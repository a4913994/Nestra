package usbmux

import (
	"context"
	"net"
	"os"
	"path/filepath"
	"testing"

	"github.com/nestclean/daemon/internal/protocol/plist"
)

func TestListDevicesMockUsbmuxd(t *testing.T) {
	tmpDir, err := os.MkdirTemp("/tmp", "nc-mux-*")
	if err != nil {
		t.Fatalf("mkdirtemp: %v", err)
	}
	defer os.RemoveAll(tmpDir)
	sock := filepath.Join(tmpDir, "usbmuxd")

	ln, err := net.Listen("unix", sock)
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	defer ln.Close()

	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		req, err := ReadPlistPacket(conn)
		if err != nil {
			return
		}
		if plist.GetString(req, "MessageType") == "ListDevices" {
			_ = WritePlistPacket(conn, 1, map[string]any{
				"DeviceList": []any{
					map[string]any{
						"DeviceID":    7,
						"MessageType": "Attached",
						"Properties": map[string]any{
							"SerialNumber":   "00008130-0011223344556677",
							"ProductID":      4776,
							"ConnectionType": "USB",
							"LocationID":     1048576,
						},
					},
				},
			})
		}
	}()

	client := NewClient(sock)
	devices, err := client.ListDevices(context.Background())
	if err != nil {
		t.Fatalf("ListDevices failed: %v", err)
	}
	if len(devices) != 1 {
		t.Fatalf("expected 1 device, got %d", len(devices))
	}
	if devices[0].UDID != "00008130-0011223344556677" || devices[0].DeviceID != 7 || devices[0].ConnectionType != "USB" {
		t.Fatalf("unexpected device: %+v", devices[0])
	}
}

func TestListenEventsMockUsbmuxd(t *testing.T) {
	tmpDir, err := os.MkdirTemp("/tmp", "nc-mux-l-*")
	if err != nil {
		t.Fatalf("mkdirtemp: %v", err)
	}
	defer os.RemoveAll(tmpDir)
	sock := filepath.Join(tmpDir, "usbmuxd")

	ln, err := net.Listen("unix", sock)
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	defer ln.Close()

	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		req, err := ReadPlistPacket(conn)
		if err != nil || plist.GetString(req, "MessageType") != "Listen" {
			return
		}
		_ = WritePlistPacket(conn, 1, map[string]any{"MessageType": "Result", "Number": 0})
		_ = WritePlistPacket(conn, 0, map[string]any{"MessageType": "Attached", "DeviceID": 9})
		_ = WritePlistPacket(conn, 0, map[string]any{"MessageType": "Detached", "DeviceID": 9})
	}()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	var events []ListenEvent
	client := NewClient(sock)
	_ = client.Listen(ctx, func(ev ListenEvent) {
		events = append(events, ev)
		if len(events) >= 2 {
			cancel()
		}
	})

	if len(events) != 2 || events[0].MessageType != "Attached" || events[1].MessageType != "Detached" {
		t.Fatalf("unexpected listen events: %+v", events)
	}
}
