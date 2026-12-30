#!/usr/bin/env bash
# Exercise Package Manager on a fresh Android 15 virtual device. No signing
# credentials are passed to this step, and no user device is connected.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)/build/release"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
image='system-images;android-35;google_apis;x86_64'
sdkmanager --install 'emulator' "$image" > "$RUNNER_TEMP/android-sdk.log" || { tail -20 "$RUNNER_TEMP/android-sdk.log"; exit 1; }
if [[ ! -w /dev/kvm ]]; then sudo chown "$(id -u)" /dev/kvm; fi
avdmanager create avd -n riftbound -k "$image" -f <<<no
emulator -avd riftbound -no-window -no-snapshot -no-boot-anim -no-audio -gpu swiftshader_indirect -memory 3072 > "$RUNNER_TEMP/emulator.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
if ! timeout 240 bash -c 'adb wait-for-device && until [[ $(adb shell getprop sys.boot_completed | tr -d "\r") == 1 ]]; do sleep 2; done'; then
  tail -50 "$RUNNER_TEMP/emulator.log"
  exit 1
fi
adb shell getprop ro.build.version.release
[[ $(adb shell getprop ro.kernel.qemu | tr -d '\r') == 1 ]] || { echo 'Expected an emulator'; exit 1; }
abis=$(adb shell getprop ro.product.cpu.abilist)
echo "Device ABIs: $abis"
package=com.manimoh.riftbound.playtest
universal=Riftbound-Android-universal.apk
arm=Riftbound-Android-arm64.apk
install_apk() {
  echo "Package Manager: $*"
  if ! adb install --no-streaming "$@"; then
    adb logcat -d -t 500 | grep -E 'PackageManager|PackageInstaller|NativeHelper|INSTALL_FAILED' | tail -40 || true
    return 1
  fi
  adb shell pm path "$package" | grep -F 'base.apk'
}
if [[ ${PREVIOUS_MAIN:-} == 3bb1138186fedda85ca28b1a105dc816440207d0 ]]; then
  # One-time comparison with the exact package reported by a player.
  curl -fsSL --retry 3 "https://github.com/$GITHUB_REPOSITORY/releases/download/playtest-3bb1138186fe/$universal" -o previous.apk
  echo '16bd0a1c958e528083897ad36dc3aec1e2f01da9e56d9de8bdddb39c7244da02  previous.apk' | sha256sum -c -
  if install_apk previous.apk; then
    install_apk -r "$universal"
    adb uninstall "$package"
  else
    echo 'Previous build rejected; testing replacement on a clean device.'
  fi
fi
install_apk "$universal"
install_apk -r "$universal"
if [[ $abis == *arm64-v8a* ]]; then
  adb uninstall "$package"
  install_apk "$arm"
  install_apk -r "$universal"
fi
