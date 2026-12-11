package device

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/nestclean/daemon/internal/ipc"
	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/services"
	"github.com/nestclean/daemon/internal/store"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

type DeviceListResult struct {
	Devices  []services.DeviceSummary `json:"devices"`
	DemoMode bool                     `json:"demo_mode"`
}

type OverviewParams struct {
	UDID string `json:"udid,omitempty"`
}

type SetDemoModeParams struct {
	Enabled bool `json:"enabled"`
}

type SetDemoModeResult struct {
	DemoMode bool `json:"demo_mode"`
}

type AppsListResult struct {
	Apps []services.InstalledApp `json:"apps"`
}

type UninstallAppParams struct {
	UDID     string `json:"udid,omitempty"`
	BundleID string `json:"bundle_id"`
}

type UninstallAppResult struct {
	BundleID string `json:"bundle_id"`
	Removed  bool   `json:"removed"`
}

type AppIconParams struct {
	UDID     string `json:"udid,omitempty"`
	BundleID string `json:"bundle_id"`
}

type MediaThumbnailParams struct {
	UDID       string `json:"udid,omitempty"`
	RemotePath string `json:"remote_path"`
}

type MediaExportParams struct {
	UDID        string   `json:"udid,omitempty"`
	RemotePaths []string `json:"remote_paths"`
	DestDir     string   `json:"dest_dir,omitempty"`
}

type HomeScreenOrganizeParams struct {
	UDID         string                     `json:"udid,omitempty"`
	Mode         string                     `json:"mode,omitempty"` // "category" | "heavy_first" | "flatten" | "original" | "save_custom"
	CustomLayout *services.HomeScreenLayout `json:"custom_layout,omitempty"`
	Label        string                     `json:"label,omitempty"`
}

type HomeScreenOrganizeResult struct {
	Layout   services.HomeScreenLayout   `json:"layout"`
	Snapshot services.HomeScreenSnapshot `json:"snapshot"`
}

type HomeScreenSnapshotsResult struct {
	Snapshots []services.HomeScreenSnapshot `json:"snapshots"`
}

type HomeScreenRollbackParams struct {
	UDID       string `json:"udid,omitempty"`
	SnapshotID string `json:"snapshot_id"`
}

type FilesListParams struct {
	UDID string `json:"udid,omitempty"`
	Path string `json:"path,omitempty"`
}

type FilesListResult struct {
	Path    string                     `json:"path"`
	Entries []services.DeviceFileEntry `json:"entries"`
}

type BackupListResult struct {
	Config  services.BackupConfig   `json:"config"`
	Backups []services.BackupRecord `json:"backups"`
}

type BackupRunParams struct {
	UDID       string `json:"udid,omitempty"`
	DeviceName string `json:"device_name,omitempty"`
}

type HistoryRecordParams struct {
	UDID      string                        `json:"udid"`
	Name      string                        `json:"name"`
	ModelName string                        `json:"model_name"`
	IsDemo    bool                          `json:"is_demo"`
	Snapshot  services.DeviceHealthSnapshot `json:"snapshot"`
}

type RememberedDevicesResult struct {
	Devices []services.RememberedDevice `json:"devices"`
}

type PendingQueueResult struct {
	Tasks []services.PendingResumeTask `json:"tasks"`
}

type ClearQueueParams struct {
	TaskID string `json:"task_id"`
}

type ClearQueueResult struct {
	TaskID  string `json:"task_id"`
	Cleared bool   `json:"cleared"`
}

// Manager coordinates usbmuxd device discovery, hot-plug notifications, and service RPC handlers.
type Manager struct {
	mux         *usbmux.Client
	server      *ipc.Server
	localStore  *store.LocalStore
	homeScreens *services.HomeScreenManager
	backups     *services.BackupManager
	history     *services.HistoryManager
	resumeQueue *services.ResumeQueueManager

	mu           sync.RWMutex
	demoMode     bool
	lastUDIDs    []string
	demoApps     []services.InstalledApp
	appsCache    map[string]cachedAppsEntry
	appsScanning map[string]bool
	mediaCache   map[string]cachedMediaEntry
	iconFetcher  *services.AppIconFetcher
	afcPool      *services.PersistentAFCSessionPool
	cacheRoot    string
	syslogCancel context.CancelFunc
}

type cachedAppsEntry struct {
	apps      []services.InstalledApp
	fetchedAt time.Time
}

type cachedMediaEntry struct {
	index     services.DeviceMediaIndexResult
	fetchedAt time.Time
}

func NewManager(mux *usbmux.Client, server *ipc.Server) *Manager {
	return NewManagerWithStateDir(mux, server, "")
}

func NewManagerWithStateDir(mux *usbmux.Client, server *ipc.Server, stateDir string) *Manager {
	if mux == nil {
		mux = usbmux.NewClient("")
	}
	st := store.NewLocalStore(stateDir)
	return &Manager{
		mux:         mux,
		server:      server,
		localStore:  st,
		homeScreens: services.NewHomeScreenManager(st),
		backups:     services.NewBackupManager(st),
		history:      services.NewHistoryManager(st),
		resumeQueue:  services.NewResumeQueueManager(st),
		demoApps:     services.BuildDemoApps(),
		appsCache:    make(map[string]cachedAppsEntry),
		appsScanning: make(map[string]bool),
		mediaCache:   make(map[string]cachedMediaEntry),
		iconFetcher:  services.NewAppIconFetcher(stateDir),
		afcPool:      services.NewPersistentAFCSessionPool(),
		cacheRoot:    stateDir,
	}
}

