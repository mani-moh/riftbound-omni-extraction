# Sprint 13.5 • Dynamic events, world simulation and raid objectives

## Player promise

A quiet salvage run and a noisy vault push through the same sector should generate different opportunities. Decide whether to divert, ambush an escort or leave while an exit is still viable. Before: an expired convoy can pay out after its marker disappears. After: the map shows what is left to do, the time available and the actual outcome. Choosing an event never buys a fare or overrides an extraction order.

Baseline [v0.13.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.13.0) `edc2d0e`. Isolated Godot 4.5 GL Compatibility 30,367 mechanics, 38/38 F9 in each world, 105/105 bills, mobile 82/82. Headless P95 8.277/12.747 ms. Android 15 upgrade and public files verified. Keep schema v2, protected equipment and insurance, inventory authority, extraction timers, the existing three events, both modes, weather damage and opt-in navigation. No new faction campaigns or world persistence.

## Trace and evidence

A fresh Main deployment ran with frozen world physics and seeded Director 41. I advanced elapsed to 165 s and heat to 60, applied each proposal and shortened the TTL to 0.1 s to isolate expiry. I also spawned 12 independent lockboxes through the real adapter. The probe ended with a failed raid and reloaded the home balance of 650. Remaining rows are inspection.

| Observation | Evidence | Consequence | Decision | Verification |
|---|---|---|---|---|
| Three simultaneous proposals after elapsed jump | Reproduced `RaidDirector.step`; diagnostics #26 explicitly requires batch output | Repeated radio alerts can mask a fight | Preserve the batch API. Live raids request at most one start per step, separate starts by 12 s and allow at most two tracked events. Defer starts during extraction | F9 unchanged, seeded schedules, no lost opportunities on deferral |
| Director active count dropped to zero while world still retained one hunter group, one convoy and one drop | Reproduced `_tick_director_events` after expiry | Stale escorts can still trigger a lockbox | Apply terminal transitions before world rewards. Remove rover and trackers, leave actors as ordinary combatants, keep landed cargo usable. Clear just the expired event waypoint | TTL boundary, stale members, used chest, selected event vs unrelated route |
| 24 incomplete rows and three duplicates across 12 boxes | Reproduced `_spawn_convoy_lockbox` manual inserts bypass normal definition and totals | Drawer previews and pickup disagree | Build guarantees from LootEngine metadata, merge quantities with rolled copies, recompute totals and source. No guaranteed random gear | Repeated rolls, forced duplicates, real pickup and reload |
| Counters and cooldowns advance before spawn succeeds | `raid_director`, `_handle_director_event`, roster cap | Rejected squads spend a limited opportunity | Hold live proposals until registration, only committed starts consume cooldown and count. Reject replayed IDs | Full roster, retry after room, same ID twice |
| Sector heat comes from kills, alarms, crafting and exit. Weapon noise only alerts local agents | `raid_loop`, `_on_player_fire`, `emit_noise` | Indiscriminate gunfire has little strategic cost | Loud shots add bounded heat at most once per second, quiet attacks stay local. Keep numeric thresholds and mode cooldowns. Weather uses existing conditions for a small acoustic modifier. No surprise weather damage changes | Quiet vs loud, cooldown, weather and mode matrix |
| Event list lacks timer; HUD gives oldest event precedence. Convoy ends at escort defeat, losing the marker | `navigation_points`, `hud_ui`, `tactical_map_modal`, `post_raid_modal` | Reward can be hard to find and urgency unclear | Keep reward marker through collection or expiry, prioritize tracked event, show status, remaining seconds and a run-local outcome log in the frozen debrief | Track moving convoy, claim once, late exit, failed write and retry |

## Proposed rules and trade-offs

Use Helldivers' optional diversions, Hunt's audible exposure and STALKER's persistent local consequences. Riftbound has short routes and a shrinking storm: keep existing first windows rather than adding a long quest chain. A landed crate can outlast its signal, so expiry costs navigation and intel without deleting earned cargo. Guards remaining in the world can still be dangerous. Existing enemies, physical pickups and the timed incident are separate lifetimes.

| Event | Timing and requirements | Decision and consequence |
|---|---|---|
| Orbital drop | 65–95 s, 115 s cooldown, two starts, 140 s signal | Raid a guarded T3 crate. A partial take leaves it active. Emptying it closes the objective. |
| Syndicate hunters | 20 s minimum, 55 heat, 75 s cooldown, three starts, 95 s pursuit | Flee, break contact or defeat the admitted group. Kill and contract progress keep their normal rules. Blitz uses 35 heat and 50 s cooldown. |
| Supply convoy | 120–160 s, one start, 150 s signal | Stop escorts before the rover leaves. Track the reward until empty or signal expiry. No lockbox for a departure or an expired convoy. |

Blitz scales first windows by 0.78. Keep the 40-agent ceiling, safe spawn rules, and the five route requirements. Weather, heat and RNG are raid-local; cache event IDs at reset and bound live admissions. The live scheduler should leave a blocked candidate eligible for a later step. The diagnostic batch and extension registration contracts remain available. No competing event acceptance menu: use existing map Track, countdown text, radio and existing sound.

| Context | Legal operations, owner, destination and failure |
|---|---|
| Home / departure | Select mode through existing Hub. Manifest freezes mode. No event counter or fee in profile. |
| Field | Director owns proposal, timer and terminal outcome. World owns actors, movement, drops and guarded spawn acceptance. Drawer owns capacity and exact source transfers. |
| Interrupted, storm or extraction | Existing events age during a hold, new starts defer. No bonus when exiting early. Death wins over extraction. A process interruption restores departure; a failed take keeps remaining loot. |
| Settling / debrief | No new events. Freeze outcome log alongside existing summary. Retry persists same payload. New loot and contracts settle once; no event-specific cash or XP. |

Worked example: guaranteed one Gold Bullion Bar at 380 and two Ammo Crates at 95 = 570 reference value. One rolled extra Ammo Crate becomes a single row of three, total 285, making 665 with the bar. No direct cash on opening. A new haul can complete the 400 contract once; returned packed items remain excluded. Paying a 150 Skiff fare from 650 still leaves 500 before earnings. An expired unclaimed box has no guaranteed settlement value.

## Delivery sequence and limits

1. Seeded quiet vs hot runs, late step, roster rejection, expiry and retry tests. Repair scheduling and terminal ownership before changing presentation.
2. Test active drop, convoy reward, duplicate merge and field pickup. Connect weather, gunfire, radio and map to the same status. Confirm no objective replaces a route automatically.
3. Run isolated mechanics, F9, manufacturing, mobile and performance smokes (5% headless threshold), verify version, CI, signed emulator upgrade and all public files before Sprint 14. Hardware controllers, real Android gameplay, rare full-session event combinations and line coverage require separate verification.
