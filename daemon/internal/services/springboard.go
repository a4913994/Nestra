package services

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/nestra/daemon/internal/protocol/plist"
	"github.com/nestra/daemon/internal/store"
	"github.com/nestra/daemon/internal/transport/usbmux"
)

// HomeScreenNode represents an item on an iPhone Home Screen page: app icon, folder, or immutable widget.
type HomeScreenNode struct {
	Type        string           `json:"type"` // "app" | "folder" | "widget"
	BundleID    string           `json:"bundle_id,omitempty"`
	DisplayName string           `json:"display_name"`
	Category    string           `json:"category,omitempty"`
	Children    []HomeScreenNode `json:"children,omitempty"`
}

// HomeScreenLayout preserves Dock and Widget nodes untouched while organizing pages.
type HomeScreenLayout struct {
	UDID      string             `json:"udid"`
	Dock      []HomeScreenNode   `json:"dock"`
	Pages     [][]HomeScreenNode `json:"pages"`
	UpdatedAt string             `json:"updated_at"`
}

type HomeScreenSnapshot struct {
	ID        string           `json:"id"`
	Label     string           `json:"label"`
	CreatedAt string           `json:"created_at"`
	Layout    HomeScreenLayout `json:"layout"`
}

type HomeScreenApplyResult struct {
	Applied        bool                `json:"applied"`
	Layout         HomeScreenLayout    `json:"layout"`
	BackupSnapshot *HomeScreenSnapshot `json:"backup_snapshot,omitempty"`
	Note           string              `json:"note"`
}

type HomeScreenWallpaperResult struct {
	UDID      string `json:"udid"`
	LocalPath string `json:"local_path"`
	ByteSize  int64  `json:"byte_size"`
	Cached    bool   `json:"cached"`
}

// FetchHomeScreenWallpaper queries com.apple.springboardservices `getHomeScreenWallpaperPNGData`
// and caches the real iPhone wallpaper PNG on disk.
func FetchHomeScreenWallpaper(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, cacheDir string, forceRefresh bool) (HomeScreenWallpaperResult, error) {
	if cacheDir == "" {
		cacheDir = os.TempDir()
	}
	wallDir := filepath.Join(cacheDir, "wallpapers")
	_ = os.MkdirAll(wallDir, 0o755)
	outPath := filepath.Join(wallDir, fmt.Sprintf("%s-homescreen.png", dev.UDID))

	if !forceRefresh {
		if st, err := os.Stat(outPath); err == nil && st.Size() > 1024 && time.Since(st.ModTime()) < 24*time.Hour {
			return HomeScreenWallpaperResult{
				UDID:      dev.UDID,
				LocalPath: outPath,
				ByteSize:  st.Size(),
				Cached:    true,
			}, nil
		}
	}

	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.springboardservices")
	if err != nil {
		return HomeScreenWallpaperResult{}, fmt.Errorf("连接主屏壁纸服务失败：%w", err)
	}
	defer conn.Close()

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"command": "getHomeScreenWallpaperPNGData",
	}); err != nil {
		return HomeScreenWallpaperResult{}, err
	}
	resp, err := readLengthPrefixedPlistWithTimeout(conn, 10*time.Second)
	if err != nil {
		return HomeScreenWallpaperResult{}, fmt.Errorf("读取壁纸超时（请解锁 iPhone 屏幕后重试）：%w", err)
	}
	pngData, ok := resp["pngData"].([]byte)
	if !ok || len(pngData) < 64 {
		return HomeScreenWallpaperResult{}, fmt.Errorf("当前 iOS 壁纸（动态/天文壁纸）未返回静态 PNG 数据")
	}
	if err := os.WriteFile(outPath, pngData, 0o644); err != nil {
		return HomeScreenWallpaperResult{}, err
	}
	return HomeScreenWallpaperResult{
		UDID:      dev.UDID,
		LocalPath: outPath,
		ByteSize:  int64(len(pngData)),
		Cached:    false,
	}, nil
}

