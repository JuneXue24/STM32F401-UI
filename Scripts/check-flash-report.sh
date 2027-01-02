#!/bin/bash
# Compare real exports with the CLI report. No device connection is required.
set -euo pipefail
cd "$(dirname "$0")/.."
cli="${1:-.build/release/uiresource}"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
for scope in library page pages runtime movie; do
    sample=Aurora
    if [[ "$scope" == movie ]]; then sample=XYD; fi
    "$cli" flash "Examples/$sample.uifstudio" "$scope" > "$dir/$scope.json"
    if [[ "$scope" != library ]]; then
        "$cli" "$scope" "Examples/$sample.uifstudio" "$dir/$scope"
        "$cli" verify "$dir/$scope/ui_assets.bin"
    fi
done
python3 - "$dir" <<'PY'
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
for file in sorted(root.glob("*.json")):
    data = json.loads(file.read_text())
    report = data["report"]
    assert report["scope"] == file.stem
    for version, key in [("uif1", "rawBytes"), ("uif2", "storedBytes")]:
        layout = data[version]
        size = report["headerAndIndex"] + sum(g[key] for g in report["groups"])
        assert size == layout["bytes"]
        assert layout["pages"] == (size+255)//256
        assert layout["sectors"] == (size+4095)//4096
        assert layout["eraseEndExclusive"] == layout["base"] + layout["sectors"]*4096
    if file.stem != "library":
        folder = root / file.stem
        manifest = json.loads((folder / "ui_assets.json").read_text())
        actual = (folder / "ui_assets.bin").stat().st_size
        assert actual == manifest["totalBytes"] == data["uif"+str(manifest["version"])]["bytes"]
        if manifest["version"] == 2:
            assert manifest["entries"] == report["entries"]
    print(file.stem, report["originalBytes"], report["compressedBytes"], "OK")
PY
