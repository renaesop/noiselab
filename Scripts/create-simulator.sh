#!/bin/bash
# Return only the new device ID on stdout so callers can clean it up safely.
set -euo pipefail
display="${1:-medium}"
# A runtime can be specific to one device family (e.g. iPhone Duo).
# Match a known compatible iPhone Pro model and runtime before creating a
# temporary device. Never reset, shut down or delete an existing simulator.
pair="$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
suffix = {"medium":" Pro","large":" Pro Max"}[sys.argv[1]]
phones = [(int(match[1]), tuple(map(int, runtime.split(".iOS-")[-1].split("-"))),
           d["deviceTypeIdentifier"], runtime)
          for runtime, group in json.load(sys.stdin)["devices"].items()
          if re.search(r"[.]iOS-\d+(?:-\d+)*$", runtime)
          for d in group if (match := re.fullmatch(r"iPhone (\d+)" + suffix, d["name"]))]
if not phones:
    sys.exit("No compatible iPhone Pro simulator is installed")
print(*max(phones)[2:])' "$display")"
read -r model runtime <<< "$pair"
echo "Creating $model on $runtime" >&2
xcrun simctl create "NoiseLab $display" "$model" "$runtime"
