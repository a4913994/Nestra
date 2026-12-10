#!/usr/bin/env bash
set -euo pipefail

# Release, Developer ID Signing, Apple Notarization & DMG Packaging Script (Step 11 & Step 23)
# Usage:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE="nestclean-notary" \
#   ./scripts/release.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/NestClean.app"
DMG_PATH="$BUILD_DIR/NestClean-0.2.0.dmg"

"$ROOT_DIR/scripts/bundle.sh" release

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  echo "==> Signing helper and app bundle with Hardened Runtime ($SIGN_IDENTITY)..."
  codesign --force --options runtime --timestamp \
    --sign "$SIGN_IDENTITY" \
    "$APP_BUNDLE/Contents/Helpers/nestclean-daemon"
  codesign --force --options runtime --timestamp \
    --entitlements "$ROOT_DIR/scripts/NestClean.entitlements" \
    --sign "$SIGN_IDENTITY" \
    "$APP_BUNDLE"
fi

echo "==> Verifying strict deep signature..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Creating compressed DMG at $DMG_PATH..."
rm -f "$DMG_PATH"
hdiutil create -volname "NestClean" -srcfolder "$APP_BUNDLE" -ov -format UDZO "$DMG_PATH"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Submitting to Apple notarization ($NOTARY_PROFILE)..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG_PATH"
fi

echo "Release artifact ready: $DMG_PATH"
