package ipc

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"time"
)

// Handler handles a single JSON-RPC method invocation.
type Handler func(ctx context.Context, params json.RawMessage) (any, *RPCError)

type clientConn struct {
	conn net.Conn
	mu   sync.Mutex
}

func (c *clientConn) writeJSON(v any) error {
	b, err := json.Marshal(v)
	if err != nil {
		return err
	}
	b = append(b, '\n')
	c.mu.Lock()
	defer c.mu.Unlock()
	_, err = c.conn.Write(b)
	return err
}

// JobManager tracks active cancellable background tasks inside the daemon.
type JobManager struct {
	mu      sync.Mutex
	seq     atomic.Uint64
	cancels map[string]context.CancelFunc
}

func NewJobManager() *JobManager {
	return &JobManager{
		cancels: make(map[string]context.CancelFunc),
	}
}

func (jm *JobManager) Start(parent context.Context, prefix string) (string, context.Context, func()) {
	id := fmt.Sprintf("%s-%d", prefix, jm.seq.Add(1))
	ctx, cancel := context.WithCancel(parent)
	jm.mu.Lock()
	jm.cancels[id] = cancel
	jm.mu.Unlock()
	cleanup := func() {
		cancel()
		jm.mu.Lock()
		delete(jm.cancels, id)
		jm.mu.Unlock()
	}
	return id, ctx, cleanup
}

func (jm *JobManager) Cancel(jobID string) bool {
	jm.mu.Lock()
	cancel, ok := jm.cancels[jobID]
	jm.mu.Unlock()
	if !ok {
		return false
	}
	cancel()
	return true
}

func (jm *JobManager) CancelAll() {
	jm.mu.Lock()
	cancels := make([]context.CancelFunc, 0, len(jm.cancels))
	for _, cancel := range jm.cancels {
		cancels = append(cancels, cancel)
	}
	jm.cancels = make(map[string]context.CancelFunc)
	jm.mu.Unlock()
	for _, cancel := range cancels {
		cancel()
	}
}

// Server serves NDJSON JSON-RPC 2.0 over a Unix Domain Socket.
type Server struct {
	socketPath string
	version    string
	startedAt  time.Time

	mu        sync.RWMutex
	handlers  map[string]Handler
	clients   map[*clientConn]struct{}
	listener  net.Listener
	onShutdown func()

	jobs *JobManager
	wg   sync.WaitGroup
}

func NewServer(socketPath, version string) *Server {
	s := &Server{
		socketPath: socketPath,
		version:    version,
		startedAt:  time.Now(),
		handlers:   make(map[string]Handler),
		clients:    make(map[*clientConn]struct{}),
		jobs:       NewJobManager(),
	}
	s.registerBuiltinHandlers()
	return s
}

func (s *Server) SetShutdownHook(fn func()) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.onShutdown = fn
}

func (s *Server) Jobs() *JobManager {
	return s.jobs
}

func (s *Server) SocketPath() string {
	return s.socketPath
}

func (s *Server) Register(method string, handler Handler) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.handlers[method] = handler
}

func (s *Server) registerBuiltinHandlers() {
	s.Register("system.ping", func(ctx context.Context, params json.RawMessage) (any, *RPCError) {
		return PingResult{
			Status:          "ok",
			PID:             os.Getpid(),
			Version:         s.version,
			ProtocolVersion: ProtocolVersion,
			UptimeSeconds:   int64(time.Since(s.startedAt).Seconds()),
			SocketPath:      s.socketPath,
		}, nil
	})

	s.Register("system.shutdown", func(ctx context.Context, params json.RawMessage) (any, *RPCError) {
		s.mu.RLock()
		hook := s.onShutdown
		s.mu.RUnlock()
		go func() {
			time.Sleep(30 * time.Millisecond)
			if hook != nil {
				hook()
			} else {
				_ = s.Close()
			}
		}()
		return map[string]any{"shutting_down": true}, nil
	})

	s.Register("job.cancel", func(ctx context.Context, params json.RawMessage) (any, *RPCError) {
		var p CancelJobParams
		if err := json.Unmarshal(params, &p); err != nil || p.JobID == "" {
			return nil, &RPCError{Code: CodeInvalidParams, Message: "job_id is required"}
		}
		canceled := s.jobs.Cancel(p.JobID)
		if !canceled {
			return nil, &RPCError{Code: CodeJobNotFound, Message: fmt.Sprintf("job not active: %s", p.JobID)}
		}
		return CancelJobResult{JobID: p.JobID, Canceled: true}, nil
	})

	// system.demo_job exercises streaming progress notifications and cancellation.
	s.Register("system.demo_job", func(ctx context.Context, params json.RawMessage) (any, *RPCError) {
		var p DemoJobParams
		if len(params) > 0 {
			if err := json.Unmarshal(params, &p); err != nil {
				return nil, &RPCError{Code: CodeInvalidParams, Message: "invalid demo_job params", Data: err.Error()}
			}
		}
		if p.Steps <= 0 {
			p.Steps = 5
		}
		if p.IntervalMS <= 0 {
			p.IntervalMS = 80
		}

		jobID, jobCtx, cleanup := s.jobs.Start(context.Background(), "demo")
		s.wg.Add(1)
		go func() {
			defer s.wg.Done()
			defer cleanup()
			ticker := time.NewTicker(time.Duration(p.IntervalMS) * time.Millisecond)
			defer ticker.Stop()

			for i := 1; i <= p.Steps; i++ {
				select {
				case <-jobCtx.Done():
					s.Publish("event.job.progress", JobProgressEvent{
						JobID:    jobID,
						Stage:    "canceled",
						Progress: float64(i-1) / float64(p.Steps),
						Message:  "Task canceled",
						Done:     true,
						Canceled: true,
					})
					return
				case <-ticker.C:
					done := i == p.Steps
					stage := "running"
					msg := fmt.Sprintf("Step %d of %d", i, p.Steps)
					if done {
						stage = "completed"
						msg = "Demo job completed"
					}
					s.Publish("event.job.progress", JobProgressEvent{
						JobID:    jobID,
						Stage:    stage,
						Progress: float64(i) / float64(p.Steps),
						Message:  msg,
						Done:     done,
					})
				}
			}
		}()

		return JobStartResult{JobID: jobID}, nil
	})
}

