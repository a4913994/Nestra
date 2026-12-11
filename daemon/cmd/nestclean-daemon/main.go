package main

import (
	"bufio"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/nestclean/daemon/internal/device"
	"github.com/nestclean/daemon/internal/ipc"
	"github.com/nestclean/daemon/internal/logx"
	"github.com/nestclean/daemon/internal/services"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

const daemonVersion = "0.2.0"

func defaultSocketPath() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return "/tmp/nestclean-daemon.sock"
	}
	return filepath.Join(home, "Library", "Application Support", "com.nestclean.app", "daemon.sock")
}

func main() {
	if len(os.Args) < 2 {
		printUsage()
		os.Exit(1)
	}

	cmd := os.Args[1]
	args := os.Args[2:]

	switch cmd {
	case "serve":
		runServe(args)
	case "ping":
		runPing(args)
	case "status":
		runStatus(args)
	case "devices":
		runDevices(args)
	case "apps":
		runApps(args)
	case "photos":
		runPhotos(args)
	case "cleanup":
		runCleanup(args)
	case "backups":
		runBackups(args)
	case "inspect":
		runInspect(args)
	case "profiles":
		runProfiles(args)
	case "wallpaper":
		runWallpaper(args)
	case "crashes":
		runCrashes(args)
	case "upload":
		runUpload(args)
	case "rpc":
		runRawRPC(args)
	case "logs":
		runLogs(args)
	case "doctor":
		runDoctor(args)
	case "version", "--version", "-v":
		fmt.Printf("nestclean %s (protocol %s)\n", daemonVersion, ipc.ProtocolVersion)
	case "help", "--help", "-h":
		printUsage()
	default:
		fmt.Fprintf(os.Stderr, "unknown command: %s\n", cmd)
		printUsage()
		os.Exit(1)
	}
}

func printUsage() {
	fmt.Fprintln(os.Stderr, `NestClean CLI — Local iPhone & Mac Space Manager (Human & AI-Agent Friendly)

Usage:
  nestclean <command> [flags]

Commands:
  status      Show daemon health, connected iPhone storage & battery summary (--json)
  devices     List USB-connected iPhones (--json)
  apps        List installed iPhone apps with disk sizes & file-sharing flags (--json)
  photos      List iPhone /DCIM photos & videos inventory (--refresh, --json)
  cleanup     Dual iPhone+Mac safe cleanup: 'cleanup scan [--json]' | 'cleanup run [--dry-run] [--json]'
  backups     List discovered local & external SSD backups (--json)
  inspect     Show genuine iPhone hardware inspection (sales channel, MDM, battery OEM) (--json)
  profiles    List installed iOS MCInstall configuration profiles & certificates (--json)
  wallpaper   Fetch real iPhone HD Home Screen wallpaper PNG (--refresh, --json)
  crashes     List and group iOS .ips/.crash reports from crashreportcopymobile (--json)
  upload      Upload a local Mac file to iPhone AFC /Downloads or App HouseArrest (--bundle-id, --dir)
  logs        Inspect unified App + Daemon JSONL execution logs (--tail N, --follow, --level, --json)
  doctor      Run full environment & USB connection self-check (--json)
  rpc         Call any JSON-RPC method directly: nestclean rpc <method> ['<json-params>']
  ping        Ping running daemon over Unix domain socket
  serve       Run embedded nestclean-daemon server (used by NestClean.app)
  version     Print version & IPC protocol version`)
}

// MARK: - Daemon Server

