#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
versions=()
for note in Releases/*.md; do
    version=${note#Releases/}
    version=${version%.md}
    if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
        [[ ! -s "$note" || -L "$note" ]] || ! awk 'NF { found=1 } END { exit !found }' "$note"; then
        echo "잘못된 릴리스 파일: $note" >&2
        exit 1
    fi
    versions+=("$version")
done
printf '%s\n' "${versions[@]}" | LC_ALL=C sort -t. -k1,1n -k2,2n -k3,3n | tail -1
