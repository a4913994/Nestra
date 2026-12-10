package services

import (
	"context"
	"fmt"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/transport/lockdown"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

type EvidenceItem struct {
	Kind    string `json:"kind"`
	Summary string `json:"summary"`
	Source  string `json:"source"`
}

type DeviceSummary struct {
	UDID           string `json:"udid"`
	Name           string `json:"name"`
	ProductType    string `json:"product_type"`
	ModelName      string `json:"model_name"`
	ProductVersion string `json:"product_version"`
	BuildVersion   string `json:"build_version"`
	SerialNumber   string `json:"serial_number,omitempty"`
	HardwareModel  string `json:"hardware_model,omitempty"`
	SupportsUSB3   bool   `json:"supports_usb3"`
	ConnectionType string `json:"connection_type"`
	Paired         bool   `json:"paired"`
	IsDemo         bool   `json:"is_demo"`
}

type StorageBreakdown struct {
	TotalBytes     int64 `json:"total_bytes"`
	AvailableBytes int64 `json:"available_bytes"`
	UsedBytes      int64 `json:"used_bytes"`
	PhotosBytes    int64 `json:"photos_bytes"`
	AppsBytes      int64 `json:"apps_bytes"`
	SystemBytes    int64 `json:"system_bytes"`
	OtherBytes     int64 `json:"other_bytes"`
}

type BatteryInfo struct {
	LevelPercent       int      `json:"level_percent"`
	CycleCount         *int     `json:"cycle_count,omitempty"`
	HealthPercent      *int     `json:"health_percent,omitempty"`
	DesignCapacityMah  *int     `json:"design_capacity_mah,omitempty"`
	NominalCapacityMah *int     `json:"nominal_capacity_mah,omitempty"`
	TemperatureC       *float64 `json:"temperature_c,omitempty"`
	VoltageMv          *int     `json:"voltage_mv,omitempty"`
	InstantAmperageMa  *int     `json:"instant_amperage_ma,omitempty"`
	AdapterWatts       *int     `json:"adapter_watts,omitempty"`
	IsCharging         bool     `json:"is_charging"`
	ExternalConnected  bool     `json:"external_connected"`
}

type BackupSummary struct {
	HasBackup     bool   `json:"has_backup"`
	LastBackupAt  string `json:"last_backup_at,omitempty"`
	Encrypted     bool   `json:"encrypted"`
	TotalBytes    int64  `json:"total_bytes"`
	Destination   string `json:"destination,omitempty"`
}

type DeviceOverview struct {
	Device    DeviceSummary    `json:"device"`
	Storage   StorageBreakdown `json:"storage"`
	Battery   BatteryInfo      `json:"battery"`
	Backup    BackupSummary    `json:"backup"`
	AppCount  int              `json:"app_count"`
	Evidence  []EvidenceItem   `json:"evidence"`
	FetchedAt string           `json:"fetched_at"`
}

// ProductDisplayName maps common Apple ProductType identifiers to human-friendly model names.
func ProductDisplayName(productType string) string {
	known := map[string]string{
		"iPhone15,2": "iPhone 14 Pro",
		"iPhone15,3": "iPhone 14 Pro Max",
		"iPhone15,4": "iPhone 15",
		"iPhone15,5": "iPhone 15 Plus",
		"iPhone16,1": "iPhone 15 Pro",
		"iPhone16,2": "iPhone 15 Pro Max",
		"iPhone17,1": "iPhone 16 Pro",
		"iPhone17,2": "iPhone 16 Pro Max",
		"iPhone17,3": "iPhone 16",
		"iPhone17,4": "iPhone 16 Plus",
		"iPhone17,5": "iPhone 16e",
		"iPhone18,1": "iPhone 17 Pro",
		"iPhone18,2": "iPhone 17 Pro Max",
		"iPhone18,3": "iPhone 17",
		"iPhone18,4": "iPhone 17 Air",
	}
	if name, ok := known[productType]; ok {
		return name
	}
	if productType == "" {
		return "iPhone"
	}
	return productType
}

// SupportsUSB3 reports whether a given iPhone hardware identifier has a USB 3 (10 Gb/s) controller.
func SupportsUSB3(productType string) bool {
	switch productType {
	case "iPhone16,1", "iPhone16,2", // iPhone 15 Pro / Pro Max
		"iPhone17,1", "iPhone17,2", // iPhone 16 Pro / Pro Max
		"iPhone18,1", "iPhone18,2": // iPhone 17 Pro / Pro Max
		return true
	default:
		return false
	}
}

// FetchOverview reads live identity, disk usage, and battery telemetry from a connected iPhone via lockdownd.
func FetchOverview(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) (*DeviceOverview, error) {
	ld, err := lockdown.Dial(ctx, mux, dev.DeviceID)
	if err != nil {
		return nil, fmt.Errorf("dial lockdownd: %w", err)
	}
	defer ld.Close()

	overview := &DeviceOverview{
		Device: DeviceSummary{
			UDID:           dev.UDID,
			Name:           "iPhone",
			ConnectionType: dev.ConnectionType,
		},
		FetchedAt: time.Now().UTC().Format(time.RFC3339),
	}

	// 1. Pair & Start authenticated TLS session when available.
	pair, pairErr := mux.ReadPairRecord(ctx, dev.UDID)
	if pairErr == nil {
		if err := ld.StartSession(pair); err == nil {
			overview.Device.Paired = true
			overview.Evidence = append(overview.Evidence, EvidenceItem{
				Kind:    "observation",
				Summary: "Authenticated TLS lockdownd session established via usbmuxd PairRecord",
				Source:  "lockdownd.StartSession",
			})
		} else {
			overview.Evidence = append(overview.Evidence, EvidenceItem{
				Kind:    "unknown",
				Summary: fmt.Sprintf("Lockdownd TLS session unavailable (%v); unlock iPhone and tap Trust", err),
				Source:  "lockdownd.StartSession",
			})
		}
	} else {
		overview.Evidence = append(overview.Evidence, EvidenceItem{
			Kind:    "unknown",
			Summary: "No host pairing record found; unlock iPhone and tap 'Trust This Computer'",
			Source:  "usbmuxd.ReadPairRecord",
		})
	}

	// 2. Device identity (basic values are readable even before full pairing on some iOS builds).
	if rawRoot, err := ld.GetValue("", ""); err == nil {
		if root, ok := plist.AsDict(rawRoot); ok {
			if name := plist.GetString(root, "DeviceName"); name != "" {
				overview.Device.Name = name
			}
			pt := plist.GetString(root, "ProductType")
			overview.Device.ProductType = pt
			overview.Device.ModelName = ProductDisplayName(pt)
			overview.Device.SupportsUSB3 = SupportsUSB3(pt)
			overview.Device.ProductVersion = plist.GetString(root, "ProductVersion")
			overview.Device.BuildVersion = plist.GetString(root, "BuildVersion")
			overview.Device.SerialNumber = plist.GetString(root, "SerialNumber")
			overview.Device.HardwareModel = plist.GetString(root, "HardwareModel")
		}
	}

	// 3. Disk usage (requires paired session).
	if overview.Device.Paired {
		if rawDisk, err := ld.GetValue("com.apple.disk_usage", ""); err == nil {
			if d, ok := plist.AsDict(rawDisk); ok {
				// On modern APFS iOS, TotalDiskCapacity is the true nominal device capacity (e.g. 128 GB),
				// and AmountDataAvailable is the user-visible free space matching iOS Settings.
				diskCap, _ := plist.GetInt64(d, "TotalDiskCapacity")
				dataCap, _ := plist.GetInt64(d, "TotalDataCapacity")
				sysTotal, _ := plist.GetInt64(d, "TotalSystemCapacity")
				sysAvail, _ := plist.GetInt64(d, "TotalSystemAvailable")

				total := diskCap
				if total <= 0 {
					total = dataCap + sysTotal
				}
				avail, hasAmtAvail := plist.GetInt64(d, "AmountDataAvailable")
				if !hasAmtAvail || avail <= 0 {
					avail, _ = plist.GetInt64(d, "TotalDataAvailable")
				}
				photos, _ := plist.GetInt64(d, "PhotoUsage")
				apps, _ := plist.GetInt64(d, "MobileApplicationUsage")
				sysUsed := sysTotal - sysAvail
				if sysUsed < 0 {
					sysUsed = 0
				}
				used := total - avail
				if used < 0 {
					used = 0
				}
				other := used - photos - apps - sysUsed
				if other < 0 {
					other = 0
				}
				overview.Storage = StorageBreakdown{
					TotalBytes:     total,
					AvailableBytes: avail,
					UsedBytes:      used,
					PhotosBytes:    photos,
					AppsBytes:      apps,
					SystemBytes:    sysUsed,
					OtherBytes:     other,
				}
				overview.Evidence = append(overview.Evidence, EvidenceItem{
					Kind:    "observation",
					Summary: "Disk capacity and available space read from com.apple.disk_usage (TotalDiskCapacity / AmountDataAvailable)",
					Source:  "lockdownd.com.apple.disk_usage",
				})
			}
		}

		// 4. Battery domain.
		if rawBat, err := ld.GetValue("com.apple.mobile.battery", ""); err == nil {
			if b, ok := plist.AsDict(rawBat); ok {
				if lvl, ok := plist.GetInt64(b, "BatteryCurrentCapacity"); ok {
					overview.Battery.LevelPercent = int(lvl)
				}
				overview.Battery.IsCharging, _ = plist.GetBool(b, "BatteryIsCharging")
				overview.Battery.ExternalConnected, _ = plist.GetBool(b, "ExternalConnected")
				overview.Evidence = append(overview.Evidence, EvidenceItem{
					Kind:    "observation",
					Summary: "Battery charge level and charging state read from com.apple.mobile.battery",
					Source:  "lockdownd.com.apple.mobile.battery",
				})
			}
		}

		// 5. Real battery cycle count, mAh capacities & temperature via diagnostics_relay (IOPMPowerSource).
		if diag := fetchBatteryHealthViaDiagnostics(ctx, mux, dev); diag.ok {
			if diag.cycles > 0 {
				c := diag.cycles
				overview.Battery.CycleCount = &c
			}
			if diag.healthPct > 0 {
				h := diag.healthPct
				overview.Battery.HealthPercent = &h
			}
			if diag.designMah > 0 {
				d := diag.designMah
				overview.Battery.DesignCapacityMah = &d
			}
			if diag.nominalMah > 0 {
				n := diag.nominalMah
				overview.Battery.NominalCapacityMah = &n
			}
			if diag.tempC > 0 {
				t := diag.tempC
				overview.Battery.TemperatureC = &t
			}
			if diag.voltageMv > 0 {
				v := diag.voltageMv
				overview.Battery.VoltageMv = &v
			}
			if diag.hasAmperage {
				a := diag.amperageMa
				overview.Battery.InstantAmperageMa = &a
			}
			if diag.adapterWatts > 0 {
				w := diag.adapterWatts
				overview.Battery.AdapterWatts = &w
			}
			overview.Evidence = append(overview.Evidence, EvidenceItem{
				Kind:    "observation",
				Summary: fmt.Sprintf("Battery cycle count (%d), health (%d%%), capacity (%d/%d mAh) read from diagnostics_relay IOPMPowerSource", diag.cycles, diag.healthPct, diag.nominalMah, diag.designMah),
				Source:  "com.apple.mobile.diagnostics_relay",
			})
		}
	}

	return overview, nil
}

type batteryDiagSample struct {
	cycles       int
	healthPct    int
	designMah    int
	nominalMah   int
	tempC        float64
	voltageMv    int
	amperageMa   int
	hasAmperage  bool
	adapterWatts int
	ok           bool
}

func fetchBatteryHealthViaDiagnostics(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) batteryDiagSample {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.diagnostics_relay")
	if err != nil {
		return batteryDiagSample{}
	}
	defer conn.Close()

	_ = conn.SetDeadline(time.Now().Add(4 * time.Second))
	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"Request":    "IORegistry",
		"EntryClass": "IOPMPowerSource",
	}); err != nil {
		return batteryDiagSample{}
	}
	resp, err := readLengthPrefixedPlistWithTimeout(conn, 4*time.Second)
	if err != nil {
		return batteryDiagSample{}
	}
	diag, okDiag := plist.AsDict(resp["Diagnostics"])
	if !okDiag {
		return batteryDiagSample{}
	}
	ioReg, okIO := plist.AsDict(diag["IORegistry"])
	if !okIO {
		return batteryDiagSample{}
	}
	var out batteryDiagSample
	if c, has := plist.GetInt64(ioReg, "CycleCount"); has {
		out.cycles = int(c)
	}
	if rawTemp, has := plist.GetInt64(ioReg, "Temperature"); has && rawTemp > 0 {
		out.tempC = float64(rawTemp) / 100.0
	}
	if v, has := plist.GetInt64(ioReg, "Voltage"); has && v > 0 {
		out.voltageMv = int(v)
	}
	if a, has := plist.GetInt64(ioReg, "InstantAmperage"); has {
		out.amperageMa = int(a)
		out.hasAmperage = true
	}
	if ad, hasAD := plist.AsDict(ioReg["AdapterDetails"]); hasAD {
		if w, hasW := plist.GetInt64(ad, "Watts"); hasW && w > 0 {
			out.adapterWatts = int(w)
		}
	}
	var designCap, nominalCap int64
	if bd, hasBD := plist.AsDict(ioReg["BatteryData"]); hasBD {
		designCap, _ = plist.GetInt64(bd, "DesignCapacity")
		nominalCap, _ = plist.GetInt64(bd, "NominalChargeCapacity")
		if nominalCap <= 0 {
			nominalCap, _ = plist.GetInt64(bd, "AppleRawMaxCapacity")
		}
		if nominalCap <= 0 {
			nominalCap, _ = plist.GetInt64(bd, "FullChargeCapacity")
		}
	}
	if designCap <= 0 {
		designCap, _ = plist.GetInt64(ioReg, "DesignCapacity")
	}
	if nominalCap <= 0 {
		nominalCap, _ = plist.GetInt64(ioReg, "NominalChargeCapacity")
	}
	out.designMah = int(designCap)
	out.nominalMah = int(nominalCap)
	if designCap > 0 && nominalCap > 0 {
		pct := int((nominalCap*100 + designCap/2) / designCap)
		if pct > 100 {
			pct = 100
		}
		out.healthPct = pct
	}
	out.ok = out.cycles > 0 || out.healthPct > 0 || out.designMah > 0
	return out
}

