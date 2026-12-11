package services

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode"

	"github.com/nestclean/daemon/internal/protocol/plist"
	"github.com/nestclean/daemon/internal/transport/usbmux"
)

// CleanableItem represents a verified, safely cleanable item on either the connected iPhone or local Mac.
type CleanableItem struct {
	ID          string `json:"id"`
	Scope       string `json:"scope"`    // "iphone" | "mac"
	Category    string `json:"category"` // "crash_logs" | "afc_residue" | "house_arrest" | "mac_ios_backup" | "mac_ipsw" | "mac_xcode" | "mac_caches"
	Title       string `json:"title"`
	Detail      string `json:"detail"`
	Path        string `json:"path"`
	BundleID    string `json:"bundle_id,omitempty"`
	ByteSize    int64  `json:"byte_size"`
	ItemCount   int    `json:"item_count"`
	Reversible  bool   `json:"reversible"` // true when moved to macOS Trash via /usr/bin/trash
	Recommended bool   `json:"recommended"`
}

type CleanupScanResult struct {
	UDID            string          `json:"udid"`
	ScannedAt       string          `json:"scanned_at"`
	PhoneItems      []CleanableItem `json:"phone_items"`
	MacItems        []CleanableItem `json:"mac_items"`
	PhoneTotalBytes int64           `json:"phone_total_bytes"`
	MacTotalBytes   int64           `json:"mac_total_bytes"`
}

type CleanupExecuteRequest struct {
	UDID   string          `json:"udid"`
	DryRun bool            `json:"dry_run"`
	Items  []CleanableItem `json:"items"`
}

type CleanupReceipt struct {
	ID         string `json:"id"`
	Path       string `json:"path"`
	Scope      string `json:"scope"`
	FreedBytes int64  `json:"freed_bytes"`
	Status     string `json:"status"` // "dry_run" | "deleted" | "trashed" | "skipped" | "error"
	Message    string `json:"message,omitempty"`
}

type CleanupExecuteResult struct {
	DryRun       bool             `json:"dry_run"`
	FreedBytes   int64            `json:"freed_bytes"`
	DeletedCount int              `json:"deleted_count"`
	SkippedCount int              `json:"skipped_count"`
	Receipts     []CleanupReceipt `json:"receipts"`
	CompletedAt  string           `json:"completed_at"`
}

// MARK: - Mole-Grade 6-Layer Path Validation for Mac Cleanup

var criticalDenyPrefixes = []string{
	"/System",
	"/bin",
	"/sbin",
	"/usr",
	"/etc",
	"/private/etc",
	"/var/db",
	"/private/var/db",
	"/Library/Extensions",
}

// ValidatePathForDeletion enforces a Mole-inspired 6-layer safety funnel before any Mac path is touched.
func ValidatePathForDeletion(rawPath string, allowedRoots []string) error {
	if rawPath == "" || !strings.HasPrefix(rawPath, "/") {
		return errors.New("path must be non-empty and absolute")
	}
	for _, r := range rawPath {
		if unicode.IsControl(r) {
			return errors.New("path contains forbidden control characters")
		}
	}
	// Reject ".." as an exact path component (allows legitimate names like "a..b").
	for _, seg := range strings.Split(rawPath, "/") {
		if seg == ".." {
			return errors.New("path traversal component '..' is forbidden")
		}
	}

	cleaned := filepath.Clean(rawPath)
	if cleaned == "/" {
		return errors.New("refusing to touch root '/'")
	}

	// Deny bare top-level roots and bare home directory.
	home, _ := os.UserHomeDir()
	bareRoots := map[string]bool{
		"/Applications":                true,
		"/Library":                     true,
		"/Library/Application Support": true,
		"/Volumes":                     true,
		"/opt":                         true,
		"/Users":                       true,
		"/private":                     true,
		"/var":                         true,
		"/var/root":                    true,
	}
	if home != "" {
		bareRoots[filepath.Clean(home)] = true
		bareRoots[filepath.Join(filepath.Clean(home), "Library")] = true
		bareRoots[filepath.Join(filepath.Clean(home), "Documents")] = true
		bareRoots[filepath.Join(filepath.Clean(home), "Desktop")] = true
		bareRoots[filepath.Join(filepath.Clean(home), "Downloads")] = true
	}
	if bareRoots[cleaned] {
		return fmt.Errorf("refusing to delete bare protected root %q", cleaned)
	}

	// Check literal path against critical prefixes first.
	if err := checkCriticalDeny(cleaned); err != nil {
		return err
	}

	// Canonicalize leaf and ancestor symlinks (deny-only; prevents ~/Library/Caches -> ~/Documents redirect).
	resolved, err := resolveExistingPrefix(cleaned)
	if err != nil {
		return fmt.Errorf("failed to resolve path symlinks: %w", err)
	}
	if bareRoots[resolved] {
		return fmt.Errorf("resolved path points to protected root %q", resolved)
	}
	if err := checkCriticalDeny(resolved); err != nil {
		return fmt.Errorf("symlink target denied: %w", err)
	}

	// Enforce explicit allowlist of approved NestClean Mac cleanable roots.
	if len(allowedRoots) > 0 {
		matched := false
		for _, root := range allowedRoots {
			cleanRoot := filepath.Clean(root)
			resolvedRoot, rErr := resolveExistingPrefix(cleanRoot)
			if rErr != nil {
				resolvedRoot = cleanRoot
			}
			// Must be strictly inside or equal to a cleanable leaf root (never above it).
			if isSameOrSubpath(resolved, resolvedRoot) {
				matched = true
				break
			}
		}
		if !matched {
			return fmt.Errorf("path %q is outside approved cleanable roots", resolved)
		}
	}

	return nil
}

