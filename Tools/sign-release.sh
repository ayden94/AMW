#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
image="AMW-$version-arm64.dmg"
feed=$(mktemp -d "$PWD/.build/feed.XXXXXXXX")
trap 'rm -rf "$feed"' EXIT
cp ".build/$image" "$feed/"
tool=.build/sparkle-2.11.2/bin/generate_appcast
args=(--maximum-deltas 0
      --download-url-prefix "https://github.com/ayden94/AMW/releases/download/v$version/"
      --link "https://github.com/ayden94/AMW/releases/tag/v$version")
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    printf '%s' "${SIGNING_KEY:?Missing AMW release key}" | "$tool" --ed-key-file - "${args[@]}" "$feed"
else
    "$tool" --account io.github.ayden94.AMW.sparkle.v1 "${args[@]}" "$feed"
fi
swift Tools/VerifyFeed.swift "$feed" "$version"
cp "$feed/appcast.xml" .build/appcast.xml
