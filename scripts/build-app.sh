#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product CapyApp
app="$PWD/dist/Capy.app"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$(swift build -c release --show-bin-path)/CapyApp" "$app/Contents/MacOS/CapyApp"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.capy.memory.demo</string>
  <key>CFBundleName</key><string>Capy</string>
  <key>CFBundleDisplayName</key><string>Capy</string>
  <key>CFBundleExecutable</key><string>CapyApp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