func (m *Manager) RegisterHandlers() {
	m.server.Register("device.list", m.handleList)
	m.server.Register("device.overview", m.handleOverview)
	m.server.Register("device.set_demo_mode", m.handleSetDemoMode)
	m.server.Register("device.set_wifi_sync", m.handleSetWifiSync)
	m.server.Register("device.restart", m.handleRestartDevice)

	// Step 4: App management, real icons & HouseArrest shared documents
	m.server.Register("apps.list", m.handleAppsList)
	m.server.Register("apps.icon", m.handleAppIcon)
	m.server.Register("apps.uninstall", m.handleAppsUninstall)
	m.server.Register("apps.shared_files", m.handleAppsSharedFiles)
	m.server.Register("apps.shared_file_export", m.handleAppsSharedFileExport)
	m.server.Register("apps.shared_file_delete", m.handleAppsSharedFileDelete)
	m.server.Register("apps.shared_file_upload", m.handleAppsSharedFileUpload)
	m.server.Register("apps.install_ipa", m.handleAppsInstallIPA)

	// Step 5: Home Screen organizer, wallpaper & rollback snapshots
	m.server.Register("homescreen.get", m.handleHomeScreenGet)
	m.server.Register("homescreen.organize", m.handleHomeScreenOrganize)
	m.server.Register("homescreen.apply", m.handleHomeScreenApply)
	m.server.Register("homescreen.wallpaper", m.handleHomeScreenWallpaper)
	m.server.Register("homescreen.snapshots", m.handleHomeScreenSnapshots)
	m.server.Register("homescreen.rollback", m.handleHomeScreenRollback)

	// Step 6: AFC / HouseArrest files, direct DCIM media, Profiles, Dual Cleaner & External Encrypted Backups
	m.server.Register("files.list", m.handleFilesList)
	m.server.Register("files.upload", m.handleFilesUpload)
	m.server.Register("profiles.list", m.handleProfilesList)
	m.server.Register("profiles.remove", m.handleProfilesRemove)
	m.server.Register("diagnostics.crashes", m.handleDiagnosticsCrashes)
	m.server.Register("diagnostics.crash_export", m.handleDiagnosticsCrashExport)
	m.server.Register("diagnostics.syslog_start", m.handleDiagnosticsSyslogStart)
	m.server.Register("diagnostics.syslog_stop", m.handleDiagnosticsSyslogStop)
	m.server.Register("media.index", m.handleMediaIndex)
	m.server.Register("media.thumbnail", m.handleMediaThumbnail)
	m.server.Register("media.export", m.handleMediaExport)
	m.server.Register("cleanup.scan", m.handleCleanupScan)
	m.server.Register("cleanup.execute", m.handleCleanupExecute)
	m.server.Register("backup.config.get", m.handleBackupConfigGet)
	m.server.Register("backup.config.set", m.handleBackupConfigSet)
	m.server.Register("backup.list", m.handleBackupList)
	m.server.Register("backup.run", m.handleBackupRun)
	m.server.Register("backup.delete", m.handleBackupDelete)

	// Lifecycle Stage 3: Long-term device health history & resumable interrupted queue
	m.server.Register("history.summary", m.handleHistorySummary)
	m.server.Register("history.record", m.handleHistoryRecord)
	m.server.Register("history.devices", m.handleRememberedDevices)
	m.server.Register("queue.pending", m.handleQueuePending)
	m.server.Register("queue.save", m.handleQueueSave)
	m.server.Register("queue.clear", m.handleQueueClear)
}

// StartHotPlugMonitor uses Apple's native event-driven usbmuxd Listen stream (0% idle CPU)
// with automatic exponential-backoff reconnection after macOS sleep/wake.
func (m *Manager) StartHotPlugMonitor(ctx context.Context, _ time.Duration) {
	go func() {
		backoff := time.Second
		for {
			if ctx.Err() != nil {
				return
			}
			// Sync current snapshot immediately on (re)connect.
			m.publishIfChanged(ctx)

			err := m.mux.Listen(ctx, func(ev usbmux.ListenEvent) {
				backoff = time.Second
				if ev.MessageType == "Attached" {
					// Give iOS lockdownd ~250ms after raw USB enumeration before reading overview.
					select {
					case <-ctx.Done():
						return
					case <-time.After(250 * time.Millisecond):
					}
				}
				m.publishIfChanged(ctx)
			})
			if ctx.Err() != nil {
				return
			}
			if err != nil {
				select {
				case <-ctx.Done():
					return
				case <-time.After(backoff):
					if backoff < 5*time.Second {
						backoff *= 2
					}
				}
			}
		}
	}()
}

func prioritizeUSBDevices(raw []usbmux.AttachedDevice) []usbmux.AttachedDevice {
	// Prefer USB over Network when the same UDID is present on both transports (Wi-Fi Sync + USB cable).
	byUDID := make(map[string]usbmux.AttachedDevice, len(raw))
	order := make([]string, 0, len(raw))
	for _, d := range raw {
		existing, ok := byUDID[d.UDID]
		if !ok {
			byUDID[d.UDID] = d
			order = append(order, d.UDID)
			continue
		}
		if existing.ConnectionType != "USB" && d.ConnectionType == "USB" {
			byUDID[d.UDID] = d
		}
	}
	out := make([]usbmux.AttachedDevice, 0, len(order))
	for _, udid := range order {
		out = append(out, byUDID[udid])
	}
	sort.SliceStable(out, func(i, j int) bool {
		if (out[i].ConnectionType == "USB") != (out[j].ConnectionType == "USB") {
			return out[i].ConnectionType == "USB"
		}
		return out[i].DeviceID < out[j].DeviceID
	})
	return out
}

func (m *Manager) publishIfChanged(ctx context.Context) {
	attachedRaw, err := m.mux.ListDevices(ctx)
	if err != nil {
		return
	}
	attached := prioritizeUSBDevices(attachedRaw)
	keys := make([]string, 0, len(attached))
	for _, d := range attached {
		keys = append(keys, fmt.Sprintf("%d:%s:%s", d.DeviceID, d.UDID, d.ConnectionType))
	}
	m.mu.Lock()
	changed := !reflect.DeepEqual(m.lastUDIDs, keys)
	if changed {
		m.lastUDIDs = keys
	}
	m.mu.Unlock()

	if changed {
		m.afcPool.InvalidateAll()
		res, _ := m.listCurrent(ctx)
		m.server.Publish("event.device.changed", res)
	}
}

