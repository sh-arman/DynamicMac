#!/bin/sh
# Builds and opens the sandboxed probe app. Usage: ./Probes/build.sh [--no-open]
set -eu
cd "$(dirname "$0")"
app=.build/Probe.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.sh-arman.DynamicMac.Probe</string>
<key>CFBundleExecutable</key><string>Probe</string>
<key>CFBundleName</key><string>DynamicMac Probe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
P
cat > .build/probe.entitlements <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.files.user-selected.read-only</key><true/>
<key>com.apple.security.files.bookmarks.app-scope</key><true/>
</dict></plist>
P
xcrun swiftc -swift-version 6 -target "$(uname -m)-apple-macos14.0" main.swift -o "$app/Contents/MacOS/Probe"
codesign --force --sign - --entitlements .build/probe.entitlements "$app"
[ "${1:-}" = --no-open ] || open "$app"