// FetchRawIconState queries com.apple.springboardservices getIconState (formatVersion 2)
// and returns the raw Apple plist array [dock, page1, page2, ...] preserving every widget/system field verbatim.
func FetchRawIconState(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) ([]any, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.springboardservices")
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"command":       "getIconState",
		"formatVersion": "2",
	}); err != nil {
		return nil, err
	}
	raw, err := readLengthPrefixedPlistAnyWithTimeout(conn, 8*time.Second)
	if err != nil {
		return nil, err
	}
	pagesRaw, ok := raw.([]any)
	if !ok || len(pagesRaw) == 0 {
		return nil, fmt.Errorf("unexpected springboardservices getIconState payload")
	}
	return pagesRaw, nil
}

// FetchRealHomeScreenLayout queries com.apple.springboardservices getIconState (formatVersion 2)
// to read the real Dock, Pages, Folders, and Widgets on a connected iPhone.
func FetchRealHomeScreenLayout(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, apps []InstalledApp) (HomeScreenLayout, error) {
	pagesRaw, err := FetchRawIconState(ctx, mux, dev)
	if err != nil {
		return HomeScreenLayout{}, err
	}

	appIndex := make(map[string]InstalledApp, len(apps))
	for _, a := range apps {
		appIndex[a.BundleID] = a
	}

	parseNode := func(item any) (HomeScreenNode, bool) {
		m, ok := plist.AsDict(item)
		if !ok {
			return HomeScreenNode{}, false
		}
		// Widget / icon stack
		if elType := plist.GetString(m, "elementType"); elType == "widget" || elType == "widgetStack" {
			disp := plist.GetString(m, "displayName")
			if disp == "" {
				disp = "桌面小组件"
			}
			return HomeScreenNode{Type: "widget", DisplayName: disp}, true
		}
		if _, hasWidgets := m["elements"]; hasWidgets {
			return HomeScreenNode{Type: "widget", DisplayName: "智能叠放小组件"}, true
		}
		// Folder
		if listType := plist.GetString(m, "listType"); listType == "folder" {
			name := plist.GetString(m, "displayName")
			if name == "" {
				name = "文件夹"
			}
			var children []HomeScreenNode
			if iconLists, ok := m["iconLists"].([]any); ok {
				for _, pageAny := range iconLists {
					if arr, ok := pageAny.([]any); ok {
						for _, ch := range arr {
							if cm, ok := plist.AsDict(ch); ok {
								if bid := plist.GetString(cm, "bundleIdentifier"); bid != "" {
									disp := plist.GetString(cm, "displayName")
									cat := "实用工具"
									if a, found := appIndex[bid]; found {
										if a.Name != "" {
											disp = a.Name
										}
										if a.Category != "" {
											cat = a.Category
										}
									}
									if disp == "" {
										disp = bid
									}
									children = append(children, HomeScreenNode{
										Type: "app", BundleID: bid, DisplayName: disp, Category: cat,
									})
								}
							}
						}
					}
				}
			}
			return HomeScreenNode{Type: "folder", DisplayName: name, Children: children}, true
		}
		// Regular app icon
		if bid := plist.GetString(m, "bundleIdentifier"); bid != "" {
			disp := plist.GetString(m, "displayName")
			cat := "实用工具"
			if a, found := appIndex[bid]; found {
				if a.Name != "" {
					disp = a.Name
				}
				if a.Category != "" {
					cat = a.Category
				}
			}
			if disp == "" {
				disp = bid
			}
			return HomeScreenNode{Type: "app", BundleID: bid, DisplayName: disp, Category: cat}, true
		}
		return HomeScreenNode{}, false
	}

	layout := HomeScreenLayout{
		UDID:      dev.UDID,
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
	}
	for idx, pageAny := range pagesRaw {
		arr, ok := pageAny.([]any)
		if !ok {
			continue
		}
		nodes := make([]HomeScreenNode, 0, len(arr))
		for _, item := range arr {
			if n, ok := parseNode(item); ok {
				nodes = append(nodes, n)
			}
		}
		if idx == 0 {
			layout.Dock = nodes
		} else if len(nodes) > 0 {
			layout.Pages = append(layout.Pages, nodes)
		}
	}
	if len(layout.Pages) == 0 {
		return HomeScreenLayout{}, fmt.Errorf("no home screen pages parsed")
	}
	return layout, nil
}

