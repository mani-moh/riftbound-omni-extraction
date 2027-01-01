# Sprint 19 • Early Access v0.19.0

[Live audit and design](sprint-19.plan.md) · baseline [Early Access v0.18.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.18.0), `5f0fddc` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The audit found short steady-state benchmarks (600-frame home and synthetic 18-enemy raid), a 12-map-reopen memory delta that printed without a budget, a sustained-frame hint that was not surfaced, and no long-session cap-pressure soak. Existing release CI exported its target matrix, headless-smoked a host-compatible Linux build and exercised Android 15 package installation/update, but did not present a per-target evidence matrix or physically test runtime performance. The Mobile preset lowers visuals/effect density but retains Balanced simulation range; Max FPS also shortens distant enemy update cadence.

RED coverage reproduced the missing slow-frame hysteresis/profile telemetry contracts. The implementation adds:

- LOD telemetry with smoothed 28 ms slow and 22 ms recovery thresholds, a 1.5-second slow dwell and 3-second healthy recovery dwell. The advisory is diagnostic only and never changes a user setting or gameplay simulation;
- F9 static memory, node/resource counts beside FPS/draw calls, LOD/spatial-grid and VFX-pool usage;
- clear Settings descriptions distinguishing Mobile’s visual/decorative effect reductions from Max FPS’s reduced distant-enemy update frequency; near critical simulation remains full rate;
- standard benchmark environment header, Citadel/raid ready timings, per-scene P50/P95/P99 and steady-window memory/node/resource peaks;
- all-12-biome terrain-build timing samples after steady-state measurements. The last llvmpipe run’s observed terrain build times ranged from **212 ms to 950 ms**, with Sunken Coral Atoll the slowest sample. This is a one-sample smoke measurement, not a device performance claim or an acceptance gate;
- a deterministic ten-simulated-minute active-raid soak at the 40-enemy roster cap, including 19 tactical-map reopenings, decorative effects and 60 static-memory/node/resource checkpoints; the release workflow runs it with a dedicated 15-minute step timeout;
- a release target evidence report in `build/release/platform-verification.json` and GitHub Actions job summary. It records package export, host Linux headless smoke, Web localhost static-asset smoke, Android signed-package checks, Android 15 emulator install/update and physical runtime status separately;
- a Web export smoke that serves `index.html`, JS, WASM and PCK over localhost HTTP. It checks static serving and payload availability; it does not claim browser gameplay;
- regression checks for threshold dwell/clearing, preset identity, F9 memory/node/resource text and cap-pressure soak growth.

The final local mechanics run passed **30,752/30,752**, including F9 Home/Raid **38/38**, manufacturing **105/105** and the bounded 5,000-family armor catalog stress. Mobile/responsive checks passed **128/128**.

## Performance and soak evidence

| Check | Result |
|---|---|
| Headless steady-state P95 | Home / 18-enemy raid 8.285 / 12.680 ms; v0.18.0 baseline 8.241 / 12.437 ms; within 5% |
| Headless resource sample | Home static memory 89.0 MiB stable; raid 104.7 to 104.9 MiB peak; nodes 2,690 to 2,695; resources 157 stable |
| Rendered llvmpipe P95 | Home / 18-enemy raid 108.663 / 112.514 ms; baseline 111.327 / 110.349 ms; within 5% |
| Rendered mobile-visuals P95 | Home / raid 50.104 / 52.262 ms; v0.18.0 baseline 49.218 / 52.941 ms; within 5% |
| Scene ready (same rendered sample) | Citadel 1,221 ms; raid 2,722 ms, including software-renderer startup/ready work |
| 12 biome terrain build samples | 212–950 ms under llvmpipe; Sunken Coral Atoll produced the 950 ms sample |
| Ten-minute active-raid soak | 36,000 physics frames; 40-enemy roster; 19 map reopens; 60 checkpoints; 611.0 s wall time; static memory 103.0 to 107.3 MiB peak; +2 nodes; +0 resources; particles peak 69/192 and ended 7/192; other pools stayed at 0 |
| Harness and release-number checks | The final `tests/performance_soak.sh` run and `tests/platform_status.sh` signed-APK handoff fixture passed; shell/Python syntax, release-version checks and `git diff --check` passed |

The rendered environment was Linux X11, GL Compatibility, llvmpipe at 640×360; changing V-Sync was unsupported. Its absolute timing does not represent a physical handset. The soak’s frame count corresponds to ten minutes at 60 Hz simulation; wall time was 611.0 seconds. The soak warned about the known intermittent Godot ObjectDB shutdown leak, but reported bounded node/resource growth.

## Platform verification scope and remaining limits

The release workflow now emits machine-readable status per target. Expected CI distinctions are:

| Target/evidence | CI evidence type |
|---|---|
| Windows x86_64/x86_32/ARM64; Linux x86_64/x86_32/ARM64/ARM32; macOS universal; Web; Android universal/ARM64; iOS Xcode; visionOS Xcode | Export/package checked |
| Linux runner-compatible artifact | Headless quit smoke when host architecture matches |
| Web | Static HTTP asset-serving smoke, not interactive browser runtime |
| Android universal/ARM64 | Certificate, manifest, ABI/alignment check and Android 15 emulator install/update |
| Physical Windows/macOS/Linux handheld/Android/iOS/visionOS runtime | Not tested by GitHub Actions unless separately recorded on hardware |

No physical-device frame, thermal, battery, audio, touch, controller or browser-compatibility result is claimed. `platform-verification.json` is generated in the CI workspace and summarized in the workflow run; it is not added as another public release asset. The existing 14 downloadable release files remain unchanged.

No gameplay rules, save schema, gear, economy, inventory, enemy sensing, extraction timing or progression changed. The next and final roadmap milestone is Sprint 20, Final Balance, Stability & Release Certification. Post-release content expansions remain separate.
