# Contributing to NestClean

Thank you for your interest in contributing to **NestClean**! Every bug report, localization polish, new app cleanup playbook, protocol improvement, and pull request helps make iPhone & Mac management safer and more transparent for everyone.

## Development Environment

- **macOS 14.0+** (macOS 26+ recommended for Liquid Glass visual verification)
- **Xcode 16+ / Swift 6.0+**
- **Go 1.21+** (`CGO_ENABLED=0`)
- **Python 3** (for `scripts/verify_ipc_contract.py`)

## Getting Started

```bash
git clone https://github.com/OWNER/NestClean.git
cd NestClean

# Build daemon, verify IPC contract, run Go & Swift test suites
make test

# Assemble and launch NestClean.app locally
make app
open build/NestClean.app
```

## Non-Negotiable Engineering Guardrails

Before submitting a PR, please ensure your changes preserve NestClean's core invariants:

1. **100% Local-First Privacy**: Never introduce telemetry, analytics, third-party servers, or transmission of personal identifiers (UDID, serial numbers, file names, photo metadata).
2. **IPC Contract Parity**: Any new or modified JSON-RPC method or streaming event must update `schema/ipc-contract.json`, `daemon/internal/ipc/`, and `Sources/IPCClient/` together. `make check-ipc` must pass.
3. **Destructive Action Safety**:
   - Device-mutating or destructive actions (`setIconState`, uninstall, restart, profile removal, backup delete) must require explicit user confirmation and preserve rollback backups where applicable.
   - Local Mac cleanup paths must go through the 6-layer path validator in `daemon/internal/services/cleaner.go` and move items via `/usr/bin/trash`.
4. **Live Bilingual i18n**: User-facing strings in `Sources/MacUI` should use `L("中文", "English")` from `Sources/DesignTokens/NestL10n.swift` so live language switching stays seamless.
5. **Idle Resource Discipline**: Avoid unbounded polling timers or active background animations when the window is idle (target `0.0%` settled idle CPU).

## Adding an App to the Local Knowledge Base

One of the easiest and highest-impact ways to contribute is adding real iOS apps to `Sources/DeviceModels/LocalAppKnowledgeBase.swift`:

1. Find the exact `CFBundleIdentifier` (e.g., `com.example.app`).
2. Specify accurate `dataSafety` (`.localOnly`, `.mixed`, or `.cloudSafe`) and `reinstallSafe`.
3. Provide clear, menu-accurate cleanup steps in both Chinese (`playbookStepsZH`) and English (`playbookStepsEN`).
4. Run `make test` to verify everything compiles and passes tests.

## Pull Request Checklist

- [ ] `make test` passes with zero errors and zero new warnings
- [ ] `make check-ipc` passes if any RPC methods/events changed
- [ ] New UI copy supports both `zh-Hans` and `en` via `L(_:, _:)`
- [ ] Privacy and destructive-action guardrails are respected
- [ ] Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`)
