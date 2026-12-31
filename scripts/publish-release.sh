#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)/build/release"
sha=$(git rev-parse HEAD)
tag="v${RIFTBOUND_VERSION:?}"
title="Riftbound · Early Access $tag"
repo=${GITHUB_REPOSITORY:-mani-moh/riftbound-omni-extraction}
export GH_REPO="$repo"
current_main() {
  local latest
  latest=$(gh api "repos/$repo/commits/main" --jq .sha) || exit 1
  if [[ $latest != "$sha" ]]; then
    echo 'A newer commit is on main. Skipping stale build.'
    exit 0
  fi
}
current_main
assets=(Riftbound-Windows-{x86_64,x86_32,arm64}.zip
        Riftbound-Linux-{x86_64,x86_32,arm64,arm32}.zip
        Riftbound-macOS-universal.zip Riftbound-Web.zip Riftbound-Android-{universal,arm64}.apk
        Riftbound-{iOS,visionOS}-Xcode.zip)
for file in "${assets[@]}"; do test -s "$file" || { echo "Missing $file"; exit 1; }; done
sha256sum "${assets[@]}" > SHA256SUMS.txt
assets+=(SHA256SUMS.txt)
cat > notes.md <<EOF
**Riftbound: Omni-Extraction · Early Access $tag** · Godot 4.5 · [${sha:0:8}](https://github.com/$repo/commit/$sha)

$(git log -1 --format=%s)

### Choose your download

* **Windows:** Most PCs use **Windows-x86_64.zip**. Extract everything together and open Riftbound.exe. Also available for ARM64 and 32-bit x86. Windows downloads are unsigned.
* **Linux / Steam Deck:** Extract Linux-x86_64.zip, then run \`chmod +x Riftbound\` and \`./Riftbound\`. ARM64, ARM32 and 32-bit x86 builds are also provided.
* **macOS:** Universal ZIP for Apple Silicon and Intel. Ad-hoc signed, not notarized.
* **Android:** Choose **Android-arm64.apk** for most modern phones or the larger **Android-universal.apk** for other devices. Both are standalone, signed builds of the same app. Install just one. Back up saves before updating.
* **Web:** Extract the ZIP and serve the folder via HTTPS or a localhost HTTP server. Open index.html through the server.
* **iPhone / iPad and Vision Pro:** Developer Xcode projects only. Choose your own team and bundle identifier in Xcode on macOS to build and sign. These ZIPs are not installable apps.

The mechanics and F9 suites passed before publication. Exports are not all device-tested. For first steps and save backups see [the playtest guide](https://github.com/$repo/blob/$sha/README.md). SHA256SUMS.txt lists checksums for each platform download.
EOF
if gh release view "$tag" --json isDraft --jq .isDraft > draft-state 2>/dev/null; then
  if [[ $(cat draft-state) == false ]]; then
    [[ $(gh api "repos/$repo/commits/$tag" --jq .sha) == "$sha" ]] || { echo "Version collision: $tag"; exit 1; }
    echo "Already published $tag"
    exit 0
  fi
  gh release edit "$tag" --target "$sha" --title "$title" --notes-file notes.md
else
  gh release create "$tag" --target "$sha" --draft --title "$title" --notes-file notes.md
fi
gh release upload "$tag" --clobber "${assets[@]}"
gh release view "$tag" --json assets --jq '.assets[] | [.name, .size] | @tsv' | sort > uploaded.tsv
for file in "${assets[@]}"; do printf '%s\t%s\n' "$file" "$(stat -c%s "$file")"; done | sort > expected.tsv
diff -u expected.tsv uploaded.tsv
gh api "repos/$repo/releases/$(gh release view "$tag" --json databaseId --jq .databaseId)" \
  --jq '.assets[] | select(.state == "uploaded") | "\(.digest | ltrimstr("sha256:"))  \(.name)"' > uploaded-checksums.txt
test "$(wc -l < uploaded-checksums.txt)" -eq "${#assets[@]}"
sha256sum --check uploaded-checksums.txt
current_main
gh release edit "$tag" --target "$sha" --draft=false --latest
