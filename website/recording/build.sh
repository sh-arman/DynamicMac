#!/bin/sh
# See README.md in this folder. WORK is an empty folder outside the repository.
S=${WORK:?Set WORK to a folder}; V=$(cd "$(dirname "$0")/../public/assets/videos" && pwd)
cd $S/demo
xcodebuild build -project DynamicMac.xcodeproj -scheme DynamicMac -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath DD PRODUCT_BUNDLE_IDENTIFIER=io.github.sh-arman.DynamicMac.demo CODE_SIGN_ENTITLEMENTS= ENABLE_HARDENED_RUNTIME=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=NO 2>&1 | grep -E "error:|BUILD" | sort -u | head -30
