#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 022
mode="${1:-install}"
if [[ "$mode" != install && "$mode" != --dmg && "$mode" != --check ]]; then
    echo "Usage: bash install.sh [--dmg|--check]" >&2
    exit 2
fi
if [[ "$(uname -m)" != arm64 ]]; then
    echo 'AMW는 Apple Silicon 맥에서만 빌드할 수 있습니다.' >&2
    exit 1
fi
version=$(bash Tools/version.sh)
sparkle=$(bash Tools/sparkle.sh)
bundle=io.github.ayden94.AMW
dest="$HOME/Applications/AMW.app"
mkdir -p .build
build=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf "$build"' EXIT
app="$build/AMW.app"
widget="$app/Contents/PlugIns/AlbumWidget.appex"
if [[ "$mode" == install && -e "$dest" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" != "$bundle" ]]; then
    echo "Another application exists at $dest" >&2
    exit 1
fi
if [[ "$mode" == install ]] && pgrep -x AMW >/dev/null; then
    echo 'Finder에서 AMW를 다시 열어 ‘AMW 종료’를 선택한 후 다시 실행하세요.' >&2
    exit 1
fi
mkdir -p "$build/AMW.iconset" "$app/Contents/MacOS" "$app/Contents/Resources" "$widget/Contents/MacOS" "$widget/Contents/Resources"
swift -warnings-as-errors Tools/Icon.swift "$build/AMW.iconset"
iconutil -c icns "$build/AMW.iconset" -o "$app/Contents/Resources/AMW.icns"
cp "$build"/Icon-*.png "$app/Contents/Resources/"
for target in "$app" "$widget"; do
    cp "$build"/Standby-*.png "$target/Contents/Resources/"
done
framework="$app/Contents/Frameworks/Sparkle.framework"
mkdir -p "$app/Contents/Frameworks"
ditto --arch arm64 "$sparkle/Sparkle.framework" "$framework"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
metadata() {
    local file="$1/Contents/Info.plist"
    plutil -create xml1 "$file"
    plutil -insert CFBundleExecutable -string "$2" "$file"
    plutil -insert CFBundleIdentifier -string "$3" "$file"
    plutil -insert CFBundleName -string AMW "$file"
    plutil -insert CFBundleDisplayName -string AMW "$file"
    plutil -insert CFBundlePackageType -string "$4" "$file"
    # Versions 0.1 and 0.2 used build numbers 1 and 2.
    plutil -insert CFBundleVersion -string "$((3 + ${version%%.*})).${version#*.}" "$file"
    plutil -insert CFBundleShortVersionString -string "$version" "$file"
    plutil -insert LSMinimumSystemVersion -string '15.0' "$file"
}
metadata "$app" AMW "$bundle" APPL
metadata "$widget" AlbumWidget "$bundle.AlbumWidget" 'XPC!'
plist="$app/Contents/Info.plist"
plutil -insert LSUIElement -bool true "$plist"
plutil -insert CFBundleIconFile -string AMW.icns "$plist"
plutil -insert SUFeedURL -string https://github.com/ayden94/AMW/releases/latest/download/appcast.xml "$plist"
plutil -insert SUPublicEDKey -string 'RxkJnQJB3dpmYgYe1zJ5VKWHIy7ienmZnOAqNvpMiD0=' "$plist"
plutil -insert SURequireSignedFeed -bool true "$plist"
plutil -insert SURequireFeedBundleIdentifier -bool true "$plist"
plutil -insert SUAllowsPackageUpdates -bool false "$plist"
plutil -insert SUVerifyUpdateBeforeExtraction -bool true "$plist"
plutil -insert SUEnableAutomaticChecks -bool true "$plist"
plutil -insert SUAutomaticallyUpdate -bool false "$plist"
plutil -insert NSAppleEventsUsageDescription -string 'AMW가 현재 앨범을 표시하고 재생과 곡 이동을 제어합니다.' "$plist"
plutil -insert CFBundleURLTypes -json '[{"CFBundleURLName":"AMW","CFBundleURLSchemes":["amw-widget"]}]' "$plist"
plutil -insert NSExtension -dictionary "$widget/Contents/Info.plist"
plutil -insert NSExtension.NSExtensionPointIdentifier -string com.apple.widgetkit-extension "$widget/Contents/Info.plist"
flags=(-warnings-as-errors -parse-as-library -target arm64-apple-macosx15.0 -O)
swiftc "${flags[@]}" -application-extension -Xlinker -e -Xlinker _NSExtensionMain \
    Sources/{Shared,AlbumWidget}.swift -o "$widget/Contents/MacOS/AlbumWidget"
swiftc "${flags[@]}" -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Sources/{Shared,AMW,Controls,Hover,WidgetLocator,Music,MusicAutomation,NowPlaying,Settings,WidgetRecovery}.swift \
    -o "$app/Contents/MacOS/AMW"
if [[ "$mode" == --check ]]; then
    echo "AMW $version: app and widget compiled"
    exit 0
fi
for item in "$framework"/Versions/B/XPCServices/*.xpc "$framework/Versions/B/Updater.app" \
            "$framework/Versions/B/Autoupdate" "$framework"; do
    codesign -fs - --preserve-metadata=identifier,entitlements,flags "$item"
done
codesign -fs - --entitlements Widget.entitlements "$widget"
codesign -fs - "$app"
codesign --verify --strict --deep "$app"
if [[ "$mode" == --dmg ]]; then
    staging="$build/image"
    mkdir "$staging"
    mv "$app" "$staging/AMW.app"
    ln -s /Applications "$staging/Applications"
    hdiutil create -ov -fs HFS+ -format UDZO -volname AMW -srcfolder "$staging" \
        "$PWD/.build/AMW-$version-arm64.dmg"
    exit 0
fi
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