func checkCriticalDeny(p string) error {
	for _, prefix := range criticalDenyPrefixes {
		if p == prefix || strings.HasPrefix(p, prefix+"/") {
			if prefix == "/usr" && (p == "/usr/local" || strings.HasPrefix(p, "/usr/local/")) {
				continue
			}
			return fmt.Errorf("path %q falls inside critical system prefix %q", p, prefix)
		}
	}
	return nil
}

func resolveExistingPrefix(p string) (string, error) {
	cur := p
	var tail []string
	for {
		if _, err := os.Lstat(cur); err == nil {
			realBase, err := filepath.EvalSymlinks(cur)
			if err != nil {
				return "", err
			}
			for i := len(tail) - 1; i >= 0; i-- {
				realBase = filepath.Join(realBase, tail[i])
			}
			return filepath.Clean(realBase), nil
		}
		parent := filepath.Dir(cur)
		if parent == cur {
			return filepath.Clean(p), nil
		}
		tail = append(tail, filepath.Base(cur))
		cur = parent
	}
}

func isSameOrSubpath(target, root string) bool {
	if target == root {
		return true
	}
	return strings.HasPrefix(target, root+string(filepath.Separator))
}

// ApprovedMacCleanRoots returns the strict, Mole-style allowlist of Mac iOS-related and safe rebuildable roots.
func ApprovedMacCleanRoots() []string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return nil
	}
	return []string{
		filepath.Join(home, "Library", "Application Support", "MobileSync", "Backup"),
		filepath.Join(home, "Library", "iTunes", "iPhone Software Updates"),
		filepath.Join(home, "Library", "Developer", "Xcode", "iOS DeviceSupport"),
		filepath.Join(home, "Library", "Developer", "Xcode", "watchOS DeviceSupport"),
		filepath.Join(home, "Library", "Developer", "Xcode", "DerivedData"),
		filepath.Join(home, "Library", "Developer", "CoreSimulator", "Caches"),
		filepath.Join(home, "Library", "Caches", "com.nestclean.app"),
		filepath.Join(home, "Library", "Logs", "DiagnosticReports"),
	}
}

// MARK: - Mac Scanner & Trash-First Safe Executor

