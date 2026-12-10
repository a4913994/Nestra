package ipc

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func startTestServer(t *testing.T) (*Server, string, context.CancelFunc) {
	t.Helper()
	// Keep Unix domain socket path well under macOS's 104-byte sun_path limit.
	tmpDir, err := os.MkdirTemp("/tmp", "nc-*")
	if err != nil {
		t.Fatalf("mkdirtemp: %v", err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(tmpDir) })
	sock := filepath.Join(tmpDir, "d.sock")
	srv := NewServer(sock, "0.1.0-test")
	ctx, cancel := context.WithCancel(context.Background())

	errCh := make(chan error, 1)
	go func() {
		errCh <- srv.Start(ctx)
	}()

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		conn, err := net.Dial("unix", sock)
		if err == nil {
			_ = conn.Close()
			break
		}
		time.Sleep(15 * time.Millisecond)
	}

	t.Cleanup(func() {
		cancel()
		_ = srv.Close()
		select {
		case err := <-errCh:
			if err != nil {
				t.Errorf("server exited with error: %v", err)
			}
		case <-time.After(2 * time.Second):
			t.Errorf("server did not shut down in time")
		}
	})

	return srv, sock, cancel
}

func TestPingAndUnknownMethod(t *testing.T) {
	_, sock, _ := startTestServer(t)

	var pong PingResult
	if err := Call(context.Background(), sock, "system.ping", nil, &pong); err != nil {
		t.Fatalf("system.ping failed: %v", err)
	}
	if pong.Status != "ok" || pong.Version != "0.1.0-test" {
		t.Fatalf("unexpected pong: %+v", pong)
	}

	err := Call(context.Background(), sock, "does.not.exist", nil, nil)
	rpcErr, ok := err.(*RPCError)
	if !ok || rpcErr.Code != CodeMethodNotFound {
		t.Fatalf("expected CodeMethodNotFound, got: %v", err)
	}
}

func TestDemoJobStreamingAndCancellation(t *testing.T) {
	_, sock, _ := startTestServer(t)

	conn, err := net.Dial("unix", sock)
	if err != nil {
		t.Fatalf("dial unix: %v", err)
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))

	startReq, _ := json.Marshal(Request{
		JSONRPC: "2.0",
		ID:      "1",
		Method:  "system.demo_job",
		Params:  json.RawMessage(`{"steps": 20, "interval_ms": 25}`),
	})
	if _, err := conn.Write(append(startReq, '\n')); err != nil {
		t.Fatalf("write startReq: %v", err)
	}

	reader := bufio.NewReader(conn)
	line, err := reader.ReadBytes('\n')
	if err != nil {
		t.Fatalf("read startResp: %v", err)
	}
	var startResp Response
	if err := json.Unmarshal(line, &startResp); err != nil || startResp.Error != nil {
		t.Fatalf("bad startResp: %v, err=%v", string(line), err)
	}
	var started JobStartResult
	if err := json.Unmarshal(startResp.Result, &started); err != nil || started.JobID == "" {
		t.Fatalf("missing job id: %s", string(startResp.Result))
	}

	// Read at least one progress notification, then cancel the job.
	line, err = reader.ReadBytes('\n')
	if err != nil {
		t.Fatalf("read first progress: %v", err)
	}
	var note Notification
	if err := json.Unmarshal(line, &note); err != nil || note.Method != "event.job.progress" {
		t.Fatalf("unexpected notification: %s", string(line))
	}

	var cancelRes CancelJobResult
	if err := Call(context.Background(), sock, "job.cancel", CancelJobParams{JobID: started.JobID}, &cancelRes); err != nil {
		t.Fatalf("job.cancel failed: %v", err)
	}
	if !cancelRes.Canceled {
		t.Fatalf("expected canceled=true")
	}

	// Wait for terminal canceled event.
	gotCanceled := false
	for i := 0; i < 20; i++ {
		line, err := reader.ReadBytes('\n')
		if err != nil {
			t.Fatalf("read canceled event: %v", err)
		}
		var n Notification
		if err := json.Unmarshal(line, &n); err != nil || n.Method != "event.job.progress" {
			continue
		}
		var ev JobProgressEvent
		if err := json.Unmarshal(n.Params, &ev); err != nil {
			continue
		}
		if ev.JobID == started.JobID && ev.Done && ev.Canceled {
			gotCanceled = true
			break
		}
	}
	if !gotCanceled {
		t.Fatalf("never received terminal canceled progress event")
	}
}