// BuildIconStatePlist converts a Nestra HomeScreenLayout back into an iOS formatVersion-2
// springboardservices `iconState` array while preserving EVERY original raw widget dict and
// raw app dict from `rawOriginal` verbatim (zero widget data loss!).
func BuildIconStatePlist(layout HomeScreenLayout, rawOriginal []any) []any {
	rawApps := make(map[string]map[string]any)
	var rawWidgets []map[string]any

	indexItem := func(item any) {
		m, ok := plist.AsDict(item)
		if !ok {
			return
		}
		if elType := plist.GetString(m, "elementType"); elType == "widget" || elType == "widgetStack" {
			rawWidgets = append(rawWidgets, m)
			return
		}
		if _, hasWidgets := m["elements"]; hasWidgets {
			rawWidgets = append(rawWidgets, m)
			return
		}
		if plist.GetString(m, "listType") == "folder" {
			if iconLists, ok := m["iconLists"].([]any); ok {
				for _, pageAny := range iconLists {
					if arr, ok := pageAny.([]any); ok {
						for _, ch := range arr {
							if cm, ok := plist.AsDict(ch); ok {
								if bid := plist.GetString(cm, "bundleIdentifier"); bid != "" {
									rawApps[bid] = cm
								}
							}
						}
					}
				}
			}
			return
		}
		if bid := plist.GetString(m, "bundleIdentifier"); bid != "" {
			rawApps[bid] = m
		}
	}

	for _, pageAny := range rawOriginal {
		if arr, ok := pageAny.([]any); ok {
			for _, item := range arr {
				indexItem(item)
			}
		}
	}

	widgetCursor := 0
	encodeApp := func(n HomeScreenNode) map[string]any {
		if orig, ok := rawApps[n.BundleID]; ok {
			return orig
		}
		return map[string]any{
			"bundleIdentifier":  n.BundleID,
			"displayIdentifier": n.BundleID,
			"displayName":       n.DisplayName,
		}
	}

	encodeNode := func(n HomeScreenNode) (any, bool) {
		switch n.Type {
		case "widget":
			if widgetCursor < len(rawWidgets) {
				w := rawWidgets[widgetCursor]
				widgetCursor++
				return w, true
			}
			return nil, false
		case "folder":
			if len(n.Children) == 0 {
				return nil, false
			}
			// iOS formatVersion 2 folders store child icons in sub-pages of 9 icons each.
			var iconLists []any
			for i := 0; i < len(n.Children); i += 9 {
				end := i + 9
				if end > len(n.Children) {
					end = len(n.Children)
				}
				subPage := make([]any, 0, end-i)
				for _, ch := range n.Children[i:end] {
					if ch.BundleID != "" {
						subPage = append(subPage, encodeApp(ch))
					}
				}
				if len(subPage) > 0 {
					iconLists = append(iconLists, subPage)
				}
			}
			if len(iconLists) == 0 {
				return nil, false
			}
			name := strings.TrimSpace(n.DisplayName)
			if name == "" {
				name = "文件夹"
			}
			return map[string]any{
				"displayName": name,
				"listType":    "folder",
				"iconLists":   iconLists,
			}, true
		case "app":
			if n.BundleID == "" {
				return nil, false
			}
			return encodeApp(n), true
		default:
			return nil, false
		}
	}

	result := make([]any, 0, 1+len(layout.Pages))
	// Index 0 = Dock
	dockArr := make([]any, 0, len(layout.Dock))
	for _, d := range layout.Dock {
		if enc, ok := encodeNode(d); ok {
			dockArr = append(dockArr, enc)
		}
	}
	result = append(result, dockArr)

	// Index 1..N = Home Screen Pages
	for _, page := range layout.Pages {
		pageArr := make([]any, 0, len(page))
		for _, node := range page {
			if enc, ok := encodeNode(node); ok {
				pageArr = append(pageArr, enc)
			}
		}
		if len(pageArr) > 0 {
			result = append(result, pageArr)
		}
	}

	// Safety net: if any original widget wasn't consumed, preserve it on page 1 so ZERO widgets ever vanish!
	if widgetCursor < len(rawWidgets) {
		if len(result) == 1 {
			result = append(result, []any{})
		}
		p1, _ := result[1].([]any)
		for ; widgetCursor < len(rawWidgets); widgetCursor++ {
			p1 = append(p1, rawWidgets[widgetCursor])
		}
		result[1] = p1
	}

	return result
}

