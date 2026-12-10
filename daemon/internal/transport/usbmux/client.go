package usbmux

import (
	"context"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"sync/atomic"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
)

const (
	DefaultSocketPath = "/var/run/usbmuxd"
	protoVersionPlist = 1
	msgTypePlist      = 8
)

// AttachedDevice represents an iOS device reported by Apple's usbmuxd daemon.
type AttachedDevice struct {
	DeviceID       int64  `json:"device_id"`
	UDID           string `json:"udid"`
	ProductID      int64  `json:"product_id"`
	ConnectionType string `json:"connection_type"`
	LocationID     int64  `json:"location_id"`
}

// PairRecord holds the TLS identity and escrow bag returned by usbmuxd ReadPairRecord.
type PairRecord struct {
	HostCertificate   []byte
	HostPrivateKey    []byte
	DeviceCertificate []byte
	RootCertificate   []byte
	HostID            string
	SystemBUID        string
	EscrowBag         []byte
}

// Client speaks Apple's usbmuxd plist framing protocol over /var/run/usbmuxd.
type Client struct {
	socketPath string
	tagSeq     atomic.Uint32
}

func NewClient(socketPath string) *Client {
	if socketPath == "" {
		socketPath = DefaultSocketPath
	}
	return &Client{socketPath: socketPath}
}

func (c *Client) SocketPath() string {
	return c.socketPath
}

func (c *Client) nextTag() uint32 {
	return c.tagSeq.Add(1)
}

func (c *Client) dial(ctx context.Context) (net.Conn, error) {
	var d net.Dialer
	conn, err := d.DialContext(ctx, "unix", c.socketPath)
	if err != nil {
		return nil, fmt.Errorf("dial usbmuxd (%s): %w", c.socketPath, err)
	}
	return conn, nil
}

// WritePlistPacket writes a 16-byte little-endian usbmuxd header followed by XML plist payload.
func WritePlistPacket(w io.Writer, tag uint32, body map[string]any) error {
	payload, err := plist.MarshalXML(body)
	if err != nil {
		return err
	}
	header := make([]byte, 16)
	binary.LittleEndian.PutUint32(header[0:4], uint32(16+len(payload)))
	binary.LittleEndian.PutUint32(header[4:8], protoVersionPlist)
	binary.LittleEndian.PutUint32(header[8:12], msgTypePlist)
	binary.LittleEndian.PutUint32(header[12:16], tag)

	if _, err := w.Write(header); err != nil {
		return err
	}
	_, err = w.Write(payload)
	return err
}

// ReadPlistPacket reads a single usbmuxd plist packet.
func ReadPlistPacket(r io.Reader) (map[string]any, error) {
	header := make([]byte, 16)
	if _, err := io.ReadFull(r, header); err != nil {
		return nil, err
	}
	totalLen := binary.LittleEndian.Uint32(header[0:4])
	if totalLen < 16 || totalLen > 16*1024*1024 {
		return nil, fmt.Errorf("invalid usbmuxd packet length: %d", totalLen)
	}
	payload := make([]byte, totalLen-16)
	if _, err := io.ReadFull(r, payload); err != nil {
		return nil, err
	}
	val, err := plist.UnmarshalXML(payload)
	if err != nil {
		return nil, err
	}
	dict, ok := plist.AsDict(val)
	if !ok {
		return nil, fmt.Errorf("usbmuxd response was not a dict")
	}
	return dict, nil
}

// ListDevices queries usbmuxd for currently attached USB/Network iOS devices.
func (c *Client) ListDevices(ctx context.Context) ([]AttachedDevice, error) {
	conn, err := c.dial(ctx)
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	} else {
		_ = conn.SetDeadline(time.Now().Add(3 * time.Second))
	}

	req := map[string]any{
		"MessageType":         "ListDevices",
		"ClientVersionString": "NestClean-0.1.0",
		"ProgName":            "NestClean",
		"kLibUSBMuxVersion":   3,
	}
	if err := WritePlistPacket(conn, c.nextTag(), req); err != nil {
		return nil, err
	}
	resp, err := ReadPlistPacket(conn)
	if err != nil {
		return nil, err
	}

	rawList, _ := resp["DeviceList"].([]any)
	devices := make([]AttachedDevice, 0, len(rawList))
	for _, entry := range rawList {
		item, ok := plist.AsDict(entry)
		if !ok {
			continue
		}
		devID, _ := plist.GetInt64(item, "DeviceID")
		props, _ := plist.AsDict(item["Properties"])
		if props == nil {
			continue
		}
		udid := plist.GetString(props, "SerialNumber")
		if udid == "" {
			continue
		}
		prodID, _ := plist.GetInt64(props, "ProductID")
		locID, _ := plist.GetInt64(props, "LocationID")
		connType := plist.GetString(props, "ConnectionType")
		if connType == "" {
			connType = "USB"
		}
		devices = append(devices, AttachedDevice{
			DeviceID:       devID,
			UDID:           udid,
			ProductID:      prodID,
			ConnectionType: connType,
			LocationID:     locID,
		})
	}
	return devices, nil
}