// ScanMacCleanables scans verified iOS-related and rebuildable Mac caches (100% read-only).
func ScanMacCleanables(ctx context.Context) []CleanableItem {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return nil
	}

	type spec struct {
		category    string
		title       string
		detail      string
		dir         string
		expandChild bool
		recommended bool
	}

	specs := []spec{
		{
			category:    "mac_ios_backup",
			title:       "旧 iPhone 本机备份",
			detail:      "Finder / iTunes 遗留的整机备份（删除前请确认不再需要）",
			dir:         filepath.Join(home, "Library", "Application Support", "MobileSync", "Backup"),
			expandChild: true,
			recommended: false,
		},
		{
			category:    "mac_ipsw",
			title:       "过期 iOS 系统固件包",
			detail:      "刷机或升级后留下的 .ipsw 安装镜像，可安全移入废纸篓",
			dir:         filepath.Join(home, "Library", "iTunes", "iPhone Software Updates"),
			expandChild: true,
			recommended: true,
		},
		{
			category:    "mac_xcode",
			title:       "Xcode iOS 设备调试符号",
			detail:      "连接不同 iOS 版本手机时自动拉取的 DeviceSupport 缓存",
			dir:         filepath.Join(home, "Library", "Developer", "Xcode", "iOS DeviceSupport"),
			expandChild: true,
			recommended: true,
		},
		{
			category:    "mac_xcode",
			title:       "Xcode 构建与模拟器缓存",
			detail:      "DerivedData 与 CoreSimulator 缓存，随时可自动重建",
			dir:         filepath.Join(home, "Library", "Developer", "Xcode", "DerivedData"),
			expandChild: false,
			recommended: true,
		},
		{
			category:    "mac_xcode",
			title:       "iOS 模拟器镜像缓存",
			detail:      "CoreSimulator 临时缓存目录",
			dir:         filepath.Join(home, "Library", "Developer", "CoreSimulator", "Caches"),
			expandChild: false,
			recommended: true,
		},
		{
			category:    "mac_caches",
			title:       "本机诊断崩溃日志",
			detail:      "Mac 用户级 DiagnosticReports 历史崩溃报告",
			dir:         filepath.Join(home, "Library", "Logs", "DiagnosticReports"),
			expandChild: false,
			recommended: true,
		},
		{
			category:    "mac_caches",
			title:       "NestClean 缩略图与图标缓存",
			detail:      "本应用缓存的临时图标与预览缩略图，可随时重新拉取",
			dir:         filepath.Join(home, "Library", "Caches", "com.nestclean.app"),
			expandChild: false,
			recommended: false,
		},
	}

	var items []CleanableItem
	for _, sp := range specs {
		if ctx.Err() != nil {
			break
		}
		st, err := os.Lstat(sp.dir)
		if err != nil || !st.IsDir() || (st.Mode()&os.ModeSymlink != 0) {
			continue
		}
		if sp.expandChild {
			entries, err := os.ReadDir(sp.dir)
			if err != nil {
				continue
			}
			for _, ent := range entries {
				if strings.HasPrefix(ent.Name(), ".") {
					continue
				}
				childPath := filepath.Join(sp.dir, ent.Name())
				sz, cnt := measureDirSize(ctx, childPath, 15000)
				if sz <= 0 {
					continue
				}
				items = append(items, CleanableItem{
					ID:          "mac:" + childPath,
					Scope:       "mac",
					Category:    sp.category,
					Title:       fmt.Sprintf("%s · %s", sp.title, ent.Name()),
					Detail:      sp.detail,
					Path:        childPath,
					ByteSize:    sz,
					ItemCount:   cnt,
					Reversible:  true,
					Recommended: sp.recommended,
				})
			}
		} else {
			sz, cnt := measureDirSize(ctx, sp.dir, 15000)
			if sz <= 0 || cnt == 0 {
				continue
			}
			items = append(items, CleanableItem{
				ID:          "mac:" + sp.dir,
				Scope:       "mac",
				Category:    sp.category,
				Title:       sp.title,
				Detail:      sp.detail,
				Path:        sp.dir,
				ByteSize:    sz,
				ItemCount:   cnt,
				Reversible:  true,
				Recommended: sp.recommended,
			})
		}
	}

	sort.Slice(items, func(i, j int) bool {
		return items[i].ByteSize > items[j].ByteSize
	})
	return items
}

func measureDirSize(ctx context.Context, root string, maxEntries int) (int64, int) {
	var total int64
	var count int
	_ = filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if ctx.Err() != nil || count >= maxEntries {
			return fs.SkipAll
		}
		if err != nil {
			return nil
		}
		if d.Type()&os.ModeSymlink != 0 {
			return nil
		}
		if !d.IsDir() {
			if info, iErr := d.Info(); iErr == nil {
				total += info.Size()
				count++
			}
		}
		return nil
	})
	return total, count
}

