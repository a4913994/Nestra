package services

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"time"

	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/store"
	"github.com/nestclean/daemon/internal/transport/usbmux"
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

// FetchRealHomeScreenLayout queries com.apple.springboardservices getIconState (formatVersion 2)
// to read the real Dock, Pages, Folders, and Widgets on a connected iPhone.
func FetchRealHomeScreenLayout(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, apps []InstalledApp) (HomeScreenLayout, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.springboardservices")
	if err != nil {
		return HomeScreenLayout{}, err
	}
	defer conn.Close()

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"command":       "getIconState",
		"formatVersion": "2",
	}); err != nil {
		return HomeScreenLayout{}, err
	}
	raw, err := readLengthPrefixedPlistAnyWithTimeout(conn, 8*time.Second)
	if err != nil {
		return HomeScreenLayout{}, err
	}
	pagesRaw, ok := raw.([]any)
	if !ok || len(pagesRaw) == 0 {
		return HomeScreenLayout{}, fmt.Errorf("unexpected springboardservices getIconState payload")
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
			{Type: "app", BundleID: "com.apple.mobilephone", DisplayName: "电话", Category: "系统"},
			{Type: "app", BundleID: "com.apple.mobilesafari", DisplayName: "Safari", Category: "系统"},
			{Type: "app", BundleID: "com.apple.MobileSMS", DisplayName: "信息", Category: "系统"},
			{Type: "app", BundleID: "com.apple.camera", DisplayName: "相机", Category: "系统"},
		},
		Pages: [][]HomeScreenNode{
			{
				{Type: "widget", DisplayName: "天气小组件（2x2，整理时保持不动）"},
				{Type: "app", BundleID: "com.tencent.xin", DisplayName: "微信", Category: "社交"},
				{Type: "app", BundleID: "com.dji.go.v5", DisplayName: "DJI Fly", Category: "摄影与录像"},
				{Type: "app", BundleID: "com.google.Drive", DisplayName: "Google 云端硬盘", Category: "效率"},
			},
			{
				{Type: "app", BundleID: "com.ideasoncanvas.mindnode", DisplayName: "MindNode", Category: "效率"},
				{Type: "app", BundleID: "com.apple.mobileslideshow", DisplayName: "照片", Category: "摄影与录像"},
				{Type: "app", BundleID: "com.atebits.Tweetie2", DisplayName: "X", Category: "社交"},
			},
		},
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
	}
}
