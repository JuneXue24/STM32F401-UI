#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:?请指定输出 icns 文件}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
setdir="$tmp/AppIcon.iconset"
mkdir "$setdir"
for size in 16 32 128 256 512; do
    name="icon_${size}x${size}"
    sips -z "$size" "$size" Assets/AppIcon.png --out "$setdir/$name.png" >/dev/null
    sips -z "$((2*size))" "$((2*size))" Assets/AppIcon.png --out "$setdir/$name@2x.png" >/dev/null
done
xcrun swift Scripts/pack-icon.swift "$setdir" "$target"
test -s "$target"
