#!/bin/bash
# Saves the named screenshots from a UI test result as JPEGs. Usage: Tools/export-pictures.sh build/Simulator.xcresult <folder>
set -euo pipefail
work=$(mktemp -d); mkdir -p "$2"
xcrun xcresulttool export attachments --path "$1" --output-path "$work" > /dev/null < /dev/null
python3 -I - "$work" <<'P' | while IFS=$'\t' read -r file name; do sips -s format jpeg -s formatOptions 75 -Z 1100 "$work/$file" --out "$2/$name.jpg" > /dev/null; done
import json, sys
for test in json.load(open(sys.argv[1] + "/manifest.json")):
    for item in test["attachments"]:
        name = item["suggestedHumanReadableName"]
        if name.endswith(".png"): print(item["exportedFileName"], name.split("_")[0], sep="\t")
P
rm -rf "$work"; ls "$2"