func (m *Manager) resolveActiveDevice(ctx context.Context, udid string) (*usbmux.AttachedDevice, bool) {
	attachedRaw, err := m.mux.ListDevices(ctx)
	if err == nil && len(attachedRaw) > 0 {
		attached := prioritizeUSBDevices(attachedRaw)
		for i := range attached {
			if udid == "" || attached[i].UDID == udid {
				return &attached[i], true
			}
		}
	}
	return nil, false
}

func (m *Manager) effectiveUDID(ctx context.Context, udid string) string {
	if udid != "" {
		return udid
	}
	if dev, ok := m.resolveActiveDevice(ctx, ""); ok {
		return dev.UDID
	}
	return "DEMO-00008140-NESTCLEAN"
}

func (m *Manager) listCurrent(ctx context.Context) (DeviceListResult, error) {
	m.mu.RLock()
	demo := m.demoMode
	m.mu.RUnlock()

	attachedRaw, err := m.mux.ListDevices(ctx)
	attached := prioritizeUSBDevices(attachedRaw)
	devices := make([]services.DeviceSummary, 0, len(attached)+1)
	if err == nil {
		for _, dev := range attached {
			summary := services.DeviceSummary{
				UDID:           dev.UDID,
				Name:           "iPhone",
				ConnectionType: dev.ConnectionType,
			}
			if ov, ovErr := services.FetchOverview(ctx, m.mux, dev); ovErr == nil && ov != nil {
				summary = ov.Device
			}
			devices = append(devices, summary)
		}
	}

	if demo && len(devices) == 0 {
		devices = append(devices, services.BuildDemoOverview().Device)
	}

	return DeviceListResult{
		Devices:  devices,
		DemoMode: demo,
	}, nil
}

func (m *Manager) handleList(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	res, err := m.listCurrent(ctx)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleOverview(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		if err := json.Unmarshal(params, &p); err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid overview params", Data: err.Error()}
		}
	}

	m.mu.RLock()
	demo := m.demoMode
	m.mu.RUnlock()

	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		ov, err := services.FetchOverview(ctx, m.mux, *dev)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: fmt.Sprintf("read device overview: %v", err)}
		}
		m.recordAutomaticHealthSnapshot(ov)
		return ov, nil
	}

	if demo || p.UDID == "DEMO-00008140-NESTCLEAN" {
		return services.BuildDemoOverview(), nil
	}

	return nil, &ipc.RPCError{
		Code:    -32010,
		Message: "No iPhone connected over USB/Wi-Fi. Connect an iPhone or enable Demo Mode.",
	}
}

func (m *Manager) recordAutomaticHealthSnapshot(ov *services.DeviceOverview) {
	if ov == nil || ov.Device.UDID == "" || ov.Device.IsDemo {
		return
	}
	summary := m.history.GetSummary(ov.Device.UDID)
	if n := len(summary.Snapshots); n > 0 {
		if lastT, err := time.Parse(time.RFC3339, summary.Snapshots[n-1].Timestamp); err == nil {
			if time.Since(lastT) < 30*time.Minute {
				return
			}
		}
	}
	healthPct := 0
	if ov.Battery.HealthPercent != nil {
		healthPct = *ov.Battery.HealthPercent
	}
	cycles := 0
	if ov.Battery.CycleCount != nil {
		cycles = *ov.Battery.CycleCount
	}
	_, _ = m.history.RecordSnapshot(
		ov.Device.UDID,
		ov.Device.Name,
		ov.Device.ModelName,
		false,
		services.DeviceHealthSnapshot{
			Timestamp:         time.Now().UTC().Format(time.RFC3339),
			UsedBytes:         ov.Storage.UsedBytes,
			AvailableBytes:    ov.Storage.AvailableBytes,
			BatteryHealthPct:  healthPct,
			BatteryCycleCount: cycles,
		},
	)
}

func (m *Manager) handleSetDemoMode(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p SetDemoModeParams
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid demo mode params", Data: err.Error()}
	}
	m.mu.Lock()
	m.demoMode = p.Enabled
	m.mu.Unlock()

	res, _ := m.listCurrent(ctx)
	m.server.Publish("event.device.changed", res)

	return SetDemoModeResult{DemoMode: p.Enabled}, nil
}

type AppsProgressEvent struct {
	UDID         string                  `json:"udid"`
	Apps         []services.InstalledApp `json:"apps"`
	ScannedCount int                     `json:"scanned_count"`
	TotalCount   int                     `json:"total_count"`
	Done         bool                    `json:"done"`
}

func (m *Manager) appsDiskCacheFile(udid string) string {
	safe := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			return r
		}
		return '_'
	}, udid)
	return "apps-cache-" + safe + ".json"
}

type persistedAppsCache struct {
	Apps      []services.InstalledApp `json:"apps"`
	FetchedAt time.Time               `json:"fetched_at"`
}

func (m *Manager) loadPersistedApps(udid string) (cachedAppsEntry, bool) {
	var p persistedAppsCache
	if ok, _ := m.localStore.LoadJSON(m.appsDiskCacheFile(udid), &p); ok && len(p.Apps) > 0 {
		return cachedAppsEntry{apps: p.Apps, fetchedAt: p.FetchedAt}, true
	}
	return cachedAppsEntry{}, false
}

func (m *Manager) savePersistedApps(udid string, apps []services.InstalledApp) {
	_ = m.localStore.SaveJSON(m.appsDiskCacheFile(udid), persistedAppsCache{
		Apps:      apps,
		FetchedAt: time.Now().UTC(),
	})
}

