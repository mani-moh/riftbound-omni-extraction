#!/usr/bin/env bash
# Export a committed tree with the official Godot 4.5 templates. No signing secrets here.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
engine=${GODOT:-godot}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
project="$work/project"
out="$PWD/build/release"
mkdir -p "$project" "$work/downloads" "$work/notices"
git archive HEAD | tar -xf - -C "$project"
version=${RIFTBOUND_VERSION:-$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' "$project/project.godot")}
[[ $version =~ ^0\.[0-9]+\.[0-9]+$ ]]
sed -i "s/^config\/version=.*/config\/version=\"$version\"/" "$project/project.godot"
cp LICENSES.txt assets/fonts/OFL.txt "$work/notices/"
for notice in LICENSE COPYRIGHT; do
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/godotengine/godot/4.5-stable/$notice.txt" -o "$work/notices/Godot-$notice.txt"
done

# Use isolated editor settings. Android requires ETC2 import even in an all-procedural game.
export XDG_CONFIG_HOME="$work/config"
mkdir -p "$XDG_CONFIG_HOME/godot"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.5.tres" <<EOF
[gd_resource type="EditorSettings" format=3]
[resource]
export/android/java_sdk_path = "${JAVA_HOME:-}"
export/android/android_sdk_path = "${ANDROID_HOME:-}"
EOF
sed -i '/^\[rendering\]/a textures/vram_compression/import_etc2_astc=true\ntextures/vram_compression/import_s3tc_bptc=true\nrenderer/rendering_method.mobile="gl_compatibility"' "$project/project.godot"

# Keep the editor's saved export paths and credentials out of the release.
index=0
linux_host_smoke="not_run"
web_static_http="not_run"
preset() {
  cat >> "$project/export_presets.cfg" <<EOF
[preset.$index]
name="$1"
platform="$2"
runnable=false
include_filter=""
export_filter="all_resources"
exclude_filter="tests/*,scripts/*"
script_export_mode=2
[preset.$index.options]
$3

EOF
  index=$((index+1))
}
rm -f "$project/export_presets.cfg"
for arch in x86_64 x86_32 arm64; do
  preset "Windows-$arch" 'Windows Desktop' "binary_format/architecture=\"$arch\"
binary_format/embed_pck=false
application/modify_resources=false
debug/export_console_wrapper=0"
done
for arch in x86_64 x86_32 arm64 arm32; do
  preset "Linux-$arch" Linux "binary_format/architecture=\"$arch\"
binary_format/embed_pck=false
debug/export_console_wrapper=0"
done
preset macOS macOS 'binary_format/architecture="universal"
application/bundle_identifier="com.manimoh.riftbound"
codesign/codesign=1'
preset Web Web 'variant/thread_support=false
vram_texture_compression/for_mobile=true
vram_texture_compression/for_desktop=true'
# The 4.5 non-Gradle exporter rewrites both FileProvider and AndroidX Startup
# to the same authority. Let Android's manifest merger create the final APKs.
for variant in universal arm64; do
  other_abis=false
  if [[ $variant == universal ]]; then other_abis=true; fi
  preset "Android-$variant" Android "gradle_build/use_gradle_build=true
gradle_build/compress_native_libraries=false
gradle_build/export_format=0
package/unique_name=\"com.manimoh.riftbound.playtest\"
package/name=\"Riftbound\"
package/signed=false
version/code=${GITHUB_RUN_NUMBER:-1}
version/name=\"$version\"
architectures/armeabi-v7a=$other_abis
architectures/arm64-v8a=true
architectures/x86=$other_abis
architectures/x86_64=$other_abis"
done
for platform in iOS visionOS; do
  # Godot requires a nonempty team during generation. Clear the placeholder
  # below so the project opens with signing unassigned on another developer's Mac.
  preset "$platform" "$platform" 'application/export_project_only=true
application/app_store_team_id="$(RIFTBOUND_TEAM_ID)"
application/bundle_identifier="com.manimoh.riftbound"'
done

run_editor() {
  if ! "$engine" --headless --path "$project" "$@" > "$work/editor.log" 2>&1 || grep -qE 'SCRIPT ERROR:|^ERROR:' "$work/editor.log"; then
    tail -100 "$work/editor.log" >&2
    return 1
  fi
}
run_editor --import
for platform in Android macOS Web iOS visionOS Windows-x86_64 Windows-x86_32 Windows-arm64 Linux-x86_64 Linux-x86_32 Linux-arm64 Linux-arm32; do
  echo "Exporting $platform"
  folder="$work/$platform"
  mkdir "$folder"
  cp "$work/notices/"* "$folder/"
  name="Riftbound-$platform"
  case "$platform" in
    Windows-*)
      run_editor --export-release "$platform" "$folder/Riftbound.exe"
      test -s "$folder/Riftbound.exe" && test -s "$folder/Riftbound.pck" || exit 1
      echo 'Extract all files together. Run Riftbound.exe. This Windows build is unsigned.' > "$folder/START-HERE.txt" ;;
    Linux-*)
      run_editor --export-release "$platform" "$folder/Riftbound"
      test -s "$folder/Riftbound"
      test -s "$folder/Riftbound.pck"
      chmod +x "$folder/Riftbound"
      echo 'Extract all files together. Run chmod +x Riftbound and ./Riftbound.' > "$folder/START-HERE.txt"
      if [[ ${platform#Linux-} == "$(uname -m)" || ( $platform == Linux-arm64 && $(uname -m) == aarch64 ) ]]; then
        HOME="$work/smoke" XDG_DATA_HOME="$work/smoke/data" timeout 45 "$folder/Riftbound" --headless --quit-after 10 > "$work/smoke.log" 2>&1 || { cat "$work/smoke.log"; exit 1; }
        if grep -E '^ERROR:|SCRIPT ERROR:' "$work/smoke.log"; then exit 1; fi
        linux_host_smoke="passed"
      fi ;;
    macOS)
      run_editor --export-release macOS "$folder/Riftbound.app"
      test -s "$folder/Riftbound.app/Contents/Info.plist"
      name=Riftbound-macOS-universal
      echo 'Intel and Apple Silicon. Ad-hoc signed, not notarized.' > "$folder/START-HERE.txt" ;;
    Web)
      run_editor --export-release Web "$folder/index.html"
      for ext in html js wasm pck; do test -s "$folder/index.$ext"; done
      python3 - "$folder" <<'PY'
import http.server
import pathlib
import sys
import threading
import urllib.request

root = pathlib.Path(sys.argv[1]).resolve()
class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(root), **kwargs)
    def log_message(self, *_args):
        pass