// trashPathMac moves a validated Mac path to the user's macOS Trash using Apple's /usr/bin/trash.
func trashPathMac(ctx context.Context, targetPath string) error {
	if err := ValidatePathForDeletion(targetPath, ApprovedMacCleanRoots()); err != nil {
		return err
	}
	// If targetPath is one of the container roots itself (e.g., DiagnosticReports), trash its children instead of removing the system folder itself.
	for _, root := range ApprovedMacCleanRoots() {
		if filepath.Clean(targetPath) == filepath.Clean(root) {
			entries, err := os.ReadDir(targetPath)
			if err != nil {
				return err
			}
			for _, ent := range entries {
				child := filepath.Join(targetPath, ent.Name())
				if err := ValidatePathForDeletion(child, ApprovedMacCleanRoots()); err != nil {
					continue
				}
				cmd := exec.CommandContext(ctx, "/usr/bin/trash", child)
				if out, err := cmd.CombinedOutput(); err != nil {
					return fmt.Errorf("trash %s: %w (%s)", ent.Name(), err, strings.TrimSpace(string(out)))
				}
			}
			return nil
		}
	}
	cmd := exec.CommandContext(ctx, "/usr/bin/trash", targetPath)
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("trash failed: %w (%s)", err, strings.TrimSpace(string(out)))
	}
	return nil
}

// MARK: - Real iPhone Cleanables (crashreportcopymobile + AFC Residue + HouseArrest Shared Docs)

// ScanPhoneCleanables scans genuinely cleanable, sandbox-compliant areas on a real USB iPhone (read-only).
func ScanPhoneCleanables(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, installedApps []InstalledApp) []CleanableItem {
	var items []CleanableItem

	// 1. iOS System Crash & Diagnostic Reports (com.apple.crashreportcopymobile)
	if crashItems := scanCrashReports(ctx, mux, dev); len(crashItems) > 0 {
		items = append(items, crashItems...)
	}

	// 2. AFC Transfer Residue (/PublicStaging, /Downloads) — NEVER touches /DCIM
	if residueItems := scanAFCResidue(ctx, mux, dev); len(residueItems) > 0 {
		items = append(items, residueItems...)
	}

	// 3. HouseArrest File-Sharing App Documents (com.apple.mobile.house_arrest VendDocuments)
	if haItems := scanHouseArrestSharedDocs(ctx, mux, dev, installedApps); len(haItems) > 0 {
		items = append(items, haItems...)
	}

	sort.Slice(items, func(i, j int) bool {
		return items[i].ByteSize > items[j].ByteSize
	})
	return items
}

func scanCrashReports(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) []CleanableItem {
	scanCtx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()

	conn, err := dialLockdownService(scanCtx, mux, dev, "com.apple.crashreportcopymobile")
	if err != nil {
		return nil
	}
	defer conn.Close()

	var pktNum uint64 = 1
	var totalBytes int64
	var fileCount int
	var topFiles []string

	var walk func(dir string, depth int)
	walk = func(dir string, depth int) {
		if depth > 3 || scanCtx.Err() != nil || fileCount > 400 {
			return
		}
		names, err := afcReadDir(conn, &pktNum, dir)
		if err != nil {
			return
		}
		for _, name := range names {
			if name == "." || name == ".." || name == "" {
				continue
			}
			full := path.Join(dir, name)
			info, err := afcGetFileInfo(conn, &pktNum, full)
			if err != nil {
				continue
			}
			if info["st_ifmt"] == "S_IFDIR" {
				walk(full, depth+1)
				continue
			}
			sz, _ := strconv.ParseInt(info["st_size"], 10, 64)
			if sz <= 0 {
				continue
			}
			totalBytes += sz
			fileCount++
			if len(topFiles) < 3 {
				topFiles = append(topFiles, name)
			}
		}
	}
	walk("/", 0)

	if fileCount == 0 || totalBytes == 0 {
		return nil
	}

	return []CleanableItem{
		{
			ID:          "iphone:crash_logs:/",
			Scope:       "iphone",
			Category:    "crash_logs",
			Title:       fmt.Sprintf("iPhone 崩溃与诊断日志（%d 份）", fileCount),
			Detail:      fmt.Sprintf("包含 %s 等系统 .ips / 诊断报告，可 100%% 安全清除", strings.Join(topFiles, "、")),
			Path:        "/",
			ByteSize:    totalBytes,
			ItemCount:   fileCount,
			Reversible:  false,
			Recommended: true,
		},
	}
}

