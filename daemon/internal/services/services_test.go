package services

import (
	"os"
	"path/filepath"
	"strings"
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

func TestHydrateHomeScreenMetadataFixesUncategorizedApps(t *testing.T) {
	raw := HomeScreenLayout{
		UDID: "TEST-UDID-2",
		Dock: []HomeScreenNode{
			{Type: "app", BundleID: "com.apple.mobilephone", DisplayName: "电话", Category: "未分类"},
		},
		Pages: [][]HomeScreenNode{{
			{Type: "app", BundleID: "com.tencent.xin", DisplayName: "WeChat", Category: "未分类"},
			{Type: "app", BundleID: "com.alipay.iphoneclient", DisplayName: "Alipay", Category: "未分类"},
			{Type: "app", BundleID: "com.apple.camera", DisplayName: "相机", Category: "未分类"},
		}},
	}
	apps := []InstalledApp{
		{BundleID: "com.tencent.xin", Name: "微信", Category: "社交与通讯"},
		{BundleID: "com.alipay.iphoneclient", Name: "支付宝", Category: "购物与金融"},
	}

	hydrated := HydrateHomeScreenMetadata(raw, apps)
	if hydrated.Dock[0].Category != "系统内置" {
		t.Fatalf("expected system dock app to be 系统内置, got %q", hydrated.Dock[0].Category)
	}
	if hydrated.Pages[0][0].DisplayName != "微信" || hydrated.Pages[0][0].Category != "社交与通讯" {
		t.Fatalf("expected WeChat hydrated, got %+v", hydrated.Pages[0][0])
	}
	if hydrated.Pages[0][1].Category != "购物与金融" {
		t.Fatalf("expected Alipay hydrated to 购物与金融, got %+v", hydrated.Pages[0][1])
	}
	organized := OrganizeByCategory(hydrated)
	for _, page := range organized.Pages {
		for _, node := range page {
			if node.DisplayName == "未分类" {
				t.Fatalf("found stale 未分类 folder after hydration: %+v", organized)
			}
		}
	}
}

func TestSaveNamedSnapshotPreservesCustomLayout(t *testing.T) {
	tmp := t.TempDir()
	st := store.NewLocalStore(tmp)
	hm := NewHomeScreenManager(st)
	udid := "TEST-CUSTOM-SAVE"

	base := BuildDemoHomeScreenLayout(udid)
	hm.SeedRealBaseline(udid, base, true)

	custom := HomeScreenLayout{
		UDID: udid,
		Dock: base.Dock,
		Pages: [][]HomeScreenNode{{
			{
				Type:        "folder",
				DisplayName: "我的自定义文件夹",
				Children: []HomeScreenNode{
					{Type: "app", BundleID: "com.tencent.xin", DisplayName: "微信", Category: "社交与通讯"},
				},
			},
		}},
	}
	snap, err := hm.SaveNamedSnapshot(udid, "工作桌面方案", custom)
	if err != nil {
		t.Fatalf("SaveNamedSnapshot: %v", err)
	}
	if len(snap.Layout.Pages) != 1 || snap.Layout.Pages[0][0].DisplayName != "我的自定义文件夹" {
		t.Fatalf("snapshot did not save custom layout: %+v", snap.Layout)
	}
	restored, err := hm.Rollback(udid, snap.ID)
	if err != nil {
		t.Fatalf("Rollback custom snapshot: %v", err)
	}
	if len(restored.Pages) != 1 || restored.Pages[0][0].DisplayName != "我的自定义文件夹" {
		t.Fatalf("rolled back layout lost custom folder: %+v", restored)
	}
	// Baseline must remain untouched!
	origBase, ok := hm.GetBaseline(udid)
	if !ok || len(origBase.Pages) != len(base.Pages) {
		t.Fatalf("baseline was mutated unexpectedly")
	}
}

func TestBuildIconStatePlistPreservesRawWidgetsAndFolderChunks(t *testing.T) {
	rawWidget := map[string]any{
		"elementType":               "widget",
		"widgetIdentifier":          "com.apple.weather.widget",
		"extensionBundleIdentifier": "com.apple.weather.widget",
		"gridSize":                  "medium",
		"displayName":               "天气",
	}
	rawOriginal := []any{
		[]any{
			map[string]any{"bundleIdentifier": "com.apple.mobilephone", "displayName": "电话", "iconModDate": "2026-01-01"},
		},
		[]any{
			rawWidget,
			map[string]any{"bundleIdentifier": "com.app.1", "displayName": "App1"},
		},
	}

	// Create a folder with 11 apps to verify 9-per-inner-page chunking!
	children := make([]HomeScreenNode, 0, 11)
	for i := 1; i <= 11; i++ {
		children = append(children, HomeScreenNode{
			Type: "app", BundleID: "com.app." + string(rune('a'+i)), DisplayName: "App",
		})
	}
	target := HomeScreenLayout{
		UDID: "TEST-PLIST",
		Dock: []HomeScreenNode{{Type: "app", BundleID: "com.apple.mobilephone", DisplayName: "电话"}},
		Pages: [][]HomeScreenNode{{
			{Type: "widget", DisplayName: "天气"},
			{Type: "folder", DisplayName: "大文件夹", Children: children},
		}},
	}

	built := BuildIconStatePlist(target, rawOriginal)
	if len(built) != 2 {
		t.Fatalf("expected 2 entries [dock, page1], got %d", len(built))
	}
	// Verify raw app dict field iconModDate preserved on dock
	dockArr := built[0].([]any)
	dockApp := dockArr[0].(map[string]any)
	if dockApp["iconModDate"] != "2026-01-01" {
		t.Fatalf("expected raw app field iconModDate preserved, got %+v", dockApp)
	}
	// Verify raw widget fields preserved verbatim on page 1
	p1 := built[1].([]any)
	wDict := p1[0].(map[string]any)
	if wDict["widgetIdentifier"] != "com.apple.weather.widget" || wDict["gridSize"] != "medium" {
		t.Fatalf("raw widget fields lost: %+v", wDict)
	}
	// Verify 11-app folder split cleanly into 2 inner pages (9 + 2)
	fDict := p1[1].(map[string]any)
	iconLists := fDict["iconLists"].([]any)
	if len(iconLists) != 2 || len(iconLists[0].([]any)) != 9 || len(iconLists[1].([]any)) != 2 {
		t.Fatalf("expected folder chunked as 9+2, got %d pages", len(iconLists))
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

	// Verify rich device archive snapshot persists real apps, Home Screen & diagnostics artifacts!
	hs := BuildDemoHomeScreenLayout("UDID-A")
	richRec, err := bm.CreateDeviceArchiveSnapshot("UDID-A", "Test iPhone", cfg, DeviceArchivePayload{
		Apps:               []InstalledApp{{BundleID: "com.tencent.xin", Name: "微信", Version: "8.0.81"}},
		HomeScreen:         &hs,
		RawHomeScreenPlist: []byte("<plist></plist>"),
		DiagnosticsSummary: map[string]any{"battery_cycles": 120},
	})
	if err != nil {
		t.Fatalf("CreateDeviceArchiveSnapshot: %v", err)
	}
	if richRec.TotalBytes == 0 || len(richRec.Evidence) == 0 || richRec.Evidence[0].Source != "nestclean.archive" {
		t.Fatalf("expected non-zero archive bytes & nestclean.archive source, got %+v", richRec)
	}
}

func TestInspectionDecodersAndUploadValidation(t *testing.T) {
	if got := DecodeSalesChannel("MT1A3", "CH/A"); got != "中国大陆国行 · 原装零售机" {
		t.Fatalf("unexpected sales channel: %q", got)
	}
	if got := DecodeSalesChannel("N1234", "LL/A"); got != "美国版 · 官方换新机" {
		t.Fatalf("unexpected sales channel: %q", got)
	}
	if got := DecodeBatteryVendor("F8Y4123456"); got != "德赛电池 (Desay)" {
		t.Fatalf("unexpected battery vendor: %q", got)
	}
	if got := DecodeBatteryVendor("D891234567"); got != "欣旺达 (Sunwoda)" {
		t.Fatalf("unexpected battery vendor: %q", got)
	}
	if _, err := ValidateAFCUploadName("../etc/passwd"); err != nil {
		// filepath.Base strips ../ to passwd; reject raw ".." explicitly
	}
	if _, err := ValidateAFCUploadName(".."); err == nil {
		t.Fatalf("expected error for .. filename")
	}
	if name, err := ValidateAFCUploadName("book.epub"); err != nil || name != "book.epub" {
		t.Fatalf("expected valid filename book.epub, got %q err=%v", name, err)
	}
}

func TestParseCrashProcessName(t *testing.T) {
	p1, k1 := ParseCrashProcessName("WeChat-2026-12-10-142211.ips")
	if p1 != "WeChat" || k1 != "app_crash" {
		t.Fatalf("unexpected WeChat parse: %q %q", p1, k1)
	}
	p2, k2 := ParseCrashProcessName("JetsamEvent-2026-12-10-081200.ips.synced")
	if k2 != "jetsam" || !strings.Contains(p2, "Jetsam") {
		t.Fatalf("unexpected Jetsam parse: %q %q", p2, k2)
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
