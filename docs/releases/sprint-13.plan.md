# Sprint 13 • Raid structure, biome identity and exploration

## Player promise

Choose a sector for its terrain, contested landmark and expected supplies. Find a low-risk first stop, decide whether to approach the local patrol and navigate back to a reliable extraction pad. Today the Hub describes a landscape and boss; the raid provides no named landmark stop. Afterward the briefing and map agree on one recognizable site, a nearby cache type and the likely guards. Exact unopened contents and unsurveyed vaults remain hidden.

[Baseline v0.12.1](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.12.1) `16de33f`: isolated Godot 4.5 GL Compatibility 30,149/30,149, F9 38/38 both scenes, 105/105 bills, mobile 82/82. P95 8.242 and 12.617 ms. Public CI, signed Android 15 upgrade and 14 files verified. Keep schema v2, stable sector IDs, starter and Soulbound gear, power, boss rewards, 5 route rules, 12 existing visual kits and both raid modes. Leave scheduled encounters and dynamic weather changes to 13.5.

## Evidence and decisions

I deployed through Main in a disposable profile for all 12 sectors, waited for physics, queried the center one metre above sampled ground and compared 12 terrain samples four metres from each major site. These probes measure local clearance, not full pathfinding. The first script referenced a class before autoload and used the wrong crate kind. The corrected run dynamically loaded terrain after Main and counted `crate` entries. Other findings are code inspection.

| Observation | Evidence | Consequence | Proposed rule | Acceptance |
|---|---|---|---|---|
| Static bodies overlap vault 0 in Glacier and Gilded, Siege in Clockwork | Reproduced using physics point queries | The site center can be embedded even if an edge is reachable | Reserve approach space for exits, breaker, vaults, terminal, jump pad, fishing, spawn and apex; keep harvest stock by relocation | Probe every sector after physics; inspect center and terrain spread |
| Worst four-metre elevation delta 3.22 m in Zero-Rift, 3.14 m in Caldera | Reproduced; `BiomeKits.CLEARINGS` still flattens (0,−72), (−84,42), (88,−34), missing Skiff. Actual pads in `WorldDetails` differ | Sloped pads and liquid can obscure prompts | Use shared anchor positions for generation and terrain. Allow for 13.57 m mesh cell spacing | Within 0.25 m vertical spread at primary pads; keep original holds, fares and generator connection |
| First crate ranged from 16 to 43 m | Live run; `world_details` cycles four kinds across ten random sites | Uneven starting options, no landmark connection | Move one existing supply crate to a fixed green approach; move a matching existing cache to a themed contested stop. No extra rolls | Ten crates, same mix, safe first supply, tier from actual position |
| 36 landmark candidates and 18 barricade candidates only protect boss vicinity | `biome_kits`, `metropolis_kit` | Collision and weak connection to decisions | Reserve one named regional landmark using existing kit and controlled cache offset. Preserve the procedural skyline | Distinct visible landmark and cache IDs in all 12 worlds |
| All sectors rotate same 18 regular roles; Hub sector selection ignores failed saves | `raid_world`, `hub_command_modal` | Selection can revert after restart; regional opposition indistinct | Use two existing patrol slots near the feature. Retain all seven roles, 18/25 counts and 34 m minimum from spawn. Save selection atomically | Failed save, successful reload, guard assignment, no hidden waypoint override |
| Navigation lists exits, surveyed nodes, lore, vaults, boss and events | `navigation_points`, `_survey`, `tactical_map_modal` | No reusable regional bearing | Show one public landmark bearing with risk, intended cache and faction, retain opt-in Track. Survey nearby ordinary crates without exposing contents | Map list, track, approach, used crate removal and old route tests |

## Sector profiles and trade-offs

Use Subnautica's landmark-led navigation, Hunt's contested compounds and Tarkov's route familiarity. A compact, named stop per sector gives short-session touch players a decision without moving familiar emergency exits. The cost is predictable guard territory. Exact enemy movement and rolled contents remain variable. Existing terrain silhouettes, palette and weather carry visual identity. The spot is a landmark, not a promise of specific equipment.

| Sector | Named stop | Focus / guards | Measured nearest crate before (m) |
|---|---|---|---:|
| Shattered Metropolis | Last Platform | weapons / Raiders | 39 |
| Neon Undercity | Relay Nine | tech / Automata | 22 |
| Verdant Canopy | Root Shrine | medicine / Wildlife | 28 |
| Sunken Coral Atoll | Coral Gate | tech / Syndicate | 22 |
| Cinder Spire Caldera | Ember Vent | weapons / Cultists | 23 |
| Glacier Drift Station | Polar Dome | medicine / Automata | 16 |
| Rustbelt Badlands | Pump Station | weapons / Raiders | 43 |
| Gilded Sand Sea | Sun Court | tech / Cultists | 20 |
| Astral Monolith | Star Needle | tech / Automata | 30 |
| Whispering Mire | Spore Crossing | medicine / Wildlife | 27 |
| Clockwork Citadel | Brass Watch | weapons / Syndicate | 27 |
| Zero-Rift | Fracture Gate | tech / Cultists | 42 |

## Ownership, numbers and release gates

| Context | Legal operations, authority and failure |
|---|---|
| Home | Hub selects a registered sector, saves once, rolls back on write failure. No fare, item or contract debit. |
| Deployment | Frozen biome ID selects terrain, actors and briefing. World owns the generated landmark, 28 resource nodes, 14 salvage props, ten barrels, ten crates and two vaults. Data keyed by biome, bounded placement checks, no profile payload for geometry. |
| Field | Map tracks the site independently of route authority. Survey reveals cache type only. Search, capacity, pickup, alarms and access follow existing paths. A full bag leaves items available. |
| Interrupted / settling | The checkpoint preserves home selection. Drop transient survey and pins with the world. The session owns cargo, contract and sale outcomes. No reward for simply tracking or visiting. |

Example: the 650-credit starter selects Polar Dome for free. A new Field Medkit has reference value 85; bringing one already packed contributes zero. If Skiff is chosen, paying 150 leaves 500 before earnings. An eligible extracted new medkit contributes 85 toward 400 new haul, never an automatic sale. The same token and fare checks still apply. The free Perimeter option stays available.

First prove safe approach and restored terrain using the existing extraction matrix. Then wire landmark, guards, briefing, selection rollback and map. Test all biomes and both modes, recheck full mechanics, F9, manufacturing, rendered controls and performance against the 5% baseline. Verify v0.13.0 public workflow and emulator upgrade before 13.5. Physical traversal, distant landmark readability, controller operation and extreme building layouts need hands-on play. No assertion of instrumented coverage.
