package services

import (
	"fmt"
	"time"

	"github.com/nestclean/daemon/internal/store"
)

type PendingResumeTask struct {
	ID              string `json:"id"`
	UDID            string `json:"udid"`
	Kind            string `json:"kind"` // "archive" | "backup"
	TotalItems      int    `json:"total_items"`
	RemainingItems  int    `json:"remaining_items"`
	TargetDirectory string `json:"target_directory"`
	Reason          string `json:"reason"` // "usb_disconnected" | "volume_unmounted"
	UpdatedAt       string `json:"updated_at"`
}

type ResumeQueueManager struct {
	store *store.LocalStore
}

func NewResumeQueueManager(st *store.LocalStore) *ResumeQueueManager {
	return &ResumeQueueManager{store: st}
}

func (rm *ResumeQueueManager) ListPending(udid string) []PendingResumeTask {
	var all []PendingResumeTask
	_, _ = rm.store.LoadJSON("pending-resume-queue.json", &all)
	if udid == "" {
		if all == nil {
			return []PendingResumeTask{}
		}
		return all
	}
	out := make([]PendingResumeTask, 0)
	for _, t := range all {
		if t.UDID == udid {
			out = append(out, t)
		}
	}
	return out
}

func (rm *ResumeQueueManager) SavePending(task PendingResumeTask) (PendingResumeTask, error) {
	if task.ID == "" {
		task.ID = fmt.Sprintf("resume-%d", time.Now().UnixNano())
	}
	task.UpdatedAt = time.Now().UTC().Format(time.RFC3339)

	all := rm.ListPending("")
	replaced := false
	for i := range all {
		if all[i].ID == task.ID {
			all[i] = task
			replaced = true
			break
		}
	}
	if !replaced {
		all = append([]PendingResumeTask{task}, all...)
	}
	if err := rm.store.SaveJSON("pending-resume-queue.json", all); err != nil {
		return PendingResumeTask{}, err
	}
	return task, nil
}

func (rm *ResumeQueueManager) ClearTask(taskID string) (bool, error) {
	all := rm.ListPending("")
	filtered := make([]PendingResumeTask, 0, len(all))
	removed := false
	for _, t := range all {
		if t.ID == taskID {
			removed = true
			continue
		}
		filtered = append(filtered, t)
	}
	if err := rm.store.SaveJSON("pending-resume-queue.json", filtered); err != nil {
		return false, err
	}
	return removed, nil
}
