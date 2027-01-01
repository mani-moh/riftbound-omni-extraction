# Sprint 17 • Early Access v0.17.0

[Live audit and design](sprint-17.plan.md) · baseline [Early Access v0.16.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.16.0), `b0c223a` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The audit found no guided first-session path, in-game rebinding, global text scaling, contrast/motion options or touch-layout customization. The HUD objective is hidden on short canvases. Keyboard actions were defined across `project.godot` and code, while controller bindings were added separately during startup. Initial regression coverage held the released mechanics baseline at 30,641 checks and failed 10 new tutorial/profile/control contracts.

The implementation adds:

- stable, data-driven tutorial lesson and Guidebook definitions; a non-modal, skippable six-step first expedition card; pause, skip, replay and save-failure feedback; canonical event observation that never grants gameplay items, XP, credits or contract rewards;
- additive schema-v2 `onboarding_state`, `accessibility` and `control_bindings` fields. Old profiles receive unforced guide state and readable defaults. Unknown future lesson IDs and preference fields survive hydration and resave; malformed known settings normalize within bounds;
- `ControlCatalog` shared by InputMap startup, UI, saved profiles and the Guidebook. Keyboard, mouse, controller button and axis remaps validate before applying; conflicts name the occupied action and offer atomic swaps. Failed writes restore live and saved mappings. Profile switches reset the prior live map, then hydrate saved overrides together so swaps work and rejected conflicts keep defaults;
- Controls & Guide UI with action groups, readable binding names, searchable explanations, restore defaults, text/contrast/reduced-motion/reduced-flash settings and touch scale/opacity/handedness/show controls. The objective and guide are reachable from the phone’s MORE menu;
- a 44-display-pixel minimum for guide actions, responsive touch placement, and shared text-scale application for themed and canvas-drawn UI. Selected/tracked map markers gain a square shape as well as their color. Reduced effects do not alter simulation, combat damage, enemy telegraph timing or extraction holds;
- regression coverage for fresh/legacy/future profiles, tutorial flow, skip/replay/pause, failed-save rollback, all action defaults, collision rejection, atomic swaps, rehydration/profile isolation, accessibility bounds and multiple mobile/responsive layouts.

The final mechanics suite passed **30,695/30,695**, including F9 Home/Raid **38/38** and manufacturing **105/105**. An isolated onboarding smoke passed **50/50**. Rendered mobile/responsive tests passed **128/128**.

## Performance and verification

| Check | Result |
|---|---|
| Mechanics | 30,695/30,695; F9 Home/Raid 38/38; manufacturing 105/105 |
| Onboarding/control isolated checks | 50/50 |
| Mobile and responsive UI | 128/128, including tutorial and guide action sizing, phone shortcuts, text scale and handedness |
| Headless P95 | Home / raid 8.350 / 12.641 ms; v0.16.0 baseline 8.423 / 12.658 ms; within 5% |
| Rendered llvmpipe P95 | Home / raid 109.754 / 115.438 ms; baseline 107.505 / 114.240 ms; within 5% |
| Rendered mobile visuals P95 | Home / raid 51.739 / 50.540 ms; baseline 52.246 / 54.116 ms |
| Release-numbering and diff checks | v0.17.0 from v0.16.0; `git diff --check` passed |

The renderer reported that changing V-Sync is unsupported. The intermittent Godot ObjectDB shutdown leak warning remains. Software-renderer timings are smoke checks, not device benchmarks.

## Compatibility and remaining validation

No save-schema version, equipment identity, ownership, inventory, raid outcome, economy price, extraction timer or progression gate changed. New state is optional in schema v2. Conflict-safe binding hydration prevents profile-to-profile input leakage; unknown future lesson IDs and simple preference fields are retained. No subagents were used.

Physical Android touch ergonomics, physical controller variants, native accessibility-service and screen-reader behavior, localization, and hands-on visual accessibility remain unverified. The guide and options were validated through Godot headless and llvmpipe-rendered regression checks; they are not an accessibility certification.

Large post-release content expansions remain outside Sprint 17. The next roadmap milestone is Sprint 18, Visual Identity, Animation, Audio & Immersion.
