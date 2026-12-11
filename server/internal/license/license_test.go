package license

import "testing"

func TestLicenseIssueActivateVerifyMaxDevicesAndDeactivate(t *testing.T) {
	mgr, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	rec, err := mgr.IssueKey(PlanProLifetime, "user@example.com", 2, 0)
	if err != nil {
		t.Fatal(err)
	}

	r1, err := mgr.Activate(rec.Key, "mac-hash-1")
	if err != nil {
		t.Fatalf("activate device 1 failed: %v", err)
	}
	if !VerifySignedReceipt(r1, mgr.PublicKeyBase64()) {
		t.Fatal("expected Ed25519 receipt verification to pass")
	}

	if _, err := mgr.Activate(rec.Key, "mac-hash-2"); err != nil {
		t.Fatalf("activate device 2 failed: %v", err)
	}
	if _, err := mgr.Activate(rec.Key, "mac-hash-3"); err == nil {
		t.Fatal("expected 3rd device to be rejected by max_devices=2")
	}

	if err := mgr.Deactivate(rec.Key, "mac-hash-1"); err != nil {
		t.Fatal(err)
	}
	if _, err := mgr.Activate(rec.Key, "mac-hash-3"); err != nil {
		t.Fatalf("expected 3rd device to activate after deactivating 1st: %v", err)
	}
}