server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), QuietHandler)
thread = threading.Thread(target=server.serve_forever, daemon=True)
thread.start()
try:
    base = "http://127.0.0.1:%d/" % server.server_address[1]
    for path in ["index.html", "index.js", "index.wasm", "index.pck"]:
        with urllib.request.urlopen(base + path, timeout=5) as response:
            if response.status != 200 or not response.read(1):
                raise SystemExit("Web static-server smoke failed for " + path)
finally:
    server.shutdown()
    server.server_close()
    thread.join(timeout=2)
print("Web static-server boot assets: OK")
PY
      web_static_http="passed"
      echo 'Serve this directory over HTTP on localhost or HTTPS. Open index.html through the server.' > "$folder/START-HERE.txt" ;;
    iOS|visionOS)
      run_editor --export-release "$platform" "$folder/Riftbound.ipa"
      test -s "$folder/Riftbound.xcodeproj/project.pbxproj"
      test -s "$folder/Riftbound.pck"
      sed -i 's/$(RIFTBOUND_TEAM_ID)/""/g' "$folder/Riftbound.xcodeproj/project.pbxproj"
      sed -i 's/$(RIFTBOUND_TEAM_ID)//g' "$folder/Riftbound/export_options.plist"
      name+="-Xcode"
      echo 'Developer project only. Open Riftbound.xcodeproj in Xcode on a Mac. Choose your signing team and a unique bundle ID before building for a device.' > "$folder/START-HERE.txt" ;;
    Android)
      run_editor --install-android-build-template --export-release Android-universal "$work/downloads/unsigned-universal.apk"
      run_editor --export-release Android-arm64 "$work/downloads/unsigned-arm64.apk"
      for variant in universal arm64; do
        unzip -tq "$work/downloads/unsigned-$variant.apk"
      done
      # Keep Android build intermediates out of all subsequent platform exports.
      rm -rf "$project/android"
      continue ;;
  esac
  (cd "$folder" && zip -qy -r -3 "$work/downloads/$name.zip" .)
  unzip -tq "$work/downloads/$name.zip"
done
mkdir -p "$out"
mv "$work/downloads/"* "$out/"
python3 - "$out" "$linux_host_smoke" "$web_static_http" <<'PY'
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1])
linux_smoke = sys.argv[2]
web_smoke = sys.argv[3]
targets = {
    "windows-x86_64": "Riftbound-Windows-x86_64.zip",
    "windows-x86_32": "Riftbound-Windows-x86_32.zip",
    "windows-arm64": "Riftbound-Windows-arm64.zip",
    "linux-x86_64": "Riftbound-Linux-x86_64.zip",
    "linux-x86_32": "Riftbound-Linux-x86_32.zip",
    "linux-arm64": "Riftbound-Linux-arm64.zip",
    "linux-arm32": "Riftbound-Linux-arm32.zip",
    "macos-universal": "Riftbound-macOS-universal.zip",
    "web": "Riftbound-Web.zip",
    "android-arm64": "Riftbound-Android-arm64.apk",
    "android-universal": "Riftbound-Android-universal.apk",
    "ios-xcode": "Riftbound-iOS-Xcode.zip",
    "visionos-xcode": "Riftbound-visionOS-Xcode.zip",
}
status = {
    "schema": 1,
    "exports": {},
    "android_signed_package_validation": "pending",
    "android_15_emulator_install_update": "pending",
    "physical_device_runtime": "not_tested",
}
for target, filename in targets.items():
    path = out / filename
    if not path.is_file() or path.stat().st_size <= 0:
        raise SystemExit("Missing export for status report: " + filename)
    runtime = "not_tested"
    if target.startswith("linux-") and linux_smoke == "passed" and target == "linux-x86_64":
        runtime = "host_headless_smoke_passed"
    if target == "web" and web_smoke == "passed":
        runtime = "static_http_asset_smoke_passed"
    status["exports"][target] = {"artifact": filename, "package_export": "passed", "runtime_evidence": runtime}
path = out / "platform-verification.json"
path.write_text(json.dumps(status, indent=2, sort_keys=True) + "\n")
print("Wrote machine-readable platform evidence: " + str(path))
PY