// Publish broadcasts a server-initiated JSON-RPC notification to all connected clients.
func (s *Server) Publish(method string, params any) {
	raw, err := json.Marshal(params)
	if err != nil {
		return
	}
	note := Notification{
		JSONRPC: "2.0",
		Method:  method,
		Params:  raw,
	}

	s.mu.RLock()
	conns := make([]*clientConn, 0, len(s.clients))
	for c := range s.clients {
		conns = append(conns, c)
	}
	s.mu.RUnlock()

	for _, c := range conns {
		_ = c.writeJSON(note)
	}
}

// Start binds the Unix Domain Socket and begins accepting client connections.
func (s *Server) Start(ctx context.Context) error {
	if err := os.MkdirAll(filepath.Dir(s.socketPath), 0o700); err != nil {
		return fmt.Errorf("create socket dir: %w", err)
	}
	// Remove stale socket file if present.
	if err := os.Remove(s.socketPath); err != nil && !errors.Is(err, os.ErrNotExist) {
		return fmt.Errorf("remove stale socket: %w", err)
	}

	ln, err := net.Listen("unix", s.socketPath)
	if err != nil {
		return fmt.Errorf("listen unix %s: %w", s.socketPath, err)
	}
	if err := os.Chmod(s.socketPath, 0o600); err != nil {
		_ = ln.Close()
		return fmt.Errorf("chmod socket: %w", err)
	}

	s.mu.Lock()
	s.listener = ln
	s.mu.Unlock()

	go func() {
		<-ctx.Done()
		_ = s.Close()
	}()

	for {
		conn, err := ln.Accept()
		if err != nil {
			if errors.Is(err, net.ErrClosed) || ctx.Err() != nil {
				return nil
			}
			continue
		}
		cc := &clientConn{conn: conn}
		s.mu.Lock()
		s.clients[cc] = struct{}{}
		s.mu.Unlock()

		s.wg.Add(1)
		go s.handleConn(ctx, cc)
	}
}

func (s *Server) handleConn(ctx context.Context, cc *clientConn) {
	defer s.wg.Done()
	defer func() {
		s.mu.Lock()
		delete(s.clients, cc)
		s.mu.Unlock()
		_ = cc.conn.Close()
	}()

	reader := bufio.NewReaderSize(cc.conn, 64*1024)
	for {
		line, err := reader.ReadBytes('\n')
		if err != nil {
			if errors.Is(err, io.EOF) || errors.Is(err, net.ErrClosed) {
				return
			}
			return
		}
		if len(line) == 0 {
			continue
		}

		var req Request
		if err := json.Unmarshal(line, &req); err != nil {
			_ = cc.writeJSON(Response{
				JSONRPC: "2.0",
				Error:   &RPCError{Code: CodeParseError, Message: "invalid JSON", Data: err.Error()},
			})
			continue
		}
		if req.JSONRPC != "2.0" || req.Method == "" {
			_ = cc.writeJSON(Response{
				JSONRPC: "2.0",
				ID:      req.ID,
				Error:   &RPCError{Code: CodeInvalidRequest, Message: "invalid JSON-RPC 2.0 request"},
			})
			continue
		}

		s.mu.RLock()
		handler, ok := s.handlers[req.Method]
		s.mu.RUnlock()
		if !ok {
			_ = cc.writeJSON(Response{
				JSONRPC: "2.0",
				ID:      req.ID,
				Error:   &RPCError{Code: CodeMethodNotFound, Message: fmt.Sprintf("method not found: %s", req.Method)},
			})
			continue
		}

		res, rpcErr := handler(ctx, req.Params)
		resp := Response{
			JSONRPC: "2.0",
			ID:      req.ID,
		}
		if rpcErr != nil {
			resp.Error = rpcErr
		} else {
			raw, marshalErr := json.Marshal(res)
			if marshalErr != nil {
				resp.Error = &RPCError{Code: CodeInternalError, Message: "failed to encode result", Data: marshalErr.Error()}
			} else {
				resp.Result = raw
			}
		}
		if err := cc.writeJSON(resp); err != nil {
			return
		}
	}
}

// Close shuts down the listener, cancels active jobs, closes client connections, and removes the socket file.
func (s *Server) Close() error {
	s.jobs.CancelAll()

	s.mu.Lock()
	ln := s.listener
	s.listener = nil
	conns := make([]*clientConn, 0, len(s.clients))
	for c := range s.clients {
		conns = append(conns, c)
	}
	s.mu.Unlock()

	var firstErr error
	if ln != nil {
		if err := ln.Close(); err != nil && !errors.Is(err, net.ErrClosed) {
			firstErr = err
		}
	}
	for _, c := range conns {
		_ = c.conn.Close()
	}
	s.wg.Wait()
	_ = os.Remove(s.socketPath)
	return firstErr
}
