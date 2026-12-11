package logx

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"time"
)

// Entry is the unified JSONL log record shared by both the Go daemon and Swift macOS app
// at ~/Library/Logs/NestClean/nestclean.jsonl (human-readable & AI-agent-friendly).
type Entry struct {
	Timestamp string            `json:"ts"`
	Source    string            `json:"source"` // "daemon" | "app" | "cli"
	Level     string            `json:"level"`  // "info" | "warn" | "error"
	Event     string            `json:"event"`
	Message   string            `json:"message"`
	Meta      map[string]string `json:"meta,omitempty"`
}

var writeMu sync.Mutex

// DefaultLogPath returns ~/Library/Logs/NestClean/nestclean.jsonl.
func DefaultLogPath() string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return filepath.Join(os.TempDir(), "nestclean.jsonl")
	}
	return filepath.Join(home, "Library", "Logs", "NestClean", "nestclean.jsonl")
}

// Append writes a single structured JSONL entry with automatic 5 MB log rotation.
func Append(source, level, event, message string, meta map[string]string) {
	p := DefaultLogPath()
	writeMu.Lock()
	defer writeMu.Unlock()

	_ = os.MkdirAll(filepath.Dir(p), 0o700)
	if info, err := os.Stat(p); err == nil && info.Size() > 5*1024*1024 {
		_ = os.Rename(p, p+".1")
	}

	e := Entry{
		Timestamp: time.Now().UTC().Format(time.RFC3339Nano),
		Source:    source,
		Level:     level,
		Event:     event,
		Message:   message,
		Meta:      meta,
	}
	raw, err := json.Marshal(e)
	if err != nil {
		return
	}
	raw = append(raw, '\n')
	f, err := os.OpenFile(p, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600)
	if err != nil {
		return
	}
	defer f.Close()
	_, _ = f.Write(raw)
}
