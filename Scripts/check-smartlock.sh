#!/bin/bash
set -eu
kit="${1:?Provide generated PageFlow runtime path}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for file in Ports/SmartLock/*; do
    cmp "$file" "Sources/UIResourceCore/RuntimeFiles/${file##*/}"
    cmp "$file" "$kit/SmartLock/${file##*/}"
done
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror -O2 -IScripts/smartlock-mock -I"$kit" -I"$kit/SmartLock" \
    "$kit"/ui_{pack,runtime,pages,actions}.c "$kit"/SmartLock/ui_smartlock{,_task}.c Scripts/smartlock-mock/test.c -o "$tmp/test"
if [[ "${2:-}" == events || "${2:-}" == home ]]; then
    "$tmp/test" "$kit/ui_assets.bin" "$2"
else
    "$tmp/test" "$kit/ui_assets.bin"
fi
