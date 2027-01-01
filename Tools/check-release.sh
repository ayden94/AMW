#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
changes=$(mktemp)
trap 'rm -f "$changes"' EXIT
# Compare the PR's simulated merge to its base. For merged releases, validate
# the PR file from GitHub, not base.sha (which may already equal the merge).
if [[ "$PR_ACTION" == closed ]]; then
    [[ "$MERGED_NOTE" == "Releases/$version.md" ]]
    printf 'A\0%s\0' "$MERGED_NOTE" > "$changes"
else
    git diff --no-renames --name-status -z "$BASE_SHA" "${GITHUB_SHA:-HEAD}" -- > "$changes"
fi
kind=docs
count=0
while IFS= read -r -d '' status && IFS= read -r -d '' file; do
    count=$((count + 1))
    case "$file" in
        Releases/*)
            if [[ "$status" != A || "$file" != "Releases/$version.md" || "$GITHUB_HEAD_REF" != "release/v$version" ]]; then
                echo "릴리스 노트는 release/v$version 브랜치에서 새 버전 파일만 추가할 수 있습니다." >&2
                exit 1
            fi
            kind=release
            ;;
        README.md|LICENSE|LICENSE.md|CONTRIBUTING.md|CHANGELOG.md|Docs/*.md|Docs/*.png|Docs/*.jpg|Docs/*.webp|Docs/*.svg)
            ;;
        *) kind=code ;;
    esac
done < "$changes"
if [[ "$GITHUB_HEAD_REF" == release/* ]]; then
    if [[ "$kind" != release || "$count" != 1 || "$GITHUB_HEAD_REF" != "release/v$version" ]]; then
        echo "버전 PR에는 Releases/$version.md 하나만 추가하세요. 코드 변경은 별도 PR로 먼저 머지하세요." >&2
        exit 1
    fi
elif [[ "$PR_ACTION" == closed ]]; then
    exit 1
fi
printf 'kind=%s\nversion=%s\n' "$kind" "$version" >> "$GITHUB_OUTPUT"
echo "AMW $version · $kind ($count files)"
