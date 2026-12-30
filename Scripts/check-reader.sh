#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
check_reader() {
    "${CC:-cc}" -std=c99 -Wall -Wextra -Werror Firmware/ui_pack.c "Firmware/$1.c" -o "$tmp/$1"
    "$tmp/$1" "$2"
}
check_reader host_test Examples/default/ui_assets.bin
check_reader page_test Examples/Unlock.reference.bin
check_reader studio_test Examples/Door.reference.bin
check_reader host_test Examples/UIF2/ui_assets.bin
