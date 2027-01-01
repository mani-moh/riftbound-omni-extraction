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
timeout 90 "$engine" --headless --script res://tests/performance_benchmark.gd > "$profile/result.log" 2>&1 || { cat "$profile/result.log"; exit 1; }
cat "$profile/result.log"
grep -q '^PERF ENV ' "$profile/result.log"
grep -q '^PERF ready_citadel_ms=' "$profile/result.log"
grep -q '^PERF ready_raid_ms=' "$profile/result.log"
[ "$(grep -c '^PERF terrain_' "$profile/result.log")" -eq 12 ]
grep -q '^PERF home ' "$profile/result.log"
grep -q '^PERF raid_18_enemies ' "$profile/result.log"
grep -q '^PASS performance benchmark$' "$profile/result.log"
if grep -E 'SCRIPT ERROR|^ERROR:' "$profile/result.log"; then exit 1; fi
