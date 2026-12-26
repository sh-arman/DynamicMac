#!/bin/sh
# Builds, signs and packs a release, then checks the result: Release/make-dmg.sh "DynamicMac Signing"
# Without a name it signs ad hoc, and macOS forgets permissions with each update.
set -eu
cd "$(dirname "$0")/.."
identity=${1:--}
build=$PWD/DerivedData/Release.noindex
rm -rf "$build"

xcodebuild build -quiet -project DynamicMac.xcodeproj -scheme DynamicMac -configuration Release \
    -destination generic/platform=macOS -derivedDataPath "$build"
app=$build/Build/Products/Release/DynamicMac.app
codesign --force --sign "$identity" --options runtime --preserve-metadata=entitlements "$app"

disk=$build/disk
mkdir "$disk"
ditto "$app" "$disk/DynamicMac.app"
ln -s /Applications "$disk/Applications"
cp "Release/How to open.txt" "$disk/"
cp Release/dmg-layout "$disk/.DS_Store"

version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
# The same name in every release, so releases/latest/download/DynamicMac.dmg is always the newest.
dmg=$build/DynamicMac.dmg
hdiutil create -quiet -volname "DynamicMac $version" -srcfolder "$disk" -fs HFS+ -format ULFO "$dmg"
codesign --sign "$identity" --identifier io.github.sh-arman.DynamicMac.dmg "$dmg"

# What people download is what gets checked.
mount=$(mktemp -d)
hdiutil verify -quiet "$dmg"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$dmg"
trap 'hdiutil detach -quiet "$mount"' EXIT
codesign --verify --deep --strict "$mount/DynamicMac.app"
for arch in arm64 x86_64; do lipo "$mount/DynamicMac.app/Contents/MacOS/DynamicMac" -verify_arch $arch; done
[ "$(readlink "$mount/Applications")" = /Applications ]
(cd "$build" && shasum -a 256 DynamicMac.dmg | tee DynamicMac.dmg.sha256)
du -h "$dmg"
