#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
bundle=io.github.ayden94.AMW
dest="$HOME/Applications/AMW.app"
app="$PWD/.build/AMW.app"
widget="$app/Contents/PlugIns/AlbumWidget.appex"
if [[ -e "$dest" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" != "$bundle" ]]; then
    echo "Another application exists at $dest" >&2
    exit 1
fi
if pgrep -x AMW >/dev/null; then
    echo '메뉴 막대의 레코드 아이콘에서 AMW를 종료한 후 다시 실행하세요.' >&2
    exit 1
fi
mkdir -p .build/AMW.iconset "$app/Contents/MacOS" "$app/Contents/Resources" "$widget/Contents/MacOS" "$widget/Contents/Resources"
swift -warnings-as-errors Tools/Icon.swift .build/AMW.iconset
iconutil -c icns .build/AMW.iconset -o "$app/Contents/Resources/AMW.icns"
for target in "$app" "$widget"; do
    cp .build/Standby.png "$target/Contents/Resources/Standby.png"
done
metadata() {
    local file="$1/Contents/Info.plist"
    plutil -create xml1 "$file"
    plutil -insert CFBundleExecutable -string "$2" "$file"
    plutil -insert CFBundleIdentifier -string "$3" "$file"
    plutil -insert CFBundleName -string AMW "$file"
    plutil -insert CFBundleDisplayName -string AMW "$file"
    plutil -insert CFBundlePackageType -string "$4" "$file"
    plutil -insert CFBundleVersion -string '2' "$file"
    plutil -insert CFBundleShortVersionString -string '0.2.0' "$file"
    plutil -insert LSMinimumSystemVersion -string '15.0' "$file"
}
metadata "$app" AMW "$bundle" APPL
metadata "$widget" AlbumWidget "$bundle.AlbumWidget" 'XPC!'
plist="$app/Contents/Info.plist"
plutil -insert LSUIElement -bool true "$plist"
plutil -insert CFBundleIconFile -string AMW.icns "$plist"
plutil -insert NSAppleEventsUsageDescription -string 'AMW가 현재 앨범을 표시하고 재생과 곡 이동을 제어합니다.' "$plist"
plutil -insert CFBundleURLTypes -json '[{"CFBundleURLName":"AMW","CFBundleURLSchemes":["amw-widget"]}]' "$plist"
plutil -insert NSExtension -dictionary "$widget/Contents/Info.plist"
plutil -insert NSExtension.NSExtensionPointIdentifier -string com.apple.widgetkit-extension "$widget/Contents/Info.plist"
flags=(-warnings-as-errors -parse-as-library -target "$(uname -m)-apple-macosx15.0" -O)
swiftc "${flags[@]}" -application-extension -Xlinker -e -Xlinker _NSExtensionMain \
    Sources/{Shared,AlbumWidget}.swift -o "$widget/Contents/MacOS/AlbumWidget"
swiftc "${flags[@]}" Sources/{Shared,AMW,Controls,Hover,Music}.swift -o "$app/Contents/MacOS/AMW"
codesign -fs - --entitlements Widget.entitlements "$widget"
codesign -fs - "$app"
codesign --verify --strict --deep "$app"
mkdir -p "$HOME/Applications"
# macOS can keep the previous extension process alive across an in-place upgrade.
executable="$dest/Contents/PlugIns/AlbumWidget.appex/Contents/MacOS/AlbumWidget"
for pid in $(pgrep -x AlbumWidget || true); do
    if [[ "$(ps -ww -p "$pid" -o comm=)" = "$executable" ]]; then
        kill -TERM "$pid"
    fi
done
ditto "$app" "$dest"
codesign --verify --strict --deep "$dest"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$dest"
pluginkit -a "$dest/Contents/PlugIns/AlbumWidget.appex"
open "$dest"
echo "AMW 설치 완료: $dest"
