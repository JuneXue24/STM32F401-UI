#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror -IFirmware Firmware/ui_pack.c Firmware/ui_player.c Scripts/player-test.c -o "$tmp/player"
"$tmp/player" "${1:-Examples/XYD/ui_assets.bin}" Examples/default/ui_assets.bin
