package services

import (
	"context"
	"crypto/tls"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"sort"
	"strings"
	"time"

	"github.com/nestra/daemon/internal/protocol/plist"
	"github.com/nestra/daemon/internal/transport/lockdown"
	"github.com/nestra/daemon/internal/transport/usbmux"
)

type InstalledApp struct {
	BundleID            string         `json:"bundle_id"`
	Name                string         `json:"name"`
	Version             string         `json:"version"`
	BuildVersion        string         `json:"build_version,omitempty"`
	MinimumOSVersion    string         `json:"minimum_os_version,omitempty"`
	BuiltWithSDK        string         `json:"built_with_sdk,omitempty"`
	SignerIdentity      string         `json:"signer_identity,omitempty"`
	IsDemotedApp        bool           `json:"is_demoted_app"`
	HasICloudSync       bool           `json:"has_icloud_sync"`
	GroupContainerCount int            `json:"group_container_count"`
	Category            string         `json:"category"`
	StaticDiskBytes     int64          `json:"static_disk_bytes"`
	DynamicDiskBytes    int64          `json:"dynamic_disk_bytes"`
	TotalDiskBytes      int64          `json:"total_disk_bytes"`
	DaysSinceLastOpened *int           `json:"days_since_last_opened,omitempty"`
	AppStoreDelisted    bool           `json:"app_store_delisted"`
	StaleUpdateOverYear bool           `json:"stale_update_over_year"`
	FileSharingEnabled  bool           `json:"file_sharing_enabled"`
	CleanupReason       string         `json:"cleanup_reason"`
	PriorityScore       int            `json:"priority_score"`
	Evidence            []EvidenceItem `json:"evidence"`
}

// ListInstalledAppsFast returns all installed user apps in ~20ms (without slow per-sandbox disk scan).
func ListInstalledAppsFast(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) ([]InstalledApp, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.installation_proxy")
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	req := map[string]any{
		"Command": "Lookup",
		"ClientOptions": map[string]any{
			"ApplicationType": "User",
			"ReturnAttributes": []string{
				"CFBundleIdentifier",
				"CFBundleDisplayName",
				"CFBundleName",
				"CFBundleShortVersionString",
				"CFBundleVersion",
				"MinimumOSVersion",
				"DTSDKName",
				"SignerIdentity",
				"IsDemotedApp",
				"Entitlements",
				"GroupContainers",
				"UIFileSharingEnabled",
				"LSSupportsOpeningDocumentsInPlace",
			},
		},
	}
	if err := writeLengthPrefixedPlist(conn, req); err != nil {
		return nil, err
	}
	resp, err := readLengthPrefixedPlistWithTimeout(conn, 10*time.Second)
	if err != nil {
		return nil, err
	}
	lookup, _ := plist.AsDict(resp["LookupResult"])
	apps := make([]InstalledApp, 0, len(lookup))
	for bundleID, rawEntry := range lookup {
		entry, ok := plist.AsDict(rawEntry)
		if !ok {
			continue
		}
		apps = append(apps, buildInstalledApp(bundleID, entry))
	}
	SortAppsForCleanup(apps)
	return apps, nil
}

// ListInstalledApps streams user apps with exact StaticDiskUsage + DynamicDiskUsage via installation_proxy Browse.
func ListInstalledApps(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) ([]InstalledApp, error) {
	return ListInstalledAppsStream(ctx, mux, dev, nil)
}