func (m *Manager) handleAppsList(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		// 1. Check fresh in-memory cache (< 5 min).
		m.mu.RLock()
		cached, hasCache := m.appsCache[dev.UDID]
		scanning := m.appsScanning[dev.UDID]
		m.mu.RUnlock()
		if hasCache && time.Since(cached.fetchedAt) < 5*time.Minute {
			return AppsListResult{Apps: cached.apps}, nil
		}

		// 2. Load persisted disk snapshot immediately (0.01s instant hydration on app relaunch — zero empty boxes!)
		// while kicking off a live streaming Browse refresh in the background.
		var immediateApps []services.InstalledApp
		if !hasCache {
			if diskCached, okDisk := m.loadPersistedApps(dev.UDID); okDisk {
				immediateApps = diskCached.apps
				m.mu.Lock()
				m.appsCache[dev.UDID] = diskCached
				m.mu.Unlock()
			}
		} else {
			immediateApps = cached.apps
		}

		if !scanning {
			m.mu.Lock()
			if !m.appsScanning[dev.UDID] {
				m.appsScanning[dev.UDID] = true
				attachedCopy := *dev
				seedCopy := append([]services.InstalledApp(nil), immediateApps...)
				go m.warmAppSizesAsync(attachedCopy, seedCopy)
			}
			m.mu.Unlock()
		}

		if len(immediateApps) > 0 {
			return AppsListResult{Apps: immediateApps}, nil
		}

		apps, err := services.ListInstalledAppsFast(ctx, m.mux, *dev)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return AppsListResult{Apps: apps}, nil
	}
	m.mu.RLock()
	apps := append([]services.InstalledApp(nil), m.demoApps...)
	m.mu.RUnlock()
	return AppsListResult{Apps: apps}, nil
}

func (m *Manager) warmAppSizesAsync(dev usbmux.AttachedDevice, seedApps []services.InstalledApp) {
	publishedDone := false
	mergedByID := make(map[string]services.InstalledApp, len(seedApps))
	for _, a := range seedApps {
		mergedByID[a.BundleID] = a
	}

	defer func() {
		m.mu.Lock()
		delete(m.appsScanning, dev.UDID)
		m.mu.Unlock()
		if !publishedDone {
			fallback := make([]services.InstalledApp, 0, len(mergedByID))
			for _, a := range mergedByID {
				fallback = append(fallback, a)
			}
			services.SortAppsForCleanup(fallback)
			m.server.Publish("event.apps.progress", AppsProgressEvent{
				UDID:         dev.UDID,
				Apps:         fallback,
				ScannedCount: len(fallback),
				TotalCount:   len(fallback),
				Done:         true,
			})
		}
	}()
	bgCtx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()

	if len(mergedByID) == 0 {
		if fast, err := services.ListInstalledAppsFast(bgCtx, m.mux, dev); err == nil {
			for _, a := range fast {
				mergedByID[a.BundleID] = a
			}
		}
	}

	var lastPublish time.Time
	apps, err := services.ListInstalledAppsStream(bgCtx, m.mux, dev, func(batch []services.InstalledApp, scanned int, total int, done bool) {
		for _, a := range batch {
			mergedByID[a.BundleID] = a
		}
		if !done && time.Since(lastPublish) < 350*time.Millisecond {
			return
		}
		lastPublish = time.Now()
		merged := make([]services.InstalledApp, 0, len(mergedByID))
		for _, a := range mergedByID {
			merged = append(merged, a)
		}
		services.SortAppsForCleanup(merged)
		if total < len(merged) {
			total = len(merged)
		}
		m.mu.Lock()
		m.appsCache[dev.UDID] = cachedAppsEntry{apps: merged, fetchedAt: time.Now()}
		m.mu.Unlock()

		if done {
			publishedDone = true
		}
		m.server.Publish("event.apps.progress", AppsProgressEvent{
			UDID:         dev.UDID,
			Apps:         merged,
			ScannedCount: scanned,
			TotalCount:   total,
			Done:         done,
		})
	})
	if err != nil || len(apps) == 0 {
		return
	}
	m.mu.Lock()
	m.appsCache[dev.UDID] = cachedAppsEntry{
		apps:      apps,
		fetchedAt: time.Now(),
	}
	m.mu.Unlock()
	m.savePersistedApps(dev.UDID, apps)
	publishedDone = true
	m.server.Publish("event.apps.progress", AppsProgressEvent{
		UDID:         dev.UDID,
		Apps:         apps,
		ScannedCount: len(apps),
		TotalCount:   len(apps),
		Done:         true,
	})
}

func (m *Manager) handleAppIcon(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p AppIconParams
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id is required"}
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		res, err := m.iconFetcher.FetchIcon(ctx, m.mux, *dev, p.BundleID)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return res, nil
	}
	return services.AppIconResult{BundleID: p.BundleID, IconPath: "", Cached: false}, nil
}

