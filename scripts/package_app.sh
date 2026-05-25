#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/.build/app/TTSMenuBar.app"
INSTALL_DIR="/Users/zhangzhiyu/Applications"
INSTALLED_APP_DIR="$INSTALL_DIR/TTSMenuBar.app"
TEMP_INSTALLED_APP_DIR="$INSTALL_DIR/TTSMenuBar.app.tmp"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

cd "$ROOT_DIR"
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
cp "$ROOT_DIR/.build/release/TTSMenuBar" "$MACOS_DIR/TTSMenuBar"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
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

echo "Installed $INSTALLED_APP_DIR"
