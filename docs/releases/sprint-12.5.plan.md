# Sprint 12.5 • Bosses, elites and combat phases

## Player promise and baseline

Read the shape, choose a counter, punish the exposed core and decide whether to risk the chest before extracting. In the released game the lane warning can cross the player harmlessly while overlapping projectiles vanish at their origin. After this change the player can step across the marked boundary, draw shots to a decoy or take cover, then see the earned trophy separately from unbanked loot.

[Early Access v0.12.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.12.0), `0105190`: 29,913/29,913 mechanics, F9 38/38 twice, bills 105/105, 80/80 rendered mobile. Home / raid P95 8.348 / 12.664 ms. Android 15 install and update, exports and public files passed. Keep Godot 4.5 GL Compatibility, schema v2, protected gear, controls, 12 articulated bosses, existing trophy IDs and perk arithmetic. No new campaign, equipment tier or boss roster.

## Evidence and decisions

A disposable headless Main run used a new profile and real boss, manual hazard rows, controlled geometry above terrain and real damage, outcome and reload callbacks. Other rows are inspection. Proposed timings below are tuning defaults.

| Observation | Evidence | Consequence | Decision | Acceptance |
|---|---|---|---|---|
| At 4 m on the centerline of a 28 m warning damage was zero | Reproduced `boss_base.tick_boss`, `BossBehaviors` | Marked zone lies | Oriented rectangle, same half-width/render width, no pulsing boundary | End, side, diagonal and outside checks |
| Projectile with 26 m/s and 4 m to travel vanished at release | Reproduced; velocity ignored | Six named attacks had no ranged travel | Swept projectile motion, finite life, block at static geometry, one hit, bounded targeting | Cross target in one large step vs small steps |
| Pool dealt 22 once then vanished despite 4.5 s duration | Reproduced; vortex pull also unused by inspection | No reason to relocate | Telegraph, active ground zone, limited periodic hits, pull while inside vortex | Enter late, exit, expiry and rate comparisons |
| Disengaging left a warning frozen at 0.1 s after 3 s | Reproduced beyond 85 m | Returning can cause an instant strike | Clear hazards, reset windup and pull back to arena; retain HP and phase | Disengage and return, no damage before fresh warning |
| Lethal hit from full emitted phase 3. Replaying defeat produced 2 chests, 2 counts, 1 trophy after loss and reload | Reproduced `apply_weapon_hit`, world callbacks, GameState | False transition and duplicated payout | Validate live world, boss identity, death and trophy. One chest and count. Preserve defeat trophy on settled loss, contingent contract on extraction only | First kill, duplicate callback, wrong ID, KIA, extract, failed save and reload |
| Boss core radius 0.95 at local (0,3.5,1.32); any hit above 2.8 counts | `boss_base`, `BossBase.tscn`, `raid_world` | Hitting the back rewards a frontal core hit | Core distance check for ordinary direct shots; keep random crit roll and special abilities | Core, shoulder and rear hit samples |
| HUD always shows boss HP, no shield or upcoming move. Difficulty scales HP only. Every attack is sent as melee | `hud_ui`, `_spawn_sector_boss`, `_physics_process` | Hard to react or judge weapon results | Display shield, phase and action cue, scale by existing difficulty, retain armor and mounted damage path; avoid repeated overlapping hits | Live cast, small screen, mounted and lethal-at-exit checks |
| No separate elite designation; hunters have 1.2 HP and 1.1 damage multipliers | `raid_world._spawn_syndicate_hunter_squad` | Veteran threat looks ordinary | Identify existing hunters visibly and on drop, keep stats and cap. No extra automatic credits | Spawn, inspect, die and loot |

## Boss-by-boss counterplay

`Registry.BIOMES` contains 12 bosses with 33 attack slots, 23 distinct IDs. Existing phases begin at 66% and 33% health. Keep those, speed up the rotation each phase, vary density and use a clean break on transition. Preserve the 28-hazard cap. Use a short recovery after changing phases so the player can line up a core hit. Preserve the current damage formulas as a starting point and avoid stacking damage from overlapping members of one volley in one tick.

