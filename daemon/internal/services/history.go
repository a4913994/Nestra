package services

import (
	"fmt"
	"time"

	"github.com/nestclean/daemon/internal/store"
)

type DeviceHealthSnapshot struct {
	Timestamp          string `json:"timestamp"`
	UsedBytes          int64  `json:"used_bytes"`
	AvailableBytes     int64  `json:"available_bytes"`
	BatteryHealthPct   int    `json:"battery_health_pct"`
	BatteryCycleCount  int    `json:"battery_cycle_count"`
	ReclaimedBytes     int64  `json:"reclaimed_bytes"`
	ArchivedPhotoCount int    `json:"archived_photo_count"`
}

type RememberedDevice struct {
	UDID                string `json:"udid"`
	Name                string `json:"name"`
	ModelName           string `json:"model_name"`
	LastSeenAt          string `json:"last_seen_at"`
	TotalReclaimedBytes int64  `json:"total_reclaimed_bytes"`
	TotalArchivedPhotos int    `json:"total_archived_photos"`
	IsDemo              bool   `json:"is_demo"`
}

type DeviceHistorySummary struct {
	UDID                string                 `json:"udid"`
	TotalReclaimedBytes int64                  `json:"total_reclaimed_bytes"`
	TotalArchivedPhotos int                    `json:"total_archived_photos"`
	SessionCount        int                    `json:"session_count"`
	Snapshots           []DeviceHealthSnapshot `json:"snapshots"`
}

type HistoryManager struct {
	store *store.LocalStore
}

func NewHistoryManager(st *store.LocalStore) *HistoryManager {
	return &HistoryManager{store: st}
}

func (hm *HistoryManager) historyFile(udid string) string {
	return fmt.Sprintf("history-%s.json", udid)
}

func (hm *HistoryManager) GetSummary(udid string) DeviceHistorySummary {
	var summary DeviceHistorySummary
	if ok, _ := hm.store.LoadJSON(hm.historyFile(udid), &summary); ok && summary.UDID != "" {
		return summary
	}
	return DeviceHistorySummary{
		UDID:      udid,
		Snapshots: []DeviceHealthSnapshot{},
	}
}

func (hm *HistoryManager) RecordSnapshot(
	udid, name, modelName string,
	isDemo bool,
	snap DeviceHealthSnapshot,
) (DeviceHistorySummary, error) {
	if snap.Timestamp == "" {
		snap.Timestamp = time.Now().UTC().Format(time.RFC3339)
	}
	summary := hm.GetSummary(udid)
	summary.UDID = udid
	summary.SessionCount++
	summary.TotalReclaimedBytes += snap.ReclaimedBytes
	summary.TotalArchivedPhotos += snap.ArchivedPhotoCount
	summary.Snapshots = append(summary.Snapshots, snap)
	if len(summary.Snapshots) > 60 {
		summary.Snapshots = summary.Snapshots[len(summary.Snapshots)-60:]
	}
	if err := hm.store.SaveJSON(hm.historyFile(udid), summary); err != nil {
		return DeviceHistorySummary{}, err
	}

	// Update remembered multi-device registry
	devices := hm.ListRememberedDevices()
	updated := false
	entry := RememberedDevice{
		UDID:                udid,
		Name:                name,
		ModelName:           modelName,
		LastSeenAt:          snap.Timestamp,
		TotalReclaimedBytes: summary.TotalReclaimedBytes,
		TotalArchivedPhotos: summary.TotalArchivedPhotos,
		IsDemo:              isDemo,
	}
	for i := range devices {
		if devices[i].UDID == udid {
			devices[i] = entry
			updated = true
			break
		}
	}
	if !updated {
		devices = append([]RememberedDevice{entry}, devices...)
	}
	_ = hm.store.SaveJSON("remembered-devices.json", devices)
	return summary, nil
}

func (hm *HistoryManager) ListRememberedDevices() []RememberedDevice {
	var devices []RememberedDevice
	_, _ = hm.store.LoadJSON("remembered-devices.json", &devices)
	if devices == nil {
		return []RememberedDevice{}
	}
	return devices
}
