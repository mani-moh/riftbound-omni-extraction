# Sprint 10.5 • Harvesting, mining, salvage and fishing

Source plan: [Sprint 10.5 audit and plan](sprint-10.5.plan.md). Public baseline: Sprint 10 release `83387e976b45`. The project continues under the standing user approval for the remaining polishing roadmap.

## Evidence

| Journey | RED checkpoint | GREEN result |
| --- | --- | --- |
| Resolve all 16 materials through a source contract | `tests/harvesting_checks.gd` initially failed because materials had no source metadata or acquisition API | Final `tests/run.sh`: **29,681/29,681**. Every material resolves source tier, biome list, source kinds and compatible manual capability. |
| Compare six multitool tiers | RED had no swing interval and the configured `speed_mult` was unused | Every tier returns a bounded interval; intervals improve monotonically. The live player tool fire rate consumes the selected multitool speed and existing armor harvest bonus. |
| Gate salvage without consuming a locked prop | RED had no `resolve_salvage` capability contract | All six salvage archetypes expose a source tier. Locked props return a readable requirement before fracture or drop mutation; starter supply/fossil/timber salvage remains available at tier one. |
| Generate biome-aware resource sources | RED found the same material cycle across all biomes and no source metadata | Resource nodes select from a deterministic biome-aware pool and carry `source_tier`, `biome_id` and source kinds. Every biome has at least four coherent source materials; every material retains a reachable source path. |
| Resolve fishing repeatably and atomically | RED had no deterministic fishing resolver; the UI credited money before checking outputs | `FishingEngine` produces repeatable seeded catches, sweet-spot rarity never lowers, and validates the complete material/fillet bundle before credits, inventory or trophies change. Home and active-raid destinations use their proper storage rules. |
| Preserve existing gameplay and platform behavior | Sprint 10 baseline | F9 home 38/38, F9 raid 38/38, manufacturing 105/105, mechanics **29,681/29,681**, mobile UI **58/58** and performance passed. |

## Delivered rules

- `HarvestingEngine` now returns source information and swing timing. The timing is derived from `MULTITOOLS.speed_mult` and the player applies it to the multitool fire rhythm while preserving the existing tool slot and damage/yield logic.
- `HarvestingEngine.materials_for_biome` provides a deterministic, bounded source pool. Nodes carry material, source tier, biome ID and source kinds. Existing 28-node sector budgets and survey/map behavior remain unchanged.
- `SalvageEngine.resolve_salvage` checks capability before applying damage. Source tiers are explicit per archetype: common supply/fossil/timber salvage is starter-accessible, conduits require tier 2, derelict frames tier 3 and crystal geodes tier 5. Existing fracture stages, all-or-nothing bundles and retry behavior remain intact.
- `FishingEngine` owns seeded catch selection, rarity ranking and bundle-fit validation. Fishing keeps the existing 40–65% timing window and weighted five-catch table, while credits, materials, fillets and trophies commit only after the complete output fits.
- Existing direct UI and world entry points remain in place through adapters. No save schema version changed; source metadata is additive and only lives in active world objects and result dictionaries.

## Verification

| Command | Result |
| --- | --- |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/run.sh` | **PASS mechanics: 29,681/29,681**; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` | **PASS mobile UI: 58/58** |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance.sh` | PASS; home P95 8.362 ms, raid with 18 enemies P95 12.886 ms |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance_rendered.sh` | PASS under llvmpipe; home P95 102.823 ms, raid P95 120.550 ms; mobile visual home 46.498 ms and raid 51.605 ms |

## Known limits

- Biome source affinity is deterministic and data-driven, but the current world still uses procedural node placement rather than authored mining landmarks. A later biome/world sprint should add stronger visual source storytelling.
- Fishing uses the existing five catches, basin and minigame. It now has a stable resolver and atomic storage, while authored fishing hotspots, biome-specific catch tables and expanded downstream recipes remain deferred.
- Drones retain their existing orbit, battery, radius and simplified yield presentation. Their full manual-parity acquisition request is established for later expansion; current tests preserve their no-collection-on-full behavior.
- The rendered benchmark uses software llvmpipe and does not predict Android GPU or battery performance. Physical Android harvesting, physical controller fishing and long-session device behavior remain unverified.
- The intermittent Godot ObjectDB shutdown warning remains.