func (m *Manager) handleMediaIndex(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID         string `json:"udid,omitempty"`
		ForceRefresh bool   `json:"force_refresh,omitempty"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		if !p.ForceRefresh {
			m.mu.RLock()
			cached, hasCache := m.mediaCache[dev.UDID]
			m.mu.RUnlock()
			if hasCache && time.Since(cached.fetchedAt) < 3*time.Minute {
				return cached.index, nil
			}
		}
		res, err := services.IndexDCIMMedia(ctx, m.mux, *dev)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		m.mu.Lock()
		m.mediaCache[dev.UDID] = cachedMediaEntry{index: res, fetchedAt: time.Now()}
		m.mu.Unlock()
		return res, nil
	}
	return services.BuildDemoMediaIndex(m.effectiveUDID(ctx, p.UDID)), nil
}

func (m *Manager) handleMediaThumbnail(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p MediaThumbnailParams
	if err := json.Unmarshal(params, &p); err != nil || p.RemotePath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "remote_path is required"}
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		cacheRoot := m.cacheRoot
		if cacheRoot == "" {
			if home, err := os.UserHomeDir(); err == nil {
				cacheRoot = filepath.Join(home, "Library", "Caches", "com.nestclean.app")
			} else {
				cacheRoot = os.TempDir()
			}
		}
		res, err := m.afcPool.FetchMediaToCache(ctx, m.mux, *dev, p.RemotePath, cacheRoot)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return res, nil
	}
	return services.MediaThumbnailResult{RemotePath: p.RemotePath, LocalPath: "", Cached: false}, nil
}

func (m *Manager) handleMediaExport(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p MediaExportParams
	if err := json.Unmarshal(params, &p); err != nil || len(p.RemotePaths) == 0 {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "remote_paths is required"}
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		res, err := services.ExportAFCMediaFiles(ctx, m.mux, *dev, p.RemotePaths, p.DestDir)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return res, nil
	}
	return services.MediaExportResult{Exported: []services.MediaExportReceipt{}, DestinationDir: p.DestDir}, nil
}

func (m *Manager) handleAppsUninstall(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p UninstallAppParams
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id is required"}
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		if err := services.UninstallApp(ctx, m.mux, *dev, p.BundleID); err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return UninstallAppResult{BundleID: p.BundleID, Removed: true}, nil
	}
	m.mu.Lock()
	filtered := make([]services.InstalledApp, 0, len(m.demoApps))
	removed := false
	for _, a := range m.demoApps {
		if a.BundleID == p.BundleID {
			removed = true
			continue
		}
		filtered = append(filtered, a)
	}
	m.demoApps = filtered
	m.mu.Unlock()
	return UninstallAppResult{BundleID: p.BundleID, Removed: removed}, nil
}

func (m *Manager) cachedAppsFor(udid string) []services.InstalledApp {
	m.mu.RLock()
	cachedApps := m.appsCache[udid].apps
	m.mu.RUnlock()
	if len(cachedApps) == 0 {
		if entry, ok := m.loadPersistedApps(udid); ok {
			cachedApps = entry.apps
		}
	}
	return cachedApps
}

func (m *Manager) handleHomeScreenGet(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID         string `json:"udid,omitempty"`
		ForceRefresh bool   `json:"force_refresh,omitempty"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		cachedApps := m.cachedAppsFor(dev.UDID)
		if p.ForceRefresh || !m.homeScreens.HasLayout(dev.UDID) {
			if realLayout, err := services.FetchRealHomeScreenLayout(ctx, m.mux, *dev, cachedApps); err == nil && len(realLayout.Pages) > 0 {
				hydrated := services.HydrateHomeScreenMetadata(realLayout, cachedApps)
				m.homeScreens.SeedRealBaseline(dev.UDID, hydrated, p.ForceRefresh)
				return hydrated, nil
			}
		}
		// Always return the true real-device baseline on normal load (never an abandoned preview!).
		if base, hasBase := m.homeScreens.GetBaseline(dev.UDID); hasBase {
			return services.HydrateHomeScreenMetadata(base, cachedApps), nil
		}
		return services.HydrateHomeScreenMetadata(m.homeScreens.GetLayout(dev.UDID), cachedApps), nil
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	if base, hasBase := m.homeScreens.GetBaseline(udid); hasBase {
		return services.HydrateHomeScreenMetadata(base, m.cachedAppsFor(udid)), nil
	}
	return services.HydrateHomeScreenMetadata(m.homeScreens.GetLayout(udid), m.cachedAppsFor(udid)), nil
}

func (m *Manager) handleHomeScreenOrganize(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p HomeScreenOrganizeParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	cachedApps := m.cachedAppsFor(udid)

	// Ensure real baseline is seeded before first organization so original multi-page view is NEVER lost!
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		udid = dev.UDID
		cachedApps = m.cachedAppsFor(dev.UDID)
		if !m.homeScreens.HasLayout(dev.UDID) {
			if realLayout, err := services.FetchRealHomeScreenLayout(ctx, m.mux, *dev, cachedApps); err == nil && len(realLayout.Pages) > 0 {
				hydrated := services.HydrateHomeScreenMetadata(realLayout, cachedApps)
				m.homeScreens.SeedRealBaseline(dev.UDID, hydrated, true)
			}
		}
	}

	if p.Mode == "original" {
		if restored, err := m.homeScreens.Rollback(udid, "baseline-original"); err == nil {
			hydrated := services.HydrateHomeScreenMetadata(restored, cachedApps)
			_ = m.homeScreens.ApplyPreviewLayout(udid, hydrated)
			return HomeScreenOrganizeResult{Layout: hydrated}, nil
		}
		if base, ok := m.homeScreens.GetBaseline(udid); ok {
			hydrated := services.HydrateHomeScreenMetadata(base, cachedApps)
			m.homeScreens.SeedRealBaseline(udid, hydrated, true)
			return HomeScreenOrganizeResult{Layout: hydrated}, nil
		}
	}

	// Always organize from the clean hydrated baseline (eliminates stale "未分类" & prevents double-folding!).
	sourceLayout := m.homeScreens.GetLayout(udid)
	if base, ok := m.homeScreens.GetBaseline(udid); ok {
		sourceLayout = base
	}
	sourceLayout = services.HydrateHomeScreenMetadata(sourceLayout, cachedApps)

	appSizes := make(map[string]int64, len(cachedApps))
	for _, a := range cachedApps {
		appSizes[a.BundleID] = a.TotalDiskBytes
	}

	mode := p.Mode
	if mode == "" {
		mode = "category"
	}

	// Explicit user-triggered snapshot save (supports BOTH custom manually dragged layouts AND preset saves!).
	if mode == "save_custom" && p.CustomLayout != nil {
		label := strings.TrimSpace(p.Label)
		if label == "" {
			label = "自定义整理方案"
		}
		custom := services.HydrateHomeScreenMetadata(*p.CustomLayout, cachedApps)
		snap, err := m.homeScreens.SaveNamedSnapshot(udid, label, custom)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return HomeScreenOrganizeResult{Layout: custom, Snapshot: snap}, nil
	}

	if strings.HasPrefix(mode, "save_") {
		targetMode := strings.TrimPrefix(mode, "save_")
		labelMap := map[string]string{
			"category":    "已保存方案：按分类自动收纳",
			"heavy_first": "已保存方案：按占用大户靠前",
			"flatten":     "已保存方案：平铺展开文件夹",
		}
		label := labelMap[targetMode]
		if label == "" {
			label = "手动保存的主屏方案"
			targetMode = "category"
		}
		computed := services.OrganizeByMode(sourceLayout, targetMode, appSizes)
		snap, err := m.homeScreens.SaveNamedSnapshot(udid, label, computed)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return HomeScreenOrganizeResult{Layout: computed, Snapshot: snap}, nil
	}

	// Pure in-memory non-destructive proposal computation:
	// Ensure permanent "baseline-original" exists, and NEVER overwrite the true real-device baseline!
	if _, hasBase := m.homeScreens.GetBaseline(udid); !hasBase {
		m.homeScreens.SeedRealBaseline(udid, sourceLayout, true)
	}
	organized := services.OrganizeByMode(sourceLayout, mode, appSizes)
	var baseSnap services.HomeScreenSnapshot
	for _, s := range m.homeScreens.ListSnapshots(udid) {
		if s.ID == "baseline-original" {
			baseSnap = s
			break
		}
	}
	if baseSnap.ID == "" {
		baseSnap = services.HomeScreenSnapshot{
			ID:        "baseline-original",
			Label:     "原始桌面布局（基线）",
			CreatedAt: sourceLayout.UpdatedAt,
			Layout:    sourceLayout,
		}
	}
	return HomeScreenOrganizeResult{Layout: organized, Snapshot: baseSnap}, nil
}

