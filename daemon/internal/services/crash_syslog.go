package services

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/nestclean/daemon/internal/transport/usbmux"
)

type CrashReportEntry struct {
	Path        string `json:"path"`
	Filename    string `json:"filename"`
	ProcessName string `json:"process_name"`
	Kind        string `json:"kind"` // "app_crash" | "jetsam" | "system"
	ByteSize    int64  `json:"byte_size"`
	ModifiedAt  string `json:"modified_at"`
}

type CrashSummaryGroup struct {
	ProcessName string `json:"process_name"`
	Kind        string `json:"kind"`
	Count       int    `json:"count"`
	TotalBytes  int64  `json:"total_bytes"`
	LatestAt    string `json:"latest_at"`
}

type CrashReportsResult struct {
	Entries    []CrashReportEntry  `json:"entries"`
	Groups     []CrashSummaryGroup `json:"groups"`
	TotalCount int                 `json:"total_count"`
	TotalBytes int64               `json:"total_bytes"`
}

type CrashExportResult struct {
	RemotePath string `json:"remote_path"`
	LocalPath  string `json:"local_path"`
	ByteSize   int64  `json:"byte_size"`
}

// ParseCrashProcessName extracts the human-readable process/app name and crash kind from an iOS .ips / .crash filename.
// Examples: "WeChat-2026-12-10-142211.ips" -> ("WeChat", "app_crash"); "JetsamEvent-2026-12-10-100000.ips" -> ("JetsamEvent", "jetsam").
func ParseCrashProcessName(filename string) (string, string) {
	base := filename
	for _, ext := range []string{".synced", ".ips", ".crash", ".log", ".gz"} {
		base = strings.TrimSuffix(base, ext)
	}
	// Strip trailing "-YYYY-MM-DD-..." timestamp pattern
	parts := strings.Split(base, "-")
	proc := base
	for i := 1; i < len(parts); i++ {
		if len(parts[i]) == 4 && parts[i][0] == '2' && parts[i][1] == '0' {
			proc = strings.Join(parts[:i], "-")
			break
		}
	}
	if proc == "" {
		proc = filename
	}
	lower := strings.ToLower(proc)
	switch {
	case strings.Contains(lower, "jetsam"):
		return "内存告急 (JetsamEvent)", "jetsam"
	case strings.Contains(lower, "panic") || strings.Contains(lower, "resetcounter") || strings.Contains(lower, "stacks") || strings.Contains(lower, "analytics"):
		return proc, "system"
	default:
		return proc, "app_crash"
	}
}

