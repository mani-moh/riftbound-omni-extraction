# Sprint 7.5 • Mobile Controls and Measured Performance

## Player outcome

On touchscreens, the left side of the screen is a visible, dynamic movement pad and the right side remains a camera-look surface. FIRE, JUMP, USE, RELOAD and ADS have large, persistent buttons. MORE separates combat abilities from BAG, MAP, CRAFT, HUB, EXFILS and diagnostics. In portrait, the HUD keeps the objective card, compacts its spacing and moves keyboard-oriented shortcuts into the touch menu. Desktop keyboard/mouse and controller input paths remain unchanged.

## Implementation

- `ui/touch_controls.gd` replaces the fixed 12-button grid with a five-action primary grid, dynamic left-thumb pad, per-finger move/look tracking and a two-tab action drawer. Menu buttons use the existing station/modal event path; diagnostics can be opened and closed from the drawer.
- `ui/hud_ui.gd` keeps the next-objective card visible in portrait, hides the keyboard quick-bar there, and reduces non-reticle HUD refreshes to 30 Hz only when touch controls are active. Desktop HUD state remains on the normal frame cadence; the reticle and expiring toasts continue to update every frame.
- `ui/next_goal_widget.gd` adds compact typography and width for the portrait card.
- `ui/ui_theme.gd` maps Android display safe bounds back into CanvasItem coordinates; HUD and touch controls keep their interactive regions inside the cutout-safe viewport.
- `project.godot` disables touch-to-mouse emulation. Native touch controls and Godot Buttons still receive screen events, while gameplay's left-mouse fire binding no longer sees synthesized taps/drags.
- `systems/interaction_engine.gd` uses squared distance for range and winner-bound rejection before square-root distance scoring. Its existing priority, range and first-winner tie behavior are preserved.
- No save schema, balance values, combat calculations, enemy AI rules or progression rules changed.

## Verification

| Claim | Evidence | Result / limit |
| --- | --- | --- |
| Existing game behavior remains intact | `GODOT="$HOME/.local/bin/godot4.5" tests/run.sh` | **1,172/1,172** mechanics checks; F9 home and raid **38/38**; manufacturing **104/104**. Existing ObjectDB shutdown warning can still appear. |
| Mobile control layout and input work at portrait and landscape logical sizes | `tests/mobile_ui.sh` on Godot 4.5 with Xvfb and the Compatibility renderer | **24/24** checks: primary targets, layout bounds, grouped actions, inventory routing, movement/fire/look input and release, no touch-to-mouse emulation, portrait objective visibility, expanded tall-canvas portrait detection and landscape reflow. This is automated desktop simulation; physical Android traversal remains outstanding. |
| Interaction winner semantics are unchanged | `tests/interaction_checks.gd`, run by the mechanics suite | 243 checks: 240 seeded candidate sets (up to 64 candidates each), inclusive range-edge coverage and safe-area transform mapping at identity and 2× scale. |
| Representative script-loop performance changes materially | `tests/performance.sh` baseline and current checkout, same Godot 4.5 binary, isolated profile, touch HUD enabled, 90 warm-up and 600 measured frames per scene | Home P95 **7.972 → 7.956 ms** (about 0.2%); raid with 18 enemies P95 **12.375 → 12.237 ms** (about 1.1%). Mean: home **6.900 → 6.902 ms**, raid **6.903 → 6.900 ms**. These small differences are within run-to-run noise; no meaningful whole-game speedup is established. |
| Rendered device performance is known | `tests/performance_rendered.sh`, Xvfb at 640×360 using Mesa llvmpipe | Roughly **3.8 FPS home / 4.4 FPS raid** on this software renderer. This is a host software-rendering limit and is not representative of an Android GPU. It cannot establish phone FPS or a GPU optimization gain. |

The “50×” aspiration was not met or claimed. The CPU benchmark does not show a significant end-to-end gain, and no Android device is attached to this workspace. The touch HUD now performs its bulk state refresh at 30 Hz instead of every rendered frame while preserving frame-rate reticle/toast updates; that is a reduction in refresh frequency, not a 50× frame-rate result.

## Remaining validation

- Test on the target phone in both orientations, including display cutouts, system gesture areas, simultaneous move/look/action fingers and modal open/close.
- Measure release-build frame-time percentiles and GPU utilization on the target device in a quiet home scene and an enemy-heavy raid. The Xvfb llvmpipe result must not be used as a phone performance estimate.
- Tune touchscreen dimensions and safe-area margins if the physical device shows clipped or undersized controls. Current layout tests validate viewport bounds but do not emulate Android density or every device cutout.
- Confirm on Android that native Buttons still receive taps after mouse-from-touch emulation is disabled. The project-level setting is expected to preserve native screen-touch events; the automated runner verifies the setting and UI routing but has no physical Android touchscreen.