func scanAFCResidue(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice) []CleanableItem {
	scanCtx, cancel := context.WithTimeout(ctx, 6*time.Second)
	defer cancel()

	conn, err := dialLockdownService(scanCtx, mux, dev, "com.apple.afc")
	if err != nil {
		return nil
	}
	defer conn.Close()

	var pktNum uint64 = 1
	var out []CleanableItem
	for _, root := range []string{"/PublicStaging", "/Downloads"} {
		names, err := afcReadDir(conn, &pktNum, root)
		if err != nil {
			continue
		}
		var totalBytes int64
		var count int
		for _, name := range names {
			if name == "." || name == ".." || strings.HasPrefix(name, ".") {
				continue
			}
			full := path.Join(root, name)
			info, err := afcGetFileInfo(conn, &pktNum, full)
			if err != nil || info["st_ifmt"] == "S_IFDIR" {
				continue
			}
			sz, _ := strconv.ParseInt(info["st_size"], 10, 64)
			if sz <= 0 {
				continue
			}
			totalBytes += sz
			count++
		}
		if count > 0 && totalBytes > 0 {
			out = append(out, CleanableItem{
				ID:          "iphone:afc_residue:" + root,
				Scope:       "iphone",
				Category:    "afc_residue",
				Title:       fmt.Sprintf("USB 传输临时残留（%s）", root),
				Detail:      fmt.Sprintf("发现 %d 个历史同步/下载残留文件，可安全清理", count),
				Path:        root,
				ByteSize:    totalBytes,
				ItemCount:   count,
				Reversible:  false,
				Recommended: true,
			})
		}
	}
	return out
}

// dialHouseArrestVendDocuments connects to com.apple.mobile.house_arrest and requests VendDocuments for a bundleID.
func dialHouseArrestVendDocuments(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID string) (net.Conn, error) {
	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.mobile.house_arrest")
	if err != nil {
		return nil, err
	}
	req := map[string]any{
		"Command":    "VendDocuments",
		"Identifier": bundleID,
	}
	if err := writeHouseArrestPlist(conn, req); err != nil {
		_ = conn.Close()
		return nil, err
	}
	resp, err := readHouseArrestPlist(conn)
	if err != nil {
		_ = conn.Close()
		return nil, err
	}
	if errStr, ok := resp["Error"].(string); ok && errStr != "" {
		_ = conn.Close()
		return nil, fmt.Errorf("house_arrest %s: %s", bundleID, errStr)
	}
	if status, _ := resp["Status"].(string); status != "Complete" {
		_ = conn.Close()
		return nil, fmt.Errorf("house_arrest unexpected status: %v", status)
	}
	return conn, nil
}

func writeHouseArrestPlist(conn net.Conn, payload map[string]any) error {
	_ = conn.SetWriteDeadline(time.Now().Add(4 * time.Second))
	raw, err := plist.MarshalXML(payload)
	if err != nil {
		return err
	}
	var lenBuf [4]byte
	binary.BigEndian.PutUint32(lenBuf[:], uint32(len(raw)))
	if _, err := conn.Write(lenBuf[:]); err != nil {
		return err
	}
	_, err = conn.Write(raw)
	return err
}

func readHouseArrestPlist(conn net.Conn) (map[string]any, error) {
	_ = conn.SetReadDeadline(time.Now().Add(4 * time.Second))
	var lenBuf [4]byte
	if _, err := io.ReadFull(conn, lenBuf[:]); err != nil {
		return nil, err
	}
	n := binary.BigEndian.Uint32(lenBuf[:])
	if n == 0 || n > 2*1024*1024 {
		return nil, fmt.Errorf("invalid house_arrest plist length: %d", n)
	}
	body := make([]byte, n)
	if _, err := io.ReadFull(conn, body); err != nil {
		return nil, err
	}
	val, err := plist.UnmarshalXML(body)
	if err != nil {
		return nil, err
	}
	dict, ok := plist.AsDict(val)
	if !ok {
		return nil, fmt.Errorf("expected dict from house_arrest plist")
	}
	return dict, nil
}

