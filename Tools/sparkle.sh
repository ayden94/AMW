#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.2
folder=".build/sparkle-$version"
archive="$folder/Sparkle-$version.tar.xz"
checksum=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
mkdir -p "$folder"
if [[ ! -f "$archive" ]]; then
    curl --fail --silent --show-error --location --retry 3 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
        -o "$archive.part"
    mv "$archive.part" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 -c - >&2
tar -xJf "$archive" -C "$folder"
echo "$PWD/$folder"
