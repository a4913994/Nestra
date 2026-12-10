package services

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/nestclean/daemon/internal/transport/usbmux"
)

type AppIconResult struct {
	BundleID string `json:"bundle_id"`
	IconPath string `json:"icon_path"`
	Cached   bool   `json:"cached"`
}

// AppIconFetcher retrieves real iOS application PNG icons over USB via com.apple.springboardservices
// and caches them on disk so subsequent lookups take <1ms with zero USB contention.
type AppIconFetcher struct {
	cacheDir string
	mu       sync.Mutex
}

func NewAppIconFetcher(stateDir string) *AppIconFetcher {
	base := stateDir
	if base == "" {
		if home, err := os.UserHomeDir(); err == nil {
			base = filepath.Join(home, "Library", "Caches", "com.nestclean.app")
		} else {
			base = os.TempDir()
		}
	}
	dir := filepath.Join(base, "icons")
	_ = os.MkdirAll(dir, 0o700)
	return &AppIconFetcher{cacheDir: dir}
}

func (f *AppIconFetcher) iconFilePath(bundleID string) string {
	safe := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '.' || r == '-' || r == '_' {
			return r
		}
		return '_'
	}, bundleID)
	return filepath.Join(f.cacheDir, safe+".png")
}

func (f *AppIconFetcher) FetchIcon(ctx context.Context, mux *usbmux.Client, dev usbmux.AttachedDevice, bundleID string) (AppIconResult, error) {
	if bundleID == "" {
		return AppIconResult{}, fmt.Errorf("bundle_id is required")
	}
	target := f.iconFilePath(bundleID)
	if info, err := os.Stat(target); err == nil && info.Size() > 64 {
		return AppIconResult{BundleID: bundleID, IconPath: target, Cached: true}, nil
	}

	// Serialize USB springboardservices icon reads so burst UI scrolling never floods USB 2.0.
	f.mu.Lock()
	defer f.mu.Unlock()

	if info, err := os.Stat(target); err == nil && info.Size() > 64 {
		return AppIconResult{BundleID: bundleID, IconPath: target, Cached: true}, nil
	}

	conn, err := dialLockdownService(ctx, mux, dev, "com.apple.springboardservices")
	if err != nil {
		return AppIconResult{}, err
	}
	defer conn.Close()

	if err := writeLengthPrefixedPlist(conn, map[string]any{
		"command":  "getIconPNGData",
		"bundleId": bundleID,
	}); err != nil {
		return AppIconResult{}, err
	}

	resp, err := readLengthPrefixedPlistWithTimeout(conn, 8*time.Second)
	if err != nil {
		return AppIconResult{}, err
	}
	pngBytes, ok := resp["pngData"].([]byte)
	if !ok || len(pngBytes) < 16 {
		return AppIconResult{}, fmt.Errorf("no pngData returned for %s", bundleID)
	}

	tmp := target + ".tmp"
	if err := os.WriteFile(tmp, pngBytes, 0o600); err != nil {
		return AppIconResult{}, err
	}
	if err := os.Rename(tmp, target); err != nil {
		_ = os.Remove(tmp)
		return AppIconResult{}, err
	}
	return AppIconResult{BundleID: bundleID, IconPath: target, Cached: false}, nil
}
