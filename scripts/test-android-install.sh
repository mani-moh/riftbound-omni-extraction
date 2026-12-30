#!/usr/bin/env bash
# Exercise Package Manager on a fresh Android 15 virtual device. No signing
# credentials are passed to this step, and no user device is connected.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)/build/release"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
image='system-images;android-35;google_apis;x86_64'
sdkmanager --install 'emulator' "$image" > "$RUNNER_TEMP/android-sdk.log" || { tail -20 "$RUNNER_TEMP/android-sdk.log"; exit 1; }
if [[ ! -w /dev/kvm ]]; then sudo chown "$(id -u)" /dev/kvm; fi
export ANDROID_USER_HOME="$RUNNER_TEMP/android-user"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
mkdir -p "$ANDROID_AVD_HOME"
avd="$ANDROID_AVD_HOME/riftbound.avd"
avdmanager create avd --name riftbound --package "$image" --path "$avd" --device pixel_6 --force <<<no
test -s "$avd/config.ini"
printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$avd" > "$ANDROID_AVD_HOME/riftbound.ini"
emulator -list-avds | grep -Fx riftbound
adb start-server
emulator -avd riftbound -no-window -no-snapshot -no-boot-anim -no-audio -gpu swiftshader_indirect -memory 3072 > "$RUNNER_TEMP/emulator.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
if ! timeout 240 bash -c 'until [[ $(adb shell getprop sys.boot_completed 2>/dev/null | tr -d "\r") == 1 ]]; do kill -0 "$1" || exit 1; sleep 2; done' _ "$pid"; then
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
if [[ ${PREVIOUS_MAIN:-} == 3bb1138186fedda85ca28b1a105dc816440207d0 || ${PREVIOUS_MAIN:-} == 1fe290eb3e265bed04b0f8c340a6c652b18fa791 ]]; then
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
