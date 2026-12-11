package catalog

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"
)

// AppPlaybook is a remotely hot-updatable cleanup & uninstall guidance record keyed by BundleID.
type AppPlaybook struct {
	BundleID      string `json:"bundle_id"`
	Name          string `json:"name"`
	Category      string `json:"category"`
	DataSafety    string `json:"data_safety"`    // "cloud_safe" | "mixed" | "local_only"
	ReinstallSafe bool   `json:"reinstall_safe"`
	Title         string `json:"title"`
	Steps         string `json:"steps"`
}

type PlaybookFile struct {
	Version   string        `json:"version"`
	UpdatedAt string        `json:"updated_at"`
	Playbooks []AppPlaybook `json:"playbooks"`
}

// AppStoreMeta holds public metadata cached from Apple's public iTunes Lookup API (zero user PII!).
type AppStoreMeta struct {
	BundleID        string    `json:"bundle_id"`
	FoundInStore    bool      `json:"found_in_store"`
	Delisted        bool      `json:"delisted"`
	LatestVersion   string    `json:"latest_version,omitempty"`
	ReleaseDate     string    `json:"release_date,omitempty"`
	StaleOverYear   bool      `json:"stale_over_year"`
	SellerName      string    `json:"seller_name,omitempty"`
	OfficialGenre   string    `json:"official_genre,omitempty"`
	TrackViewURL    string    `json:"track_view_url,omitempty"`
	AverageRating   float64   `json:"average_rating,omitempty"`
	FetchedAt       time.Time `json:"fetched_at"`
}

// EnrichedAppInfo combines public App Store lookup + hot-updatable NestClean playbook.
type EnrichedAppInfo struct {
	BundleID string        `json:"bundle_id"`
	Store    *AppStoreMeta `json:"store,omitempty"`
	Playbook *AppPlaybook  `json:"playbook,omitempty"`
}

type Service struct {
	playbookPath string
	httpClient   *http.Client
	lookupBase   string // overridable in unit tests

	mu              sync.RWMutex
	playbookVersion string
	playbooksByID   map[string]AppPlaybook
	storeCache      map[string]AppStoreMeta // key: "<country>:<bundleID>"
	cacheTTL        time.Duration
}

func NewService(playbookPath string) *Service {
	s := &Service{
		playbookPath:  playbookPath,
		httpClient:    &http.Client{Timeout: 6 * time.Second},
		lookupBase:    "https://itunes.apple.com/lookup",
		playbooksByID: make(map[string]AppPlaybook),
		storeCache:    make(map[string]AppStoreMeta),
		cacheTTL:      24 * time.Hour,
	}
	_ = s.ReloadPlaybooks()
	return s
}

func (s *Service) SetLookupBaseURL(u string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lookupBase = u
}

func (s *Service) ReloadPlaybooks() error {
	if s.playbookPath == "" {
		return nil
	}
	raw, err := os.ReadFile(s.playbookPath)
	if err != nil {
		return err
	}
	var pf PlaybookFile
	if err := json.Unmarshal(raw, &pf); err != nil {
		return err
	}
	byID := make(map[string]AppPlaybook, len(pf.Playbooks))
	for _, p := range pf.Playbooks {
		byID[strings.ToLower(p.BundleID)] = p
	}
	s.mu.Lock()
	s.playbookVersion = pf.Version
	s.playbooksByID = byID
	s.mu.Unlock()
	return nil
}

func (s *Service) ListPlaybooks() PlaybookFile {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]AppPlaybook, 0, len(s.playbooksByID))
	for _, p := range s.playbooksByID {
		out = append(out, p)
	}
	return PlaybookFile{
		Version:   s.playbookVersion,
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
		Playbooks: out,
	}
}

