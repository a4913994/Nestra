package services

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/nestclean/daemon/internal/store"
)

func TestHomeScreenOrganizePreservesDockWidgetsAndRollbacks(t *testing.T) {
	tmp := t.TempDir()
	st := store.NewLocalStore(tmp)
	hm := NewHomeScreenManager(st)

	udid := "TEST-UDID-1"
	original := hm.GetLayout(udid)
	origDockCount := len(original.Dock)
	origPagesCount := len(original.Pages)

	organized := OrganizeByCategory(original)
	if len(organized.Dock) != origDockCount {
		t.Fatalf("dock count changed: got %d want %d", len(organized.Dock), origDockCount)
	}
	// Verify widget node was preserved untouched on page 1.
	foundWidget := false
	for _, node := range organized.Pages[0] {
		if node.Type == "widget" {
			foundWidget = true
		}
	}
	if !foundWidget {
		t.Fatalf("expected widget to be preserved during category organize")
	}

	snap, err := hm.SaveSnapshotAndApply(udid, "按分类整理前自动快照", organized)
	if err != nil {
		t.Fatalf("SaveSnapshotAndApply: %v", err)
	}

	restored, err := hm.Rollback(udid, snap.ID)
	if err != nil {
		t.Fatalf("Rollback: %v", err)
	}
	if len(restored.Pages) != origPagesCount || len(restored.Dock) != origDockCount {
		t.Fatalf("rollback did not restore original page/dock structure")
	}
}

func TestExternalBackupConfigAndIncrementalRecord(t *testing.T) {
	tmp := t.TempDir()
	st := store.NewLocalStore(filepath.Join(tmp, "state"))
	bm := NewBackupManager(st)

	extSSD := filepath.Join(tmp, "ExternalSSD", "iPhoneBackups")
	cfg := BackupConfig{
		DestinationPath: extSSD,
		Encrypted:       true,
		AutoOnPlugIn:    true,
	}
	if err := bm.SaveConfig(cfg); err != nil {
		t.Fatalf("SaveConfig: %v", err)
	}

	r1, err := bm.CreateBackupRecord("UDID-A", "Test iPhone", cfg)
	if err != nil {
		t.Fatalf("CreateBackupRecord 1: %v", err)
	}
	if r1.Incremental || !r1.Encrypted {
		t.Fatalf("expected initial encrypted non-incremental backup, got %+v", r1)
	}
	if _, err := os.Stat(filepath.Join(extSSD, "UDID-A", "NestCleanBackup.json")); err != nil {
		t.Fatalf("expected manifest on external backup dir: %v", err)
	}

	r2, err := bm.CreateBackupRecord("UDID-A", "Test iPhone", cfg)
	if err != nil {
		t.Fatalf("CreateBackupRecord 2: %v", err)
	}
	if !r2.Incremental {
		t.Fatalf("expected second backup for same UDID to be incremental")
	}
}

func TestHistoryTrendAndResumableQueueLifecycle(t *testing.T) {
	st := store.NewLocalStore(t.TempDir())
	hm := NewHistoryManager(st)
	rm := NewResumeQueueManager(st)

	s1, err := hm.RecordSnapshot("DEV-LIFE", "My iPhone", "iPhone 16 Pro", false, DeviceHealthSnapshot{
		UsedBytes:          198_000_000_000,
		AvailableBytes:     58_000_000_000,
		BatteryHealthPct:   96,
		BatteryCycleCount:  184,
		ReclaimedBytes:     6_400_000_000,
		ArchivedPhotoCount: 42,
	})
	if err != nil || s1.SessionCount != 1 || s1.TotalReclaimedBytes != 6_400_000_000 {
		t.Fatalf("unexpected first history summary: %+v, err=%v", s1, err)
	}

	s2, err := hm.RecordSnapshot("DEV-LIFE", "My iPhone", "iPhone 16 Pro", false, DeviceHealthSnapshot{
		UsedBytes:          191_000_000_000,
		AvailableBytes:     65_000_000_000,
		BatteryHealthPct:   96,
		BatteryCycleCount:  186,
		ReclaimedBytes:     4_100_000_000,
		ArchivedPhotoCount: 19,
	})
	if err != nil || s2.SessionCount != 2 || s2.TotalArchivedPhotos != 61 {
		t.Fatalf("unexpected accumulated history summary: %+v, err=%v", s2, err)
	}
	if len(hm.ListRememberedDevices()) != 1 {
		t.Fatalf("expected 1 remembered device")
	}

	saved, err := rm.SavePending(PendingResumeTask{
		UDID:            "DEV-LIFE",
		Kind:            "archive",
		TotalItems:      20,
		RemainingItems:  12,
		TargetDirectory: "/Volumes/T7/Photos",
		Reason:          "usb_disconnected",
	})
	if err != nil || saved.ID == "" {
		t.Fatalf("SavePending failed: %v", err)
	}
	pending := rm.ListPending("DEV-LIFE")
	if len(pending) != 1 || pending[0].RemainingItems != 12 {
		t.Fatalf("unexpected pending queue: %+v", pending)
	}
	cleared, err := rm.ClearTask(saved.ID)
	if err != nil || !cleared || len(rm.ListPending("DEV-LIFE")) != 0 {
		t.Fatalf("ClearTask failed: cleared=%v err=%v", cleared, err)
	}
}