func runServe(args []string) {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	usbmuxPath := fs.String("usbmux", usbmux.DefaultSocketPath, "Apple usbmuxd Unix socket path")
	stateDir := fs.String("state-dir", "", "Persistent local state directory")
	watchStdin := fs.Bool("watch-stdin", false, "Exit automatically when stdin pipe closes (prevents zombie daemons)")
	_ = fs.Parse(args)

	resolvedStateDir := *stateDir
	resolvedUsbmuxPath := *usbmuxPath
	isIsolated := strings.HasPrefix(*socketPath, "/tmp/")
	if isIsolated {
		resolvedStateDir = filepath.Join(filepath.Dir(*socketPath), "state")
		resolvedUsbmuxPath = filepath.Join(filepath.Dir(*socketPath), "isolated-usbmuxd.sock")
	}

	baseCtx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	ctx, cancel := context.WithCancel(baseCtx)
	defer cancel()

	if *watchStdin {
		go func() {
			_, _ = io.Copy(io.Discard, os.Stdin)
			cancel()
		}()
	}

	srv := ipc.NewServer(*socketPath, daemonVersion)
	srv.SetShutdownHook(cancel)
	mux := usbmux.NewClient(resolvedUsbmuxPath)
	mgr := device.NewManagerWithStateDir(mux, srv, resolvedStateDir)
	mgr.RegisterHandlers()
	mgr.StartHotPlugMonitor(ctx, 0)

	if !isIsolated {
		logx.Append("daemon", "info", "daemon.start", "nestclean-daemon started", map[string]string{
			"socket":  *socketPath,
			"version": daemonVersion,
			"pid":     fmt.Sprintf("%d", os.Getpid()),
		})
	}

	fmt.Fprintf(os.Stderr, "[nestclean-daemon] listening on %s (pid=%d, version=%s)\n", *socketPath, os.Getpid(), daemonVersion)
	if err := srv.Start(ctx); err != nil {
		if !isIsolated {
			logx.Append("daemon", "error", "daemon.exit", err.Error(), nil)
		}
		fmt.Fprintf(os.Stderr, "[nestclean-daemon] fatal: %v\n", err)
		os.Exit(1)
	}
}

// MARK: - CLI RPC Client Helper

func callDaemon(socketPath, method string, params any, timeout time.Duration) (json.RawMessage, error) {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	var raw json.RawMessage
	if err := ipc.Call(ctx, socketPath, method, params, &raw); err != nil {
		return nil, fmt.Errorf("daemon RPC %q failed (%v) — is NestClean running? (socket: %s)", method, err, socketPath)
	}
	return raw, nil
}

func printPrettyJSON(raw json.RawMessage) {
	var parsed any
	if err := json.Unmarshal(raw, &parsed); err != nil {
		fmt.Println(string(raw))
		return
	}
	out, _ := json.MarshalIndent(parsed, "", "  ")
	fmt.Println(string(out))
}

func formatBytes(b int64) string {
	const (
		kb = 1000.0
		mb = kb * 1000.0
		gb = mb * 1000.0
	)
	fb := float64(b)
	switch {
	case fb >= gb:
		return fmt.Sprintf("%.1f GB", fb/gb)
	case fb >= mb:
		return fmt.Sprintf("%.1f MB", fb/mb)
	case fb >= kb:
		return fmt.Sprintf("%.0f KB", fb/kb)
	default:
		return fmt.Sprintf("%d B", b)
	}
}

// MARK: - CLI Subcommands

