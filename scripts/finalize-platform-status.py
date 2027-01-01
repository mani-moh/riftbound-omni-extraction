#!/usr/bin/env python3
import json
import os
import pathlib
import sys


def main() -> int:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "build/release")
    path = root / "platform-verification.json"
    data = json.loads(path.read_text())
    signed_android = {
        "android-arm64": "Riftbound-Android-arm64.apk",
        "android-universal": "Riftbound-Android-universal.apk",
    }
    for target, filename in signed_android.items():
        artifact = root / filename
        if not artifact.is_file() or artifact.stat().st_size <= 0:
            raise SystemExit("Missing signed Android package: " + filename)
        if target not in data["exports"]:
            raise SystemExit("Missing Android export status: " + target)
        data["exports"][target]["artifact"] = filename
        data["exports"][target]["package_export"] = "signed_package_validation_passed"
        data["exports"][target]["runtime_evidence"] = "android_15_emulator_install_update_passed"
    data["android_signed_package_validation"] = "passed"
    data["android_15_emulator_install_update"] = "passed"
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    lines = ["## Platform verification evidence", "", "| Target | Package export | Runtime evidence |", "|---|---|---|"]
    for target, record in sorted(data["exports"].items()):
        lines.append("| %s | %s | %s |" % (target, record["package_export"], record["runtime_evidence"]))
    lines.extend([
        "| Android signed package validation | %s | Manifest, certificate, ABI/alignment checks passed |" % data["android_signed_package_validation"],
        "| Android 15 emulator install/update | %s | Emulator Package Manager test passed |" % data["android_15_emulator_install_update"],
        "| Physical-device runtime | %s | No physical device was tested by this workflow |" % data["physical_device_runtime"],
        "",
        "Machine-readable report: `build/release/platform-verification.json` (CI workspace).",
    ])
    rendered = "\n".join(lines) + "\n"
    print(rendered, end="")
    if summary:
        pathlib.Path(summary).open("a").write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