// ListInstalledAppsStream invokes onBatch incrementally as iOS installd streams CurrentList batches
// so the Mac UI hydrates app sizes live instead of waiting ~16-25s for completion.
func ListInstalledAppsStream(
	ctx context.Context,
	mux *usbmux.Client,
	dev usbmux.AttachedDevice,
	onBatch func(appsSoFar []InstalledApp, scanned int, total int, done bool),
) ([]InstalledApp, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.installation_proxy")
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	req := map[string]any{
		"Command": "Browse",
		"ClientOptions": map[string]any{
			"ApplicationType": "User",
			"ReturnAttributes": []string{
				"CFBundleIdentifier",
				"CFBundleDisplayName",
				"CFBundleName",
				"CFBundleShortVersionString",
				"CFBundleVersion",
				"MinimumOSVersion",
				"DTSDKName",
				"SignerIdentity",
				"IsDemotedApp",
				"Entitlements",
				"GroupContainers",
				"StaticDiskUsage",
				"DynamicDiskUsage",
				"UIFileSharingEnabled",
				"LSSupportsOpeningDocumentsInPlace",
			},
		},
	}
	if err := writeLengthPrefixedPlist(conn, req); err != nil {
		return nil, err
	}

	apps := make([]InstalledApp, 0, 64)
	totalAmount := 0
	for {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		resp, err := readLengthPrefixedPlistWithTimeout(conn, 60*time.Second)
		if err != nil {
			return nil, err
		}
		if errStr := plist.GetString(resp, "Error"); errStr != "" {
			return nil, fmt.Errorf("installation_proxy browse error: %s", errStr)
		}
		if t, ok := plist.GetInt64(resp, "Total"); ok && t > 0 {
			totalAmount = int(t)
		}
		if list, ok := resp["CurrentList"].([]any); ok {
			for _, rawEntry := range list {
				entry, ok := plist.AsDict(rawEntry)
				if !ok {
					continue
				}
				bundleID := plist.GetString(entry, "CFBundleIdentifier")
				if bundleID == "" {
					continue
				}
				apps = append(apps, buildInstalledApp(bundleID, entry))
			}
		}
		done := plist.GetString(resp, "Status") == "Complete"
		if onBatch != nil && (len(apps) > 0 || done) {
			snapshot := append([]InstalledApp(nil), apps...)
			SortAppsForCleanup(snapshot)
			total := totalAmount
			if total < len(snapshot) {
				total = len(snapshot)
			}
			onBatch(snapshot, len(snapshot), total, done)
		}
		if done {
			break
		}
	}
	SortAppsForCleanup(apps)
	return apps, nil
}

func buildInstalledApp(bundleID string, entry map[string]any) InstalledApp {
	name := plist.GetString(entry, "CFBundleDisplayName")
	if name == "" {
		name = plist.GetString(entry, "CFBundleName")
	}
	if name == "" {
		name = bundleID
	}
	staticBytes, _ := plist.GetInt64(entry, "StaticDiskUsage")
	dynamicBytes, _ := plist.GetInt64(entry, "DynamicDiskUsage")
	total := staticBytes + dynamicBytes
	uiSharing, _ := plist.GetBool(entry, "UIFileSharingEnabled")
	openInPlace, _ := plist.GetBool(entry, "LSSupportsOpeningDocumentsInPlace")
	isDemoted, _ := plist.GetBool(entry, "IsDemotedApp")
	groupCount := 0
	if gc, ok := plist.AsDict(entry["GroupContainers"]); ok {
		groupCount = len(gc)
	}
	hasICloud := false
	if ent, ok := plist.AsDict(entry["Entitlements"]); ok {
		if _, has1 := ent["com.apple.developer.icloud-container-identifiers"]; has1 {
			hasICloud = true
		}
		if _, has2 := ent["com.apple.developer.ubiquity-container-identifiers"]; has2 {
			hasICloud = true
		}
		if _, has3 := ent["com.apple.developer.icloud-services"]; has3 {
			hasICloud = true
		}
	}

	app := InstalledApp{
		BundleID:            bundleID,
		Name:                name,
		Version:             plist.GetString(entry, "CFBundleShortVersionString"),
		BuildVersion:        plist.GetString(entry, "CFBundleVersion"),
		MinimumOSVersion:    plist.GetString(entry, "MinimumOSVersion"),
		BuiltWithSDK:        plist.GetString(entry, "DTSDKName"),
		SignerIdentity:      plist.GetString(entry, "SignerIdentity"),
		IsDemotedApp:        isDemoted,
		HasICloudSync:       hasICloud,
		GroupContainerCount: groupCount,
		Category:            classifyAppCategory(bundleID, name),
		StaticDiskBytes:     staticBytes,
		DynamicDiskBytes:    dynamicBytes,
		TotalDiskBytes:      total,
		FileSharingEnabled:  uiSharing || openInPlace,
		Evidence: []EvidenceItem{
			{
				Kind:    "observation",
				Summary: "Bundle size, data size, and metadata reported by installation_proxy",
				Source:  "com.apple.mobile.installation_proxy",
			},
		},
	}
	scoreAppCleanupPriority(&app)
	return app
}