// ApplyHomeScreenToDevice writes `targetLayout` to the connected physical iPhone via
// `com.apple.springboardservices` `setIconState` while preserving raw widget dicts and saving a
// pre-write raw plist backup file on disk.
func ApplyHomeScreenToDevice(
	ctx context.Context,
	mux *usbmux.Client,
	dev usbmux.AttachedDevice,
	targetLayout HomeScreenLayout,
	apps []InstalledApp,
	backupDir string,
) (HomeScreenLayout, error) {
	rawOriginal, err := FetchRawIconState(ctx, mux, dev)
	if err != nil {
		return HomeScreenLayout{}, fmt.Errorf("写入前读取真机主屏失败（请确认手机已解锁）：%w", err)
	}

	// Save verbatim XML plist backup on disk before touching SpringBoard!
	if backupDir != "" {
		if xmlBytes, mErr := plist.MarshalXML(rawOriginal); mErr == nil {
			_ = os.MkdirAll(backupDir, 0o755)
			_ = os.WriteFile(filepath.Join(backupDir, fmt.Sprintf("homescreen-raw-backup-%s.plist", dev.UDID)), xmlBytes, 0o600)
		}
	}

	iconState := BuildIconStatePlist(targetLayout, rawOriginal)

	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.springboardservices")
	if err != nil {
		return HomeScreenLayout{}, fmt.Errorf("连接 iPhone 主屏服务失败（请解锁屏幕后重试）：%w", err)
	}
	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"command":   "setIconState",
		"iconState": iconState,
	}); err != nil {
		_ = conn.Close()
		return HomeScreenLayout{}, fmt.Errorf("发送主屏布局失败：%w", err)
	}
	// iOS SpringBoard either returns an empty dict/error dict or closes the socket immediately on apply.
	if resp, rErr := readLengthPrefixedPlistWithTimeout(conn, 2500*time.Millisecond); rErr == nil {
		if errMsg := plist.GetString(resp, "Error"); errMsg != "" {
			_ = conn.Close()
			return HomeScreenLayout{}, fmt.Errorf("iPhone 拒绝写入主屏：%s", errMsg)
		}
	}
	_ = conn.Close()

	// Wait briefly for SpringBoard animation/commit, then re-read real layout from iPhone to verify!
	select {
	case <-ctx.Done():
		return targetLayout, nil
	case <-time.After(1100 * time.Millisecond):
	}
	verified, vErr := FetchRealHomeScreenLayout(ctx, mux, dev, apps)
	if vErr != nil || len(verified.Pages) == 0 {
		return HydrateHomeScreenMetadata(targetLayout, apps), nil
	}
	return HydrateHomeScreenMetadata(verified, apps), nil
}

// OrganizeByMode supports multiple non-destructive Home Screen organization presets while strictly preserving Dock and Widgets.
// Supported modes: "category" (auto-folders by category), "flatten" (dissolve folders into clean pages), "heavy_first" (sort largest/most active apps first).
func OrganizeByMode(current HomeScreenLayout, mode string, appSizes map[string]int64) HomeScreenLayout {
	switch mode {
	case "flatten":
		next := HomeScreenLayout{
			UDID:      current.UDID,
			Dock:      append([]HomeScreenNode(nil), current.Dock...),
			UpdatedAt: time.Now().UTC().Format(time.RFC3339),
		}
		var widgets []HomeScreenNode
		var apps []HomeScreenNode
		for _, page := range current.Pages {
			for _, n := range page {
				switch n.Type {
				case "widget":
					widgets = append(widgets, n)
				case "folder":
					for _, ch := range n.Children {
						if ch.Type == "app" {
							apps = append(apps, ch)
						}
					}
				case "app":
					apps = append(apps, n)
				}
			}
		}
		next.Pages = paginateNodes(widgets, apps, 20)
		return next

	case "heavy_first":
		next := HomeScreenLayout{
			UDID:      current.UDID,
			Dock:      append([]HomeScreenNode(nil), current.Dock...),
			UpdatedAt: time.Now().UTC().Format(time.RFC3339),
		}
		var widgets []HomeScreenNode
		var apps []HomeScreenNode
		for _, page := range current.Pages {
			for _, n := range page {
				switch n.Type {
				case "widget":
					widgets = append(widgets, n)
				case "folder":
					for _, ch := range n.Children {
						if ch.Type == "app" {
							apps = append(apps, ch)
						}
					}
				case "app":
					apps = append(apps, n)
				}
			}
		}
		sort.SliceStable(apps, func(i, j int) bool {
			si := appSizes[apps[i].BundleID]
			sj := appSizes[apps[j].BundleID]
			if si != sj {
				return si > sj
			}
			return apps[i].DisplayName < apps[j].DisplayName
		})
		next.Pages = paginateNodes(widgets, apps, 20)
		return next

	default:
		return OrganizeByCategory(current)
	}
}

