package ipc

import (
	"encoding/json"
	"fmt"
)

const ProtocolVersion = "1.0.0"

// ErrorCode follows JSON-RPC 2.0 error conventions plus daemon-specific codes.
const (
	CodeParseError     = -32700
	CodeInvalidRequest = -32600
	CodeMethodNotFound = -32601
	CodeInvalidParams  = -32602
	CodeInternalError  = -32603
	CodeJobNotFound    = -32001
	CodeJobCanceled    = -32002
)

type Request struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      string          `json:"id"`
	Method  string          `json:"method"`
	Params  json.RawMessage `json:"params,omitempty"`
}

type Response struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      string          `json:"id"`
	Result  json.RawMessage `json:"result,omitempty"`
	Error   *RPCError       `json:"error,omitempty"`
}

type Notification struct {
	JSONRPC string          `json:"jsonrpc"`
	Method  string          `json:"method"`
	Params  json.RawMessage `json:"params,omitempty"`
}

type RPCError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
	Data    string `json:"data,omitempty"`
}

func (e *RPCError) Error() string {
	if e.Data != "" {
		return fmt.Sprintf("rpc error %d: %s (%s)", e.Code, e.Message, e.Data)
	}
	return fmt.Sprintf("rpc error %d: %s", e.Code, e.Message)
}

type PingResult struct {
	Status          string `json:"status"`
	PID             int    `json:"pid"`
	Version         string `json:"version"`
	ProtocolVersion string `json:"protocol_version"`
	UptimeSeconds   int64  `json:"uptime_seconds"`
	SocketPath      string `json:"socket_path"`
}

type JobStartResult struct {
	JobID string `json:"job_id"`
}

type JobProgressEvent struct {
	JobID    string  `json:"job_id"`
	Stage    string  `json:"stage"`
	Progress float64 `json:"progress"`
	Message  string  `json:"message"`
	Done     bool    `json:"done"`
	Canceled bool    `json:"canceled,omitempty"`
	Error    string  `json:"error,omitempty"`
}

type CancelJobParams struct {
	JobID string `json:"job_id"`
}

type CancelJobResult struct {
	JobID    string `json:"job_id"`
	Canceled bool   `json:"canceled"`
}

type DemoJobParams struct {
	Steps      int `json:"steps,omitempty"`
	IntervalMS int `json:"interval_ms,omitempty"`
}
