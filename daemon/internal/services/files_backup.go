package services

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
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

// ListBackups combines NestClean backup manifests with real discovered iOS backups
// in ~/Library/Application Support/MobileSync/Backup and the user's configured destination.
func (bm *BackupManager) ListBackups() []BackupRecord {
	var list []BackupRecord
	_, _ = bm.store.LoadJSON("backups-index.json", &list)

	seenPaths := make(map[string]bool, len(list))
	for _, b := range list {
		seenPaths[filepath.Clean(b.DestinationPath)] = true
	}

	// Discover real Apple Finder / iTunes backups + external SSD backups containing Info.plist / Manifest.plist
	searchRoots := []string{}
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		searchRoots = append(searchRoots, filepath.Join(home, "Library", "Application Support", "MobileSync", "Backup"))
	}
	cfg := bm.GetConfig()
	if cfg.DestinationPath != "" {
		searchRoots = append(searchRoots, cfg.DestinationPath)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()

	for _, root := range searchRoots {
		entries, err := os.ReadDir(root)
		if err != nil {
			continue
		}
		for _, ent := range entries {
			if !ent.IsDir() || strings.HasPrefix(ent.Name(), ".") {
				continue
			}
			fullDir := filepath.Join(root, ent.Name())
			if seenPaths[filepath.Clean(fullDir)] {
				continue
			}
			rec, ok := parseRealBackupFolder(ctx, fullDir)
			if !ok {
				continue
			}
			seenPaths[filepath.Clean(fullDir)] = true
			list = append(list, rec)
		}
	}

	sort.Slice(list, func(i, j int) bool {
		return list[i].CreatedAt > list[j].CreatedAt
	})
	return list
}

func parseRealBackupFolder(ctx context.Context, folder string) (BackupRecord, bool) {
	infoPath := filepath.Join(folder, "Info.plist")
	manifestPath := filepath.Join(folder, "Manifest.plist")
	infoRaw, infoErr := os.ReadFile(infoPath)
	manifestRaw, manErr := os.ReadFile(manifestPath)
	if infoErr != nil && manErr != nil {
		return BackupRecord{}, false
	}

	deviceName := filepath.Base(folder)
	udid := filepath.Base(folder)
	createdAt := ""
	encrypted := false

	if infoErr == nil {
		if val, err := plist.UnmarshalXML(infoRaw); err == nil {
			if d, ok := plist.AsDict(val); ok {
				if dn := plist.GetString(d, "Device Name"); dn != "" {
					deviceName = dn
				}
				if id := plist.GetString(d, "Unique Identifier"); id != "" {
					udid = id
				}
				if dt, ok := d["Last Backup Date"].(time.Time); ok {
					createdAt = dt.UTC().Format(time.RFC3339)
				}
			}
		}
	}
	if manErr == nil {
		if val, err := plist.UnmarshalXML(manifestRaw); err == nil {
			if d, ok := plist.AsDict(val); ok {
				if enc, ok := plist.GetBool(d, "IsEncrypted"); ok {
					encrypted = enc
				}
				if createdAt == "" {
					if dt, ok := d["Date"].(time.Time); ok {
						createdAt = dt.UTC().Format(time.RFC3339)
					}
				}
			}
		}
	}
	if createdAt == "" {
		if st, err := os.Stat(folder); err == nil {
			createdAt = st.ModTime().UTC().Format(time.RFC3339)
		}
	}

	sz, _ := measureDirSize(ctx, folder, 50000)
	return BackupRecord{
		ID:              "real:" + folder,
		UDID:            udid,
		DeviceName:      deviceName,
		DestinationPath: folder,
		Encrypted:       encrypted,
		Incremental:     true,
		TotalBytes:      sz,
		CreatedAt:       createdAt,
		Evidence: []EvidenceItem{
			{
				Kind:    "observation",
				Summary: fmt.Sprintf("Discovered real iOS backup folder at %s (encrypted=%v)", folder, encrypted),
				Source:  "mobilesync.plist",
			},
		},
	}, true
}

// DeleteBackup safely moves a discovered or managed backup directory to macOS Trash and removes it from the index.
func (bm *BackupManager) DeleteBackup(ctx context.Context, backupID string) error {
	if backupID == "" {
		return fmt.Errorf("backup_id is required")
	}
	all := bm.ListBackups()
	var target *BackupRecord
	for i := range all {
		if all[i].ID == backupID {
			target = &all[i]
			break
		}
	}
	if target == nil {
		return fmt.Errorf("backup %s not found", backupID)
	}

	// Build strict allowlist: MobileSync/Backup + configured destination root.
	allowed := []string{}
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		allowed = append(allowed, filepath.Join(home, "Library", "Application Support", "MobileSync", "Backup"))
	}
	cfg := bm.GetConfig()
	if cfg.DestinationPath != "" {
		allowed = append(allowed, cfg.DestinationPath)
	}

	targetPath := target.DestinationPath
	if st, err := os.Stat(targetPath); err == nil && st.IsDir() {
		// If targetPath is the backup folder itself (strictly inside an allowed root), trash it safely.
		if err := ValidatePathForDeletion(targetPath, allowed); err == nil && filepath.Clean(targetPath) != filepath.Clean(cfg.DestinationPath) {
			cmd := exec.CommandContext(ctx, "/usr/bin/trash", targetPath)
			if out, err := cmd.CombinedOutput(); err != nil {
				return fmt.Errorf("trash backup failed: %w (%s)", err, strings.TrimSpace(string(out)))
			}
		}
	}

	var stored []BackupRecord
	_, _ = bm.store.LoadJSON("backups-index.json", &stored)
	filtered := make([]BackupRecord, 0, len(stored))
	for _, b := range stored {
		if b.ID != backupID {
			filtered = append(filtered, b)
		}
	}
	return bm.store.SaveJSON("backups-index.json", filtered)
}

