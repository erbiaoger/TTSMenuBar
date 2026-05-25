#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/.build/app/TTSMenuBar.app"
INSTALL_DIR="/Users/zhangzhiyu/Applications"
INSTALLED_APP_DIR="$INSTALL_DIR/TTSMenuBar.app"
TEMP_INSTALLED_APP_DIR="$INSTALL_DIR/TTSMenuBar.app.tmp"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICON_SOURCE_PNG="$ROOT_DIR/.build/TTSMenuBar-icon.png"
ICONSET_DIR="$ROOT_DIR/.build/TTSMenuBar.iconset"
ICON_FILE_BASENAME="TTSMenuBar"
ICON_FILE_NAME="$ICON_FILE_BASENAME.icns"

cd "$ROOT_DIR"
./scripts/generate_app_icon.swift --output "$ICON_SOURCE_PNG" --size 1024
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$ROOT_DIR/.build/release/TTSMenuBar" "$MACOS_DIR/TTSMenuBar"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
sips -z 16 16 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
sips -z 32 32 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
sips -z 64 64 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -z 256 256 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -z 512 512 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$ICON_SOURCE_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
cp "$ICON_SOURCE_PNG" "$ICONSET_DIR/icon_512x512@2x.png"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/$ICON_FILE_NAME"
./scripts/set_app_file_icon.swift --image "$ICON_SOURCE_PNG" --target "$APP_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>TTSMenuBar</string>
  <key>CFBundleIconFile</key>
  <string>TTSMenuBar</string>
  <key>CFBundleIconName</key>
  <string>TTSMenuBar</string>
  <key>CFBundleIdentifier</key>
  <string>com.local.TTSMenuBar</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>TTSMenuBar</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>TTSMenuBar uses system events to copy selected text when Accessibility selected-text reading is unavailable.</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>TTSMenuBar does not record microphone audio.</string>
</dict>
</plist>
PLIST

echo "Created $APP_DIR"

mkdir -p "$INSTALL_DIR"
rm -rf "$TEMP_INSTALLED_APP_DIR"
cp -R "$APP_DIR" "$TEMP_INSTALLED_APP_DIR"
rm -rf "$INSTALLED_APP_DIR"
mv "$TEMP_INSTALLED_APP_DIR" "$INSTALLED_APP_DIR"
./scripts/set_app_file_icon.swift --image "$ICON_SOURCE_PNG" --target "$INSTALLED_APP_DIR"

echo "Installed $INSTALLED_APP_DIR"
