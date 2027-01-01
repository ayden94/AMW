#!/bin/bash
# Real Git trees, without creating commits or changing the checkout's index.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools" "$tmp/Releases"
cp Tools/{check-release,version}.sh "$tmp/Tools/"
cd "$tmp"
git init --quiet
export GITHUB_OUTPUT="$tmp/output"
export PR_ACTION=opened
note=Releases/1.10.0.md
branch=release/v1.10.0
printf 'old\n' > Releases/1.9.0.md
printf 'example\n' > README.md
git add Releases README.md
BASE_SHA=$(git write-tree)
export BASE_SHA

check() {
    local expected=$1
    export GITHUB_HEAD_REF=$2
    export GITHUB_SHA
    GITHUB_SHA=$(git write-tree)
    : > "$GITHUB_OUTPUT"
    if bash Tools/check-release.sh; then
        [[ "$expected" != reject ]]
        [[ "$(head -1 "$GITHUB_OUTPUT")" == "kind=$expected" ]]
    else
        [[ "$expected" == reject ]]
    fi
}

printf 'next\n' > "$note"
git add "$note"
check release "$branch"
check reject release/v1.9.0
check reject feat/notes
printf 'new\n' > README.md
git add README.md
check reject "$branch"
git restore --source="$BASE_SHA" --staged -- "$note"
check docs docs/help
check reject "$branch"
git add Tools/version.sh
check code docs/help
git add "$note"
check reject "$branch"
PR_ACTION=closed MERGED_NOTE="$note" check release "$branch"
PR_ACTION=closed MERGED_NOTE=Releases/1.9.0.md check reject "$branch"
echo "PR scope checks passed for $root"
