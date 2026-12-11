package license

import (
	"crypto/ed25519"
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// PlanTier defines NestClean commercial tiers.
const (
	PlanProLifetime = "pro_lifetime"
	PlanProYearly   = "pro_yearly"
	PlanTrial7D     = "trial_7d"
)

type LicenseRecord struct {
	Key        string    `json:"key"`
	Plan       string    `json:"plan"`
	Email      string    `json:"email,omitempty"`
	MaxDevices int       `json:"max_devices"`
	Devices    []string  `json:"devices"`
	Revoked    bool      `json:"revoked"`
	CreatedAt  time.Time `json:"created_at"`
	ExpiresAt  *time.Time `json:"expires_at,omitempty"`
}

// SignedReceipt is verified offline on macOS using CryptoKit.Curve25519.Signing.PublicKey!
type SignedReceipt struct {
	Payload   ReceiptPayload `json:"payload"`
	Signature string         `json:"signature"` // base64(Ed25519(canonical_payload_json))
	PublicKey string         `json:"public_key"`
}

type ReceiptPayload struct {
	LicenseKey  string `json:"license_key"`
	Plan        string `json:"plan"`
	DeviceHash  string `json:"device_hash"`
	ActiveCount int    `json:"active_count"`
	MaxDevices  int    `json:"max_devices"`
	IssuedAt    string `json:"issued_at"`
	ExpiresAt   string `json:"expires_at,omitempty"`
}

type Manager struct {
	dataDir string
	privKey ed25519.PrivateKey
	pubKey  ed25519.PublicKey

	mu       sync.RWMutex
	licenses map[string]*LicenseRecord
}

func NewManager(dataDir string) (*Manager, error) {
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return nil, err
	}
	m := &Manager{
		dataDir:  dataDir,
		licenses: make(map[string]*LicenseRecord),
	}
	if err := m.loadOrCreateKeypair(); err != nil {
		return nil, err
	}
	_ = m.loadLicenses()
	return m, nil
}

func (m *Manager) PublicKeyBase64() string {
	return base64.StdEncoding.EncodeToString(m.pubKey)
}

func (m *Manager) loadOrCreateKeypair() error {
	keyPath := filepath.Join(m.dataDir, "ed25519.key")
	if raw, err := os.ReadFile(keyPath); err == nil && len(raw) == ed25519.PrivateKeySize {
		m.privKey = ed25519.PrivateKey(raw)
		m.pubKey = m.privKey.Public().(ed25519.PublicKey)
		return nil
	}
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return err
	}
	if err := os.WriteFile(keyPath, priv, 0o600); err != nil {
		return err
	}
	m.privKey = priv
	m.pubKey = pub
	return nil
}

func (m *Manager) licensesFile() string {
	return filepath.Join(m.dataDir, "licenses.json")
}

func (m *Manager) loadLicenses() error {
	raw, err := os.ReadFile(m.licensesFile())
	if err != nil {
		return err
	}
	var list []*LicenseRecord
	if err := json.Unmarshal(raw, &list); err != nil {
		return err
	}
	m.mu.Lock()
	for _, r := range list {
		m.licenses[strings.ToUpper(r.Key)] = r
	}
	m.mu.Unlock()
	return nil
}

func (m *Manager) saveLicensesLocked() error {
	list := make([]*LicenseRecord, 0, len(m.licenses))
	for _, r := range m.licenses {
		list = append(list, r)
	}
	raw, err := json.MarshalIndent(list, "", "  ")
	if err != nil {
		return err
	}
	tmp := m.licensesFile() + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, m.licensesFile())
}

// IssueKey generates a cryptographically random NestClean license key (`NC-XXXX-XXXX-XXXX-XXXX`).
func (m *Manager) IssueKey(plan, email string, maxDevices int, validDays int) (*LicenseRecord, error) {
	if plan == "" {
		plan = PlanProLifetime
	}
	if maxDevices <= 0 {
		maxDevices = 2
	}
	var buf [8]byte
	if _, err := rand.Read(buf[:]); err != nil {
		return nil, err
	}
	hexStr := strings.ToUpper(hex.EncodeToString(buf[:]))
	key := fmt.Sprintf("NC-%s-%s-%s-%s", hexStr[0:4], hexStr[4:8], hexStr[8:12], hexStr[12:16])

	now := time.Now().UTC()
	var exp *time.Time
	if validDays > 0 {
		t := now.Add(time.Duration(validDays) * 24 * time.Hour)
		exp = &t
	}
	rec := &LicenseRecord{
		Key:        key,
		Plan:       plan,
		Email:      email,
		MaxDevices: maxDevices,
		Devices:    []string{},
		CreatedAt:  now,
		ExpiresAt:  exp,
	}

	m.mu.Lock()
	m.licenses[key] = rec
	err := m.saveLicensesLocked()
	m.mu.Unlock()
	return rec, err
}

