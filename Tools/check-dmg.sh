#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
image=".build/AMW-$version-arm64.dmg"
mount=$(mktemp -d)
trap 'rmdir "$mount"' EXIT
hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$image"
trap 'hdiutil detach "$mount" && rmdir "$mount"' EXIT
app="$mount/AMW.app"
widget="$app/Contents/PlugIns/AlbumWidget.appex"
[[ "$(readlink "$mount/Applications")" == /Applications ]]
codesign --verify --strict --deep --verbose "$app"
for bundle in "$app" "$widget"; do
    plist="$bundle/Contents/Info.plist"
    [[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" == "$version" ]]
    executable="$bundle/Contents/MacOS/$(plutil -extract CFBundleExecutable raw "$plist")"
    [[ -x "$executable" && "$(lipo -archs "$executable")" == arm64 ]]
done
echo "AMW $version: verified arm64 app and widget."
