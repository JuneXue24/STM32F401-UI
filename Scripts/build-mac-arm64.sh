#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then echo '需要 Apple Silicon Mac 原生终端及 Xcode Command Line Tools'; exit 1; fi
swift build -c release --arch arm64 --product UIFontStudio
BIN="$(swift build -c release --arch arm64 --show-bin-path)"
APP="$PWD/dist/UI Font Studio.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/UIFontStudio" "$APP/Contents/MacOS/UIFontStudio"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleExecutable</key><string>UIFontStudio</string>
<key>CFBundleIdentifier</key><string>local.xyd.uifontstudio</string>
<key>CFBundleName</key><string>UI Font Studio</string>
<key>CFBundleDisplayName</key><string>UI 字库生成器</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.26.0</string>
<key>CFBundleVersion</key><string>26</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>UI Font Studio 工程</string>
<key>CFBundleTypeRole</key><string>Editor</string>
<key>LSHandlerRank</key><string>Owner</string>
<key>LSItemContentTypes</key><array><string>local.xyd.uifontstudio.project</string></array>
</dict></array>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>local.xyd.uifontstudio.project</string>
<key>UTTypeConformsTo</key><array><string>public.data</string></array>
<key>UTTypeDescription</key><string>UI Font Studio 工程</string>
<key>UTTypeTagSpecification</key><dict>
<key>public.filename-extension</key><array><string>uifstudio</string></array>
</dict></dict></array>
</dict></plist>
PLIST
mkdir -p "$APP/Contents/Resources/RuntimeFiles"
cp Sources/UIResourceCore/RuntimeFiles/* "$APP/Contents/Resources/RuntimeFiles/"
cp Docs/NOTO-LICENSE.txt "$APP/Contents/Resources/NOTO-LICENSE.txt"
bash Scripts/build-icon.sh "$APP/Contents/Resources/AppIcon.icns"
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --strict "$APP"
/usr/bin/lipo -verify_arch arm64 "$APP/Contents/MacOS/UIFontStudio"
minimum=$(plutil -extract LSMinimumSystemVersion raw "$APP/Contents/Info.plist")
binary_minimum=$(xcrun vtool -show-build "$APP/Contents/MacOS/UIFontStudio" | awk '$1 == "minos" {print $2}')
if [[ "$minimum" != "27.0" || "$binary_minimum" != "$minimum" ]]; then
    echo "最低系统版本不匹配，Info.plist 为 $minimum，Mach-O 为 $binary_minimum" >&2
    exit 1
fi
/usr/bin/file "$APP/Contents/MacOS/UIFontStudio"
echo "构建完成: $APP"