func classifyAppCategory(bundleID, name string) string {
	b := strings.ToLower(bundleID)
	n := strings.ToLower(name)
	matchAny := func(keys ...string) bool {
		for _, k := range keys {
			if strings.Contains(b, k) || strings.Contains(n, k) {
				return true
			}
		}
		return false
	}
	switch {
	case matchAny("tencent.xin", "tencent.ww", "tencent.mqq", "dingtalk", "ding", "telegram", "tweetie", "xingin.discover", "weibo", "whatsapp", "slack", "lark", "feishu", "discord", "facebook", "messenger", "picaboo", "snapchat", "reddit", "linkedin", "signal", "viber", "kakaotalk", "pinterest", "instagram", "barcelona", "line", "douban", "tieba", "微信", "钉", "小红书", "知乎", "zhihu"):
		return "社交与通讯"
	case matchAny("aweme", "douyin", "tiktok", "musically", "huya", "douyu", "bilibili", "youtube", "netflix", "disney", "hbo", "hulu", "twitch", "aivapp", "iqiyi", "youku", "hunantv", "spotify", "soundcloud", "audible", "plex", "vimeo", "music", "vlc", "infuse", "podcast", "ximalaya", "iting", "抖音", "快手", "虎牙", "直播", "视频"):
		return "影音与直播"
	case matchAny("taobao", "alipay", "jingdong", "jd.", "pinduoduo", "meituan", "eleme", "dianping", "fleamarket", "duapp", "hippo", "amazon.amazon", "ebay", "temu", "zzkko", "shein", "ubereats", "doordash", "paypal", "ppclient", "squareup.cash", "venmo", "revolut", "bank", "pingan", "cmb", "icbc", "unionpay", "wallet", "淘宝", "支付宝", "京东", "银行", "美团"):
		return "购物与金融"
	case matchAny("openai", "chatgpt", "gemini", "deepseek", "grok", "anthropic", "claude", "doubao", "larus.nova", "moonshot", "kimi", "chrome", "msedge", "firefox", "gmail", "outlook", "zoom", "teams", "dropbox", "obsidian", "evernote", "figma", "canva", "notion", "github", "vscode", "wps", "office", "drive", "skydrive", "netdisk", "smartdrive", "ucweb", "mindnode", "rex", "shadowrocket", "lemon.lv", "retouch", "meitu", "lrmobile"):
		return "AI 与效率"
	case matchAny("xiaopeng", "xpeng", "tesla", "mijia", "xiaomi", "midea", "amap", "autonavi", "baidu.map", "google.maps", "waze", "uber", "lyft", "zimride", "airbnb", "booking", "expedia", "strava", "didi", "ctrip", "12306", "cainiao", "小鹏", "米家", "美的", "日历", "出行", "任行"):
		return "出行与生活"
	case matchAny("smoba", "pubgm", "tencent.ig", "mihoyo", "yuanshen", "hkrpg", "jkchess", "lolm", "netease.party", "roblox", "minecraft", "pokemongo", "supercell", "callofduty", "steam", "game", "游戏"):
		return "游戏"
	case matchAny("qidian", "weread", "dragon.read", "kindle", "lassen", "book", "起点", "读书", "小说", "新概念"):
		return "阅读与学习"
	default:
		return "实用工具"
	}
}

// UninstallApp removes a user application by BundleID via com.apple.mobile.installation_proxy.
func UninstallApp(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID string) error {
	if bundleID == "" {
		return fmt.Errorf("bundle_id is required")
	}
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.installation_proxy")
	if err != nil {
		return err
	}
	defer conn.Close()

	req := map[string]any{
		"Command":               "Uninstall",
		"ApplicationIdentifier": bundleID,
	}
	if err := writeLengthPrefixedPlist(conn, req); err != nil {
		return err
	}
	for {
		resp, err := readLengthPrefixedPlist(conn)
		if err != nil {
			return err
		}
		if errStr := plist.GetString(resp, "Error"); errStr != "" {
			return fmt.Errorf("installation_proxy uninstall error: %s", errStr)
		}
		if plist.GetString(resp, "Status") == "Complete" {
			return nil
		}
	}
}

