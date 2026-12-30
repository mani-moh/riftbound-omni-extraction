#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(git rev-parse --show-toplevel)/build/release"
key=$(mktemp)
trap 'rm -f "$key"' EXIT
printf '%s' "${RIFTBOUND_ANDROID_KEYSTORE:?Missing Android playtest signing key}" | base64 --decode > "$key"
unset RIFTBOUND_ANDROID_KEYSTORE
signer="$ANDROID_HOME/build-tools/35.0.0/apksigner"
apk=Riftbound-Android-universal.apk
"$signer" sign --ks "$key" --ks-key-alias riftbound --ks-pass env:RIFTBOUND_ANDROID_PASSWORD \
  --v4-signing-enabled false --out "$apk" unsigned.apk
"$signer" verify --print-certs "$apk"
unzip -Z1 "$apk" > android-files.txt
for abi in arm64-v8a armeabi-v7a x86 x86_64; do
  grep -Fxq "lib/$abi/libgodot_android.so" android-files.txt
done
rm android-files.txt unsigned.apk
