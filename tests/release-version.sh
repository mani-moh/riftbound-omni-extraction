#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
check() {
  local result
  result=$(bash scripts/release-version.sh "$1" "$2" "$3")
  [[ $result == "$4" ]] || { echo "Expected $4, got $result" >&2; exit 1; }
}
check 0.11.0 playtest-4ef7d6d75a38 new 0.11.0
check 0.11.0 v0.11.0 new 0.11.1
check 0.11.0 v0.11.9 new 0.11.10
check 0.12.0 v0.11.9 new 0.12.0
check 0.11.0 v0.11.12 rerun 0.11.12
for bad in v0.11 v0.011.3 0.11.3 v0.12.0 v1.0.0; do
  if bash scripts/release-version.sh 0.11.0 "$bad" new; then exit 1; fi
done
echo 'PASS release numbering'