type IPAInstallResult struct {
	Installed   bool   `json:"installed"`
	PackageName string `json:"package_name"`
	Note        string `json:"note"`
}

// InstallIPA uploads a local .ipa file to /PublicStaging via AFC and triggers `installation_proxy` Install.
// Works for Apple-signed / Developer / Enterprise IPAs; returns the exact iOS signature diagnostic if unsigned.
func InstallIPA(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, localIPAPath string) (IPAInstallResult, error) {
	if !strings.HasSuffix(strings.ToLower(localIPAPath), ".ipa") {
		return IPAInstallResult{}, fmt.Errorf("请选择有效的 .ipa 安装包文件")
	}
	uploaded, err := UploadAFCFile(ctx, mux, dev, localIPAPath, "/PublicStaging")
	if err != nil {
		return IPAInstallResult{}, fmt.Errorf("上传安装包至手机暂存区失败：%w", err)
	}

	// Best-effort cleanup of /PublicStaging/<name>.ipa when finished.
	defer func() {
		cleanCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if afcConn, cErr := dialLockdownService(cleanCtx, mux, dev, "com.apple.afc"); cErr == nil {
			var pkt uint64 = 1
			_ = afcRemovePath(afcConn, &pkt, uploaded.RemotePath)
			_ = afcConn.Close()
		}
	}()

	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.installation_proxy")
	if err != nil {
		return IPAInstallResult{}, err
	}
	defer conn.Close()

	req := map[string]any{
		"Command":     "Install",
		"PackagePath": uploaded.RemotePath,
		"ClientOptions": map[string]any{
			"PackageType": "Customer",
		},
	}
	if err := writeLengthPrefixedPlist(conn, req); err != nil {
		return IPAInstallResult{}, err
	}
	for {
		resp, err := readLengthPrefixedPlistWithTimeout(conn, 90*time.Second)
		if err != nil {
			return IPAInstallResult{}, err
		}
		if errStr := plist.GetString(resp, "Error"); errStr != "" {
			desc := plist.GetString(resp, "ErrorDescription")
			if desc != "" {
				return IPAInstallResult{}, fmt.Errorf("iOS 安装拒绝（%s）：%s", errStr, desc)
			}
			return IPAInstallResult{}, fmt.Errorf("iOS 安装拒绝：%s（请确认 IPA 已有效签名）", errStr)
		}
		if plist.GetString(resp, "Status") == "Complete" {
			return IPAInstallResult{
				Installed:   true,
				PackageName: strings.TrimPrefix(uploaded.RemotePath, "/PublicStaging/"),
				Note:        "已通过 installation_proxy 安装至 iPhone",
			}, nil
		}
	}
}

func scoreAppCleanupPriority(app *InstalledApp) {
	score := 0
	var reasons []string
	if app.AppStoreDelisted {
		score += 50
		reasons = append(reasons, "App Store 已下架")
	}
	if app.DaysSinceLastOpened != nil && *app.DaysSinceLastOpened >= 28 {
		score += 35
		reasons = append(reasons, fmt.Sprintf("%d 天未打开", *app.DaysSinceLastOpened))
	}
	if app.StaleUpdateOverYear {
		score += 20
		reasons = append(reasons, "超过 1 年未更新")
	}
	if app.DynamicDiskBytes >= 1000*1000*1000 {
		score += 25
		reasons = append(reasons, fmt.Sprintf("文稿与数据占用 %.1f GB（非越狱设备需卸载或 App 内清理）", float64(app.DynamicDiskBytes)/1e9))
	}
	app.PriorityScore = score
	if len(reasons) == 0 {
		app.CleanupReason = "常规已安装 App"
	} else {
		app.CleanupReason = reasons[0]
		for _, r := range reasons[1:] {
			app.CleanupReason += " · " + r
		}
	}
}

func SortAppsForCleanup(apps []InstalledApp) {
	sort.Slice(apps, func(i, j int) bool {
		if apps[i].PriorityScore != apps[j].PriorityScore {
			return apps[i].PriorityScore > apps[j].PriorityScore
		}
		return apps[i].TotalDiskBytes > apps[j].TotalDiskBytes
	})
}

