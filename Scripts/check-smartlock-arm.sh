#!/bin/bash
set -euo pipefail
kit="${1:?Provide the exported 240x240 runtime directory}"
base="${2:?Provide the STM32F401_SmartDoorLock project directory}"
dir="$base/STM32F4xx_DSP_StdPeriph_Lib_V1.9.0/Libraries"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for file in "$kit"/ui_{pack,runtime,pages,actions}.c "$kit/SmartLock/ui_smartlock.c"; do
    arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -Os -std=c99 -fstack-usage \
        -DSTM32F401xx -DUSE_STDPERIPH_DRIVER -Wall -Werror=implicit-function-declaration \
        -I"$kit" -I"$dir/CMSIS" -I"$dir/CMSIS/Include" -I"$dir/STM32F4xx_StdPeriph_Driver/inc" \
        -c "$file" -o "$tmp/$(basename "$file" .c).o"
done
cd "$tmp"
arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -r -nostdlib ui_*.o -o kit.o
arm-none-eabi-size ui_*.o
arm-none-eabi-nm -u kit.o
