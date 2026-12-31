# Sprint 7.6 • Mobile graphics profile and measured raid optimization

## Player-facing result

Hub → Settings adds **PERF: MOBILE**. It turns off environment bloom and primary-sun shadows while retaining the balanced enemy simulation distances. Balanced/Ultra continue to use the full environment preset; the existing Max FPS preset keeps its shorter simulation distance and reduced visual effects. The change is selectable, reversible, and does not alter weapon, enemy, progression, or save-schema rules.

## Implementation

- `WorldKit.apply_performance_tier()` applies the environment settings at world creation and when settings change. Mobile and Max FPS disable environment glow and primary-sun shadows; other tiers restore them. SSAO behavior is explicit for this preset.
- `LodDirector.PRESETS.mobile` uses the same distances as Balanced. Tests compare its classification with Balanced.
- Enemy alert-label presentation and hidden sniper-laser state now skip repeated assignments when their displayed state is already current. These are no-op-write reductions; no AI transition, timer, attack or query cadence changed.
- Project input configuration is in its own `[input_devices]` section. Touch-to-mouse emulation remains disabled so ordinary finger movement/look cannot synthesize left-click fire.

## Measured evidence

| Claim | Evidence | Result / limit |
| --- | --- | --- |
| Mobile profile changes rendering while preserving enemy simulation distances | `tests/run.sh` environment/profile assertions and the `mobile` vs `balanced` LodDirector classification check | **1,177/1,177** mechanics checks pass. Profile toggling restores bloom and sun shadows. F9 remains 38/38 in each world. |
| The selectable profile can reduce cost on a renderer limited by effects/lights | `tests/performance_rendered.sh`, Xvfb 640×360, Godot 4.5, Mesa llvmpipe Compatibility renderer, 20 warm-up and 120 samples per pass, same live scene toggled Balanced → Mobile | Host P95: home **385.5 → 236.7 ms** (38.6% lower); 18-enemy raid **278.8 → 159.3 ms** (42.9% lower). Host mean: home **257.4 → 153.6 ms**; raid **230.9 → 147.4 ms**. This is CPU software rendering on this host, far below useful game speed; it does not predict an Android GPU. |
| Core script-loop performance improved | `tests/performance.sh` before/after runs on this host | **Not established.** Samples varied significantly between runs (including raid P95 around 12–20 ms), so no CPU improvement is claimed for the alert/laser no-op-write changes. |
| Touch UI remains functional with the project input setting | `tests/mobile_ui.sh` | **24/24** mobile UI checks; ordinary movement/look drags, explicit fire-button action, menu routes, orientation and safe-area transform coverage. Physical phone testing remains outstanding. |

The earlier planning estimate for a GPU-bound phone was 1.2–1.8× FPS. The observed llvmpipe effect reduction is evidence that Mobile can matter on an effects/light-bound renderer, but it is not a phone result. On Android, the defensible estimate remains **unknown** until measured on the target device. A GPU-bound device may benefit; a CPU-bound device may show little change. There is no 50× whole-game claim.

## Remaining work and limits

- Measure Balanced and Mobile on the target phone in home and enemy-heavy raid, using a release build and repeated frame-time samples. Record Android/device/GPU, resolution and whether each run is CPU- or GPU-bound.
- Confirm the visual trade-off is acceptable on that display. Mobile intentionally removes bloom and directional shadows.
- The rendered benchmark uses llvmpipe under Xvfb and is a renderer-change check, not a realistic performance target.
- Enemy alert/laser writes are simplified, but the general script benchmark is too noisy to establish their speed impact. Retain only as behavior-identical reductions; investigate deeper AI/LOS changes only with a device profile and behavior tests.
