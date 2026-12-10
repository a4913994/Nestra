package store

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"sync"
)

// LocalStore persists NestClean daemon metadata (layout snapshots, backup configs, companion pairings)
// atomically under ~/Library/Application Support/com.nestclean.app/state/.
type LocalStore struct {
	rootDir string
	mu      sync.Mutex
}

func NewLocalStore(rootDir string) *LocalStore {
	if rootDir == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			rootDir = "/tmp/nestclean-state"
		} else {
			rootDir = filepath.Join(home, "Library", "Application Support", "com.nestclean.app", "state")
		}
	}
	return &LocalStore{rootDir: rootDir}
}

func (s *LocalStore) RootDir() string {
	return s.rootDir
}

func (s *LocalStore) SaveJSON(name string, v any) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	if err := os.MkdirAll(s.rootDir, 0o700); err != nil {
		return err
	}
	data, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	target := filepath.Join(s.rootDir, name)
	tmp := target + ".tmp"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, target)
}

func (s *LocalStore) LoadJSON(name string, out any) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	target := filepath.Join(s.rootDir, name)
	data, err := os.ReadFile(target)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return false, nil
		}
		return false, err
	}
	if err := json.Unmarshal(data, out); err != nil {
		return false, err
	}
	return true, nil
}
