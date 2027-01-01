#!/usr/bin/env bash
set -euo pipefail
tmp_base=${TMPDIR:-/tmp}
if [[ -d /tmp/opencode ]]; then tmp_base=/tmp/opencode; fi
root=$(mktemp -d "$tmp_base/platform-status.XXXXXX")
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/build/release"
python3 - "$root/build/release" <<'PY'
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
names = {
    "windows-x86_64": "Riftbound-Windows-x86_64.zip",
    "windows-x86_32": "Riftbound-Windows-x86_32.zip",
    "windows-arm64": "Riftbound-Windows-arm64.zip",
    "linux-x86_64": "Riftbound-Linux-x86_64.zip",
    "linux-x86_32": "Riftbound-Linux-x86_32.zip",
    "linux-arm64": "Riftbound-Linux-arm64.zip",
    "linux-arm32": "Riftbound-Linux-arm32.zip",
    "macos-universal": "Riftbound-macOS-universal.zip",
    "web": "Riftbound-Web.zip",
    "android-arm64": "unsigned-arm64.apk",
    "android-universal": "unsigned-universal.apk",
    "ios-xcode": "Riftbound-iOS-Xcode.zip",
    "visionos-xcode": "Riftbound-visionOS-Xcode.zip",
}
for name in names.values():
    (root / name).write_bytes(b"export fixture")
for name in ["Riftbound-Android-arm64.apk", "Riftbound-Android-universal.apk"]:
    (root / name).write_bytes(b"signed fixture")
status = {
    "schema": 1,
    "exports": {
        key: {"artifact": value, "package_export": "passed", "runtime_evidence": "not_tested"}
        for key, value in names.items()
    },
    "android_signed_package_validation": "pending",
    "android_15_emulator_install_update": "pending",
    "physical_device_runtime": "not_tested",
}
(root / "platform-verification.json").write_text(json.dumps(status))
PY
GITHUB_STEP_SUMMARY="$root/summary.md" python3 "$(dirname "$0")/../scripts/finalize-platform-status.py" "$root/build/release" > "$root/output.txt"
python3 - "$root/build/release/platform-verification.json" "$root/summary.md" <<'PY'
import json
import pathlib
import sys

status = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert len(status["exports"]) == 13
for target, filename in [("android-arm64", "Riftbound-Android-arm64.apk"), ("android-universal", "Riftbound-Android-universal.apk")]:
    assert status["exports"][target]["artifact"] == filename
    assert status["exports"][target]["runtime_evidence"] == "android_15_emulator_install_update_passed"
assert status["physical_device_runtime"] == "not_tested"
assert "Physical-device runtime" in pathlib.Path(sys.argv[2]).read_text()
PY
grep -q '^## Platform verification evidence$' "$root/output.txt"
echo 'PASS platform verification status'
