#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
kit="${1:-Examples/RuntimeKit}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
"${CC:-cc}" -std=c99 -O2 -Wall -Wextra -Werror -I"$kit" "$kit/ui_pack.c" "$kit/ui_runtime.c" "$kit/ui_pages.c" Scripts/runtime-test.c -o "$tmp/test"
"$tmp/test" "$kit/ui_assets.bin"
"${CC:-cc}" -std=c99 -O2 -Wall -Wextra -Werror -I"$kit" -IScripts/queue-mock "$kit/ui_pack.c" "$kit/ui_runtime.c" "$kit/ui_pages.c" "$kit/ui_task.example.c" Scripts/queue-mock/test.c -o "$tmp/queue"
"$tmp/queue" "$kit/ui_assets.bin"
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror -I"$kit" -c "$kit/link_port.example.c" -o "$tmp/port.o"
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror -I"$kit" -c "$kit/link_receiver.c" -o "$tmp/receiver.o"
