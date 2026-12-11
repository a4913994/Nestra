# Security Policy

## Local-First Privacy Guarantee

NestClean is built around strict local-first privacy boundaries:

- **Zero Telemetry & Zero Remote Servers**: NestClean has no backend server, no analytics SDK, and no account system.
- **Device Identifiers Stay Local**: iPhone UDIDs, serial numbers, installed app lists, photo libraries, crash reports, and backups never leave your Mac.
- **Optional App Store Lookup**: When you manually click **Check Store / 核对商店**, NestClean queries Apple's public `https://itunes.apple.com/lookup` endpoint directly using only public `bundle_id`s and caches results locally for 24 hours.
- **Safe Local Cleanup & Device Mutations**:
  - Mac cleanup validates paths against a strict 6-layer safety filter (rejecting root, system directories, home root, symlink escapes, and path traversal) and uses `/usr/bin/trash`.
  - Home Screen layout write-back (`setIconState`) automatically creates a raw plist backup and a named layout snapshot before writing.
  - Photo export verifies byte count, SHA-256 checksum, and `CGImageSource` decodability before allowing deletion authorization.

## Supported Versions

Security fixes are provided for the latest release on the `main` branch.

| Version | Supported |
| ------- | --------- |
| `main` / `1.x` | :white_check_mark: |

## Reporting a Vulnerability

If you discover a security vulnerability (for example: path traversal in AFC/HouseArrest/Mac cleaner, unsafe plist parsing, privilege escalation, or unintended data exposure):

1. **Please do not open a public GitHub issue** with exploit details.
2. Use GitHub **Private Vulnerability Reporting** ("Security" tab → "Report a vulnerability") on this repository.
3. Include a clear description, reproduction steps, affected component (`daemon/` or `Sources/`), and suggested impact.

We aim to acknowledge reports within **72 hours** and coordinate a fix and disclosure timeline with you.