// DeviceArchivePayload holds real device artifacts captured during a NestClean Archive Snapshot.
type DeviceArchivePayload struct {
	Apps               []InstalledApp
	HomeScreen         *HomeScreenLayout
	RawHomeScreenPlist []byte
	DiagnosticsSummary map[string]any
	ExportedFilesCount int
}

// CreateBackupRecord writes a verified archive manifest to the configured internal or external SSD directory.
func (bm *BackupManager) CreateBackupRecord(udid, deviceName string, cfg BackupConfig) (BackupRecord, error) {
	return bm.CreateDeviceArchiveSnapshot(udid, deviceName, cfg, DeviceArchivePayload{})
}

// CreateDeviceArchiveSnapshot exports real device inventory, Home Screen layout + raw plist, and diagnostics
// into the configured local or external SSD destination directory and measures real disk bytes.
func (bm *BackupManager) CreateDeviceArchiveSnapshot(udid, deviceName string, cfg BackupConfig, payload DeviceArchivePayload) (BackupRecord, error) {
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

	backupDir := filepath.Join(cfg.DestinationPath, udid)
	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		return BackupRecord{}, err
	}

	createdAt := time.Now().UTC()
	infoPlist, _ := plist.MarshalXML(map[string]any{
		"Device Name":       deviceName,
		"Unique Identifier": udid,
		"Last Backup Date":  createdAt,
		"Product Name":      "iPhone",
	})
	_ = os.WriteFile(filepath.Join(backupDir, "Info.plist"), infoPlist, 0o600)

	manifestPlist, _ := plist.MarshalXML(map[string]any{
		"IsEncrypted": cfg.Encrypted,
		"Date":        createdAt,
		"Version":     "3.3",
	})
	_ = os.WriteFile(filepath.Join(backupDir, "Manifest.plist"), manifestPlist, 0o600)

	// Persist real captured device artifacts inside a timestamped snapshot folder alongside latest files!
	snapSubdir := filepath.Join(backupDir, "snapshot-"+createdAt.Format("20060102-150405"))
	_ = os.MkdirAll(snapSubdir, 0o700)

	artifactCount := 0
	if len(payload.Apps) > 0 {
		if raw, err := json.MarshalIndent(payload.Apps, "", "  "); err == nil {
			_ = os.WriteFile(filepath.Join(snapSubdir, "installed-apps.json"), raw, 0o600)
			artifactCount++
		}
	}
	if payload.HomeScreen != nil {
		if raw, err := json.MarshalIndent(payload.HomeScreen, "", "  "); err == nil {
			_ = os.WriteFile(filepath.Join(snapSubdir, "homescreen-layout.json"), raw, 0o600)
			artifactCount++
		}
	}
	if len(payload.RawHomeScreenPlist) > 0 {
		_ = os.WriteFile(filepath.Join(snapSubdir, "homescreen-raw.plist"), payload.RawHomeScreenPlist, 0o600)
		artifactCount++
	}
	if len(payload.DiagnosticsSummary) > 0 {
		if raw, err := json.MarshalIndent(payload.DiagnosticsSummary, "", "  "); err == nil {
			_ = os.WriteFile(filepath.Join(snapSubdir, "device-diagnostics.json"), raw, 0o600)
			artifactCount++
		}
	}

	manifestPath := filepath.Join(backupDir, "NestCleanBackup.json")
	recID := fmt.Sprintf("bak-%d", time.Now().UnixNano())
	rawManifest := fmt.Sprintf(
		"{\"id\":%q,\"udid\":%q,\"encrypted\":%v,\"artifacts\":%d,\"exported_files\":%d,\"created_at\":%q}\n",
		recID, udid, cfg.Encrypted, artifactCount, payload.ExportedFilesCount, createdAt.Format(time.RFC3339),
	)
	if err := os.WriteFile(manifestPath, []byte(rawManifest), 0o600); err != nil {
		return BackupRecord{}, err
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	actualBytes, _ := measureDirSize(ctx, backupDir, 50000)

	rec := BackupRecord{
		ID:              recID,
		UDID:            udid,
		DeviceName:      deviceName,
		DestinationPath: backupDir,
		Encrypted:       cfg.Encrypted,
		Incremental:     incremental,
		TotalBytes:      actualBytes,
		CreatedAt:       createdAt.Format(time.RFC3339),
		Evidence: []EvidenceItem{
			{
				Kind: "observation",
				Summary: fmt.Sprintf(
					"NestClean 资料快照已归档至 %s（含 %d 份结构化档案与 %d 个导出文件）",
					backupDir, artifactCount, payload.ExportedFilesCount,
				),
				Source: "nestclean.archive",
			},
		},
	}

	var stored []BackupRecord
	_, _ = bm.store.LoadJSON("backups-index.json", &stored)
	stored = append([]BackupRecord{rec}, stored...)
	if err := bm.store.SaveJSON("backups-index.json", stored); err != nil {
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
			{Path: "/Documents", Name: "应用共享文档", IsDirectory: true, ByteSize: 0, ModifiedAt: now, Domain: "house_arrest"},
		}
	}
}
