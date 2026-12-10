package services

import (
	"os"
	"path/filepath"
	"testing"
)

func TestValidatePathForDeletionRejectsDangerousPathsAndSymlinkEscapes(t *testing.T) {
	tmpRoot := t.TempDir()
	allowed := filepath.Join(tmpRoot, "allowed-cache")
	forbidden := filepath.Join(tmpRoot, "precious-docs")
	if err := os.MkdirAll(allowed, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(forbidden, 0o700); err != nil {
		t.Fatal(err)
	}

	// Valid file strictly inside allowed root must pass.
	validFile := filepath.Join(allowed, "stale.log")
	if err := os.WriteFile(validFile, []byte("ok"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := ValidatePathForDeletion(validFile, []string{allowed}); err != nil {
		t.Fatalf("expected valid path to pass, got %v", err)
	}

	// Dangerous literal paths must all be rejected.
	dangerous := []string{
		"",
		"relative/path",
		"/",
		"/System/Library/CoreServices",
		"/bin/sh",
		"/etc/hosts",
		"/Users",
		"/Applications",
		filepath.Join(allowed, "..", "precious-docs"),
		filepath.Join(allowed, "bad\nname"),
		forbidden,
	}
	for _, p := range dangerous {
		if err := ValidatePathForDeletion(p, []string{allowed}); err == nil {
			t.Fatalf("expected dangerous path %q to be rejected", p)
		}
	}

	// Ancestor symlink redirecting allowed/escape -> forbidden must be rejected!
	linkDir := filepath.Join(allowed, "escape")
	if err := os.Symlink(forbidden, linkDir); err != nil {
		t.Fatal(err)
	}
	escapedLeaf := filepath.Join(linkDir, "secret.txt")
	if err := ValidatePathForDeletion(escapedLeaf, []string{allowed}); err == nil {
		t.Fatalf("expected ancestor symlink escape %q to be rejected", escapedLeaf)
	}
}
