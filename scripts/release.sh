#!/usr/bin/env bash
set -euo pipefail

# Release, Developer ID Signing, Apple Notarization & Commercial Dark-Aurora DMG Packaging Script
# Usage:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE="nestclean-notary" \
#   ./scripts/release.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/NestClean.app"
DMG_PATH="$BUILD_DIR/NestClean-0.2.0.dmg"
RW_DMG="$BUILD_DIR/NestClean-rw.dmg"
STAGE_DIR="$BUILD_DIR/dmg-stage"
BG_PNG="$BUILD_DIR/dmg-bg.png"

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

echo "==> Generating 660x420 @2x Dark Aurora DMG background..."
swift "$ROOT_DIR/scripts/generate_dmg_bg.swift" "$BG_PNG"

echo "==> Staging commercial DMG layout (NestClean.app -> Applications)..."
rm -rf "$STAGE_DIR" "$RW_DMG" "$DMG_PATH"
mkdir -p "$STAGE_DIR/.background"
cp -R "$APP_BUNDLE" "$STAGE_DIR/NestClean.app"
ln -s /Applications "$STAGE_DIR/Applications"
cp "$BG_PNG" "$STAGE_DIR/.background/bg.png"

# Build temporary read-write DMG, configure Finder window geometry (best-effort in GUI session), then compress!
hdiutil create -volname "NestClean" -srcfolder "$STAGE_DIR" -ov -format UDRW "$RW_DMG" >/dev/null
MOUNT_POINT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | awk '/\/Volumes\/NestClean/{print $3; exit}')

if [[ -n "${MOUNT_POINT:-}" && -d "$MOUNT_POINT" ]]; then
  osascript <<EOF >/dev/null 2>&1 || true
tell application "Finder"
  tell disk "NestClean"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {220, 160, 880, 580}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 116
    set background picture of viewOptions to file ".background:bg.png"
    set position of item "NestClean.app" of container window to {176, 210}
    set position of item "Applications" of container window to {484, 210}
    close
    open
    update without registering applications
    delay 0.5
    close
  end tell
end tell
EOF
  sync
  hdiutil detach "$MOUNT_POINT" -quiet || hdiutil detach "$MOUNT_POINT" -force -quiet || true
fi

echo "==> Compressing final DMG at $DMG_PATH..."
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH" >/dev/null
rm -rf "$STAGE_DIR" "$RW_DMG"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Submitting to Apple notarization ($NOTARY_PROFILE)..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG_PATH"
fi

echo "Release artifact ready: $DMG_PATH"