func (m *Manager) handleHomeScreenApply(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID   string                    `json:"udid,omitempty"`
		Layout services.HomeScreenLayout `json:"layout"`
	}
	if err := json.Unmarshal(params, &p); err != nil || len(p.Layout.Pages) == 0 {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "layout with at least one page is required"}
	}

	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		cachedApps := m.cachedAppsFor(dev.UDID)
		// 1. Mandatory pre-write safety backup of the live real iPhone Home Screen!
		var backupSnap *services.HomeScreenSnapshot
		if curReal, err := services.FetchRealHomeScreenLayout(ctx, m.mux, *dev, cachedApps); err == nil && len(curReal.Pages) > 0 {
			hydratedReal := services.HydrateHomeScreenMetadata(curReal, cachedApps)
			if snap, sErr := m.homeScreens.SaveNamedSnapshot(dev.UDID, "写入真机前自动备份", hydratedReal); sErr == nil {
				backupSnap = &snap
			}
		}

		// 2. Apply via com.apple.springboardservices setIconState with raw widget preservation + disk plist backup.
		verified, err := services.ApplyHomeScreenToDevice(ctx, m.mux, *dev, p.Layout, cachedApps, m.localStore.RootDir())
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}

		// 3. Update local current baseline to reflect the verified physical iPhone layout.
		m.homeScreens.SeedRealBaseline(dev.UDID, verified, true)
		return services.HomeScreenApplyResult{
			Applied:        true,
			Layout:         verified,
			BackupSnapshot: backupSnap,
			Note:           "已写入 iPhone 主屏（已自动留存写入前备份，随时可一键写回）",
		}, nil
	}

	// Demo / disconnected fallback
	udid := m.effectiveUDID(ctx, p.UDID)
	snap, _ := m.homeScreens.SaveNamedSnapshot(udid, "写入前自动备份（体验模式）", m.homeScreens.GetLayout(udid))
	m.homeScreens.SeedRealBaseline(udid, p.Layout, true)
	return services.HomeScreenApplyResult{
		Applied:        true,
		Layout:         p.Layout,
		BackupSnapshot: &snap,
		Note:           "已在体验模式中应用新主屏布局",
	}, nil
}

func (m *Manager) handleHomeScreenSnapshots(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	return HomeScreenSnapshotsResult{Snapshots: m.homeScreens.ListSnapshots(udid)}, nil
}

func (m *Manager) handleHomeScreenRollback(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p HomeScreenRollbackParams
	if err := json.Unmarshal(params, &p); err != nil || p.SnapshotID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "snapshot_id is required"}
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	restored, err := m.homeScreens.Rollback(udid, p.SnapshotID)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return restored, nil
}

func (m *Manager) handleFilesList(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p FilesListParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	dir := p.Path
	if dir == "" {
		dir = "/"
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		if entries, err := services.ListAFCFiles(ctx, m.mux, *dev, dir); err == nil {
			return FilesListResult{
				Path:    dir,
				Entries: entries,
			}, nil
		}
	}
	return FilesListResult{
		Path:    dir,
		Entries: services.ListDemoFiles(dir),
	}, nil
}

func (m *Manager) handleBackupConfigGet(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	return m.backups.GetConfig(), nil
}

func (m *Manager) handleBackupConfigSet(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var cfg services.BackupConfig
	if err := json.Unmarshal(params, &cfg); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid backup config", Data: err.Error()}
	}
	if err := m.backups.SaveConfig(cfg); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return cfg, nil
}