// BuildDemoOverview returns a clearly-labeled simulated iPhone overview for UI exploration without hardware attached.
func BuildDemoOverview() *DeviceOverview {
	cycles := 184
	health := 96
	temp := 29.4
	const gb int64 = 1000 * 1000 * 1000
	return &DeviceOverview{
		Device: DeviceSummary{
			UDID:           "DEMO-00008140-NESTCLEAN",
			Name:           "Demo iPhone 16 Pro",
			ProductType:    "iPhone17,1",
			ModelName:      "iPhone 16 Pro",
			ProductVersion: "18.3",
			BuildVersion:   "22D63",
			ConnectionType: "USB (Demo)",
			Paired:         true,
			IsDemo:         true,
		},
		Storage: StorageBreakdown{
			TotalBytes:     256 * gb,
			AvailableBytes: 58 * gb,
			UsedBytes:      198 * gb,
			PhotosBytes:    94 * gb,
			AppsBytes:      52 * gb,
			SystemBytes:    28 * gb,
			OtherBytes:     24 * gb,
		},
		Battery: BatteryInfo{
			LevelPercent:      86,
			CycleCount:        &cycles,
			HealthPercent:     &health,
			TemperatureC:      &temp,
			IsCharging:        true,
			ExternalConnected: true,
		},
		Backup: BackupSummary{
			HasBackup:    true,
			LastBackupAt: time.Now().Add(-21 * time.Hour).UTC().Format(time.RFC3339),
			Encrypted:    true,
			TotalBytes:   132 * gb,
			Destination:  "~/Library/Application Support/com.nestclean.app/Backups",
		},
		AppCount: 42,
		Evidence: []EvidenceItem{
			{
				Kind:    "inference",
				Summary: "Demo mode active: showing synthetic device telemetry because no physical iPhone is selected",
				Source:  "nestclean.demo_provider",
			},
		},
		FetchedAt: time.Now().UTC().Format(time.RFC3339),
	}
}
