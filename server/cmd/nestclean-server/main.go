package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"github.com/nestclean/server/internal/api"
	"github.com/nestclean/server/internal/catalog"
	"github.com/nestclean/server/internal/license"
)

func main() {
	if len(os.Args) < 2 {
		runServe(os.Args[1:])
		return
	}
	switch os.Args[1] {
	case "serve":
		runServe(os.Args[2:])
	case "issue-key":
		runIssueKey(os.Args[2:])
	default:
		runServe(os.Args[1:])
	}
}

func runServe(args []string) {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	addr := fs.String("addr", envOr("NESTCLEAN_SERVER_ADDR", ":8787"), "HTTP listen address")
	dataDir := fs.String("data-dir", envOr("NESTCLEAN_DATA_DIR", "./data"), "Persistent state directory (keys, licenses)")
	playbooks := fs.String("playbooks", envOr("NESTCLEAN_PLAYBOOKS", "./data/playbooks.json"), "Path to hot-updatable playbooks.json")
	adminToken := fs.String("admin-token", envOr("NESTCLEAN_ADMIN_TOKEN", ""), "Bearer token for /v1/admin/* endpoints")
	_ = fs.Parse(args)

	licMgr, err := license.NewManager(*dataDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "init license manager: %v\n", err)
		os.Exit(1)
	}
	catSvc := catalog.NewService(*playbooks)
	apiSrv := api.NewServer(catSvc, licMgr, *adminToken, "0.2.0")

	httpSrv := &http.Server{
		Addr:              *addr,
		Handler:           apiSrv.Handler(),
		ReadHeaderTimeout: 5 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	go func() {
		fmt.Fprintf(os.Stderr, "[nestclean-server] listening on %s (data=%s, pubkey=%s)\n", *addr, *dataDir, licMgr.PublicKeyBase64())
		if err := httpSrv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			fmt.Fprintf(os.Stderr, "[nestclean-server] fatal: %v\n", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = httpSrv.Shutdown(shutdownCtx)
}

func runIssueKey(args []string) {
	fs := flag.NewFlagSet("issue-key", flag.ExitOnError)
	dataDir := fs.String("data-dir", envOr("NESTCLEAN_DATA_DIR", "./data"), "Persistent state directory")
	plan := fs.String("plan", license.PlanProLifetime, "Plan tier: pro_lifetime | pro_yearly | trial_7d")
	email := fs.String("email", "", "Customer email")
	maxDevices := fs.Int("max-devices", 2, "Maximum bound Mac devices")
	validDays := fs.Int("valid-days", 0, "Expiration in days (0 = lifetime)")
	_ = fs.Parse(args)

	absDir, _ := filepath.Abs(*dataDir)
	licMgr, err := license.NewManager(absDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "init license manager: %v\n", err)
		os.Exit(1)
	}
	rec, err := licMgr.IssueKey(*plan, *email, *maxDevices, *validDays)
	if err != nil {
		fmt.Fprintf(os.Stderr, "issue key failed: %v\n", err)
		os.Exit(1)
	}
	enc := json.NewEncoder(os.Stdout)
	enc.SetIndent("", "  ")
	_ = enc.Encode(rec)
}

func envOr(k, fallback string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return fallback
}
