package main

import (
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
	case "devices":
		runDevices(args)
	case "version":
		fmt.Printf("nestclean-daemon %s (protocol %s)\n", daemonVersion, ipc.ProtocolVersion)
	default:
		fmt.Fprintf(os.Stderr, "unknown command: %s\n", cmd)
		printUsage()
		os.Exit(1)
	}
}

func printUsage() {
	fmt.Fprintln(os.Stderr, "Usage: nestclean-daemon <serve|ping|devices|version> [flags]")
}

func runServe(args []string) {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	usbmuxPath := fs.String("usbmux", usbmux.DefaultSocketPath, "Apple usbmuxd Unix socket path")
	stateDir := fs.String("state-dir", "", "Persistent local state directory")
	watchStdin := fs.Bool("watch-stdin", false, "Exit automatically when stdin pipe closes (prevents zombie daemons)")
	_ = fs.Parse(args)

	resolvedStateDir := *stateDir
	resolvedUsbmuxPath := *usbmuxPath
	if strings.HasPrefix(*socketPath, "/tmp/") {
		// Keep temporary/test daemon instances strictly isolated from user state and physical USB hardware.
		if resolvedStateDir == "" {
			resolvedStateDir = filepath.Join(filepath.Dir(*socketPath), "state")
		}
		if resolvedUsbmuxPath == usbmux.DefaultSocketPath {
			resolvedUsbmuxPath = filepath.Join(filepath.Dir(*socketPath), "isolated-usbmuxd.sock")
		}
	}

	baseCtx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	ctx, cancel := context.WithCancel(baseCtx)
	defer cancel()

	// Ship-Readiness #10: when launched by NestClean.app with a stdin pipe,
	// closing the pipe (normal quit OR parent SIGKILL crash) immediately tears down this daemon.
	if *watchStdin {
		go func() {
			_, _ = io.Copy(io.Discard, os.Stdin)
			cancel()
		}()
	}

	srv := ipc.NewServer(*socketPath, daemonVersion)
	srv.SetShutdownHook(cancel)
	mux := usbmux.NewClient(resolvedUsbmuxPath)
	devMgr := device.NewManagerWithStateDir(mux, srv, resolvedStateDir)
	devMgr.RegisterHandlers()
	devMgr.StartHotPlugMonitor(ctx, 0)

	fmt.Fprintf(os.Stderr, "[nestclean-daemon] listening on %s (pid=%d, version=%s)\n", *socketPath, os.Getpid(), daemonVersion)
	if err := srv.Start(ctx); err != nil {
		fmt.Fprintf(os.Stderr, "[nestclean-daemon] fatal: %v\n", err)
		os.Exit(1)
	}
}

func runPing(args []string) {
	fs := flag.NewFlagSet("ping", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	_ = fs.Parse(args)

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()

	var result ipc.PingResult
	if err := ipc.Call(ctx, *socketPath, "system.ping", nil, &result); err != nil {
		fmt.Fprintf(os.Stderr, "ping failed: %v\n", err)
		os.Exit(1)
	}
	printJSON(result)
}

func runDevices(args []string) {
	fs := flag.NewFlagSet("devices", flag.ExitOnError)
	socketPath := fs.String("socket", defaultSocketPath(), "Unix domain socket path")
	_ = fs.Parse(args)

	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()

	var result device.DeviceListResult
	if err := ipc.Call(ctx, *socketPath, "device.list", nil, &result); err != nil {
		fmt.Fprintf(os.Stderr, "devices query failed: %v\n", err)
		os.Exit(1)
	}
	printJSON(result)
}

func printJSON(v any) {
	enc := json.NewEncoder(os.Stdout)
	enc.SetIndent("", "  ")
	_ = enc.Encode(v)
}
