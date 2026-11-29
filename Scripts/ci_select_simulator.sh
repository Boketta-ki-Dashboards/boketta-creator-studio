#!/usr/bin/env bash
# Prints the UDID of the newest available iPhone simulator (used by CI and local scripts).
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json, sys, re
data = json.load(sys.stdin)["devices"]
best = None
for runtime, devices in data.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        if d.get("isAvailable") and d["name"].startswith("iPhone"):
            pro = "Pro" in d["name"]
            key = (version, pro, d["name"])
            if best is None or key > best[0]:
                best = (key, d["udid"], d["name"], runtime)
if best is None:
    sys.exit("No iPhone simulator available")
print(best[1])
print(f"Selected {best[2]} ({best[3]})", file=sys.stderr)
'