func BuildDemoApps() []InstalledApp {
	d12 := 12
	d32 := 32
	d45 := 45
	d120 := 120
	const mb int64 = 1000 * 1000
	apps := []InstalledApp{
		{
			BundleID:            "com.tencent.xin",
			Name:                "WeChat",
			Version:             "8.0.55",
			Category:            "社交与通讯",
			StaticDiskBytes:     680 * mb,
			DynamicDiskBytes:    18200 * mb,
			TotalDiskBytes:      18880 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "observation", Summary: "Local-only chat history boundary — clear cache inside WeChat Settings → General → Storage", Source: "ios.sandbox_boundary"},
			},
		},
		{
			BundleID:            "com.miHoYo.Yuanshen",
			Name:                "Genshin Impact",
			Version:             "5.4.0",
			Category:            "游戏",
			StaticDiskBytes:     3900 * mb,
			DynamicDiskBytes:    14600 * mb,
			TotalDiskBytes:      18500 * mb,
			BuiltWithSDK:        "iOS 18.0",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Large past quest resource packs", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.zhiliaoapp.musically",
			Name:                "TikTok",
			Version:             "38.4.0",
			Category:            "影音与直播",
			StaticDiskBytes:     540 * mb,
			DynamicDiskBytes:    7860 * mb,
			TotalDiskBytes:      8400 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "High short-video preload cache", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.dji.go.v5",
			Name:                "DJI Fly",
			Version:             "1.15.4",
			Category:            "实用工具",
			StaticDiskBytes:     1280 * mb,
			DynamicDiskBytes:    5120 * mb,
			TotalDiskBytes:      6400 * mb,
			FileSharingEnabled:  true,
			DaysSinceLastOpened: &d32,
			BuiltWithSDK:        "iOS 18.0",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Cached aerial footage & flight logs", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.spotify.client",
			Name:                "Spotify",
			Version:             "9.0.12",
			Category:            "影音与直播",
			StaticDiskBytes:     240 * mb,
			DynamicDiskBytes:    4650 * mb,
			TotalDiskBytes:      4890 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Offline playlists & lossless audio cache", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.google.ios.youtube",
			Name:                "YouTube",
			Version:             "20.06.3",
			Category:            "影音与直播",
			StaticDiskBytes:     360 * mb,
			DynamicDiskBytes:    3420 * mb,
			TotalDiskBytes:      3780 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Offline Smart Downloads cache", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "ph.telegra.Telegraph",
			Name:                "Telegram",
			Version:             "11.7",
			Category:            "社交与通讯",
			StaticDiskBytes:     195 * mb,
			DynamicDiskBytes:    3180 * mb,
			TotalDiskBytes:      3375 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Channel video & media cache", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.burbn.instagram",
			Name:                "Instagram",
			Version:             "366.0",
			Category:            "社交与通讯",
			StaticDiskBytes:     310 * mb,
			DynamicDiskBytes:    2450 * mb,
			TotalDiskBytes:      2760 * mb,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Reels & Stories feed cache", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.google.Maps",
			Name:                "Google Maps",
			Version:             "25.04",
			Category:            "出行与生活",
			StaticDiskBytes:     290 * mb,
			DynamicDiskBytes:    1420 * mb,
			TotalDiskBytes:      1710 * mb,
			DaysSinceLastOpened: &d12,
			BuiltWithSDK:        "iOS 18.1",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Downloaded offline map regions", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "md.obsidian",
			Name:                "Obsidian",
			Version:             "1.8.4",
			Category:            "AI 与效率",
			StaticDiskBytes:     88 * mb,
			DynamicDiskBytes:    1120 * mb,
			TotalDiskBytes:      1208 * mb,
			FileSharingEnabled:  true,
			HasICloudSync:       true,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "observation", Summary: "Local Markdown vault with attachments", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.google.chrome.ios",
			Name:                "Chrome",
			Version:             "133.0",
			Category:            "AI 与效率",
			StaticDiskBytes:     265 * mb,
			DynamicDiskBytes:    780 * mb,
			TotalDiskBytes:      1045 * mb,
			FileSharingEnabled:  true,
			BuiltWithSDK:        "iOS 18.2",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Web cache & local downloads", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.google.Drive",
			Name:                "Google Drive",
			Version:             "4.2024.10",
			Category:            "AI 与效率",
			StaticDiskBytes:     424 * mb,
			DynamicDiskBytes:    251 * mb,
			TotalDiskBytes:      675 * mb,
			HasICloudSync:       true,
			DaysSinceLastOpened: &d45,
			StaleUpdateOverYear: true,
			BuiltWithSDK:        "iOS 17.5",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Demo stale app candidate", Source: "nestra.demo_provider"},
			},
		},
		{
			BundleID:            "com.ideasoncanvas.mindnode",
			Name:                "MindNode",
			Version:             "2023.4",
			Category:            "AI 与效率",
			StaticDiskBytes:     170 * mb,
			DynamicDiskBytes:    48 * mb,
			TotalDiskBytes:      218 * mb,
			FileSharingEnabled:  true,
			DaysSinceLastOpened: &d120,
			AppStoreDelisted:    true,
			BuiltWithSDK:        "iOS 16.4",
			Evidence: []EvidenceItem{
				{Kind: "inference", Summary: "Demo delisted app candidate", Source: "nestra.demo_provider"},
			},
		},
	}
	for i := range apps {
		scoreAppCleanupPriority(&apps[i])
	}
	SortAppsForCleanup(apps)
	return apps
}

