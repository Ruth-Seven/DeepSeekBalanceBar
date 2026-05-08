#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT_DIR/.build/DeepSeekBalanceBar.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICON_FILE="$ROOT_DIR/.build/DeepSeekBalanceBar.icns"

cd "$ROOT_DIR"
swift build -c release
swift "$ROOT_DIR/Scripts/make_app_icon.swift" "$ICON_FILE"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$ROOT_DIR/.build/release/DeepSeekBalanceBar" "$MACOS_DIR/DeepSeekBalanceBar"
cp "$ICON_FILE" "$RESOURCES_DIR/DeepSeekBalanceBar.icns"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>DeepSeekBalanceBar</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.DeepSeekBalanceBar</string>
    <key>CFBundleName</key>
    <string>DeepSeekBalanceBar</string>
    <key>CFBundleDisplayName</key>
    <string>DeepSeekBalanceBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>DeepSeekBalanceBar</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026</string>
</dict>
</plist>
PLIST

echo "$APP_DIR"