func (m *Manager) handleHomeScreenWallpaper(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID         string `json:"udid,omitempty"`
		ForceRefresh bool   `json:"force_refresh,omitempty"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		res, err := services.FetchHomeScreenWallpaper(ctx, m.mux, *dev, m.cacheRoot, p.ForceRefresh)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return res, nil
	}
	return services.HomeScreenWallpaperResult{UDID: m.effectiveUDID(ctx, p.UDID)}, nil
}

func (m *Manager) handleFilesUpload(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID      string `json:"udid,omitempty"`
		LocalPath string `json:"local_path"`
		RemoteDir string `json:"remote_dir,omitempty"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.LocalPath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "local_path is required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	res, err := services.UploadAFCFile(ctx, m.mux, *dev, p.LocalPath, p.RemoteDir)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleAppsSharedFileUpload(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID      string `json:"udid,omitempty"`
		BundleID  string `json:"bundle_id"`
		LocalPath string `json:"local_path"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" || p.LocalPath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id and local_path are required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	res, err := services.UploadHouseArrestFile(ctx, m.mux, *dev, p.BundleID, p.LocalPath)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleProfilesList(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		list, err := services.ListConfigurationProfiles(ctx, m.mux, *dev)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return services.ProfilesListResult{Profiles: list}, nil
	}
	return services.ProfilesListResult{Profiles: []services.ConfigurationProfile{}}, nil
}

func (m *Manager) handleProfilesRemove(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID       string `json:"udid,omitempty"`
		Identifier string `json:"identifier"`
		UUID       string `json:"uuid,omitempty"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.Identifier == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "identifier is required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	if err := services.RemoveConfigurationProfile(ctx, m.mux, *dev, p.Identifier, p.UUID); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return map[string]any{"removed": true, "identifier": p.Identifier}, nil
}

func (m *Manager) handleSetWifiSync(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID    string `json:"udid,omitempty"`
		Enabled bool   `json:"enabled"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid params"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	if err := services.SetWifiSync(ctx, m.mux, *dev, p.Enabled); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return map[string]any{"wifi_sync_enabled": p.Enabled}, nil
}

func (m *Manager) handleRestartDevice(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	if err := services.RestartDevice(ctx, m.mux, *dev); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return map[string]any{"restarting": true}, nil
}

func (m *Manager) handleAppsInstallIPA(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID      string `json:"udid,omitempty"`
		LocalPath string `json:"local_path"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.LocalPath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "local_path is required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	res, err := services.InstallIPA(ctx, m.mux, *dev, p.LocalPath)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	// Invalidate app cache so newly installed app shows up right away
	m.mu.Lock()
	delete(m.appsCache, dev.UDID)
	m.mu.Unlock()
	return res, nil
}

func (m *Manager) handleDiagnosticsCrashes(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		res, err := services.ListCrashReports(ctx, m.mux, *dev)
		if err != nil {
			return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
		}
		return res, nil
	}
	return services.CrashReportsResult{Entries: []services.CrashReportEntry{}, Groups: []services.CrashSummaryGroup{}}, nil
}