func paginateNodes(widgets, apps []HomeScreenNode, perPage int) [][]HomeScreenNode {
	if perPage < 8 {
		perPage = 16
	}
	var pages [][]HomeScreenNode
	first := make([]HomeScreenNode, 0, perPage)
	first = append(first, widgets...)
	idx := 0
	firstSlots := perPage - len(widgets)*2
	if firstSlots < 4 {
		firstSlots = 4
	}
	for idx < len(apps) && len(first) < len(widgets)+firstSlots {
		first = append(first, apps[idx])
		idx++
	}
	if len(first) > 0 {
		pages = append(pages, first)
	}
	for idx < len(apps) {
		end := idx + perPage
		if end > len(apps) {
			end = len(apps)
		}
		pages = append(pages, append([]HomeScreenNode(nil), apps[idx:end]...))
		idx = end
	}
	if len(pages) == 0 {
		pages = [][]HomeScreenNode{{}}
	}
	return pages
}

// HydrateHomeScreenMetadata refreshes every app node's display name and Chinese category
// from the latest installed apps inventory + classifyAppCategory (eliminating stale "未分类" folders).
func HydrateHomeScreenMetadata(layout HomeScreenLayout, apps []InstalledApp) HomeScreenLayout {
	appIndex := make(map[string]InstalledApp, len(apps))
	for _, a := range apps {
		appIndex[a.BundleID] = a
	}

	resolveCategory := func(bundleID, name, current string) string {
		if a, ok := appIndex[bundleID]; ok {
			if a.Category != "" && a.Category != "未分类" {
				return a.Category
			}
			return classifyAppCategory(bundleID, a.Name)
		}
		if strings.HasPrefix(strings.ToLower(bundleID), "com.apple.") {
			return "系统内置"
		}
		if current != "" && current != "未分类" && current != "实用工具" {
			return current
		}
		return classifyAppCategory(bundleID, name)
	}

	hydrateNode := func(n HomeScreenNode) HomeScreenNode {
		switch n.Type {
		case "app":
			if a, ok := appIndex[n.BundleID]; ok && a.Name != "" {
				n.DisplayName = a.Name
			}
			n.Category = resolveCategory(n.BundleID, n.DisplayName, n.Category)
		case "folder":
			if len(n.Children) > 0 {
				nextChildren := make([]HomeScreenNode, len(n.Children))
				for i, ch := range n.Children {
					if a, ok := appIndex[ch.BundleID]; ok && a.Name != "" {
						ch.DisplayName = a.Name
					}
					ch.Category = resolveCategory(ch.BundleID, ch.DisplayName, ch.Category)
					nextChildren[i] = ch
				}
				n.Children = nextChildren
			}
		}
		return n
	}

	out := HomeScreenLayout{
		UDID:      layout.UDID,
		Dock:      make([]HomeScreenNode, len(layout.Dock)),
		Pages:     make([][]HomeScreenNode, len(layout.Pages)),
		UpdatedAt: layout.UpdatedAt,
	}
	for i, d := range layout.Dock {
		out.Dock[i] = hydrateNode(d)
	}
	for pi, page := range layout.Pages {
		nextPage := make([]HomeScreenNode, len(page))
		for ni, n := range page {
			nextPage[ni] = hydrateNode(n)
		}
		out.Pages[pi] = nextPage
	}
	return out
}

