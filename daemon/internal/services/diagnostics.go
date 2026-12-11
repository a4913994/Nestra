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
	UDID             string `json:"udid"`
	Name             string `json:"name"`
	ProductType      string `json:"product_type"`
	ModelName        string `json:"model_name"`
	ProductVersion   string `json:"product_version"`
	BuildVersion     string `json:"build_version"`
	SerialNumber     string `json:"serial_number,omitempty"`
	HardwareModel    string `json:"hardware_model,omitempty"`
	ModelNumber      string `json:"model_number,omitempty"`
	RegionInfo       string `json:"region_info,omitempty"`
	SalesChannel     string `json:"sales_channel,omitempty"`
	ActivationState  string `json:"activation_state,omitempty"`
	IsSupervised     bool   `json:"is_supervised"`
	OrganizationName string `json:"organization_name,omitempty"`
	WifiSyncEnabled  bool   `json:"wifi_sync_enabled"`
	SupportsUSB3     bool   `json:"supports_usb3"`
	ConnectionType   string `json:"connection_type"`
	Paired           bool   `json:"paired"`
	IsDemo           bool   `json:"is_demo"`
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
	LevelPercent          int      `json:"level_percent"`
	CycleCount            *int     `json:"cycle_count,omitempty"`
	RatedCycleCount       *int     `json:"rated_cycle_count,omitempty"`
	HealthPercent         *int     `json:"health_percent,omitempty"`
	DesignCapacityMah     *int     `json:"design_capacity_mah,omitempty"`
	NominalCapacityMah    *int     `json:"nominal_capacity_mah,omitempty"`
	RawCurrentCapacityMah *int     `json:"raw_current_capacity_mah,omitempty"`
	TemperatureC          *float64 `json:"temperature_c,omitempty"`
	VoltageMv             *int     `json:"voltage_mv,omitempty"`
	InstantAmperageMa     *int     `json:"instant_amperage_ma,omitempty"`
	AdapterWatts          *int     `json:"adapter_watts,omitempty"`
	AdapterVoltageMv      *int     `json:"adapter_voltage_mv,omitempty"`
	AdapterCurrentMa      *int     `json:"adapter_current_ma,omitempty"`
	IsWirelessCharging    *bool    `json:"is_wireless_charging,omitempty"`
	BatterySerial         string   `json:"battery_serial,omitempty"`
	BatteryVendor         string   `json:"battery_vendor,omitempty"`
	LifetimeMaxTempC      *float64 `json:"lifetime_max_temp_c,omitempty"`
	LifetimeMinTempC      *float64 `json:"lifetime_min_temp_c,omitempty"`
	LifetimeAvgTempC      *float64 `json:"lifetime_avg_temp_c,omitempty"`
	TotalOperatingHours   *int     `json:"total_operating_hours,omitempty"`
	TimeAtHighSocHours    *int     `json:"time_at_high_soc_hours,omitempty"`
	IsCharging            bool     `json:"is_charging"`
	ExternalConnected     bool     `json:"external_connected"`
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
			overview.Device.ModelNumber = plist.GetString(root, "ModelNumber")
			overview.Device.RegionInfo = plist.GetString(root, "RegionInfo")
			overview.Device.SalesChannel = DecodeSalesChannel(overview.Device.ModelNumber, overview.Device.RegionInfo)
			overview.Device.ActivationState = plist.GetString(root, "ActivationState")
		}
	}

	// 2b. Supervision (MDM) & Wi-Fi Sync domain checks (requires paired session).
	if overview.Device.Paired {
		if rawChap, err := ld.GetValue("com.apple.mobile.chaperone", ""); err == nil {
			if cm, ok := plist.AsDict(rawChap); ok {
				overview.Device.IsSupervised, _ = plist.GetBool(cm, "DeviceIsSupervised")
				overview.Device.OrganizationName = plist.GetString(cm, "OrganizationName")
			}
		}
		if rawWifi, err := ld.GetValue("com.apple.mobile.wireless_lockdown", "EnableWifiConnections"); err == nil {
			if b, ok := rawWifi.(bool); ok {
				overview.Device.WifiSyncEnabled = b
			}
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

		// 5. Real battery cycle count, mAh capacities, power & lifetime metrics via diagnostics_relay (IOPMPowerSource).
		ratedCycles := ratedCycleCountForProduct(overview.Device.ProductType)
		overview.Battery.RatedCycleCount = &ratedCycles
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
			if diag.rawCurrentMah > 0 {
				rc := diag.rawCurrentMah
				overview.Battery.RawCurrentCapacityMah = &rc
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
			if diag.adapterVoltageMv > 0 {
				av := diag.adapterVoltageMv
				overview.Battery.AdapterVoltageMv = &av
			}
			if diag.adapterCurrentMa > 0 {
				ac := diag.adapterCurrentMa
				overview.Battery.AdapterCurrentMa = &ac
			}
			if diag.hasWireless {
				wl := diag.isWireless
				overview.Battery.IsWirelessCharging = &wl
			}
			if diag.batterySerial != "" {
				overview.Battery.BatterySerial = diag.batterySerial
				overview.Battery.BatteryVendor = DecodeBatteryVendor(diag.batterySerial)
			}
			if diag.hasMaxTemp {
				mt := diag.maxTempC
				overview.Battery.LifetimeMaxTempC = &mt
			}
			if diag.hasMinTemp {
				nt := diag.minTempC
				overview.Battery.LifetimeMinTempC = &nt
			}
			if diag.hasAvgTemp {
				at := diag.avgTempC
				overview.Battery.LifetimeAvgTempC = &at
			}
			if diag.totalOpHours > 0 {
				oh := diag.totalOpHours
				overview.Battery.TotalOperatingHours = &oh
			}
			if diag.highSocHours > 0 {
				sh := diag.highSocHours
				overview.Battery.TimeAtHighSocHours = &sh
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

// Apple officially rates iPhone 15 series (iPhone15,4 / iPhone15,5 / iPhone16,*) and newer for 1000 charge cycles at 80% capacity.
func ratedCycleCountForProduct(productType string) int {
	if productType == "iPhone15,4" || productType == "iPhone15,5" {
		return 1000
	}
	if len(productType) >= 8 && productType[:6] == "iPhone" {
		var major int
		_, _ = fmt.Sscanf(productType[6:], "%d", &major)
		if major >= 16 {
			return 1000
		}
	}
	return 500
}

type batteryDiagSample struct {
	cycles           int
	healthPct        int
	designMah        int
	nominalMah       int
	rawCurrentMah    int
	tempC            float64
	voltageMv        int
	amperageMa       int
	hasAmperage      bool
	adapterWatts     int
	adapterVoltageMv int
	adapterCurrentMa int
	isWireless       bool
	hasWireless      bool
	batterySerial    string
	maxTempC         float64
	hasMaxTemp       bool
	minTempC         float64
	hasMinTemp       bool
	avgTempC         float64
	hasAvgTemp       bool
	totalOpHours     int
	highSocHours     int
	ok               bool
}

func normalizeLifetimeTemp(raw int64) float64 {
	if raw > 100 || raw < -100 {
		return float64(raw) / 100.0
	}
	return float64(raw)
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
		if av, hasV := plist.GetInt64(ad, "Voltage"); hasV && av > 0 {
			out.adapterVoltageMv = int(av)
		}
		if ac, hasC := plist.GetInt64(ad, "Current"); hasC && ac > 0 {
			out.adapterCurrentMa = int(ac)
		}
		if wl, hasWL := plist.GetBool(ad, "IsWireless"); hasWL {
			out.isWireless = wl
			out.hasWireless = true
		}
	}
	if rc, hasRC := plist.GetInt64(ioReg, "AppleRawCurrentCapacity"); hasRC && rc > 0 {
		out.rawCurrentMah = int(rc)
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
		if ser := plist.GetString(bd, "Serial"); ser != "" {
			out.batterySerial = ser
		}
		if ld, hasLD := plist.AsDict(bd["LifetimeData"]); hasLD {
			if mt, ok := plist.GetInt64(ld, "MaximumTemperature"); ok && mt > 0 {
				out.maxTempC = normalizeLifetimeTemp(mt)
				out.hasMaxTemp = true
			}
			if nt, ok := plist.GetInt64(ld, "MinimumTemperature"); ok {
				out.minTempC = normalizeLifetimeTemp(nt)
				out.hasMinTemp = true
			}
			if at, ok := plist.GetInt64(ld, "AverageTemperature"); ok && at > 0 {
				out.avgTempC = normalizeLifetimeTemp(at)
				out.hasAvgTemp = true
			}
			if tot, ok := plist.GetInt64(ld, "TotalOperatingTime"); ok && tot > 0 {
				out.totalOpHours = int(tot)
			}
			if hs, ok := plist.GetInt64(ld, "TimeAtHighSoc"); ok && hs > 0 {
				out.highSocHours = int(hs)
			}
		}
	}
	if out.batterySerial == "" {
		out.batterySerial = plist.GetString(ioReg, "Serial")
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

// SetWifiSync toggles `com.apple.mobile.wireless_lockdown` EnableWifiConnections via lockdownd SetValue.
func SetWifiSync(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, enabled bool) error {
	pair, err := mux.ReadPairRecord(ctx, dev.UDID)
	if err != nil {
		return fmt.Errorf("请先在 iPhone 上信任此电脑：%w", err)
	}
	ld, err := lockdown.Dial(ctx, mux, dev.DeviceID)
	if err != nil {
		return err
	}
	defer ld.Close()
	if err := ld.StartSession(pair); err != nil {
		return err
	}
	return ld.SetValue("com.apple.mobile.wireless_lockdown", "EnableWifiConnections", enabled)
}

// RestartDevice sends a clean `Restart` command via `com.apple.mobile.diagnostics_relay`.
func RestartDevice(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) error {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.diagnostics_relay")
	if err != nil {
		return fmt.Errorf("连接诊断服务失败：%w", err)
	}
	defer conn.Close()
	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"Request": "Restart",
	}); err != nil {
		return err
	}
	_, _ = readLengthPrefixedPlistWithTimeout(conn, 3*time.Second)
	return nil
}
