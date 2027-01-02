#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(jq -er '.version | strings' package.json)
if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "package.json의 AMW 버전은 X.Y.Z 형식이어야 합니다." >&2
    exit 1
fi
printf '%s\n' "$version"
