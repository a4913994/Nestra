#!/usr/bin/env python3
"""Verifies that Go daemon handlers and Swift IPCClient stay strictly aligned with schema/ipc-contract.json (T2)."""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCHEMA = json.loads((ROOT / "schema/ipc-contract.json").read_text(encoding="utf-8"))

go_files = list((ROOT / "daemon/internal").rglob("*.go"))
go_text = "\n".join(p.read_text(encoding="utf-8") for p in go_files if not p.name.endswith("_test.go"))

swift_files = list((ROOT / "Sources/IPCClient").rglob("*.swift"))
swift_text = "\n".join(p.read_text(encoding="utf-8") for p in swift_files)

errors = []

# 1. Verify schema_version matches both Go and Swift constants.
expected_ver = SCHEMA["schema_version"]
if f'ProtocolVersion = "{expected_ver}"' not in go_text:
    errors.append(f"Go ProtocolVersion does not match schema_version {expected_ver}")
if f'expectedProtocolVersion = "{expected_ver}"' not in swift_text:
    errors.append(f"Swift expectedProtocolVersion does not match schema_version {expected_ver}")

# 2. Verify every declared request method is registered in Go AND referenced in Swift IPCClient.
for method in SCHEMA["requests"]:
    if f'Register("{method}"' not in go_text:
        errors.append(f"Go daemon missing Register(\"{method}\")")
    if f'"{method}"' not in swift_text:
        errors.append(f"Swift IPCClient missing method \"{method}\"")

# 3. Verify no undeclared Go Register(...) methods drifted outside the schema.
registered_go = set(re.findall(r'Register\("([^"]+)"', go_text))
undeclared_go = sorted(registered_go - set(SCHEMA["requests"]))
if undeclared_go:
    errors.append(f"Go registers methods missing from schema/ipc-contract.json: {undeclared_go}")

# 4. Verify declared events exist in Go Publish(...)
for ev in SCHEMA["events"]:
    if f'Publish("{ev}"' not in go_text:
        errors.append(f"Go daemon missing Publish(\"{ev}\")")

if errors:
    print("IPC CONTRACT DRIFT DETECTED:", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    sys.exit(1)

print(f"IPC contract verified: v{expected_ver} ({len(SCHEMA['requests'])} requests, {len(SCHEMA['events'])} events)")
