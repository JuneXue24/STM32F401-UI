#!/bin/bash
set -eu
kit="${1:?Provide a generated runtime directory}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for module in ui_pack ui_runtime ui_pages ui_actions; do
    arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -Os -std=c99 -ffreestanding -Wall -Wextra -Werror \
        -fstack-usage -I"$kit" -c "$kit/$module.c" -o "$tmp/$module.o"
done
arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -r -nostdlib "$tmp"/ui_*.o -o "$tmp/kit.o"
arm-none-eabi-size "$tmp"/ui_*.o
arm-none-eabi-nm -u "$tmp/kit.o"
cat "$tmp/ui_actions.su"
