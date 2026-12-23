"""Stops shell commands that reset permissions, delete app data, rewrite history or read signing keys."""

import json
import re
import sys

BLOCKED = {
    r"\btccutil\s+reset": "resets the user's privacy permissions",
    r"\brm\b.*(Library/Containers|Application Support)": "deletes app data",
    r"\bgit\s+push\b.*(\s--force(?!-with-lease)|\s-f\b)": "force-pushes",
    r"\bsecurity\s+(find-\w+-password|export|dump-keychain)": "reads the keychain",
}

command = json.load(sys.stdin).get("tool_input", {}).get("command", "")
for pattern, reason in BLOCKED.items():
    if re.search(pattern, command):
        print(f"Blocked: this command {reason}. Ask the owner to run it.", file=sys.stderr)
        sys.exit(2)