// Shared helper to open any lockdownd-brokered service connection with TLS when requested.
func dialLockdownService(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, serviceName string) (net.Conn, error) {
	ld, err := lockdown.Dial(ctx, mux, dev.DeviceID)
	if err != nil {
		return nil, err
	}
	defer ld.Close()

	pair, err := mux.ReadPairRecord(ctx, dev.UDID)
	if err != nil {
		return nil, err
	}
	if err := ld.StartSession(pair); err != nil {
		return nil, err
	}
	port, enableSSL, err := ld.StartService(serviceName)
	if err != nil {
		return nil, err
	}
	conn, err := mux.Connect(ctx, dev.DeviceID, port)
	if err != nil {
		return nil, err
	}
	if enableSSL {
		cert, err := tls.X509KeyPair(pair.HostCertificate, pair.HostPrivateKey)
		if err != nil {
			_ = conn.Close()
			return nil, err
		}
		tlsConn := tls.Client(conn, &tls.Config{
			Certificates:       []tls.Certificate{cert},
			InsecureSkipVerify: true,
		})
		if err := tlsConn.Handshake(); err != nil {
			_ = conn.Close()
			return nil, err
		}
		return tlsConn, nil
	}
	return conn, nil
}

func writeLengthPrefixedPlist(conn net.Conn, body map[string]any) error {
	_ = conn.SetDeadline(time.Now().Add(15 * time.Second))
	payload, err := plist.MarshalXML(body)
	if err != nil {
		return err
	}
	lenBuf := make([]byte, 4)
	binary.BigEndian.PutUint32(lenBuf, uint32(len(payload)))
	if _, err := conn.Write(lenBuf); err != nil {
		return err
	}
	_, err = conn.Write(payload)
	return err
}

func readLengthPrefixedPlist(conn net.Conn) (map[string]any, error) {
	return readLengthPrefixedPlistWithTimeout(conn, 15*time.Second)
}

func readLengthPrefixedPlistWithTimeout(conn net.Conn, timeout time.Duration) (map[string]any, error) {
	val, err := readLengthPrefixedPlistAnyWithTimeout(conn, timeout)
	if err != nil {
		return nil, err
	}
	dict, ok := plist.AsDict(val)
	if !ok {
		return nil, fmt.Errorf("service plist response was not a dict")
	}
	return dict, nil
}

func readLengthPrefixedPlistAnyWithTimeout(conn net.Conn, timeout time.Duration) (any, error) {
	_ = conn.SetDeadline(time.Now().Add(timeout))
	lenBuf := make([]byte, 4)
	if _, err := io.ReadFull(conn, lenBuf); err != nil {
		return nil, err
	}
	respLen := binary.BigEndian.Uint32(lenBuf)
	if respLen == 0 || respLen > 32*1024*1024 {
		return nil, fmt.Errorf("invalid service plist frame length: %d", respLen)
	}
	payload := make([]byte, respLen)
	if _, err := io.ReadFull(conn, payload); err != nil {
		return nil, err
	}
	return plist.UnmarshalXML(payload)
}
