#!/usr/bin/env bash
set -euo pipefail
repo=${GITHUB_REPOSITORY:?}
sha=$(git rev-parse HEAD)
floor=$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' project.godot)
latest=$(gh api "repos/$repo/releases/latest" --jq .tag_name)
target=$(gh api "repos/$repo/commits/$latest" --jq .sha)
mode=new
if [[ $sha == "$target" ]]; then mode=rerun; fi
version=$(bash scripts/release-version.sh "$floor" "$latest" "$mode")
echo "Early Access v$version ($mode)"
echo "RIFTBOUND_VERSION=$version" >> "${GITHUB_ENV:?}"