// ReadPairRecord fetches the macOS pairing record for a paired iPhone UDID.
func (c *Client) ReadPairRecord(ctx context.Context, udid string) (*PairRecord, error) {
	conn, err := c.dial(ctx)
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(3 * time.Second))

	req := map[string]any{
		"MessageType":         "ReadPairRecord",
		"PairRecordID":        udid,
		"ClientVersionString": "NestClean-0.1.0",
		"ProgName":            "NestClean",
	}
	if err := WritePlistPacket(conn, c.nextTag(), req); err != nil {
		return nil, err
	}
	resp, err := ReadPlistPacket(conn)
	if err != nil {
		return nil, err
	}
	if num, ok := plist.GetInt64(resp, "Number"); ok && num != 0 {
		return nil, fmt.Errorf("ReadPairRecord error code %d (device may not be trusted yet)", num)
	}
	rawRecord, ok := plist.GetBytes(resp, "PairRecordData")
	if !ok {
		return nil, fmt.Errorf("missing PairRecordData in usbmuxd response")
	}
	val, err := plist.UnmarshalXML(rawRecord)
	if err != nil {
		return nil, fmt.Errorf("parse PairRecordData: %w", err)
	}
	dict, ok := plist.AsDict(val)
	if !ok {
		return nil, fmt.Errorf("PairRecordData was not a dict")
	}
	rec := &PairRecord{
		HostID:     plist.GetString(dict, "HostID"),
		SystemBUID: plist.GetString(dict, "SystemBUID"),
	}
	rec.HostCertificate, _ = plist.GetBytes(dict, "HostCertificate")
	rec.HostPrivateKey, _ = plist.GetBytes(dict, "HostPrivateKey")
	rec.DeviceCertificate, _ = plist.GetBytes(dict, "DeviceCertificate")
	rec.RootCertificate, _ = plist.GetBytes(dict, "RootCertificate")
	rec.EscrowBag, _ = plist.GetBytes(dict, "EscrowBag")
	return rec, nil
}

// Connect opens a raw TCP tunnel through usbmuxd to a port on the target iPhone.
// Note: usbmuxd expects PortNumber in network byte order (htons).
func (c *Client) Connect(ctx context.Context, deviceID int64, port uint16) (net.Conn, error) {
	conn, err := c.dial(ctx)
	if err != nil {
		return nil, err
	}
	swappedPort := (port>>8)&0xff | (port<<8)&0xff00
	req := map[string]any{
		"MessageType":         "Connect",
		"DeviceID":            deviceID,
		"PortNumber":          int(swappedPort),
		"ClientVersionString": "NestClean-0.1.0",
		"ProgName":            "NestClean",
	}
	if err := WritePlistPacket(conn, c.nextTag(), req); err != nil {
		_ = conn.Close()
		return nil, err
	}
	resp, err := ReadPlistPacket(conn)
	if err != nil {
		_ = conn.Close()
		return nil, err
	}
	if num, ok := plist.GetInt64(resp, "Number"); !ok || num != 0 {
		_ = conn.Close()
		return nil, fmt.Errorf("usbmuxd Connect(%d, port=%d) failed with code %d", deviceID, port, num)
	}
	return conn, nil
}

// ListenEvent represents an asynchronous USB attach/detach packet pushed by Apple's usbmuxd.
type ListenEvent struct {
	MessageType string // "Attached" | "Detached"
	DeviceID    int64
}

// Listen opens a zero-polling blocking event stream to /var/run/usbmuxd (`MessageType: "Listen"`),
// waking up ONLY when an iOS device is physically attached or detached (0% idle CPU).
func (c *Client) Listen(ctx context.Context, onEvent func(ListenEvent)) error {
	conn, err := c.dial(ctx)
	if err != nil {
		return err
	}
	defer conn.Close()

	go func() {
		<-ctx.Done()
		_ = conn.Close()
	}()

	req := map[string]any{
		"MessageType":         "Listen",
		"ClientVersionString": "NestClean-0.2.0",
		"ProgName":            "NestClean",
		"kLibUSBMuxVersion":   3,
	}
	if err := WritePlistPacket(conn, c.nextTag(), req); err != nil {
		return err
	}

	// First response acknowledges the Listen subscription (`MessageType: Result, Number: 0`).
	ack, err := ReadPlistPacket(conn)
	if err != nil {
		return err
	}
	if num, ok := plist.GetInt64(ack, "Number"); ok && num != 0 {
		return fmt.Errorf("usbmuxd Listen rejected with code %d", num)
	}

	for {
		pkt, err := ReadPlistPacket(conn)
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			return err
		}
		msgType := plist.GetString(pkt, "MessageType")
		if msgType == "Attached" || msgType == "Detached" {
			devID, _ := plist.GetInt64(pkt, "DeviceID")
			onEvent(ListenEvent{MessageType: msgType, DeviceID: devID})
		}
	}
}
