package lockdown

import (
	"context"
	"crypto/tls"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

const LockdownPort uint16 = 62078

// Client speaks Apple's lockdownd protocol (uint32 BE length-prefixed XML plist) over usbmuxd.
type Client struct {
	conn      net.Conn
	sessionID string
}

func Dial(ctx context.Context, mux *usbmux.Client, deviceID int64) (*Client, error) {
	conn, err := mux.Connect(ctx, deviceID, LockdownPort)
	if err != nil {
		return nil, err
	}
	return &Client{conn: conn}, nil
}

func (c *Client) Close() error {
	if c.sessionID != "" {
		_, _ = c.sendAndReceive(map[string]any{
			"Label":     "NestClean",
			"Request":   "StopSession",
			"SessionID": c.sessionID,
		})
		c.sessionID = ""
	}
	if c.conn != nil {
		return c.conn.Close()
	}
	return nil
}

func (c *Client) sendAndReceive(req map[string]any) (map[string]any, error) {
	_ = c.conn.SetDeadline(time.Now().Add(5 * time.Second))
	payload, err := plist.MarshalXML(req)
	if err != nil {
		return nil, err
	}
	lenBuf := make([]byte, 4)
	binary.BigEndian.PutUint32(lenBuf, uint32(len(payload)))
	if _, err := c.conn.Write(lenBuf); err != nil {
		return nil, err
	}
	if _, err := c.conn.Write(payload); err != nil {
		return nil, err
	}

	if _, err := io.ReadFull(c.conn, lenBuf); err != nil {
		return nil, err
	}
	respLen := binary.BigEndian.Uint32(lenBuf)
	if respLen == 0 || respLen > 16*1024*1024 {
		return nil, fmt.Errorf("invalid lockdownd frame length: %d", respLen)
	}
	respPayload := make([]byte, respLen)
	if _, err := io.ReadFull(c.conn, respPayload); err != nil {
		return nil, err
	}
	val, err := plist.UnmarshalXML(respPayload)
	if err != nil {
		return nil, err
	}
	dict, ok := plist.AsDict(val)
	if !ok {
		return nil, fmt.Errorf("lockdownd response was not a dict")
	}
	if errStr := plist.GetString(dict, "Error"); errStr != "" {
		return dict, fmt.Errorf("lockdownd error: %s", errStr)
	}
	return dict, nil
}

// StartSession establishes an authenticated TLS lockdownd session using the host's PairRecord.
func (c *Client) StartSession(pair *usbmux.PairRecord) error {
	resp, err := c.sendAndReceive(map[string]any{
		"Label":           "NestClean",
		"ProtocolVersion": "2",
		"Request":         "StartSession",
		"HostID":          pair.HostID,
		"SystemBUID":      pair.SystemBUID,
	})
	if err != nil {
		return err
	}
	c.sessionID = plist.GetString(resp, "SessionID")
	enableSSL, _ := plist.GetBool(resp, "EnableSessionSSL")
	if enableSSL {
		cert, err := tls.X509KeyPair(pair.HostCertificate, pair.HostPrivateKey)
		if err != nil {
			return fmt.Errorf("load pair keypair: %w", err)
		}
		tlsConn := tls.Client(c.conn, &tls.Config{
			Certificates:       []tls.Certificate{cert},
			InsecureSkipVerify: true, // Device certificate is verified by usbmuxd pairing trust
		})
		if err := tlsConn.Handshake(); err != nil {
			return fmt.Errorf("lockdownd TLS handshake: %w", err)
		}
		c.conn = tlsConn
	}
	return nil
}

// GetValue queries a lockdownd domain (or root domain when domain=="") and optional key.
func (c *Client) GetValue(domain, key string) (any, error) {
	req := map[string]any{
		"Label":   "NestClean",
		"Request": "GetValue",
	}
	if domain != "" {
		req["Domain"] = domain
	}
	if key != "" {
		req["Key"] = key
	}
	resp, err := c.sendAndReceive(req)
	if err != nil {
		return nil, err
	}
	return resp["Value"], nil
}

// SetValue updates a writable lockdownd domain key (e.g., com.apple.mobile.wireless_lockdown EnableWifiConnections).
func (c *Client) SetValue(domain, key string, value any) error {
	req := map[string]any{
		"Label":   "NestClean",
		"Request": "SetValue",
		"Value":   value,
	}
	if domain != "" {
		req["Domain"] = domain
	}
	if key != "" {
		req["Key"] = key
	}
	_, err := c.sendAndReceive(req)
	return err
}

// StartService asks lockdownd to start a named iOS service (e.g., com.apple.afc, com.apple.mobile.installation_proxy)
// and returns the service port and whether SSL is required.
func (c *Client) StartService(serviceName string) (uint16, bool, error) {
	resp, err := c.sendAndReceive(map[string]any{
		"Label":   "NestClean",
		"Request": "StartService",
		"Service": serviceName,
	})
	if err != nil {
		return 0, false, err
	}
	port, ok := plist.GetInt64(resp, "Port")
	if !ok || port <= 0 || port > 65535 {
		return 0, false, fmt.Errorf("invalid port returned for service %s", serviceName)
	}
	ssl, _ := plist.GetBool(resp, "EnableServiceSSL")
	return uint16(port), ssl, nil
}