// EnrichApps resolves public App Store metadata (with 24h cache) and playbooks for a list of BundleIDs.
// Privacy contract: accepts ONLY public bundle_ids & country code — never touches user/device PII.
func (s *Service) EnrichApps(ctx context.Context, bundleIDs []string, country string, skipRemoteLookup bool) map[string]EnrichedAppInfo {
	if country == "" {
		country = "cn"
	}
	country = strings.ToLower(country)

	// Deduplicate & cap batch size to protect upstream Apple API.
	seen := make(map[string]bool, len(bundleIDs))
	cleanIDs := make([]string, 0, len(bundleIDs))
	for _, id := range bundleIDs {
		id = strings.TrimSpace(id)
		if id == "" || seen[id] {
			continue
		}
		seen[id] = true
		cleanIDs = append(cleanIDs, id)
		if len(cleanIDs) >= 80 {
			break
		}
	}

	var missing []string
	result := make(map[string]EnrichedAppInfo, len(cleanIDs))

	s.mu.RLock()
	for _, id := range cleanIDs {
		info := EnrichedAppInfo{BundleID: id}
		if pb, ok := s.playbooksByID[strings.ToLower(id)]; ok {
			pbCopy := pb
			info.Playbook = &pbCopy
		}
		cacheKey := country + ":" + strings.ToLower(id)
		if cached, ok := s.storeCache[cacheKey]; ok && time.Since(cached.FetchedAt) < s.cacheTTL {
			cCopy := cached
			info.Store = &cCopy
		} else {
			missing = append(missing, id)
		}
		result[id] = info
	}
	lookupURL := s.lookupBase
	s.mu.RUnlock()

	if !skipRemoteLookup && len(missing) > 0 && lookupURL != "" {
		fetched := s.fetchItunesBatch(ctx, lookupURL, missing, country)
		now := time.Now().UTC()
		s.mu.Lock()
		for _, id := range missing {
			meta, found := fetched[strings.ToLower(id)]
			if !found {
				meta = AppStoreMeta{
					BundleID:     id,
					FoundInStore: false,
					Delisted:     true,
					FetchedAt:    now,
				}
			} else {
				meta.FetchedAt = now
			}
			s.storeCache[country+":"+strings.ToLower(id)] = meta
			info := result[id]
			mCopy := meta
			info.Store = &mCopy
			result[id] = info
		}
		s.mu.Unlock()
	}

	return result
}

func (s *Service) fetchItunesBatch(ctx context.Context, baseURL string, bundleIDs []string, country string) map[string]AppStoreMeta {
	out := make(map[string]AppStoreMeta, len(bundleIDs))
	// Chunk into groups of 25 to keep URL length safe.
	for start := 0; start < len(bundleIDs); start += 25 {
		end := start + 25
		if end > len(bundleIDs) {
			end = len(bundleIDs)
		}
		chunk := bundleIDs[start:end]
		u := fmt.Sprintf("%s?bundleId=%s&country=%s", baseURL, url.QueryEscape(strings.Join(chunk, ",")), url.QueryEscape(country))
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
		if err != nil {
			continue
		}
		resp, err := s.httpClient.Do(req)
		if err != nil {
			continue
		}
		var payload struct {
			Results []struct {
				BundleID                  string  `json:"bundleId"`
				Version                   string  `json:"version"`
				CurrentVersionReleaseDate string  `json:"currentVersionReleaseDate"`
				SellerName                string  `json:"sellerName"`
				PrimaryGenreName          string  `json:"primaryGenreName"`
				TrackViewURL              string  `json:"trackViewUrl"`
				AverageUserRating         float64 `json:"averageUserRating"`
			} `json:"results"`
		}
		_ = json.NewDecoder(resp.Body).Decode(&payload)
		_ = resp.Body.Close()

		for _, r := range payload.Results {
			if r.BundleID == "" {
				continue
			}
			stale := false
			if t, err := time.Parse(time.RFC3339, r.CurrentVersionReleaseDate); err == nil {
				stale = time.Since(t) > 365*24*time.Hour
			}
			out[strings.ToLower(r.BundleID)] = AppStoreMeta{
				BundleID:      r.BundleID,
				FoundInStore:  true,
				Delisted:      false,
				LatestVersion: r.Version,
				ReleaseDate:   r.CurrentVersionReleaseDate,
				StaleOverYear: stale,
				SellerName:    r.SellerName,
				OfficialGenre: r.PrimaryGenreName,
				TrackViewURL:  r.TrackViewURL,
				AverageRating: r.AverageUserRating,
			}
		}
	}
	return out
}