| Sector boss | Attacks and player response |
|---|---|
| Mecha-Colossus | Leave the targeted mortar splash, strafe between shoulder shots. |
| Neon Leviathan | Step sideways out of the laser lanes, then leave the EMP disc. |
| Ancient Stone Golem | Avoid the boulder impact and move across the thorn fan. |
| Kraken Sub-Mech | Avoid persistent geysers, break tracking torpedoes against cover. |
| Magma Drake | Dodge meteors then escape the spreading breath lanes. |
| Frost Titan | Back out of the cryo radius, sprint against the spiral pull. |
| War Rig Convoy | Sidestep the charge corridor, use distance to split flak. |
| Pharaoh Automaton | Dodge solar lines, resist the sand vortex. Avoid forced screen blackouts. |
| Astral Seraph | Escape the gravity pull before the starfall pattern. |
| Spore Matriarch | Leave toxic ground, face the telegraphed stalker reinforcement. Respect the shared roster limit. |
| Clockwork Dreadnought | Cross gaps in the saw wave, leave the vent radius. |
| Zero-Rift Sovereign | Read the pulse and the ten borrowed attacks in rotation; keep their learned counters. |

Adapt the readable recovery windows of Elden Ring, target prioritization of Destiny, learnable tells of Monster Hunter and floor patterns of Hades. Riftbound has field construction, short extraction timers and touch aiming. The trade-off is bounded local shapes and an arena reset instead of persistent pursuit. Deployed cover can intercept travelling attacks. Area markers describe ground danger; a wall does not shield a player already inside a marked ground blast. Decoys can redirect casts, riding transfers the impact to the rig, and Bullet-Time slows the boss clock. Use sound and words alongside shape and color. Leave boss map tracking opt-in.

## Ownership and accounting

| Context | Legal operations, cost, destination and failure |
|---|---|
| Home / departure | Existing loadout and ammo costs; checkpoint owns banked trophy IDs. No arena state stored. |
| Active | Boss owns phases, casts and hazards. World owns target selection and one chest. Existing player impact and vehicle code own health. XP, trophy and Rift route follow the same world death. |
| Interrupted / retreat | Cancel warnings on retreat, keep HP. Process interruption uses departure recovery. A settled death retains the historical trophy rule and drops unbanked contract work. |
| Settlement / retry | Session freezes credit, XP and outcome once. Show trophy and perk even on loss. Only new carried loot earns haul; no free chest value. Save retry writes the frozen result. |

Worked example: a fresh Colossus defeat grants one kill, 350 base combat XP and +6% max shield from the unique trophy. The 920 listed trophy value is not cash. A single-kill clean run at route and mode factors 1 earns 80 + 15 + 100 = 195 fee credits, plus the 300 first-exit contract if available. A prior banked lore stage additionally enables the 580 cr / 340 base XP / 140 rep boss job. A repeat kill in a new run can roll a new chest; it cannot stack the same perk. Preserve the historical XP multiplier behavior including trophy effects on general XP; broader progression tuning belongs to Sprint 15.

## Sequence and acceptance

1. Test the thin path: lane warning → sidestep or hit → phase break → death → chest → Rift unlock → settle and reload. Add geometry, expiry, overlap and cap cases for every registered move and phase.
2. Implement shared hazard geometry and lifecycle, arena leash, core validation and target selection. Test blocked projectiles, pools, decoys and phase interruption. Keep pre-existing same-tick lethal outcome precedence.
3. Connect the elite label, trophy receipt and readable HUD to actual state. Test loss, duplicate callbacks, failed save and exit. Validate isolated Godot mechanics, F9, manufacturing, rendered sizes and performance within 5% of the prior headless sample. Verify release numbering, public CI, emulator install/update and checksums before Sprint 13. Physical gamepads, real phones, long-session pacing and full difficulty balance require hands-on validation.
