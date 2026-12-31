# Sprint 9 • Extraction, tactical navigation and raid rewards

Source: approved continuation brief for `914eeb5`. The active project uses Godot 4.5 stable, GL Compatibility and schema v2. Commands below use `GODOT=/home/ubuntu/.local/bin/godot4.5` and the existing temporary-profile wrappers.

## Regression evidence

| Journey | RED checkpoint | GREEN evidence |
| --- | --- | --- |
| Pack solar materials, deploy to Transit, lose power, operate the breaker outside the zone, resume and reload | `372e996` — 14 failures, including screen USE, hold scaling, offline prompt, busy routes, repeated starts, paid receipt and sale rollback | `ad318c5` — `tests/run.sh` 2,059/2,059. `tests/extraction_checks.gd` packs two Silicon and two Copper, places a panel, checks the 20 W load and verifies remaining home stock after the saved result. |
| Navigate live, including an unlock while the map is open | `296d2f5` — movement and selection failures | `ad318c5` — View, east Back and screen Track through the viewport; the exit matrix checks five route outcomes in each of 12 biomes and both raid modes. |
| Read the map on a phone and select a route | `644d0b0` — portrait Track was 12–13 physical pixels high under expanded canvas scaling | `67c2483` — `tests/mobile_ui.sh` 42/42, including screen-space bounds and legible targets. Inspected Xvfb captures at 1920×1080, 1280×720, 1024×768, 844×390, 390×844, 360×800. |
| Keep full-bag remote cargo, resolve a wreck, die to a boss on completion or abandon, retry a frozen outcome | `644d0b0` adds end-to-end coverage to the initial failures | `tests/run.sh` 2,094/2,094. All four results reloaded. Confirming a cancellation has its own Back path. |
| Choose a preflight route, compare Fast Collapse times, pan and zoom, reopen the map | `74d51ea` — selection missing; headless default viewport too small for wheel test | `73e2caa` — 2,220/2,220. Explicit 1280×720 viewport, 26.09 s Transit at 24 s scale with Fast Collapse. Twelve reopens retained rows and selection; static memory delta around 50–75 KB in these short runs, no long-session leak claim. |
| Run F9 after a fare and restrict sales to this run | `1c74f92`, `b1ce1fc` — fixture credit changes polluted the field ledger; unrelated Chrono-Capacitor could be sold | `951b573` — 2,223/2,223 including F9 home and raid 38/38 each and manufacturing 104/104. The fixture detaches the live session before resetting credits. |

## Contracts and limits

- Four sites share registry base times and bonuses. The preflight plan is one deployment only. The map refreshes at 5 Hz, keeps route buttons across updates and limits grid previews; start rechecks the current run, site, position, funds and power. O opens the exits filter in the same live map. Survey radii are 15 m for vaults and lore, 25 m for resources. Jett reveals vaults across the sector. Travel estimates use walking speed and a direct path.
- Extraction waves advance only with the hold and skip spawning above 37 enemies, allowing a maximum three-unit extraction wave up to 40. Other encounters keep their own rules. A steady terrain-following band marks the zone; the damage overlay takes precedence over waypoint arrows.
- The receipt keeps settlement, optional sale and reference value separate. Sales re-quote stock and FiR against the committed result; a failed write restores balances and quantities. A pending initial outcome is frozen in memory. The durable checkpoint still represents departure until a successful settlement write.
- Tests use synthetic keyboard, mouse, controller and touchscreen events, with some direct state setup and manually advanced simulation ticks. The matrix tests starts, costs, bounds and cancellations, with separate settlement journeys. No physical gamepad or Android gameplay test, exhaustive device coverage, line-coverage percentage or crash-resumable raid is claimed. Godot sometimes reports the pre-existing ObjectDB warning on exit.

## Performance and release gates

`tests/performance.sh` ran with global seed 914009 and the same 600-frame samples on an archived pre-implementation tree (`372e996`) and the final implementation (`951b573`). The Director has a separate randomized event schedule. The last three paired samples, run sequentially in alternating order without other test jobs, gave:

| P95 frame time (ms) | Baseline samples | Sprint 9 samples | Baseline → Sprint 9 median |
| --- | --- | --- | --- |
| Home | 8.049, 8.282, 11.389 | 8.057, 8.124, 8.678 | 8.282 → 8.124 |
| Raid +18 enemies | 13.361, 12.812, 16.998 | 12.690, 13.783, 13.363 | 13.361 → 13.363 |

Both final medians were within the 5% target. Earlier development samples varied substantially: one three-pair comparison before the input changes had medians 8.036 → 11.003 ms home and 13.943 → 18.067 ms raid. These measurements do not establish a general speedup.

`tests/performance_rendered.sh` used Xvfb/Mesa llvmpipe at 640×360. The first run exceeded 180 seconds; with a 360-second timeout and unchanged frame counts all four scenarios completed. P95 ms: home 477.917, Mobile home 251.882, raid 510.551, Mobile raid 321.158. These are software-renderer results. Build/import, script parsing, F9, mechanics, rendered UI, benchmark completion and `git diff --check` passed locally. No GDScript coverage runner is configured. The existing main-branch workflow handles official exports, Android signing, package verification, emulator checks and publication.
