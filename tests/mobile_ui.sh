#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
export HOME="$profile" XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache"
export RIFTBOUND_TEST_PROFILE="$profile"
engine=${GODOT:-godot}
"$engine" --headless --import > "$profile/import.log" 2>&1 || { cat "$profile/import.log"; exit 1; }
if grep -E 'SCRIPT ERROR|^ERROR:' "$profile/import.log"; then exit 1; fi
timeout 90 xvfb-run -a "$engine" --accessibility disabled --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy --path . --script res://tests/mobile_ui.gd > "$profile/result.log" 2>&1 || { cat "$profile/result.log"; exit 1; }
cat "$profile/result.log"
grep -q '^PASS mobile UI:' "$profile/result.log"
if grep -E 'SCRIPT ERROR|^ERROR:' "$profile/result.log"; then exit 1; fi