// OrganizeByCategory groups regular apps into real Chinese category folders while strictly preserving Dock and all Widget nodes.
func OrganizeByCategory(current HomeScreenLayout) HomeScreenLayout {
	next := HomeScreenLayout{
		UDID:      current.UDID,
		Dock:      append([]HomeScreenNode(nil), current.Dock...),
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
	}

	var preservedWidgets []HomeScreenNode
	byCategory := make(map[string][]HomeScreenNode)

	collect := func(nodes []HomeScreenNode) {
		for _, n := range nodes {
			switch n.Type {
			case "widget":
				preservedWidgets = append(preservedWidgets, n)
			case "folder":
				for _, child := range n.Children {
					if child.Type == "app" {
						cat := child.Category
						if cat == "" || cat == "未分类" {
							cat = classifyAppCategory(child.BundleID, child.DisplayName)
						}
						byCategory[cat] = append(byCategory[cat], child)
					}
				}
			case "app":
				cat := n.Category
				if cat == "" || cat == "未分类" {
					cat = classifyAppCategory(n.BundleID, n.DisplayName)
				}
				byCategory[cat] = append(byCategory[cat], n)
			}
		}
	}

	for _, page := range current.Pages {
		collect(page)
	}

	categories := make([]string, 0, len(byCategory))
	for k := range byCategory {
		categories = append(categories, k)
	}
	sort.Strings(categories)

	folderItems := make([]HomeScreenNode, 0, len(categories))
	for _, cat := range categories {
		apps := byCategory[cat]
		sort.Slice(apps, func(i, j int) bool { return apps[i].DisplayName < apps[j].DisplayName })
		if len(apps) == 1 {
			folderItems = append(folderItems, apps[0])
		} else {
			folderItems = append(folderItems, HomeScreenNode{
				Type:        "folder",
				DisplayName: cat,
				Category:    cat,
				Children:    apps,
			})
		}
	}
	next.Pages = paginateNodes(preservedWidgets, folderItems, 16)
	return next
}

// HomeScreenManager manages snapshots and rollback semantics via LocalStore.
type HomeScreenManager struct {
	store *store.LocalStore
}

func NewHomeScreenManager(st *store.LocalStore) *HomeScreenManager {
	return &HomeScreenManager{store: st}
}

func (hm *HomeScreenManager) snapshotFile(udid string) string {
	return fmt.Sprintf("homescreen-snapshots-%s.json", udid)
}

func (hm *HomeScreenManager) layoutFile(udid string) string {
	return fmt.Sprintf("homescreen-current-%s.json", udid)
}

func (hm *HomeScreenManager) baselineFile(udid string) string {
	return fmt.Sprintf("homescreen-baseline-%s.json", udid)
}

func (hm *HomeScreenManager) HasLayout(udid string) bool {
	var layout HomeScreenLayout
	ok, _ := hm.store.LoadJSON(hm.layoutFile(udid), &layout)
	return ok && len(layout.Pages) > 0
}

// SeedRealBaseline stores the real iPhone layout read from springboardservices as both current layout
// and the permanent "原始桌面布局（设备实读）" baseline snapshot so rollback NEVER loses the original multi-page view.
func (hm *HomeScreenManager) SeedRealBaseline(udid string, real HomeScreenLayout, forceOverwrite bool) {
	real.UDID = udid
	if real.UpdatedAt == "" {
		real.UpdatedAt = time.Now().UTC().Format(time.RFC3339)
	}
	var existingBaseline HomeScreenLayout
	hasBaseline, _ := hm.store.LoadJSON(hm.baselineFile(udid), &existingBaseline)
	if !hasBaseline || len(existingBaseline.Pages) == 0 || forceOverwrite {
		_ = hm.store.SaveJSON(hm.baselineFile(udid), real)
		snaps := hm.ListSnapshots(udid)
		filtered := make([]HomeScreenSnapshot, 0, len(snaps)+1)
		for _, s := range snaps {
			if s.ID != "baseline-original" {
				filtered = append(filtered, s)
			}
		}
		baselineSnap := HomeScreenSnapshot{
			ID:        "baseline-original",
			Label:     "原始桌面布局（设备实读基线）",
			CreatedAt: real.UpdatedAt,
			Layout:    real,
		}
		filtered = append(filtered, baselineSnap)
		_ = hm.store.SaveJSON(hm.snapshotFile(udid), filtered)
	}
	if !hm.HasLayout(udid) || forceOverwrite {
		_ = hm.store.SaveJSON(hm.layoutFile(udid), real)
	}
}

func (hm *HomeScreenManager) GetBaseline(udid string) (HomeScreenLayout, bool) {
	var base HomeScreenLayout
	ok, _ := hm.store.LoadJSON(hm.baselineFile(udid), &base)
	return base, ok && len(base.Pages) > 0
}

