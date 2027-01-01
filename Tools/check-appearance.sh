#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
scratch=$(mktemp -d "$PWD/.build/appearance.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
app="$scratch/AppearanceTests.app"
mkdir -p "$app/Contents/"{MacOS,Resources} "$scratch/AMW.iconset"
swift -warnings-as-errors Tools/Icon.swift "$scratch/AMW.iconset"
cp "$scratch"/{Icon,Standby}-*.png "$app/Contents/Resources/"
plist="$app/Contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleIdentifier -string io.github.ayden94.AMWAppearanceTests "$plist"
plutil -insert CFBundleExecutable -string AppearanceTests "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
sparkle="$PWD/.build/sparkle-2.11.2"
swiftc -parse-as-library -warnings-as-errors -F "$sparkle" -framework Sparkle \
    -Xlinker -rpath -Xlinker "$sparkle" Sources/{Shared,Settings}.swift Tests/Appearance.swift \
    -o "$app/Contents/MacOS/AppearanceTests"
codesign -fs - "$app"
"$app/Contents/MacOS/AppearanceTests"
codesign --verify --strict --deep "$app"
