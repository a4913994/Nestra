package services

import (
	"fmt"
	"sort"
	"time"

	"github.com/nestclean/daemon/internal/store"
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

// OrganizeByCategory groups regular apps into category folders while strictly preserving Dock and all Widget nodes.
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
						if cat == "" {
							cat = "实用工具"
						}
						byCategory[cat] = append(byCategory[cat], child)
					}
				}
			case "app":
				cat := n.Category
				if cat == "" {
					cat = "实用工具"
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

	firstPage := make([]HomeScreenNode, 0, len(preservedWidgets)+len(categories))
	firstPage = append(firstPage, preservedWidgets...)
	for _, cat := range categories {
		apps := byCategory[cat]
		sort.Slice(apps, func(i, j int) bool { return apps[i].DisplayName < apps[j].DisplayName })
		if len(apps) == 1 {
			firstPage = append(firstPage, apps[0])
		} else {
			firstPage = append(firstPage, HomeScreenNode{
				Type:        "folder",
				DisplayName: cat,
				Category:    cat,
				Children:    apps,
			})
		}
	}
	next.Pages = [][]HomeScreenNode{firstPage}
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

// SaveSnapshotAndApply persists a rollback snapshot before applying the new layout.
func (hm *HomeScreenManager) SaveSnapshotAndApply(udid, label string, next HomeScreenLayout) (HomeScreenSnapshot, error) {
	current := hm.GetLayout(udid)
	snaps := hm.ListSnapshots(udid)
	snap := HomeScreenSnapshot{
		ID:        fmt.Sprintf("snap-%d", time.Now().UnixNano()),
		Label:     label,
		CreatedAt: time.Now().UTC().Format(time.RFC3339),
		Layout:    current,
	}
	snaps = append([]HomeScreenSnapshot{snap}, snaps...)
	if len(snaps) > 20 {
		snaps = snaps[:20]
	}
	if err := hm.store.SaveJSON(hm.snapshotFile(udid), snaps); err != nil {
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