// Activate binds a Mac deviceHash to a valid license key and returns an Ed25519-signed offline receipt.
func (m *Manager) Activate(rawKey, deviceHash string) (SignedReceipt, error) {
	key := strings.ToUpper(strings.TrimSpace(rawKey))
	deviceHash = strings.TrimSpace(deviceHash)
	if key == "" || deviceHash == "" {
		return SignedReceipt{}, errors.New("license_key and device_hash are required")
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	rec, ok := m.licenses[key]
	if !ok {
		return SignedReceipt{}, errors.New("无效的激活码，请核对后重试")
	}
	if rec.Revoked {
		return SignedReceipt{}, errors.New("该激活码已被停用")
	}
	if rec.ExpiresAt != nil && time.Now().UTC().After(*rec.ExpiresAt) {
		return SignedReceipt{}, errors.New("该激活码已到期，请续费后继续使用")
	}

	alreadyBound := false
	for _, d := range rec.Devices {
		if d == deviceHash {
			alreadyBound = true
			break
		}
	}
	if !alreadyBound {
		if len(rec.Devices) >= rec.MaxDevices {
			return SignedReceipt{}, fmt.Errorf("已达到最大绑定设备数上限（%d 台），请先在旧设备解绑", rec.MaxDevices)
		}
		rec.Devices = append(rec.Devices, deviceHash)
		if err := m.saveLicensesLocked(); err != nil {
			return SignedReceipt{}, err
		}
	}

	return m.signReceipt(rec, deviceHash)
}

func (m *Manager) Verify(rawKey, deviceHash string) (SignedReceipt, error) {
	key := strings.ToUpper(strings.TrimSpace(rawKey))
	m.mu.RLock()
	defer m.mu.RUnlock()

	rec, ok := m.licenses[key]
	if !ok || rec.Revoked {
		return SignedReceipt{}, errors.New("license not found or revoked")
	}
	if rec.ExpiresAt != nil && time.Now().UTC().After(*rec.ExpiresAt) {
		return SignedReceipt{}, errors.New("license expired")
	}
	bound := false
	for _, d := range rec.Devices {
		if d == deviceHash {
			bound = true
			break
		}
	}
	if !bound {
		return SignedReceipt{}, errors.New("device is not activated for this license")
	}
	return m.signReceipt(rec, deviceHash)
}

func (m *Manager) Deactivate(rawKey, deviceHash string) error {
	key := strings.ToUpper(strings.TrimSpace(rawKey))
	m.mu.Lock()
	defer m.mu.Unlock()

	rec, ok := m.licenses[key]
	if !ok {
		return errors.New("license not found")
	}
	filtered := make([]string, 0, len(rec.Devices))
	for _, d := range rec.Devices {
		if d != deviceHash {
			filtered = append(filtered, d)
		}
	}
	rec.Devices = filtered
	return m.saveLicensesLocked()
}

func (m *Manager) signReceipt(rec *LicenseRecord, deviceHash string) (SignedReceipt, error) {
	expStr := ""
	if rec.ExpiresAt != nil {
		expStr = rec.ExpiresAt.UTC().Format(time.RFC3339)
	}
	payload := ReceiptPayload{
		LicenseKey:  rec.Key,
		Plan:        rec.Plan,
		DeviceHash:  deviceHash,
		ActiveCount: len(rec.Devices),
		MaxDevices:  rec.MaxDevices,
		IssuedAt:    time.Now().UTC().Format(time.RFC3339),
		ExpiresAt:   expStr,
	}
	canonical, err := json.Marshal(payload)
	if err != nil {
		return SignedReceipt{}, err
	}
	sig := ed25519.Sign(m.privKey, canonical)
	return SignedReceipt{
		Payload:   payload,
		Signature: base64.StdEncoding.EncodeToString(sig),
		PublicKey: m.PublicKeyBase64(),
	}, nil
}

// VerifySignedReceipt verifies a SignedReceipt offline using only the Ed25519 public key.
func VerifySignedReceipt(r SignedReceipt, expectedPubKeyBase64 string) bool {
	pubRaw, err := base64.StdEncoding.DecodeString(expectedPubKeyBase64)
	if err != nil || len(pubRaw) != ed25519.PublicKeySize {
		return false
	}
	sigRaw, err := base64.StdEncoding.DecodeString(r.Signature)
	if err != nil || len(sigRaw) != ed25519.SignatureSize {
		return false
	}
	canonical, err := json.Marshal(r.Payload)
	if err != nil {
		return false
	}
	return ed25519.Verify(ed25519.PublicKey(pubRaw), canonical, sigRaw)
}
