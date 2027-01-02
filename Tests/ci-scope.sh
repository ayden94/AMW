#!/bin/bash
# Construct synthetic PR merges only in a disposable Git repository.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools" "$tmp/Releases" "$tmp/.changeset"
cp Tools/{check-release,version,release-notes}.sh "$tmp/Tools/"
cp .changeset/config.json "$tmp/.changeset/"
ln -s "$root/node_modules" "$tmp/node_modules"
jq '.version = "1.9.0"' package.json > "$tmp/package.json"
cd "$tmp"
git init --quiet -b main
git config user.name 'CI fixture'
git config user.email 'test@example.invalid'
export GITHUB_OUTPUT="$tmp/output"
export PR_ACTION=opened
export PR_COMMITS=1
unset MERGE_SHA
branch=changeset-release/main
printf 'old\n' > Releases/1.9.0.md
printf 'example\n' > README.md
printf '# AMW\n\n## 1.9.0\n\n- old\n' > CHANGELOG.md
printf '%s\n' '---' '"amw": minor' '---' '' 'New controls' > .changeset/controls.md
printf '%s\n' '---' '"amw": patch' '---' '' 'Fix cover' > .changeset/cover.md
git add Tools Releases README.md CHANGELOG.md package.json .changeset
base=$(git commit-tree "$(git write-tree)" -m 'base')
export BASE_SHA="$base"
git update-ref refs/heads/main "$base"

check() {
    local expected=$1
    export GITHUB_HEAD_REF=$2
    export GITHUB_SHA
    local head actual=reject
    head=$(git commit-tree "$(git write-tree)" -p "$BASE_SHA" -m 'PR head')
    GITHUB_SHA=$(git commit-tree "$(git write-tree)" -p "$base" -p "$head" -m 'test merge')
    if [[ "$PR_ACTION" == closed ]]; then
        export MERGE_SHA="$head"
    fi
    : > "$GITHUB_OUTPUT"
    if bash Tools/check-release.sh; then
        actual=$(head -1 "$GITHUB_OUTPUT")
        actual=${actual#kind=}
    fi
    if [[ "$actual" != "$expected" ]]; then
        echo "$PR_ACTION $GITHUB_HEAD_REF: expected $expected, got $actual" >&2
        exit 1
    fi
    if [[ "$actual" == release && "$(tail -1 "$GITHUB_OUTPUT")" != version=1.10.0 ]]; then
        echo "Expected a single 1.10.0 release" >&2
        exit 1
    fi
    unset MERGE_SHA
}

# Multiple pending changesets produce one version and only that version's notes.
node node_modules/@changesets/cli/bin.js version
git add -u
release_tree=$(git write-tree)
notes=$(bash Tools/release-notes.sh)
if [[ "$notes" != *"New controls"* || "$notes" != *"Fix cover"* || "$notes" == *"- old"* ]]; then
    echo "Expected only the two pending changes in the release notes" >&2
    exit 1
fi
check release "$branch"
PR_ACTION=closed check release "$branch"
PR_COMMITS=2 PR_ACTION=closed check reject "$branch"
check reject release/v1.9.0
check reject feat/notes
PR_ACTION=closed check reject feat/notes
git restore --source="$base" --staged -- .changeset/cover.md
check reject "$branch"
git restore --source="$release_tree" --staged -- .changeset
printf 'extra\n' >> CHANGELOG.md
git add CHANGELOG.md
PR_ACTION=closed check reject "$branch"
git restore --source="$release_tree" --staged --worktree -- CHANGELOG.md
printf 'new\n' > README.md
git add README.md
check reject "$branch"
git restore --source="$base" --staged --worktree -- .changeset package.json CHANGELOG.md
check docs docs/help
check reject "$branch"
printf 'next\n' > Releases/1.10.0.md
git add Releases
check reject release/v1.10.0
check reject feat/notes
git restore --source="$base" --staged -- Releases
printf 'code\n' > app.swift
git add app.swift
check code docs/help
git restore --source="$release_tree" --staged --worktree -- .changeset package.json CHANGELOG.md README.md
check reject "$branch"
PR_ACTION=closed check reject "$branch"

# A release already on main must not be attributed to an older documentation PR.
git restore --source="$base" --staged -- app.swift
base=$(git commit-tree "$release_tree" -p "$BASE_SHA" -m 'main includes release')
printf 'later\n' > README.md
git add README.md
check docs docs/older-branch
echo "PR scope checks passed for $root"