// ListCrashReports enumerates real crash logs via `com.apple.crashreportcopymobile` and aggregates them by process.
func ListCrashReports(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) (CrashReportsResult, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.crashreportcopymobile")
	if err != nil {
		return CrashReportsResult{}, fmt.Errorf("连接崩溃日志服务失败：%w", err)
	}
	defer conn.Close()

	var pkt uint64 = 1
	var entries []CrashReportEntry

	var walk func(dir string, depth int)
	walk = func(dir string, depth int) {
		if depth > 2 || len(entries) >= 300 || ctx.Err() != nil {
			return
		}
		names, err := afcReadDir(conn, &pkt, dir)
		if err != nil {
			return
		}
		for _, name := range names {
			if name == "." || name == ".." || name == "" {
				continue
			}
			full := path.Join(dir, name)
			info, err := afcGetFileInfo(conn, &pkt, full)
			if err != nil {
				continue
			}
			if info["st_ifmt"] == "S_IFDIR" {
				walk(full, depth+1)
				continue
			}
			lower := strings.ToLower(name)
			if !strings.Contains(lower, ".ips") && !strings.Contains(lower, ".crash") && !strings.Contains(lower, "jetsam") {
				continue
			}
			var sz int64
			fmt.Sscanf(info["st_size"], "%d", &sz)
			modAt := ""
			var ns int64
			if _, err := fmt.Sscanf(info["st_mtime"], "%d", &ns); err == nil && ns > 0 {
				modAt = time.Unix(0, ns).UTC().Format(time.RFC3339)
			}
			proc, kind := ParseCrashProcessName(name)
			entries = append(entries, CrashReportEntry{
				Path:        full,
				Filename:    name,
				ProcessName: proc,
				Kind:        kind,
				ByteSize:    sz,
				ModifiedAt:  modAt,
			})
		}
	}
	walk("/", 0)

	sort.Slice(entries, func(i, j int) bool {
		return entries[i].ModifiedAt > entries[j].ModifiedAt
	})

	groupMap := make(map[string]*CrashSummaryGroup)
	var totalBytes int64
	for _, e := range entries {
		totalBytes += e.ByteSize
		g, ok := groupMap[e.ProcessName]
		if !ok {
			g = &CrashSummaryGroup{
				ProcessName: e.ProcessName,
				Kind:        e.Kind,
				LatestAt:    e.ModifiedAt,
			}
			groupMap[e.ProcessName] = g
		}
		g.Count++
		g.TotalBytes += e.ByteSize
		if e.ModifiedAt > g.LatestAt {
			g.LatestAt = e.ModifiedAt
		}
	}

	groups := make([]CrashSummaryGroup, 0, len(groupMap))
	for _, g := range groupMap {
		groups = append(groups, *g)
	}
	sort.Slice(groups, func(i, j int) bool {
		if groups[i].Count != groups[j].Count {
			return groups[i].Count > groups[j].Count
		}
		return groups[i].LatestAt > groups[j].LatestAt
	})

	return CrashReportsResult{
		Entries:    entries,
		Groups:     groups,
		TotalCount: len(entries),
		TotalBytes: totalBytes,
	}, nil
}

// ExportCrashReport copies a single .ips / .crash report from `com.apple.crashreportcopymobile` onto Mac.
func ExportCrashReport(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, remotePath, destDir string) (CrashExportResult, error) {
	clean := path.Clean("/" + strings.TrimPrefix(remotePath, "/"))
	if clean == "/" || strings.Contains(clean, "..") {
		return CrashExportResult{}, fmt.Errorf("invalid crash report path: %s", remotePath)
	}
	if destDir == "" {
		home, _ := os.UserHomeDir()
		destDir = filepath.Join(home, "Downloads", "NestClean-Archive", "CrashReports")
	}
	if err := os.MkdirAll(destDir, 0o755); err != nil {
		return CrashExportResult{}, err
	}

	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.crashreportcopymobile")
	if err != nil {
		return CrashExportResult{}, err
	}
	defer conn.Close()

	var pkt uint64 = 1
	localPath := filepath.Join(destDir, filepath.Base(clean))
	written, _, err := afcDownloadFile(conn, &pkt, clean, localPath)
	if err != nil {
		return CrashExportResult{}, err
	}
	return CrashExportResult{
		RemotePath: clean,
		LocalPath:  localPath,
		ByteSize:   written,
	}, nil
}

// StreamSyslog connects to `com.apple.syslog_relay` and invokes `onLine` for each live iOS console log line
// until `ctx` is canceled (zero zombie goroutine guarantee).
func StreamSyslog(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, onLine func(string)) error {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.syslog_relay")
	if err != nil {
		return fmt.Errorf("连接实时日志服务失败：%w", err)
	}
	go func() {
		<-ctx.Done()
		_ = conn.Close()
	}()
	defer conn.Close()

	reader := bufio.NewReaderSize(conn, 32*1024)
	for {
		if ctx.Err() != nil {
			return nil
		}
		_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		chunk, err := reader.ReadBytes(0x00)
		if len(chunk) > 0 {
			cleaned := bytes.TrimRight(chunk, "\x00\r\n")
			for _, rawLine := range bytes.Split(cleaned, []byte{'\n'}) {
				line := strings.TrimSpace(string(bytes.TrimRight(rawLine, "\r\x00")))
				if line != "" && onLine != nil {
					onLine(line)
				}
			}
		}
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			if ne, ok := err.(interface{ Timeout() bool }); ok && ne.Timeout() {
				continue
			}
			return err
		}
	}
}
