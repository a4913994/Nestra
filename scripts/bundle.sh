#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/NestClean.app"
CONFIG="${1:-debug}"

mkdir -p "$BUILD_DIR"

echo "==> [1/4] Building Go daemon (nestclean-daemon)..."
(
  cd "$ROOT_DIR/daemon"
  CGO_ENABLED=0 go build -o "$BUILD_DIR/nestclean-daemon" ./cmd/nestclean-daemon
)

echo "==> [2/4] Building Swift AppKit client ($CONFIG)..."
(
  cd "$ROOT_DIR"
  swift build -c "$CONFIG" --product NestClean
)
SWIFT_BIN="$(cd "$ROOT_DIR" && swift build -c "$CONFIG" --show-bin-path)/NestClean"

echo "==> [3/4] Assembling $APP_BUNDLE (Rex-style Contents/Helpers layout)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Helpers"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$SWIFT_BIN" "$APP_BUNDLE/Contents/MacOS/NestClean"
cp "$BUILD_DIR/nestclean-daemon" "$APP_BUNDLE/Contents/Helpers/nestclean-daemon"
cp "$BUILD_DIR/nestclean-daemon" "$BUILD_DIR/nestclean"
chmod +x "$APP_BUNDLE/Contents/MacOS/NestClean" "$APP_BUNDLE/Contents/Helpers/nestclean-daemon" "$BUILD_DIR/nestclean"

ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>NestClean</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.nestclean.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>NestClean</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.2.0</string>
  <key>CFBundleVersion</key>
  <string>2</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>com.nestclean.url</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>nestclean</string>
      </array>
    </dict>
  </array>
  <key>LSMultipleInstancesProhibited</key>
  <true/>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPhotoLibraryUsageDescription</key>
  <string>NestClean 仅在你确认无损归档并校验原图后，通过本机照片库将对应照片安全移入 30 天「最近删除」，以支持开启 iCloud 照片的 iPhone 同步清理。</string>
  <key>NSLocalNetworkUsageDescription</key>
  <string>NestClean 仅用于本机 Mac 与同一局域网内的 iPhone 伴侣应用之间进行加密清理清单传输。</string>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
    <key>NSAllowsArbitraryLoads</key>
    <true/>
  </dict>
</dict>
</plist>
PLIST

echo "==> [4/4] Signing bundle..."
# Prefer a stable local signing identity (Developer ID / Apple Development / NestClean Local Dev)
# so macOS TCC (Photos privacy permission) persists permanently across rebuilds!
AUTO_SIGN_ID="${SIGN_IDENTITY:-}"
if [[ -z "$AUTO_SIGN_ID" ]]; then
  AUTO_SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application|Apple Development|NestClean Local Dev/ {print $2; exit}' || true)"
fi

if [[ -n "$AUTO_SIGN_ID" ]]; then
  echo "    Using stable signing identity: $AUTO_SIGN_ID (TCC permissions will persist across rebuilds)"
  codesign --force --sign "$AUTO_SIGN_ID" "$APP_BUNDLE/Contents/Helpers/nestclean-daemon"
  codesign --force --sign "$AUTO_SIGN_ID" "$APP_BUNDLE"
else
  echo "    Using ad-hoc signing (tip: run ./scripts/setup_local_codesign.sh once to keep TCC PhotoKit permissions across rebuilds)"
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "Done: $APP_BUNDLE"
