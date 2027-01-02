#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sha=${MERGE_SHA:-$GITHUB_SHA}
# The first parent is the actual base, even if main advanced after the PR opened.
base=$(git rev-parse "$sha^1")
if [[ "$GITHUB_HEAD_REF" == changeset-release/main ]]; then
    # A single generated commit keeps the same base for rebase, squash and merge.
    if [[ "$PR_COMMITS" != 1 ]]; then
        echo "릴리스 PR에는 Changesets가 만든 커밋 하나만 허용됩니다." >&2
        exit 1
    fi
    git clone --quiet --local --no-checkout . "$tmp/expected"
    git -C "$tmp/expected" checkout --quiet --detach "$base"
    ln -s "$PWD/node_modules" "$tmp/expected/node_modules"
    (
        cd "$tmp/expected"
        previous=$(bash Tools/version.sh)
        node node_modules/@changesets/cli/bin.js version
        if [[ "$version" == "$previous" ]]; then
            echo "릴리스 PR에는 새 AMW 버전이 필요합니다." >&2
            exit 1
        fi
        # Compare the entire tree, not just the names of the edited files.
        git diff --exit-code "$sha" --
    )
    bash Tools/release-notes.sh >/dev/null
    kind=release
else
    if [[ "$PR_ACTION" == closed || "$GITHUB_HEAD_REF" == release/* ]]; then
        echo "배포는 changeset-release/main PR에서만 가능합니다." >&2
        exit 1
    fi
    kind=docs
    git diff --no-renames --name-only -z "$base" "$sha" -- > "$tmp/changes"
    while IFS= read -r -d '' file; do
        case "$file" in
            Releases/*)
                echo "이전 릴리스는 수정하지 말고 .changeset/에 변경 내역을 추가하세요." >&2
                exit 1
                ;;
            CHANGELOG.md|package.json)
                # The initial migration adds both files at the last released version.
                if git cat-file -e "$base:package.json" 2>/dev/null; then
                    previous=$(git show "$base:package.json" | jq -er .version)
                    if [[ "$file" == CHANGELOG.md || "$version" != "$previous" ]]; then
                        echo "버전과 CHANGELOG.md는 Changesets가 갱신합니다." >&2
                        exit 1
                    fi
                fi
                kind=code
                ;;
            README.md|LICENSE|LICENSE.md|CONTRIBUTING.md|Docs/*.md|Docs/*.png|Docs/*.jpg|Docs/*.webp|Docs/*.svg)
                ;;
            *) kind=code ;;
        esac
    done < "$tmp/changes"
fi
printf 'kind=%s\nversion=%s\n' "$kind" "$version" >> "$GITHUB_OUTPUT"
echo "AMW $version · $kind"