func runPing(args []string) {
	fs := flag.NewFlagSet("ping", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "system.ping", nil, 3*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	printPrettyJSON(raw)
}

func runStatus(args []string) {
	fs := flag.NewFlagSet("status", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)

	pingRaw, err := callDaemon(*socketPath, "system.ping", nil, 3*time.Second)
	if err != nil {
		if *asJSON {
			out, _ := json.MarshalIndent(map[string]any{"connected": false, "error": err.Error(), "socket": *socketPath}, "", "  ")
			fmt.Println(string(out))
		} else {
			fmt.Fprintf(os.Stderr, "NestClean daemon is not running (%s)\n", *socketPath)
		}
		os.Exit(1)
	}
	ovRaw, ovErr := callDaemon(*socketPath, "device.overview", map[string]any{}, 6*time.Second)
	if *asJSON {
		var pObj, oObj any
		_ = json.Unmarshal(pingRaw, &pObj)
		if ovErr == nil {
			_ = json.Unmarshal(ovRaw, &oObj)
		}
		out, _ := json.MarshalIndent(map[string]any{
			"connected": true,
			"daemon":    pObj,
			"overview":  oObj,
			"log_file":  logx.DefaultLogPath(),
		}, "", "  ")
		fmt.Println(string(out))
		return
	}

	var ping struct {
		Version string `json:"version"`
		PID     int    `json:"pid"`
	}
	_ = json.Unmarshal(pingRaw, &ping)
	fmt.Printf("Daemon:  v%s (PID %d) · %s\n", ping.Version, ping.PID, *socketPath)
	fmt.Printf("Logs:    %s\n", logx.DefaultLogPath())
	if ovErr != nil {
		fmt.Println("Device:  No iPhone connected")
		return
	}
	var ov struct {
		Device struct {
			Name           string `json:"name"`
			ModelName      string `json:"model_name"`
			ProductVersion string `json:"product_version"`
			UDID           string `json:"udid"`
		} `json:"device"`
		Storage struct {
			TotalBytes     int64 `json:"total_bytes"`
			UsedBytes      int64 `json:"used_bytes"`
			AvailableBytes int64 `json:"available_bytes"`
		} `json:"storage"`
		Battery struct {
			LevelPercent  int  `json:"level_percent"`
			HealthPercent *int `json:"health_percent"`
			CycleCount    *int `json:"cycle_count"`
		} `json:"battery"`
	}
	_ = json.Unmarshal(ovRaw, &ov)
	fmt.Printf("Device:  %s (%s · iOS %s · %s)\n", ov.Device.Name, ov.Device.ModelName, ov.Device.ProductVersion, ov.Device.UDID)
	fmt.Printf("Storage: %s free / %s total (used %s)\n", formatBytes(ov.Storage.AvailableBytes), formatBytes(ov.Storage.TotalBytes), formatBytes(ov.Storage.UsedBytes))
	healthStr := ""
	if ov.Battery.HealthPercent != nil {
		healthStr = fmt.Sprintf(" · health %d%%", *ov.Battery.HealthPercent)
	}
	cyclesStr := ""
	if ov.Battery.CycleCount != nil {
		cyclesStr = fmt.Sprintf(" · %d cycles", *ov.Battery.CycleCount)
	}
	fmt.Printf("Battery: %d%%%s%s\n", ov.Battery.LevelPercent, healthStr, cyclesStr)
}

func runDevices(args []string) {
	fs := flag.NewFlagSet("devices", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)

	raw, err := callDaemon(*socketPath, "device.list", nil, 5*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res struct {
		Devices []struct {
			UDID           string `json:"udid"`
			Name           string `json:"name"`
			ModelName      string `json:"model_name"`
			ProductVersion string `json:"product_version"`
			ConnectionType string `json:"connection_type"`
			Paired         bool   `json:"paired"`
		} `json:"devices"`
	}
	_ = json.Unmarshal(raw, &res)
	if len(res.Devices) == 0 {
		fmt.Println("No iPhone detected.")
		return
	}
	for _, d := range res.Devices {
		fmt.Printf("%-20s  %-16s  iOS %-7s  %-4s  paired=%v  %s\n", d.Name, d.ModelName, d.ProductVersion, d.ConnectionType, d.Paired, d.UDID)
	}
}

func runApps(args []string) {
	fs := flag.NewFlagSet("apps", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	limit := fs.Int("limit", 20, "Max apps to display in text mode")
	_ = fs.Parse(args)

	raw, err := callDaemon(*socketPath, "apps.list", map[string]any{}, 15*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res struct {
		Apps []struct {
			Name               string `json:"name"`
			BundleID           string `json:"bundle_id"`
			TotalDiskBytes     int64  `json:"total_disk_bytes"`
			DynamicDiskBytes   int64  `json:"dynamic_disk_bytes"`
			FileSharingEnabled bool   `json:"file_sharing_enabled"`
		} `json:"apps"`
	}
	_ = json.Unmarshal(raw, &res)
	fmt.Printf("Installed apps: %d\n", len(res.Apps))
	n := len(res.Apps)
	if *limit > 0 && n > *limit {
		n = *limit
	}
	for _, a := range res.Apps[:n] {
		share := ""
		if a.FileSharingEnabled {
			share = " [FileSharing]"
		}
		fmt.Printf("  %-24s  %9s (data %8s)%s\n", a.Name, formatBytes(a.TotalDiskBytes), formatBytes(a.DynamicDiskBytes), share)
	}
}

func runPhotos(args []string) {
	fs := flag.NewFlagSet("photos", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	refresh := fs.Bool("refresh", false, "Bypass 3-minute daemon cache and re-scan /DCIM live")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)

	raw, err := callDaemon(*socketPath, "media.index", map[string]any{"force_refresh": *refresh}, 30*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res struct {
		PhotoCount      int   `json:"photo_count"`
		VideoCount      int   `json:"video_count"`
		LargeVideoCount int   `json:"large_video_count"`
		TotalBytes      int64 `json:"total_bytes"`
		IndexedAt       string `json:"indexed_at"`
	}
	_ = json.Unmarshal(raw, &res)
	fmt.Printf("Camera Roll (/DCIM): %d photos · %d videos (%d large) · %s (indexed %s)\n",
		res.PhotoCount, res.VideoCount, res.LargeVideoCount, formatBytes(res.TotalBytes), res.IndexedAt)
}

func runCleanup(args []string) {
	if len(args) == 0 {
		fmt.Fprintln(os.Stderr, "Usage: nestclean cleanup <scan|run> [--dry-run] [--json]")
		os.Exit(1)
	}
	sub := args[0]
	fs := flag.NewFlagSet("cleanup", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	dryRun := fs.Bool("dry-run", true, "Dry-run preview without deleting (default true for CLI safety)")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args[1:])

	switch sub {
	case "scan":
		raw, err := callDaemon(*socketPath, "cleanup.scan", map[string]any{}, 25*time.Second)
		if err != nil {
			fmt.Fprintf(os.Stderr, "%v\n", err)
			os.Exit(1)
		}
		if *asJSON {
			printPrettyJSON(raw)
			return
		}
		var res struct {
			PhoneTotalBytes int64 `json:"phone_total_bytes"`
			MacTotalBytes   int64 `json:"mac_total_bytes"`
			PhoneItems      []struct {
				Title    string `json:"title"`
				ByteSize int64  `json:"byte_size"`
			} `json:"phone_items"`
			MacItems []struct {
				Title    string `json:"title"`
				ByteSize int64  `json:"byte_size"`
			} `json:"mac_items"`
		}
		_ = json.Unmarshal(raw, &res)
		fmt.Printf("Cleanable — iPhone: %s (%d items) · Mac: %s (%d items)\n",
			formatBytes(res.PhoneTotalBytes), len(res.PhoneItems), formatBytes(res.MacTotalBytes), len(res.MacItems))
		for _, it := range res.PhoneItems {
			fmt.Printf("  [iPhone] %-40s  %9s\n", it.Title, formatBytes(it.ByteSize))
		}
		for _, it := range res.MacItems {
			fmt.Printf("  [Mac]    %-40s  %9s\n", it.Title, formatBytes(it.ByteSize))
		}
	case "run":
		scanRaw, err := callDaemon(*socketPath, "cleanup.scan", map[string]any{}, 25*time.Second)
		if err != nil {
			fmt.Fprintf(os.Stderr, "%v\n", err)
			os.Exit(1)
		}
		var scan struct {
			UDID       string           `json:"udid"`
			PhoneItems []map[string]any `json:"phone_items"`
			MacItems   []map[string]any `json:"mac_items"`
		}
		_ = json.Unmarshal(scanRaw, &scan)
		var recommended []map[string]any
		for _, it := range append(scan.PhoneItems, scan.MacItems...) {
			if rec, ok := it["recommended"].(bool); ok && rec {
				recommended = append(recommended, it)
			}
		}
		execRaw, err := callDaemon(*socketPath, "cleanup.execute", map[string]any{
			"udid":    scan.UDID,
			"dry_run": *dryRun,
			"items":   recommended,
		}, 30*time.Second)
		if err != nil {
			fmt.Fprintf(os.Stderr, "%v\n", err)
			os.Exit(1)
		}
		printPrettyJSON(execRaw)
	default:
		fmt.Fprintf(os.Stderr, "unknown cleanup subcommand: %s\n", sub)
		os.Exit(1)
	}
}

func runBackups(args []string) {
	fs := flag.NewFlagSet("backups", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "backup.list", nil, 10*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	printPrettyJSON(raw)
}

func runRawRPC(args []string) {
	fs := flag.NewFlagSet("rpc", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	_ = fs.Parse(args)
	rest := fs.Args()
	if len(rest) == 0 {
		fmt.Fprintln(os.Stderr, "Usage: nestclean rpc [--socket ...] <method> ['<json-params>']")
		os.Exit(1)
	}
	method := rest[0]
	var params any
	if len(rest) >= 2 {
		if err := json.Unmarshal([]byte(rest[1]), &params); err != nil {
			fmt.Fprintf(os.Stderr, "invalid JSON params: %v\n", err)
			os.Exit(1)
		}
	}
	raw, err := callDaemon(*socketPath, method, params, 30*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	printPrettyJSON(raw)
}

func runLogs(args []string) {
	fs := flag.NewFlagSet("logs", flag.ExitOnError)
	tailN := fs.Int("tail", 40, "Show last N log entries")
	follow := fs.Bool("follow", false, "Stream new log entries continuously")
	level := fs.String("level", "", "Filter by level: info|warn|error")
	asJSON := fs.Bool("json", false, "Output raw JSONL lines")
	_ = fs.Parse(args)

	logPath := logx.DefaultLogPath()
	raw, err := os.ReadFile(logPath)
	if err != nil {
		if os.IsNotExist(err) {
			fmt.Fprintf(os.Stderr, "No logs yet at %s\n", logPath)
			return
		}
		fmt.Fprintf(os.Stderr, "read log failed: %v\n", err)
		os.Exit(1)
	}

	lines := strings.Split(strings.TrimRight(string(raw), "\n"), "\n")
	var filtered []string
	for _, line := range lines {
		if strings.TrimSpace(line) == "" {
			continue
		}
		if *level != "" {
			var e logx.Entry
			if json.Unmarshal([]byte(line), &e) == nil && e.Level != *level {
				continue
			}
		}
		filtered = append(filtered, line)
	}
	if *tailN > 0 && len(filtered) > *tailN {
		filtered = filtered[len(filtered)-*tailN:]
	}
	for _, line := range filtered {
		printLogLine(line, *asJSON)
	}

	if !*follow {
		return
	}
	f, err := os.Open(logPath)
	if err != nil {
		return
	}
	defer f.Close()
	_, _ = f.Seek(0, io.SeekEnd)
	reader := bufio.NewReader(f)
	for {
		line, err := reader.ReadString('\n')
		if err != nil {
			time.Sleep(250 * time.Millisecond)
			continue
		}
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		if *level != "" {
			var e logx.Entry
			if json.Unmarshal([]byte(line), &e) == nil && e.Level != *level {
				continue
			}
		}
		printLogLine(line, *asJSON)
	}
}

func printLogLine(raw string, asJSON bool) {
	if asJSON {
		fmt.Println(raw)
		return
	}
	var e logx.Entry
	if err := json.Unmarshal([]byte(raw), &e); err != nil {
		fmt.Println(raw)
		return
	}
	ts := e.Timestamp
	if len(ts) >= 19 {
		ts = strings.ReplaceAll(ts[:19], "T", " ")
	}
	metaStr := ""
	if len(e.Meta) > 0 {
		b, _ := json.Marshal(e.Meta)
		metaStr = " " + string(b)
	}
	fmt.Printf("%s [%-6s] %-5s %-28s %s%s\n", ts, e.Source, strings.ToUpper(e.Level), e.Event, e.Message, metaStr)
}

func runDoctor(args []string) {
	fs := flag.NewFlagSet("doctor", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)

	_, usbmuxErr := os.Stat(usbmux.DefaultSocketPath)
	_, sockErr := os.Stat(*socketPath)
	_, logErr := os.Stat(logx.DefaultLogPath())
	_, pingErr := callDaemon(*socketPath, "system.ping", nil, 2*time.Second)

	report := map[string]any{
		"usbmuxd_present": usbmuxErr == nil,
		"daemon_socket":   *socketPath,
		"socket_present":  sockErr == nil,
		"daemon_healthy":  pingErr == nil,
		"log_file":        logx.DefaultLogPath(),
		"log_present":     logErr == nil,
		"protocol":        ipc.ProtocolVersion,
	}
	if *asJSON {
		out, _ := json.MarshalIndent(report, "", "  ")
		fmt.Println(string(out))
		return
	}
	fmt.Printf("usbmuxd (/var/run/usbmuxd): %v\n", usbmuxErr == nil)
	fmt.Printf("daemon socket healthy:      %v (%s)\n", pingErr == nil, *socketPath)
	fmt.Printf("structured JSONL log:       %s (exists=%v)\n", logx.DefaultLogPath(), logErr == nil)
}

func runInspect(args []string) {
	fs := flag.NewFlagSet("inspect", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "device.overview", map[string]any{}, 10*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var ov struct {
		Device struct {
			Name            string `json:"name"`
			ModelName       string `json:"model_name"`
			ModelNumber     string `json:"model_number"`
			RegionInfo      string `json:"region_info"`
			SalesChannel    string `json:"sales_channel"`
			SerialNumber    string `json:"serial_number"`
			IsSupervised    bool   `json:"is_supervised"`
			WifiSyncEnabled bool   `json:"wifi_sync_enabled"`
		} `json:"device"`
		Battery struct {
			HealthPercent *int   `json:"health_percent"`
			CycleCount    *int   `json:"cycle_count"`
			BatteryVendor string `json:"battery_vendor"`
		} `json:"battery"`
	}
	_ = json.Unmarshal(raw, &ov)
	fmt.Printf("Device:   %s (%s)\n", ov.Device.Name, ov.Device.ModelName)
	fmt.Printf("Channel:  %s (%s %s)\n", ov.Device.SalesChannel, ov.Device.ModelNumber, ov.Device.RegionInfo)
	fmt.Printf("Serial:   %s\n", ov.Device.SerialNumber)
	fmt.Printf("MDM Lock: %v\n", ov.Device.IsSupervised)
	fmt.Printf("WiFiSync: %v\n", ov.Device.WifiSyncEnabled)
	if ov.Battery.HealthPercent != nil && ov.Battery.CycleCount != nil {
		fmt.Printf("Battery:  %d%% health, %d cycles, vendor=%s\n", *ov.Battery.HealthPercent, *ov.Battery.CycleCount, ov.Battery.BatteryVendor)
	}
}

func runProfiles(args []string) {
	fs := flag.NewFlagSet("profiles", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "profiles.list", map[string]any{}, 12*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res services.ProfilesListResult
	_ = json.Unmarshal(raw, &res)
	fmt.Printf("Installed configuration profiles: %d\n", len(res.Profiles))
	for _, p := range res.Profiles {
		fmt.Printf("  - %s (%s) managed=%v\n", p.DisplayName, p.Identifier, p.IsManaged)
	}
}

func runWallpaper(args []string) {
	fs := flag.NewFlagSet("wallpaper", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	refresh := fs.Bool("refresh", false, "Force re-read from iPhone")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "homescreen.wallpaper", map[string]any{"force_refresh": *refresh}, 15*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res services.HomeScreenWallpaperResult
	_ = json.Unmarshal(raw, &res)
	fmt.Printf("Wallpaper PNG: %s (%s, cached=%v)\n", res.LocalPath, formatBytes(res.ByteSize), res.Cached)
}

func runCrashes(args []string) {
	fs := flag.NewFlagSet("crashes", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	asJSON := fs.Bool("json", false, "Output structured JSON")
	_ = fs.Parse(args)
	raw, err := callDaemon(*socketPath, "diagnostics.crashes", map[string]any{}, 15*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	if *asJSON {
		printPrettyJSON(raw)
		return
	}
	var res services.CrashReportsResult
	_ = json.Unmarshal(raw, &res)
	fmt.Printf("Crash reports: %d files (%s)\n", res.TotalCount, formatBytes(res.TotalBytes))
	for _, g := range res.Groups {
		fmt.Printf("  %-26s  %3d crashes  %8s\n", g.ProcessName, g.Count, formatBytes(g.TotalBytes))
	}
}

func runUpload(args []string) {
	fs := flag.NewFlagSet("upload", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	bundleID := fs.String("bundle-id", "", "Target App Bundle ID (HouseArrest /Documents)")
	remoteDir := fs.String("dir", "/Downloads", "Target AFC directory (when --bundle-id is omitted)")
	_ = fs.Parse(args)
	if fs.NArg() < 1 {
		fmt.Fprintln(os.Stderr, "Usage: nestclean upload [--bundle-id <id> | --dir /Downloads] <local-file>")
		os.Exit(2)
	}
	localPath := fs.Arg(0)
	var raw json.RawMessage
	var err error
	if *bundleID != "" {
		raw, err = callDaemon(*socketPath, "apps.shared_file_upload", map[string]any{"bundle_id": *bundleID, "local_path": localPath}, 120*time.Second)
	} else {
		raw, err = callDaemon(*socketPath, "files.upload", map[string]any{"local_path": localPath, "remote_dir": *remoteDir}, 120*time.Second)
	}
	if err != nil {
		fmt.Fprintf(os.Stderr, "%v\n", err)
		os.Exit(1)
	}
	printPrettyJSON(raw)
}
