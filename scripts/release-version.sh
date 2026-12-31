#!/usr/bin/env bash
# Version floor is set at the start of each new Early Access series.
set -euo pipefail
floor=${1:?expected version floor}
latest=${2:?expected latest tag}
mode=${3:?expected new or rerun}
pattern='^0\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ $floor =~ $pattern && ( $mode == new || $mode == rerun ) ]] || exit 2
minor=${BASH_REMATCH[1]}
patch=${BASH_REMATCH[2]}
if [[ $latest =~ ^playtest-[0-9a-f]{12}$ ]]; then
  echo "$floor"
  exit 0
fi
[[ $latest == v* && ${latest#v} =~ $pattern ]] || exit 2
prev_minor=${BASH_REMATCH[1]}
prev_patch=${BASH_REMATCH[2]}
if [[ $mode == rerun ]]; then
  echo "${latest#v}"
elif (( minor > prev_minor || (minor == prev_minor && patch > prev_patch) )); then
  echo "$floor"
elif (( minor == prev_minor )); then
  echo "0.$minor.$((prev_patch+1))"
else
  echo 'Refusing to publish an older Early Access series.' >&2
  exit 1
fi
