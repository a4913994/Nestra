package device

import (
	"context"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/nestclean/daemon/internal/ipc"
	"github.com/nestclean/daemon/internal/services"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

func TestDeviceListAndDemoOverviewRPC(t *testing.T) {
	tmpDir, err := os.MkdirTemp("/tmp", "nc-dev-*")
	if err != nil {
		t.Fatalf("mkdirtemp: %v", err)
	}
	defer os.RemoveAll(tmpDir)

	sock := filepath.Join(tmpDir, "d.sock")
	srv := ipc.NewServer(sock, "0.2.0-test")
	// Point usbmux at non-existent path so test is deterministic regardless of attached hardware.
	mgr := NewManager(usbmux.NewClient(filepath.Join(tmpDir, "no-usbmuxd")), srv)
	mgr.RegisterHandlers()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = srv.Start(ctx) }()

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		if c, err := net.Dial("unix", sock); err == nil {
			_ = c.Close()
			break
		}
		time.Sleep(15 * time.Millisecond)
	}
	defer srv.Close()

	// 1. Without demo mode and no hardware, device.list returns empty list.
	var listRes DeviceListResult
	if err := ipc.Call(ctx, sock, "device.list", nil, &listRes); err != nil {
		t.Fatalf("device.list: %v", err)
	}
	if len(listRes.Devices) != 0 || listRes.DemoMode {
		t.Fatalf("expected 0 devices, got %+v", listRes)
	}

	// 2. Enable demo mode -> returns synthetic Demo iPhone 16 Pro with explicit is_demo=true.
	var demoRes SetDemoModeResult
	if err := ipc.Call(ctx, sock, "device.set_demo_mode", SetDemoModeParams{Enabled: true}, &demoRes); err != nil {
		t.Fatalf("device.set_demo_mode: %v", err)
	}
	if !demoRes.DemoMode {
		t.Fatalf("expected demo_mode=true")
	}

	var overview services.DeviceOverview
	if err := ipc.Call(ctx, sock, "device.overview", nil, &overview); err != nil {
		t.Fatalf("device.overview: %v", err)
	}
	if !overview.Device.IsDemo || overview.Device.ModelName != "iPhone 16 Pro" || overview.Storage.TotalBytes == 0 {
		t.Fatalf("unexpected overview: %+v", overview)
	}
}
