package services

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

// ConfigurationProfile represents a real iOS configuration profile / MDM / certificate
// read from `com.apple.mobile.MCInstall` (`GetProfileList`).
type ConfigurationProfile struct {
	UUID         string `json:"uuid"`
	Identifier   string `json:"identifier"`
	DisplayName  string `json:"display_name"`
	Organization string `json:"organization,omitempty"`
	Description  string `json:"description,omitempty"`
	IsManaged    bool   `json:"is_managed"`
	IsEncrypted  bool   `json:"is_encrypted"`
	Version      int    `json:"version"`
}

type ProfilesListResult struct {
	Profiles []ConfigurationProfile `json:"profiles"`
}

// ListConfigurationProfiles queries `com.apple.mobile.MCInstall` GetProfileList on a connected iPhone.
func ListConfigurationProfiles(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) ([]ConfigurationProfile, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.MCInstall")
	if err != nil {
		return nil, fmt.Errorf("连接描述文件服务失败（请解锁 iPhone）：%w", err)
	}
	defer conn.Close()

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"RequestType": "GetProfileList",
	}); err != nil {
		return nil, err
	}
	resp, err := readLengthPrefixedPlistWithTimeout(conn, 8*time.Second)
	if err != nil {
		return nil, err
	}
	status := plist.GetString(resp, "Status")
	if status != "" && status != "Acknowledged" {
		return nil, fmt.Errorf("MCInstall GetProfileList status=%s", status)
	}

	metaDict, _ := plist.AsDict(resp["ProfileMetadata"])
	ordered, _ := resp["OrderedIdentifiers"].([]any)

	profiles := make([]ConfigurationProfile, 0, len(metaDict))
	seen := make(map[string]bool)

	addByID := func(ident string, m map[string]any) {
		if seen[ident] {
			return
		}
		seen[ident] = true
		disp := plist.GetString(m, "PayloadDisplayName")
		if disp == "" {
			disp = ident
		}
		ver, _ := plist.GetInt64(m, "PayloadVersion")
		isEnc, _ := plist.GetBool(m, "PayloadIsEncrypted")
		isManaged, _ := plist.GetBool(m, "IsManaged")
		profiles = append(profiles, ConfigurationProfile{
			UUID:         plist.GetString(m, "PayloadUUID"),
			Identifier:   ident,
			DisplayName:  disp,
			Organization: plist.GetString(m, "PayloadOrganization"),
			Description:  plist.GetString(m, "PayloadDescription"),
			IsManaged:    isManaged,
			IsEncrypted:  isEnc,
			Version:      int(ver),
		})
	}

	for _, idAny := range ordered {
		if ident, ok := idAny.(string); ok {
			if m, ok := plist.AsDict(metaDict[ident]); ok {
				addByID(ident, m)
			}
		}
	}
	for ident, v := range metaDict {
		if m, ok := plist.AsDict(v); ok {
			addByID(ident, m)
		}
	}
	return profiles, nil
}

// RemoveConfigurationProfile sends `RemoveProfile` to `com.apple.mobile.MCInstall`.
func RemoveConfigurationProfile(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, identifier, uuid string) error {
	if identifier == "" {
		return fmt.Errorf("profile identifier is required")
	}
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.MCInstall")
	if err != nil {
		return fmt.Errorf("连接描述文件服务失败：%w", err)
	}
	defer conn.Close()

	profileMeta := map[string]any{
		"PayloadType":       "Configuration",
		"PayloadIdentifier": identifier,
		"PayloadVersion":    1,
	}
	if uuid != "" {
		profileMeta["PayloadUUID"] = uuid
	}
	rawMeta, err := plist.MarshalXML(profileMeta)
	if err != nil {
		return err
	}

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"RequestType":       "RemoveProfile",
		"ProfileIdentifier": rawMeta,
	}); err != nil {
		return err
	}
	resp, err := readLengthPrefixedPlistWithTimeout(conn, 10*time.Second)
	if err != nil {
		return err
	}
	status := plist.GetString(resp, "Status")
	if status != "" && status != "Acknowledged" {
		return fmt.Errorf("移除描述文件失败（请在 iPhone 上解锁或确认，status=%s）", status)
	}
	return nil
}

// DecodeSalesChannel translates Apple ModelNumber + RegionInfo (e.g. "MT1A3" + "CH/A") into plain Chinese
// inspection labels (零售机/官换机/官翻机/演示机 + 销售地区).
func DecodeSalesChannel(modelNumber, regionInfo string) string {
	m := strings.ToUpper(strings.TrimSpace(modelNumber))
	r := strings.ToUpper(strings.TrimSpace(regionInfo))

	unitType := ""
	if len(m) > 0 {
		switch m[0] {
		case 'M':
			unitType = "原装零售机"
		case 'N':
			unitType = "官方换新机"
		case 'F':
			unitType = "官方翻新机"
		case '3':
			unitType = "门店演示机"
		case 'P':
			unitType = "定制镌刻机"
		}
	}

	regionMap := map[string]string{
		"CH/A": "中国大陆国行",
		"ZP/A": "中国香港 / 澳门版",
		"TA/A": "中国台湾版",
		"LL/A": "美国版",
		"J/A":  "日本版",
		"KH/A": "韩国版",
		"B/A":  "英国版",
		"ZA/A": "新加坡版",
		"X/A":  "澳大利亚版",
		"VC/A": "加拿大版",
		"ZD/A": "欧洲版",
	}
	regionLabel := regionMap[r]
	if regionLabel == "" && r != "" {
		regionLabel = r
	}

	if unitType != "" && regionLabel != "" {
		return regionLabel + " · " + unitType
	}
	if regionLabel != "" {
		return regionLabel
	}
	return unitType
}

// DecodeBatteryVendor identifies the original Apple battery OEM manufacturer from the battery serial prefix.
func DecodeBatteryVendor(batterySerial string) string {
	s := strings.ToUpper(strings.TrimSpace(batterySerial))
	if len(s) < 3 {
		return ""
	}
	prefix := s[:3]
	switch prefix {
	case "F5D", "F8Y", "C7G", "DTP", "G99":
		return "德赛电池 (Desay)"
	case "F9G", "D89", "DNY", "C02", "G07":
		return "欣旺达 (Sunwoda)"
	case "C3F", "F1K", "D0Y":
		return "新普科技 (Simplo)"
	case "F2L", "C4H":
		return "华普 (Huapu)"
	default:
		return "原厂认证电芯 (" + prefix + ")"
	}
}
