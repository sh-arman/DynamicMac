#!/bin/sh
# See README.md in this folder. WORK is an empty folder outside the repository.
S=${WORK:?Set WORK to a folder}; V=$(cd "$(dirname "$0")/../public/assets/videos" && pwd)
mkdir -p $S/raw
DEMO_OUT=$S/raw DEMO_STEPS=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") $S/demo/DD/Build/Products/Release/DynamicMac.app/Contents/MacOS/DynamicMac --temporary-data DynamicMac.demo.$RANDOM 2>&1 | grep -E "STEP|^  "