func (hm *HomeScreenManager) GetLayout(udid string) HomeScreenLayout {
	var layout HomeScreenLayout
	if ok, _ := hm.store.LoadJSON(hm.layoutFile(udid), &layout); ok && len(layout.Pages) > 0 {
		return layout
	}
	return BuildDemoHomeScreenLayout(udid)
}

func (hm *HomeScreenManager) ListSnapshots(udid string) []HomeScreenSnapshot {
	var snaps []HomeScreenSnapshot
	_, _ = hm.store.LoadJSON(hm.snapshotFile(udid), &snaps)
	return snaps
}

// ApplyPreviewLayout persists the active preview layout without creating redundant duplicate snapshots.
func (hm *HomeScreenManager) ApplyPreviewLayout(udid string, next HomeScreenLayout) error {
	next.UDID = udid
	next.UpdatedAt = time.Now().UTC().Format(time.RFC3339)
	return hm.store.SaveJSON(hm.layoutFile(udid), next)
}

// SaveNamedSnapshot persists the exact `snapshotLayout` (e.g., user's manually dragged/foldered layout)
// into the snapshots list WITHOUT overwriting `baseline-original` or saving the stale old layout.
func (hm *HomeScreenManager) SaveNamedSnapshot(udid, label string, snapshotLayout HomeScreenLayout) (HomeScreenSnapshot, error) {
	snapshotLayout.UDID = udid
	now := time.Now().UTC().Format(time.RFC3339)
	snapshotLayout.UpdatedAt = now
	snap := HomeScreenSnapshot{
		ID:        fmt.Sprintf("snap-%d", time.Now().UnixNano()),
		Label:     label,
		CreatedAt: now,
		Layout:    snapshotLayout,
	}
	snaps := hm.ListSnapshots(udid)
	var nonBase []HomeScreenSnapshot
	var baseline *HomeScreenSnapshot
	for _, s := range snaps {
		if s.ID == "baseline-original" {
			cp := s
			baseline = &cp
		} else {
			nonBase = append(nonBase, s)
		}
	}
	nonBase = append([]HomeScreenSnapshot{snap}, nonBase...)
	if len(nonBase) > 12 {
		nonBase = nonBase[:12]
	}
	if baseline != nil {
		nonBase = append(nonBase, *baseline)
	}
	if err := hm.store.SaveJSON(hm.snapshotFile(udid), nonBase); err != nil {
		return HomeScreenSnapshot{}, err
	}
	return snap, nil
}

// SaveSnapshotAndApply persists a rollback snapshot before applying the new layout (with dedupe & cap).
func (hm *HomeScreenManager) SaveSnapshotAndApply(udid, label string, next HomeScreenLayout) (HomeScreenSnapshot, error) {
	current := hm.GetLayout(udid)
	snaps := hm.ListSnapshots(udid)
	snap := HomeScreenSnapshot{
		ID:        fmt.Sprintf("snap-%d", time.Now().UnixNano()),
		Label:     label,
		CreatedAt: time.Now().UTC().Format(time.RFC3339),
		Layout:    current,
	}
	// Keep permanent baseline-original intact while capping non-baseline snapshots to 8.
	var nonBase []HomeScreenSnapshot
	var baseline *HomeScreenSnapshot
	for _, s := range snaps {
		if s.ID == "baseline-original" {
			cp := s
			baseline = &cp
		} else {
			nonBase = append(nonBase, s)
		}
	}
	nonBase = append([]HomeScreenSnapshot{snap}, nonBase...)
	if len(nonBase) > 8 {
		nonBase = nonBase[:8]
	}
	if baseline != nil {
		nonBase = append(nonBase, *baseline)
	}
	if err := hm.store.SaveJSON(hm.snapshotFile(udid), nonBase); err != nil {
		return HomeScreenSnapshot{}, err
	}
	next.UDID = udid
	next.UpdatedAt = time.Now().UTC().Format(time.RFC3339)
	if err := hm.store.SaveJSON(hm.layoutFile(udid), next); err != nil {
		return HomeScreenSnapshot{}, err
	}
	return snap, nil
}

