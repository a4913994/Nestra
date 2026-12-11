package catalog

import (
	"context"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
)

func TestCatalogEnrichMergesPlaybooksAndItunesLookupWithDelistedDetection(t *testing.T) {
	mockApple := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{
			"resultCount": 1,
			"results": [{
				"bundleId": "com.tencent.xin",
				"version": "8.0.85",
				"currentVersionReleaseDate": "2026-12-01T00:00:00Z",
				"sellerName": "Tencent Technology (Shenzhen) Company Limited",
				"primaryGenreName": "Social Networking",
				"averageUserRating": 4.7
			}]
		}`))
	}))
	defer mockApple.Close()

	svc := NewService(filepath.Join("..", "..", "data", "playbooks.json"))
	svc.SetLookupBaseURL(mockApple.URL)

	res := svc.EnrichApps(context.Background(), []string{"com.tencent.xin", "com.delisted.oldapp"}, "cn", false)

	wx := res["com.tencent.xin"]
	if wx.Playbook == nil || wx.Playbook.DataSafety != "local_only" {
		t.Fatalf("expected WeChat playbook with local_only safety, got %+v", wx.Playbook)
	}
	if wx.Store == nil || wx.Store.Delisted || wx.Store.LatestVersion != "8.0.85" {
		t.Fatalf("expected WeChat live store meta 8.0.85, got %+v", wx.Store)
	}

	old := res["com.delisted.oldapp"]
	if old.Store == nil || !old.Store.Delisted {
		t.Fatalf("expected com.delisted.oldapp to be marked delisted=true, got %+v", old.Store)
	}
}
