# Sprint 14.5 • Drones, companions and dependable automation

## Player promise

Bring one support unit into a raid, understand what it can reach, keep it out of danger and know what you will recover when it stops. Today the player can deploy a second carried drone over an active one, a MK-II can process a tier-6 salvage prop, a companion can damage through a wall, and a Chrono-Swarm ping never becomes a map target. After this sprint, support has one authoritative runtime, capability locks match harvesting, companions respect cover and friendly state, and a useful drone ping becomes trackable map intel.

Baseline [Early Access v0.14.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.14.0), `af08d53`. Godot 4.5 GL Compatibility: 30,470 mechanics, F9 38/38 in Home and Raid, manufacturing 105/105, mobile 94/94; headless P95 8.200/12.297 ms. Preserve schema v2, equipment protection, vehicle ownership, extraction settlement, the existing six companion definitions and three collector drone definitions. Ability specialization remains Sprint 14.6. No new companion or drone content.

## Live audit and evidence

I deployed Main in a disposable profile, froze the live world after construction, used the actual `deploy_collector_drone` path with two carried MK-I units, advanced the real runtime timers, and spawned an enemy plus a physical wall for companion targeting. I separately inspected the six companion definitions, three drone definitions, inventory consumption, raid construction, save state, HUD telemetry, tactical map points and Market recruitment.

| Observed behavior | Source / reproduction | Player consequence | Proposed rule | Verification |
|---|---|---|---|---|
| Deploying MK-I twice left one active runtime but consumed both carried units | Reproduced with two `MK-I Quarry Micro-Drone` entries in the Raid Bag | A mis-press permanently loses a second unit and resets battery and progress | One active collector per raid. Reject a second deploy before consuming stock, preserving the original runtime | Two deploys leave one carried unit and the first battery/id/items unchanged |
| MK-II processed a tier-6 salvage prop | Reproduced with `source_tier=6`, MK-II max tier 4, `tick_drone` | Automation bypasses the same source capability boundary used by the player | Apply `max_tier` to salvage source metadata; blocked props remain alive and silent | MK-II refuses T5/T6, MK-III collects, full inventory preserves both |
| MK-III ping emitted only a notification | Reproduced after 6.5 s; `navigation_points()` contained no drone point | The player cannot act on the promised vault signal | Choose the nearest unused vault within the ping radius, create a run-local `drone_ping` point with expiry and Track support, and refresh the map | Ping appears once, tracks, expires, does not modify vault loot or reveal contents |
| Robo-Dog damaged an enemy through a physical wall | Reproduced: target HP 95 → 77.72 with a wall between companion and target | Cover and companion positioning do not agree | Companion attacks require a swept line of sight and skip friendly or hacked targets | Wall blocks, open line hits, friendly timer prevents damage |
| Companion had no health, downed state, recovery or readable condition | Code-inspected `companion_base.gd`; no health fields or signals | A support unit cannot be disabled, protected or recovered deliberately | Add bounded support health, `take_damage`, downed state and timed field recovery; no profile durability or surprise item loss | Damage downs, attack and passive stop, recovery restores a known fraction, settlement clears transient state |
| Companion follow offset is fixed and no command state exists | Code-inspected tick path; target always follows player right side | Different companions cannot hold a safe position while the player mines, extracts or uses cover | Add run-local `follow`, `hold` and `focus` commands behind one cycle action. Hold preserves position; focus permits the nearest legal hostile only | Cycle action, touch command, hold under movement and focus target selection |
| Companion passive effects are centralized but runtime attacks bypass shared LOS/faction checks | `GameplayHooks` supplies persistent modifiers; runtime directly calls `apply_hit` | Future companion variants can drift into unbounded behavior | Keep definitions data-driven, cap attack cadence/range, use a common target predicate and preserve registered modifiers | All six definitions, deterministic cadence and expansion stress definitions |
| Drone deployment consumes a carried item before runtime construction, while expiry only clears transient state | `GameState.consume_drone`, `RaidWorld.deploy_collector_drone`, `CollectorDrone.tick_drone` | A failed or duplicate action can lose inventory | Validate active slot first, consume once, and record only run-local telemetry. Deployed units are consumables; expiration does not refund a spent raid item | Duplicate, empty bag, battery expiry, failed extraction and reload |