func (hm *HomeScreenManager) Rollback(udid, snapshotID string) (HomeScreenLayout, error) {
	snaps := hm.ListSnapshots(udid)
	for _, s := range snaps {
		if s.ID == snapshotID {
			restored := s.Layout
			restored.UpdatedAt = time.Now().UTC().Format(time.RFC3339)
			if err := hm.store.SaveJSON(hm.layoutFile(udid), restored); err != nil {
				return HomeScreenLayout{}, err
			}
			return restored, nil
		}
	}
	return HomeScreenLayout{}, fmt.Errorf("snapshot not found: %s", snapshotID)
}

func BuildDemoHomeScreenLayout(udid string) HomeScreenLayout {
	return HomeScreenLayout{
		UDID: udid,
		Dock: []HomeScreenNode{
			{Type: "app", BundleID: "com.apple.mobilephone", DisplayName: "Phone", Category: "系统"},
			{Type: "app", BundleID: "com.apple.mobilesafari", DisplayName: "Safari", Category: "系统"},
			{Type: "app", BundleID: "com.apple.MobileSMS", DisplayName: "Messages", Category: "系统"},
			{Type: "app", BundleID: "com.apple.camera", DisplayName: "Camera", Category: "系统"},
		},
		Pages: [][]HomeScreenNode{
			{
				{Type: "widget", DisplayName: "Weather · 22° Clear"},
				{Type: "app", BundleID: "com.apple.mobilecal", DisplayName: "Calendar", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.apple.mobileslideshow", DisplayName: "Photos", Category: "摄影与录像"},
				{Type: "app", BundleID: "com.apple.mobilenotes", DisplayName: "Notes", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.apple.Preferences", DisplayName: "Settings", Category: "实用工具"},
				{Type: "app", BundleID: "com.tencent.xin", DisplayName: "WeChat", Category: "社交与通讯"},
				{Type: "app", BundleID: "com.zhiliaoapp.musically", DisplayName: "TikTok", Category: "影音与直播"},
				{Type: "app", BundleID: "com.spotify.client", DisplayName: "Spotify", Category: "影音与直播"},
				{Type: "app", BundleID: "com.google.ios.youtube", DisplayName: "YouTube", Category: "影音与直播"},
				{Type: "app", BundleID: "ph.telegra.Telegraph", DisplayName: "Telegram", Category: "社交与通讯"},
				{Type: "app", BundleID: "com.burbn.instagram", DisplayName: "Instagram", Category: "社交与通讯"},
				{Type: "app", BundleID: "com.google.Maps", DisplayName: "Maps", Category: "出行与生活"},
				{Type: "app", BundleID: "com.dji.go.v5", DisplayName: "DJI Fly", Category: "实用工具"},
			},
			{
				{Type: "app", BundleID: "com.miHoYo.Yuanshen", DisplayName: "Genshin", Category: "游戏"},
				{Type: "app", BundleID: "md.obsidian", DisplayName: "Obsidian", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.google.chrome.ios", DisplayName: "Chrome", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.google.Drive", DisplayName: "Drive", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.ideasoncanvas.mindnode", DisplayName: "MindNode", Category: "AI 与效率"},
				{Type: "app", BundleID: "com.atebits.Tweetie2", DisplayName: "X", Category: "社交与通讯"},
				{
					Type:        "folder",
					DisplayName: "Work",
					Category:    "AI 与效率",
					Children: []HomeScreenNode{
						{Type: "app", BundleID: "notion.id", DisplayName: "Notion", Category: "AI 与效率"},
						{Type: "app", BundleID: "com.tinyspeck.chatlyio", DisplayName: "Slack", Category: "社交与通讯"},
						{Type: "app", BundleID: "com.github.stormcolor", DisplayName: "GitHub", Category: "AI 与效率"},
					},
				},
				{
					Type:        "folder",
					DisplayName: "Travel",
					Category:    "出行与生活",
					Children: []HomeScreenNode{
						{Type: "app", BundleID: "com.airbnb.app", DisplayName: "Airbnb", Category: "出行与生活"},
						{Type: "app", BundleID: "com.ubercab.UberClient", DisplayName: "Uber", Category: "出行与生活"},
						{Type: "app", BundleID: "com.booking.BookingApp", DisplayName: "Booking", Category: "出行与生活"},
					},
				},
			},
		},
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
	}
}
