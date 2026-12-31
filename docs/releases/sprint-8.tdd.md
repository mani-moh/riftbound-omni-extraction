# Sprint 8 • Weapons, ammunition and gunfeel

## Player journey

Prepare an AR and shotgun in the Citadel → deploy with visible magazine/reserve amounts → fire → partially reload → swap during a reload → use carried matching ammo → return by extraction or failure. A player can read what is loaded, what reserve is accessible, and how many rounds a shot/reload transfers. Weapon copies keep independent magazines.

## Baseline and constraints

- Authoritative project: Godot 4.5, GDScript 2.0, GL Compatibility.
- Sprint 7.6 baseline before this sprint: **1,177/1,177** mechanics; mobile UI **24/24**.
- Current registry has 24 weapon models. Ammo families remain the existing four: Kinetic, Energy, Shells, and Heavy.
- Preserve all weapon prices, recipe costs/yields, ammo-crate grants, starter and Soulbound protections, weapon stats, save schema v2, and extraction/failure settlement rules.
- One weapon shot spends one round; pellet count and special effects remain consequences of that shot.

## Implementation completed so far

- `EquipmentKit.reload_preview(uid)` is the shared calculation for weapon eligibility, family, attachment-adjusted capacity, loaded amount, accessible reserve and exact transfer. It returns explicit reasons for unavailable weapon, full magazine and empty reserve.
- `EquipmentKit.load_mag(uid)` uses that transfer. In raids it consumes raid reserve first, then exact accessible carried stacks; in the Citadel it consumes stash rounds. It refuses an unavailable/stale transfer and does not debit reserve before validating carried ammunition.
- `Player.start_reload()` uses the shared preview to reject an empty reload and retains the existing timed completion and swap-cancellation behavior.
- Raid HUD now labels **MAG** and **RESERVE** separately. The expedition brief reports each copy’s current and capacity values as well as accessible reserve and family.
- No damage, firing-rate, spread, recoil, economy, crate, recipe, save, or settlement tuning was made. The gunfeel review found no reproducible balance defect in this implementation slice; those values stay unchanged.

## TDD checkpoints

| Stage | Commit / command | Evidence |
| --- | --- | --- |
| RED test checkpoint | `ebfa0a0` — `test: add red ammo-family and exact reload journey coverage` | Against the pre-implementation code, the focused suite called the missing `EquipmentKit.reload_preview()` and failed. Because that uncaught call aborts the fixture, later existing ammo assertions in that RED run also fail from incomplete cleanup; those cascading failures are not independent bug evidence. |
| GREEN implementation | Current working changes; `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/run.sh` | **1,243/1,243** mechanics, including 38/38 F9 home and raid, 104/104 bills, all 24 weapon family mappings plus copy IDs, reload conservation, and partial shotgun/fire/swap cases. |
| Mobile regression | `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` | **24/24** mobile UI checks. No control or touch routing changes in this sprint. |
| Performance sanity | `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance.sh` | Pass. Host raid P95 was 27.197 ms in this run; measurements are noisy and no performance improvement is claimed by Sprint 8. |

## Regression guarantees

| Guarantee | Test | Result |
| --- | --- | --- |
| All 24 model ammo families follow the existing class rule, including copied IDs | `tests/weapons_ammo_checks.gd` | Pass |
| Melee and multitool do not expose reload families | `tests/weapons_ammo_checks.gd` | Pass |
| Preview and commit agree on exact transfer using attachment-adjusted capacity | `tests/weapons_ammo_checks.gd` | Pass |
| Preview counts raid reserve plus rig/backpack stacks and reports no-reserve without mutation | `tests/weapons_ammo_checks.gd` | Pass |
| Same copy’s magazine changes by the exact loaded rounds; accessible sources debit by the same amount | `tests/weapons_ammo_checks.gd` | Pass |
| A shotgun trigger shot consumes one shell, reload can be partial, and weapon swap cancels without debit | `tests/weapons_ammo_checks.gd` | Pass |
| Raid HUD names magazine and reserve explicitly | `tests/weapons_ammo_checks.gd` | Pass |
| Existing duplicate-copy, legacy, extraction/failure, crate, workshop, and starter-protection integration remains green | `tests/mechanics.gd` and existing suites | Pass |

## Known limits

- The automated UI test checks the HUD string state, while a full physical Android combat traversal remains untested on the user’s device.
- This slice centralizes reload preview/commit and improves the ammo readout. It does not perform a broad per-weapon balance pass: no device or reproducible player report established a specific damage/recoil/spread problem to tune safely.
- Godot’s existing ObjectDB shutdown warning may still appear; the test wrapper rejects script errors and the final suite passed.
