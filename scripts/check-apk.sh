#!/usr/bin/env bash
# Run on the final, signed file, before exposing it to the package installer.
set -euo pipefail
apk=${1:?Expected signed APK}
variant=${2:?Expected universal or arm64}
tools="${ANDROID_HOME:?}/build-tools/35.0.0"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case "$variant" in
  arm64) abis=(arm64-v8a) ;;
  universal) abis=(arm64-v8a armeabi-v7a x86 x86_64) ;;
  *) exit 2 ;;
esac
unzip -tq "$apk"
"$tools/apksigner" verify --verbose --print-certs "$apk" > "$work/signature"
grep -Fx 'Signer #1 certificate SHA-256 digest: a63a185f38c983797631f07a5a53c53b39707ad1fda25141be95196e7225a72d' "$work/signature"
"$tools/zipalign" -c -P 16 4 "$apk"
"$tools/aapt" dump badging "$apk" > "$work/badging"
grep -F "package: name='com.manimoh.riftbound.playtest' versionCode='${GITHUB_RUN_NUMBER:-1}'" "$work/badging"
if [[ -n ${RIFTBOUND_VERSION:-} ]]; then
  grep -F "versionName='$RIFTBOUND_VERSION'" "$work/badging"
fi
grep '^launchable-activity:'  "$work/badging"
"$tools/aapt" dump xmltree "$apk" AndroidManifest.xml > "$work/manifest"
awk -F'"' '/A: android:authorities\(/ {print $2}' "$work/manifest" > "$work/providers"
if [[ -n $(sort "$work/providers" | uniq -d) ]]; then
  echo 'Duplicate Android provider authority:' >&2
  sort "$work/providers" | uniq -d >&2
  exit 1
fi
grep -Fx 'com.manimoh.riftbound.playtest.fileprovider' "$work/providers"
unzip -Z1 "$apk" > "$work/entries"
awk -F/ '/^lib\/.*\.so$/ {print $2}' "$work/entries" | sort -u > "$work/actual"
printf '%s\n' "${abis[@]}" | sort > "$work/expected"
diff -u "$work/expected" "$work/actual"
for abi in "${abis[@]}"; do
  grep -Fxq "lib/$abi/libgodot_android.so" "$work/entries"
  grep -Fxq "lib/$abi/libc++_shared.so" "$work/entries"
done
unzip -lv "$apk" | awk '$NF ~ /^lib\/.*\.so$/ && $2 != "Stored" {print "Unexpected compressed library:", $NF; bad=1} END {exit bad}'