func (m *Manager) handleDiagnosticsCrashExport(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p struct {
		UDID       string `json:"udid,omitempty"`
		RemotePath string `json:"remote_path"`
		DestDir    string `json:"dest_dir,omitempty"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.RemotePath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "remote_path is required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}
	res, err := services.ExportCrashReport(ctx, m.mux, *dev, p.RemotePath, p.DestDir)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleDiagnosticsSyslogStart(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: "no connected USB iPhone"}
	}

	m.mu.Lock()
	if m.syslogCancel != nil {
		m.syslogCancel()
		m.syslogCancel = nil
	}
	streamCtx, cancel := context.WithCancel(context.Background())
	m.syslogCancel = cancel
	m.mu.Unlock()

	attached := *dev
	go func() {
		defer func() {
			m.mu.Lock()
			if m.syslogCancel != nil {
				m.syslogCancel = nil
			}
			m.mu.Unlock()
		}()
		_ = services.StreamSyslog(streamCtx, m.mux, attached, func(line string) {
			m.server.Publish("event.syslog.line", map[string]any{
				"udid": attached.UDID,
				"line": line,
				"ts":   time.Now().UTC().Format(time.RFC3339),
			})
		})
	}()
	return map[string]any{"streaming": true, "udid": dev.UDID}, nil
}

func (m *Manager) handleDiagnosticsSyslogStop(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	m.mu.Lock()
	if m.syslogCancel != nil {
		m.syslogCancel()
		m.syslogCancel = nil
	}
	m.mu.Unlock()
	return map[string]any{"streaming": false}, nil
}

func (m *Manager) handleBackupList(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	return BackupListResult{
		Config:  m.backups.GetConfig(),
		Backups: m.backups.ListBackups(),
	}, nil
}

func (m *Manager) handleBackupRun(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p BackupRunParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	name := p.DeviceName
	if name == "" {
		name = "iPhone"
	}
	cfg := m.backups.GetConfig()

	// Gather real device artifacts (apps list, real Home Screen layout + raw plist, diagnostics, and /Downloads files)!
	payload := services.DeviceArchivePayload{
		Apps: m.cachedAppsFor(udid),
	}
	if base, ok := m.homeScreens.GetBaseline(udid); ok {
		hs := services.HydrateHomeScreenMetadata(base, payload.Apps)
		payload.HomeScreen = &hs
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		udid = dev.UDID
		if rawState, err := services.FetchRawIconState(ctx, m.mux, *dev); err == nil {
			if xmlBytes, mErr := plist.MarshalXML(rawState); mErr == nil {
				payload.RawHomeScreenPlist = xmlBytes
			}
		}
		if ov, err := services.FetchOverview(ctx, m.mux, *dev); err == nil && ov != nil {
			if ov.Device.Name != "" {
				name = ov.Device.Name
			}
			payload.DiagnosticsSummary = map[string]any{
				"device":   ov.Device,
				"storage":  ov.Storage,
				"battery":  ov.Battery,
				"evidence": ov.Evidence,
				"captured": time.Now().UTC().Format(time.RFC3339),
			}
		}
		// Also archive any real files inside AFC /Downloads (up to 40 files) into the backup directory.
		if dlEntries, err := services.ListAFCFiles(ctx, m.mux, *dev, "/Downloads"); err == nil {
			var remotePaths []string
			for _, e := range dlEntries {
				if !e.IsDirectory && e.ByteSize > 0 && len(remotePaths) < 40 {
					remotePaths = append(remotePaths, e.Path)
				}
			}
			if len(remotePaths) > 0 {
				dlDest := filepath.Join(cfg.DestinationPath, udid, "Downloads")
				if exp, expErr := services.ExportAFCMediaFiles(ctx, m.mux, *dev, remotePaths, dlDest); expErr == nil {
					payload.ExportedFilesCount = len(exp.Exported)
				}
			}
		}
	}

	rec, err := m.backups.CreateDeviceArchiveSnapshot(udid, name, cfg, payload)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return rec, nil
}

type BackupDeleteParams struct {
	BackupID string `json:"backup_id"`
}

type BackupDeleteResult struct {
	BackupID string `json:"backup_id"`
	Deleted  bool   `json:"deleted"`
}

func (m *Manager) handleBackupDelete(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p BackupDeleteParams
	if err := json.Unmarshal(params, &p); err != nil || p.BackupID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "backup_id is required"}
	}
	if err := m.backups.DeleteBackup(ctx, p.BackupID); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return BackupDeleteResult{BackupID: p.BackupID, Deleted: true}, nil
}

func (m *Manager) handleAppsSharedFiles(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p AppIconParams
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id is required"}
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		entries, err := services.ListHouseArrestDocuments(ctx, m.mux, *dev, p.BundleID)
		if err != nil {
			return FilesListResult{Path: "/Documents", Entries: []services.DeviceFileEntry{}}, nil
		}
		return FilesListResult{Path: "/Documents", Entries: entries}, nil
	}
	return FilesListResult{Path: "/Documents", Entries: []services.DeviceFileEntry{}}, nil
}

type SharedFileOpParams struct {
	UDID       string `json:"udid,omitempty"`
	BundleID   string `json:"bundle_id"`
	RemotePath string `json:"remote_path"`
	DestDir    string `json:"dest_dir,omitempty"`
}

func (m *Manager) handleAppsSharedFileExport(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p SharedFileOpParams
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" || p.RemotePath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id and remote_path are required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: -32010, Message: "未检测到已连接的 iPhone"}
	}
	res, err := services.ExportHouseArrestFile(ctx, m.mux, *dev, p.BundleID, p.RemotePath, p.DestDir)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleAppsSharedFileDelete(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p SharedFileOpParams
	if err := json.Unmarshal(params, &p); err != nil || p.BundleID == "" || p.RemotePath == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "bundle_id and remote_path are required"}
	}
	dev, ok := m.resolveActiveDevice(ctx, p.UDID)
	if !ok {
		return nil, &ipc.RPCError{Code: -32010, Message: "未检测到已连接的 iPhone"}
	}
	res, err := services.DeleteHouseArrestFile(ctx, m.mux, *dev, p.BundleID, p.RemotePath)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return res, nil
}

func (m *Manager) handleCleanupScan(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	res := services.CleanupScanResult{
		UDID:       m.effectiveUDID(ctx, p.UDID),
		ScannedAt:  time.Now().UTC().Format(time.RFC3339),
		PhoneItems: []services.CleanableItem{},
		MacItems:   services.ScanMacCleanables(ctx),
	}
	if dev, ok := m.resolveActiveDevice(ctx, p.UDID); ok {
		res.UDID = dev.UDID
		m.mu.RLock()
		knownApps := m.appsCache[dev.UDID].apps
		m.mu.RUnlock()
		if len(knownApps) == 0 {
			if entry, ok := m.loadPersistedApps(dev.UDID); ok {
				knownApps = entry.apps
			}
		}
		res.PhoneItems = services.ScanPhoneCleanables(ctx, m.mux, *dev, knownApps)
	}
	for _, it := range res.PhoneItems {
		res.PhoneTotalBytes += it.ByteSize
	}
	for _, it := range res.MacItems {
		res.MacTotalBytes += it.ByteSize
	}
	return res, nil
}

func (m *Manager) handleCleanupExecute(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var req services.CleanupExecuteRequest
	if err := json.Unmarshal(params, &req); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid cleanup request", Data: err.Error()}
	}
	var activeDev *usbmux.AttachedDevice
	if dev, ok := m.resolveActiveDevice(ctx, req.UDID); ok {
		activeDev = dev
	}
	return services.ExecuteCleanup(ctx, m.mux, activeDev, req), nil
}

func (m *Manager) handleHistorySummary(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	return m.history.GetSummary(udid), nil
}

func (m *Manager) handleHistoryRecord(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p HistoryRecordParams
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid history record params", Data: err.Error()}
	}
	udid := m.effectiveUDID(ctx, p.UDID)
	name := p.Name
	if name == "" {
		name = "iPhone"
	}
	model := p.ModelName
	if model == "" {
		model = "iPhone"
	}
	summary, err := m.history.RecordSnapshot(udid, name, model, p.IsDemo, p.Snapshot)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return summary, nil
}

func (m *Manager) handleRememberedDevices(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	return RememberedDevicesResult{Devices: m.history.ListRememberedDevices()}, nil
}

func (m *Manager) handleQueuePending(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p OverviewParams
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	return PendingQueueResult{Tasks: m.resumeQueue.ListPending(p.UDID)}, nil
}

func (m *Manager) handleQueueSave(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var task services.PendingResumeTask
	if err := json.Unmarshal(params, &task); err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "invalid queue task", Data: err.Error()}
	}
	if task.UDID == "" {
		task.UDID = m.effectiveUDID(ctx, "")
	}
	saved, err := m.resumeQueue.SavePending(task)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return saved, nil
}

func (m *Manager) handleQueueClear(ctx context.Context, params json.RawMessage) (any, *ipc.RPCError) {
	var p ClearQueueParams
	if err := json.Unmarshal(params, &p); err != nil || p.TaskID == "" {
		return nil, &ipc.RPCError{Code: ipc.CodeInvalidParams, Message: "task_id is required"}
	}
	cleared, err := m.resumeQueue.ClearTask(p.TaskID)
	if err != nil {
		return nil, &ipc.RPCError{Code: ipc.CodeInternalError, Message: err.Error()}
	}
	return ClearQueueResult{TaskID: p.TaskID, Cleared: cleared}, nil
}
