#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="build/oMLX Monitor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/module-cache
export MACOSX_DEPLOYMENT_TARGET=13.0
xcrun swift -module-cache-path build/module-cache scripts/make-icon.swift "$app/Contents/Resources/AppIcon.icns"
cp LICENSE NOTICE "$app/Contents/Resources/"
xcrun swiftc -target arm64-apple-macosx13.0 -O -swift-version 5 -module-cache-path build/module-cache Rates.swift Credentials.swift Client.swift ConnectionSettings.swift Appearance.swift main.swift -o "$app/Contents/MacOS/OMLXMonitor"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.omlx.speedmeter</string>
<key>CFBundleExecutable</key><string>OMLXMonitor</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleDisplayName</key><string>oMLX Monitor</string>
<key>CFBundleName</key><string>oMLX Monitor</string>
<key>CFBundleShortVersionString</key><string>1.3.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
