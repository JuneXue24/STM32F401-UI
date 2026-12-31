#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then echo "请在 Apple Silicon Mac 原生终端执行"; exit 1; fi
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
mkdir -p dist
exec > >(tee dist/build.log) 2>&1
trap 'echo "未完成，请查看 dist/build.log 第一个 error"' ERR
xcrun swift --version
xcrun swift test -c release
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
xcrun swift run -c release uiresource export "$tmp/assets"
xcrun swift run -c release uiresource verify "$tmp/assets/ui_assets.bin"
cmp Examples/default/ui_assets.bin "$tmp/assets/ui_assets.bin"
xcrun clang -std=c99 -Wall -Wextra -Werror Firmware/ui_pack.c Firmware/host_test.c -o "$tmp/reader"
"$tmp/reader" "$tmp/assets/ui_assets.bin"
xcrun swift run -c release uiresource page Examples/Unlock.uifstudio "$tmp/page"
cmp Examples/Unlock.reference.bin "$tmp/page/ui_assets.bin"
xcrun clang -std=c99 -Wall -Wextra -Werror Firmware/ui_pack.c Firmware/page_test.c -o "$tmp/page-reader"
"$tmp/page-reader" "$tmp/page/ui_assets.bin"
xcrun swift run -c release uiresource page Examples/SmartLock.uifstudio "$tmp/legacy"
xcrun swift run -c release uiresource verify "$tmp/legacy/ui_assets.bin"
xcrun swift run -c release uiresource pages Examples/Door.uifstudio "$tmp/pages"
cmp Examples/Door.reference.bin "$tmp/pages/ui_assets.bin"
xcrun clang -std=c99 -Wall -Wextra -Werror Firmware/ui_pack.c Firmware/studio_test.c -o "$tmp/multi-reader"
"$tmp/multi-reader" "$tmp/pages/ui_assets.bin"
xcrun swift run -c release uiresource compact "$tmp/compact"
cmp Examples/UIF2/ui_assets.bin "$tmp/compact/ui_assets.bin"
xcrun swift run -c release uiresource verify "$tmp/compact/ui_assets.bin"
"$tmp/reader" "$tmp/compact/ui_assets.bin"
xcrun swift run -c release uiresource movie "$tmp/movie"
cmp Examples/XYD/ui_assets.bin "$tmp/movie/ui_assets.bin"
xcrun swift run -c release uiresource movie Examples/XYD.uifstudio "$tmp/saved-movie"
cmp Examples/XYD/ui_assets.bin "$tmp/saved-movie/ui_assets.bin"
bash Scripts/check-player.sh "$tmp/movie/ui_assets.bin"
xcrun swift run -c release uiresource runtime Examples/LiveDoor.uifstudio "$tmp/kit"
for name in ui_display.h ui_pages.h ui_pages.c ui_assets.bin; do
    cmp "Examples/RuntimeKit/$name" "$tmp/kit/$name"
done
bash Scripts/check-runtime.sh "$tmp/kit"
xcrun swift run -c release uiresource runtime Examples/WideDoor.uifstudio "$tmp/wide"
for name in ui_display.h ui_pages.h ui_pages.c ui_assets.bin; do
    cmp "Examples/WideKit/$name" "$tmp/wide/$name"
done
xcrun clang -std=c99 -Wall -Wextra -Werror -I"$tmp/wide" "$tmp/wide/ui_runtime.c" "$tmp/wide/ui_pack.c" "$tmp/wide/ui_pages.c" Scripts/display-test.c -o "$tmp/wide-test"
"$tmp/wide-test" "$tmp/wide/ui_assets.bin"
xcrun swift run -c release uiresource runtime Examples/PageFlow.uifstudio "$tmp/flow"
bash Scripts/check-actions.sh "$tmp/flow"
bash Scripts/check-smartlock.sh "$tmp/flow"
xcrun swift run -c release uiresource runtime Examples/EventFlow.uifstudio "$tmp/events"
cmp "$tmp/flow/ui_assets.bin" "$tmp/events/ui_assets.bin"
bash Scripts/check-smartlock.sh "$tmp/events" events
xcrun swift run -c release uiresource runtime Examples/SmartHome.uifstudio "$tmp/home"
bash Scripts/check-smartlock.sh "$tmp/home" home
xcrun clang -std=c99 -Wall -Wextra -Werror -I"$tmp/kit" -c "$tmp/kit/ui_actions.c" -o "$tmp/empty-actions.o"
bash Scripts/build-mac-arm64.sh
open "dist/UI Font Studio.app"