## Content and capability matrix

| Unit | Battery | Radius | Max source tier | Special behavior | Decision |
|---|---:|---:|---:|---|---|
| MK-I Quarry | 60 s | 36 m | 3 | Resource nodes | Cheap prospecting, cannot salvage |
| MK-II Salvage | 75 s | 42 m | 4 | Nodes and salvage, vacuum | Mid-tier material access; source lock is authoritative |
| MK-III Chrono-Swarm | 90 s | 48 m | 6 | Nodes, salvage, auto-smelt, 6.5 s vault ping | High value and intel, loud enough to matter, no hidden contents |
| Robo-Dog | run-local health 100 | 26 m | n/a | Pulse attack | General combat support |
| Mini-Drone | run-local health 70 | 30 m | n/a | Shield regeneration and attack | Defensive support |
| Crystal Fox | run-local health 80 | 24 m | n/a | Loot and elemental passive | Exploration support |
| Hover-Cat | run-local health 80 | 14 m | n/a | Close attack and movement passive | Aggressive short range |
| Wolf | run-local health 110 | 10 m | n/a | Strong melee and critical passive | High-risk close support |

These health values are proposed runtime values, not equipment durability. A downed unit returns after 8 seconds at 35% health if the player remains in the raid; it gives no additional inventory item and does not affect extraction rewards. Leaving the raid clears the node. The companion command action cycles `FOLLOW → HOLD → FOCUS`; FOCUS returns to FOLLOW when its target dies or leaves 30 m. HOLD stops attacks unless a hostile enters 10 m. The command is a local tactical state, never a save payload.

## Context and ownership

| Context | Legal actions, owner and failure |
|---|---|
| Citadel | Buy, recruit, equip, craft and pack support units through existing Market and Electronics flows. `GameState` owns durable stock and equipment choice; failed writes restore the snapshot. |
| Deployment | Move one manufactured drone from the Raid Bag into the active runtime. The Raid World owns the transient drone and companion nodes. A second drone is rejected with no consumption. |
| Field | Drone harvest, salvage, auto-smelt, ping, companion follow/hold/focus and support attacks. World and support controllers own effects; `GameState` owns capacity and pickup. Full storage leaves source alive. |
| Interrupted / settling | Support timers stop with the raid; no new deployment, command or pickup is legal while settling. Successful extraction settles carried outputs through the existing path. Failure does not refund a consumed drone or award companion XP. |
| Reload | Durable stock and equipped companion reload. Active units, health, command mode, ping marker and battery are transient and are not serialized into schema v2. |

Worked example: a player packs two MK-II units, deploys one and attempts a second deployment. One unit remains in the Raid Bag. The active MK-II can collect a T4 Cobalt source but leaves a T5 prop alive. A MK-III consumes 6.5 seconds to ping a nearby vault; the map shows `DRONE PING • T3 VAULT` and Track points to its location while the contents remain hidden. If the player fills the bag before the next harvest, the node remains and the battery continues to age. This preserves the existing automation tension without duplicating loot.

## Local adaptation and trade-off

Use the readable support roles of Mass Effect, the capacity tension of Subnautica drones and the command clarity of tactical companions. Riftbound sessions are short and extraction-focused, so support should be a bounded field decision with explicit state. The trade-off is deliberate: a companion can be downed and a drone can expire, but neither creates a repair economy or a long offline timer before the first good release. Future expansions can add data-driven roles, command modifiers and battery upgrades through stable IDs without changing the runtime contract.

## Delivery sequence and gates

1. Add RED tests for duplicate deployment, source-tier gates, ping point lifecycle, LOS/faction filtering, companion health/recovery and command transitions.
2. Fix shared runtime ownership and source capability checks. Connect ping to the existing `navigation_points` and map tracking contract.
3. Add companion support state, command action, HUD condition/command feedback and touch-sized controls. Keep ability use and persistent build modifiers for 14.6.
4. Verify all six companions and three drones, full inventory, failed settlement retry, old saves, F9, manufacturing, mobile rendered controls, headless/rendered performance and the v0.14.1 release. Physical Android support behavior, controller feel, long battery sessions and instrumented coverage remain hands-on limits.