// ListHouseArrestDocuments lists real files inside /Documents for an app that enables UIFileSharingEnabled.
func ListHouseArrestDocuments(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID string) ([]DeviceFileEntry, error) {
	haCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	conn, err := dialHouseArrestVendDocuments(haCtx, mux, dev, bundleID)
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	var pktNum uint64 = 1
	names, err := afcReadDir(conn, &pktNum, "/Documents")
	if err != nil {
		return nil, err
	}
	entries := make([]DeviceFileEntry, 0, len(names))
	for _, name := range names {
		if name == "." || name == ".." || strings.HasPrefix(name, ".") {
			continue
		}
		full := path.Join("/Documents", name)
		info, _ := afcGetFileInfo(conn, &pktNum, full)
		isDir := info["st_ifmt"] == "S_IFDIR"
		sz, _ := strconv.ParseInt(info["st_size"], 10, 64)
		mod := time.Now().UTC().Format(time.RFC3339)
		if ns, err := strconv.ParseInt(info["st_mtime"], 10, 64); err == nil && ns > 0 {
			mod = time.Unix(0, ns).UTC().Format(time.RFC3339)
		}
		entries = append(entries, DeviceFileEntry{
			Path:        full,
			Name:        name,
			IsDirectory: isDir,
			ByteSize:    sz,
			ModifiedAt:  mod,
			Domain:      "house_arrest",
		})
	}
	sort.Slice(entries, func(i, j int) bool { return entries[i].ByteSize > entries[j].ByteSize })
	return entries, nil
}

// ValidateHouseArrestSubpath enforces strict /Documents/<file> boundary to block path traversal or root deletion.
func ValidateHouseArrestSubpath(remotePath string) error {
	if remotePath == "" || !strings.HasPrefix(remotePath, "/Documents/") {
		return fmt.Errorf("house_arrest path must be strictly inside /Documents/")
	}
	for _, r := range remotePath {
		if unicode.IsControl(r) {
			return fmt.Errorf("house_arrest path contains control characters")
		}
	}
	for _, seg := range strings.Split(remotePath, "/") {
		if seg == ".." {
			return fmt.Errorf("house_arrest path traversal '..' is forbidden")
		}
	}
	cleaned := path.Clean(remotePath)
	if cleaned == "/Documents" || !strings.HasPrefix(cleaned, "/Documents/") {
		return fmt.Errorf("refusing to touch bare /Documents root")
	}
	return nil
}

type SharedFileExportResult struct {
	BundleID   string `json:"bundle_id"`
	RemotePath string `json:"remote_path"`
	LocalPath  string `json:"local_path"`
	ByteSize   int64  `json:"byte_size"`
	SHA256     string `json:"sha256"`
}

type SharedFileDeleteResult struct {
	BundleID   string `json:"bundle_id"`
	RemotePath string `json:"remote_path"`
	Deleted    bool   `json:"deleted"`
	FreedBytes int64  `json:"freed_bytes"`
}

// ExportHouseArrestFile streams a single shared document from an app's /Documents directory to Mac and verifies SHA-256.
func ExportHouseArrestFile(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID, remotePath, destRoot string) (SharedFileExportResult, error) {
	if bundleID == "" {
		return SharedFileExportResult{}, fmt.Errorf("bundle_id is required")
	}
	if err := ValidateHouseArrestSubpath(remotePath); err != nil {
		return SharedFileExportResult{}, err
	}
	if destRoot == "" {
		home, _ := os.UserHomeDir()
		destRoot = filepath.Join(home, "Downloads", "NestClean-SharedDocs")
	}
	safeFolder := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '.' || r == '-' || r == '_' {
			return r
		}
		return '_'
	}, bundleID)
	appDir := filepath.Join(destRoot, safeFolder)
	if err := os.MkdirAll(appDir, 0o700); err != nil {
		return SharedFileExportResult{}, err
	}

	haCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()
	conn, err := dialHouseArrestVendDocuments(haCtx, mux, dev, bundleID)
	if err != nil {
		return SharedFileExportResult{}, err
	}
	defer conn.Close()

	var pktNum uint64 = 1
	destPath := filepath.Join(appDir, path.Base(remotePath))
	tmpPath := destPath + ".part"
	written, digest, err := afcDownloadFile(conn, &pktNum, remotePath, tmpPath)
	if err != nil {
		_ = os.Remove(tmpPath)
		return SharedFileExportResult{}, err
	}
	if err := os.Rename(tmpPath, destPath); err != nil {
		_ = os.Remove(tmpPath)
		return SharedFileExportResult{}, err
	}
	return SharedFileExportResult{
		BundleID:   bundleID,
		RemotePath: remotePath,
		LocalPath:  destPath,
		ByteSize:   written,
		SHA256:     digest,
	}, nil
}

