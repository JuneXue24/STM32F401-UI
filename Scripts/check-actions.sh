#!/bin/bash
set -eu
kit="${1:?Provide generated PageFlow runtime path}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for file in Actions.md ui_actions.h ui_actions_impl.inc; do
    cmp "Runtime/$file" "Sources/UIResourceCore/RuntimeFiles/$file"
    cmp "Runtime/$file" "$kit/$file"
done
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror -O2 -I"$kit" "$kit/ui_runtime.c" "$kit/ui_pack.c" "$kit/ui_pages.c" "$kit/ui_actions.c" Scripts/action-test.c -o "$tmp/test"
"$tmp/test" "$kit/ui_assets.bin"
