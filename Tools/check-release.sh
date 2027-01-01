#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
if [[ "$GITHUB_HEAD_REF" == release/* ]]; then
    if [[ "$GITHUB_HEAD_REF" != "release/v$version" ]]; then
        echo "브랜치 이름은 release/v$version 이어야 합니다." >&2
        exit 1
    fi
    expected=$'A\t'"Releases/$version.md"
else
    expected=''
fi
changes=$(git diff --name-status --no-renames "$BASE_SHA" HEAD -- Releases/)
if [[ "$changes" != "$expected" && "${PR_ACTION:-}" != closed ]]; then
    echo '릴리스 PR에만 새 버전의 변경 내역 파일을 하나 추가하세요. 기존 릴리스 파일은 변경할 수 없습니다.' >&2
    exit 1
fi
echo "version=$version" >> "$GITHUB_OUTPUT"
