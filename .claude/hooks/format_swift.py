"""Formats a Swift file after Claude edits it. Does nothing where Xcode is not installed."""

import json
import shutil
import subprocess
import sys

path = json.load(sys.stdin).get("tool_input", {}).get("file_path", "")
if path.endswith(".swift") and shutil.which("xcrun"):
    sys.exit(subprocess.run(["xcrun", "swift-format", "format", "--in-place", path]).returncode)
