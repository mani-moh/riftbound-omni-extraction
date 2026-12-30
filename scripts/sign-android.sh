#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(git rev-parse --show-toplevel)/build/release"
key=$(mktemp)
trap 'rm -f "$key"' EXIT
printf '%s' "${RIFTBOUND_ANDROID_KEYSTORE:?Missing Android playtest signing key}" | base64 --decode > "$key"
unset RIFTBOUND_ANDROID_KEYSTORE
tools="$ANDROID_HOME/build-tools/35.0.0"
for variant in universal arm64; do
  apk="Riftbound-Android-$variant.apk"
  "$tools/zipalign" -P 16 -f 4 "unsigned-$variant.apk" aligned.apk
  "$tools/apksigner" sign --ks "$key" --ks-key-alias riftbound --ks-pass env:RIFTBOUND_ANDROID_PASSWORD \
    --v4-signing-enabled false --out "$apk" aligned.apk
  rm aligned.apk "unsigned-$variant.apk"
done