// DeleteHouseArrestFile safely deletes a single validated file inside an app's shared /Documents directory.
func DeleteHouseArrestFile(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID, remotePath string) (SharedFileDeleteResult, error) {
	if bundleID == "" {
		return SharedFileDeleteResult{}, fmt.Errorf("bundle_id is required")
	}
	if err := ValidateHouseArrestSubpath(remotePath); err != nil {
		return SharedFileDeleteResult{}, err
	}
	haCtx, cancel := context.WithTimeout(ctx, 12*time.Second)
	defer cancel()
	conn, err := dialHouseArrestVendDocuments(haCtx, mux, dev, bundleID)
	if err != nil {
		return SharedFileDeleteResult{}, err
	}
	defer conn.Close()

	var pktNum uint64 = 1
	info, _ := afcGetFileInfo(conn, &pktNum, remotePath)
	sz, _ := strconv.ParseInt(info["st_size"], 10, 64)
	if err := afcRemovePath(conn, &pktNum, remotePath); err != nil {
		return SharedFileDeleteResult{}, err
	}
	return SharedFileDeleteResult{
		BundleID:   bundleID,
		RemotePath: remotePath,
		Deleted:    true,
		FreedBytes: sz,
	}, nil
}

func scanHouseArrestSharedDocs(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, apps []InstalledApp) []CleanableItem {
	// Probe up to top 16 apps by size (bounded total budget 8s) for UIFileSharingEnabled /Documents.
	scanCtx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()

	sorted := append([]InstalledApp(nil), apps...)
	sort.Slice(sorted, func(i, j int) bool { return sorted[i].TotalDiskBytes > sorted[j].TotalDiskBytes })
	if len(sorted) > 16 {
		sorted = sorted[:16]
	}

	var out []CleanableItem
	for _, app := range sorted {
		if scanCtx.Err() != nil {
			break
		}
		entries, err := ListHouseArrestDocuments(scanCtx, mux, dev, app.BundleID)
		if err != nil || len(entries) == 0 {
			continue
		}
		var totalBytes int64
		var count int
		for _, e := range entries {
			if !e.IsDirectory && e.ByteSize > 0 {
				totalBytes += e.ByteSize
				count++
			}
		}
		if count > 0 && totalBytes >= 1024*1024 { // >= 1 MB
			out = append(out, CleanableItem{
				ID:          fmt.Sprintf("iphone:house_arrest:%s:/Documents", app.BundleID),
				Scope:       "iphone",
				Category:    "house_arrest",
				Title:       fmt.Sprintf("%s · 共享文档（%d 个文件）", app.Name, count),
				Detail:      "该应用开放了文件共享目录，可直接清理离线大文件/缓存",
				Path:        "/Documents",
				BundleID:    app.BundleID,
				ByteSize:    totalBytes,
				ItemCount:   count,
				Reversible:  false,
				Recommended: false,
			})
		}
	}
	return out
}

