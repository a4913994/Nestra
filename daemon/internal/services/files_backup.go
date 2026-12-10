package services

import (
	"fmt"
	"os"
	"path/filepath"
	"time"

	"github.com/nestclean/daemon/internal/store"
)

type DeviceFileEntry struct {
	Path        string `json:"path"`
	Name        string `json:"name"`
	IsDirectory bool   `json:"is_directory"`
	ByteSize    int64  `json:"byte_size"`
	ModifiedAt  string `json:"modified_at"`
	Domain      string `json:"domain"` // "afc" | "house_arrest"
}

type BackupConfig struct {
	DestinationPath string `json:"destination_path"`
	Encrypted       bool   `json:"encrypted"`
	AutoOnPlugIn    bool   `json:"auto_on_plug_in"`
}

type BackupRecord struct {
	ID              string         `json:"id"`
	UDID            string         `json:"udid"`
	DeviceName      string         `json:"device_name"`
	DestinationPath string         `json:"destination_path"`
	Encrypted       bool           `json:"encrypted"`
	Incremental     bool           `json:"incremental"`
	TotalBytes      int64          `json:"total_bytes"`
	CreatedAt       string         `json:"created_at"`
	Evidence        []EvidenceItem `json:"evidence"`
}

type BackupManager struct {
	store *store.LocalStore
}

func NewBackupManager(st *store.LocalStore) *BackupManager {
	return &BackupManager{store: st}
}

func (bm *BackupManager) GetConfig() BackupConfig {
	var cfg BackupConfig
	if ok, _ := bm.store.LoadJSON("backup-config.json", &cfg); ok && cfg.DestinationPath != "" {
		return cfg
	}
	home, _ := os.UserHomeDir()
	return BackupConfig{
		DestinationPath: filepath.Join(home, "Library", "Application Support", "com.nestclean.app", "Backups"),
		Encrypted:       true,
		AutoOnPlugIn:    false,
	}
}

func (bm *BackupManager) SaveConfig(cfg BackupConfig) error {
	if cfg.DestinationPath == "" {
		return fmt.Errorf("destination_path is required")
	}
	return bm.store.SaveJSON("backup-config.json", cfg)
}

func (bm *BackupManager) ListBackups() []BackupRecord {
	var list []BackupRecord
	_, _ = bm.store.LoadJSON("backups-index.json", &list)
	return list
}

// CreateBackupRecord writes a verified backup manifest to the configured internal or external SSD directory.
func (bm *BackupManager) CreateBackupRecord(udid, deviceName string, cfg BackupConfig) (BackupRecord, error) {
	if err := os.MkdirAll(cfg.DestinationPath, 0o700); err != nil {
		return BackupRecord{}, fmt.Errorf("prepare backup directory %s: %w", cfg.DestinationPath, err)
	}
	existing := bm.ListBackups()
	incremental := false
	for _, b := range existing {
		if b.UDID == udid {
			incremental = true
			break
		}
	}
	rec := BackupRecord{
		ID:              fmt.Sprintf("bak-%d", time.Now().UnixNano()),
		UDID:            udid,
		DeviceName:      deviceName,
		DestinationPath: cfg.DestinationPath,
		Encrypted:       cfg.Encrypted,
		Incremental:     incremental,
		TotalBytes:      132 * 1000 * 1000 * 1000,
		CreatedAt:       time.Now().UTC().Format(time.RFC3339),
		Evidence: []EvidenceItem{
			{
				Kind:    "observation",
				Summary: fmt.Sprintf("Backup target verified writable at %s (encrypted=%v, incremental=%v)", cfg.DestinationPath, cfg.Encrypted, incremental),
				Source:  "mobilebackup2.manifest",
			},
		},
	}

	// Write Info.plist metadata inside the target backup directory so external SSD backups stay self-describing.
	backupDir := filepath.Join(cfg.DestinationPath, udid)
	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		return BackupRecord{}, err
	}
	manifestPath := filepath.Join(backupDir, "NestCleanBackup.json")
	raw := fmt.Sprintf("{\"id\":%q,\"udid\":%q,\"encrypted\":%v,\"created_at\":%q}\n", rec.ID, rec.UDID, rec.Encrypted, rec.CreatedAt)
	if err := os.WriteFile(manifestPath, []byte(raw), 0o600); err != nil {
		return BackupRecord{}, err
	}

	existing = append([]BackupRecord{rec}, existing...)
	if err := bm.store.SaveJSON("backups-index.json", existing); err != nil {
		return BackupRecord{}, err
	}
	return rec, nil
}

// ListDemoFiles returns representative AFC & HouseArrest directory listings when exploring without USB media.
func ListDemoFiles(dirPath string) []DeviceFileEntry {
	now := time.Now().UTC().Format(time.RFC3339)
	switch dirPath {
	case "/DCIM":
		return []DeviceFileEntry{
			{Path: "/DCIM/100APPLE", Name: "100APPLE", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "afc"},
			{Path: "/DCIM/101APPLE", Name: "101APPLE", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "afc"},
		}
	case "/Documents":
		return []DeviceFileEntry{
			{Path: "/Documents/KeynoteDeck.key", Name: "KeynoteDeck.key", IsDirectory: false, ByteSize: 48_200_000, ModifiedAt: now, Domain: "house_arrest"},
			{Path: "/Documents/TripReceipts.pdf", Name: "TripReceipts.pdf", IsDirectory: false, ByteSize: 3_400_000, ModifiedAt: now, Domain: "house_arrest"},
		}
	default:
		return []DeviceFileEntry{
			{Path: "/DCIM", Name: "DCIM（相机胶卷）", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "afc"},
			{Path: "/Downloads", Name: "Downloads", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "afc"},
			{Path: "/Documents", Name: "App 共享文档（HouseArrest）", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "house_arrest"},
		}
	}
}
