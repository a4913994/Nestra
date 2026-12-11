package api

import (
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/nestclean/server/internal/catalog"
	"github.com/nestclean/server/internal/license"
)

type Server struct {
	catalog    *catalog.Service
	licenses   *license.Manager
	adminToken string
	appVersion string
	mux        *http.ServeMux
}

func NewServer(cat *catalog.Service, lic *license.Manager, adminToken, latestAppVersion string) *Server {
	if latestAppVersion == "" {
		latestAppVersion = "0.2.0"
	}
	s := &Server{
		catalog:    cat,
		licenses:   lic,
		adminToken: adminToken,
		appVersion: latestAppVersion,
		mux:        http.NewServeMux(),
	}
	s.routes()
	return s
}

func (s *Server) Handler() http.Handler {
	return s.mux
}

func (s *Server) routes() {
	s.mux.HandleFunc("/healthz", s.handleHealth)
	s.mux.HandleFunc("/v1/apps/enrich", s.handleAppsEnrich)
	s.mux.HandleFunc("/v1/playbooks", s.handlePlaybooks)
	s.mux.HandleFunc("/v1/releases/latest", s.handleLatestRelease)

	// Commercial license endpoints (Ed25519 offline-verifiable receipts)
	s.mux.HandleFunc("/v1/license/public-key", s.handlePublicKey)
	s.mux.HandleFunc("/v1/license/activate", s.handleLicenseActivate)
	s.mux.HandleFunc("/v1/license/verify", s.handleLicenseVerify)
	s.mux.HandleFunc("/v1/license/deactivate", s.handleLicenseDeactivate)
	s.mux.HandleFunc("/v1/admin/licenses/issue", s.handleAdminIssueLicense)
	s.mux.HandleFunc("/v1/webhooks/payment", s.handlePaymentWebhook)
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"status":     "ok",
		"service":    "nestclean-server",
		"time":       time.Now().UTC().Format(time.RFC3339),
		"public_key": s.licenses.PublicKeyBase64(),
	})
}

func (s *Server) handlePlaybooks(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	writeJSON(w, http.StatusOK, s.catalog.ListPlaybooks())
}

func (s *Server) handleAppsEnrich(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	var req struct {
		BundleIDs        []string `json:"bundle_ids"`
		Country          string   `json:"country"`
		SkipRemoteLookup bool     `json:"skip_remote_lookup"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 256*1024)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid JSON body"})
		return
	}
	enriched := s.catalog.EnrichApps(r.Context(), req.BundleIDs, req.Country, req.SkipRemoteLookup)
	writeJSON(w, http.StatusOK, map[string]any{
		"country": req.Country,
		"apps":    enriched,
	})
}

func (s *Server) handleLatestRelease(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"version":      s.appVersion,
		"published_at": time.Now().UTC().Format(time.RFC3339),
		"notes":        "NestClean 原生 macOS 客户端最新版（支持液态玻璃双栏应用检查器与双源图库）",
	})
}

func (s *Server) handlePublicKey(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{
		"algorithm":  "Ed25519",
		"public_key": s.licenses.PublicKeyBase64(),
	})
}

func (s *Server) handleLicenseActivate(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	var req struct {
		LicenseKey string `json:"license_key"`
		DeviceHash string `json:"device_hash"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16*1024)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request"})
		return
	}
	receipt, err := s.licenses.Activate(req.LicenseKey, req.DeviceHash)
	if err != nil {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, receipt)
}

func (s *Server) handleLicenseVerify(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	var req struct {
		LicenseKey string `json:"license_key"`
		DeviceHash string `json:"device_hash"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16*1024)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request"})
		return
	}
	receipt, err := s.licenses.Verify(req.LicenseKey, req.DeviceHash)
	if err != nil {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, receipt)
}

func (s *Server) handleLicenseDeactivate(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	var req struct {
		LicenseKey string `json:"license_key"`
		DeviceHash string `json:"device_hash"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16*1024)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request"})
		return
	}
	if err := s.licenses.Deactivate(req.LicenseKey, req.DeviceHash); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"deactivated": true})
}

func (s *Server) handleAdminIssueLicense(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	auth := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	if s.adminToken == "" || auth != s.adminToken {
		writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized admin token"})
		return
	}
	var req struct {
		Plan       string `json:"plan"`
		Email      string `json:"email"`
		MaxDevices int    `json:"max_devices"`
		ValidDays  int    `json:"valid_days"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16*1024)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request"})
		return
	}
	rec, err := s.licenses.IssueKey(req.Plan, req.Email, req.MaxDevices, req.ValidDays)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusCreated, rec)
}

// handlePaymentWebhook is a ready-to-wire extension point for Lemon Squeezy / Paddle / Creem / WeChat Pay / Alipay.
func (s *Server) handlePaymentWebhook(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "POST required"})
		return
	}
	writeJSON(w, http.StatusAccepted, map[string]string{
		"status": "accepted",
		"note":   "Verify provider HMAC signature and call licenses.IssueKey(...) here for automated fulfillment.",
	})
}