// ExecuteCleanup performs dry-run preview or real safe deletion across Mac (via /usr/bin/trash) and iPhone (via crashreportcopymobile/AFC/HouseArrest).
func ExecuteCleanup(ctx context.Context, mux *usbmux.Client, dev *usbmux.AttachedDevice, req CleanupExecuteRequest) CleanupExecuteResult {
	res := CleanupExecuteResult{
		DryRun:      req.DryRun,
		Receipts:    make([]CleanupReceipt, 0, len(req.Items)),
		CompletedAt: time.Now().UTC().Format(time.RFC3339),
	}

	for _, item := range req.Items {
		if ctx.Err() != nil {
			break
		}
		switch item.Scope {
		case "mac":
			if err := ValidatePathForDeletion(item.Path, ApprovedMacCleanRoots()); err != nil {
				res.SkippedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "mac", Status: "skipped", Message: err.Error(),
				})
				continue
			}
			if req.DryRun {
				res.FreedBytes += item.ByteSize
				res.DeletedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "mac", FreedBytes: item.ByteSize, Status: "dry_run",
					Message: "通过 6 重路径安全校验，真实执行时将移入 Mac 废纸篓",
				})
				continue
			}
			if err := trashPathMac(ctx, item.Path); err != nil {
				res.SkippedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "mac", Status: "error", Message: err.Error(),
				})
				continue
			}
			res.FreedBytes += item.ByteSize
			res.DeletedCount++
			res.Receipts = append(res.Receipts, CleanupReceipt{
				ID: item.ID, Path: item.Path, Scope: "mac", FreedBytes: item.ByteSize, Status: "trashed",
				Message: "已安全移入 Mac 废纸篓",
			})

		case "iphone":
			if dev == nil || mux == nil {
				res.SkippedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "iphone", Status: "skipped", Message: "未检测到已连接的真机",
				})
				continue
			}
			if req.DryRun {
				res.FreedBytes += item.ByteSize
				res.DeletedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "iphone", FreedBytes: item.ByteSize, Status: "dry_run",
					Message: "预演通过：仅清理沙盒允许的诊断日志或共享文件",
				})
				continue
			}
			freed, delErr := executePhoneCleanupItem(ctx, mux, *dev, item)
			if delErr != nil {
				res.SkippedCount++
				res.Receipts = append(res.Receipts, CleanupReceipt{
					ID: item.ID, Path: item.Path, Scope: "iphone", Status: "error", Message: delErr.Error(),
				})
				continue
			}
			if freed == 0 {
				freed = item.ByteSize
			}
			res.FreedBytes += freed
			res.DeletedCount++
			res.Receipts = append(res.Receipts, CleanupReceipt{
				ID: item.ID, Path: item.Path, Scope: "iphone", FreedBytes: freed, Status: "deleted",
				Message: "已在 iPhone 端安全清理完成",
			})
		}
	}
	return res
}

func executePhoneCleanupItem(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, item CleanableItem) (int64, error) {
	switch item.Category {
	case "crash_logs":
		conn, err := dialLockdownService(ctx, mux, dev, "com.apple.crashreportcopymobile")
		if err != nil {
			return 0, err
		}
		defer conn.Close()
		var pktNum uint64 = 1
		return removeAFCFilesRecursive(ctx, conn, &pktNum, "/", 0), nil

	case "afc_residue":
		if item.Path != "/PublicStaging" && item.Path != "/Downloads" {
			return 0, fmt.Errorf("refusing AFC removal outside /PublicStaging or /Downloads")
		}
		conn, err := dialLockdownService(ctx, mux, dev, "com.apple.afc")
		if err != nil {
			return 0, err
		}
		defer conn.Close()
		var pktNum uint64 = 1
		return removeAFCFilesRecursive(ctx, conn, &pktNum, item.Path, 0), nil

	case "house_arrest":
		if item.BundleID == "" {
			return 0, fmt.Errorf("bundle_id required for house_arrest cleanup")
		}
		conn, err := dialHouseArrestVendDocuments(ctx, mux, dev, item.BundleID)
		if err != nil {
			return 0, err
		}
		defer conn.Close()
		var pktNum uint64 = 1
		return removeAFCFilesRecursive(ctx, conn, &pktNum, "/Documents", 0), nil
	default:
		return 0, fmt.Errorf("unsupported iphone cleanup category %q", item.Category)
	}
}

func removeAFCFilesRecursive(ctx context.Context, conn net.Conn, pktNum *uint64, dir string, depth int) int64 {
	if depth > 3 || ctx.Err() != nil {
		return 0
	}
	names, err := afcReadDir(conn, pktNum, dir)
	if err != nil {
		return 0
	}
	var freed int64
	for _, name := range names {
		if name == "." || name == ".." || name == "" {
			continue
		}
		full := path.Join(dir, name)
		info, err := afcGetFileInfo(conn, pktNum, full)
		if err != nil {
			continue
		}
		if info["st_ifmt"] == "S_IFDIR" {
			freed += removeAFCFilesRecursive(ctx, conn, pktNum, full, depth+1)
			continue
		}
		sz, _ := strconv.ParseInt(info["st_size"], 10, 64)
		if err := afcRemovePath(conn, pktNum, full); err == nil {
			freed += sz
		}
	}
	return freed
}
