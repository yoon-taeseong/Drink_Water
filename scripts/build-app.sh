#!/bin/bash
# dist/Drinking Water.app을 만든다.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bin=$(swift build -c release --show-bin-path)
app="dist/Drinking Water.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$bin/DrinkingWater" "$app/Contents/MacOS/"
cp -R "$bin/OpenMultitouchSupportXCF.framework" "$app/Contents/Frameworks/"
cp LICENSE THIRD_PARTY_LICENSES.md design/icon/cup/AppIcon.icns "$app/Contents/Resources/"
plutil -lint -s Resources/*.lproj/Localizable.strings
cp -R Resources/*.lproj "$app/Contents/Resources/"
install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/DrinkingWater"

# 기록은 번들 ID별로 저장된다. 바꾸면 기존 기록이 보이지 않는다.
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.yoon-taeseong.DrinkingWater</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ko</string></array>
    <key>CFBundleName</key><string>Drinking Water</string>
    <key>CFBundleExecutable</key><string>DrinkingWater</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$app"
echo "완료: $app"
