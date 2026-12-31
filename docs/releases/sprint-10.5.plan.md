# Sprint 10.5 • Harvesting, mining, salvage and fishing

Status: implementation begins under the standing user approval for all remaining polishing sprints.

Source: live audit of public Sprint 10 release `83387e976b45`. Godot 4.5 stable, GL Compatibility, schema v2. Current baseline: 29,562 mechanics checks, 58 mobile UI checks, F9 home and raid 38/38, manufacturing 105/105.

## Player promise

Resources should have a readable reason to exist and a dependable way to acquire them. A player who pins a manufacturing project should know which tool, biome, object or fishing spot can supply its materials, understand why a node is locked, and trust that a full pouch leaves the source intact. Harvesting should feel like an activity with timing, feedback and decisions, while drones and vehicles should extend the same rules instead of silently using a second economy.

Before: the game has 16 material definitions, six multitool tiers, 28 ore nodes, six salvage archetypes, three collector drones and one fishing minigame. Tool hardness gates work, and existing resource/salvage collection is all-or-nothing when the pouch is full. The audit found that `speed_mult` is defined on every multitool but is not included in swing timing; generated nodes cycle the same material order across all biomes and carry no source tier or biome affinity; salvage drops are not checked against tool or threat progression; drones use a separate simplified yield path; and fishing adds credits before validating its material outputs.

After: material definitions declare acquisition tags, minimum source tier, preferred biomes and downstream uses. Harvest, salvage, drone and vehicle paths resolve through one bounded acquisition contract. Tool speed affects the actual swing cooldown, source locks are visible and non-destructive, full destinations preserve the source, and fishing commits its credit and material bundle only after the complete catch fits.

## Live content audit

| System | Current content | Reachable path |
| --- | ---: | --- |
| Raw materials | 16, tiers 1 through 6 | Resource nodes, salvage, containers, harvesting and manufacturing |
| Multitools | 6, max node tiers 2 through 6 | Citadel upgrade path and field weapon slot 3 |
| Resource nodes | 28 per generated sector | Procedurally placed at 16–160 m; material order cycles through registry keys |
| Salvage archetypes | 6 | 14 destructible props per sector, including shipping crates, frames, conduits, fossils, timber and geodes |
| Collector drones | 3 | MK-I ore through tier 3, MK-II salvage through tier 4, MK-III salvage/auto-smelt through tier 6 |
| Fishing catches | 5 weighted outcomes | One basin per sector, interactive timing minigame, material and fillet output |
| Biomes | 12 | All currently share the same node/material generation algorithm |

## Audit findings

| Finding | Evidence | Player consequence | Proposed rule | Verification |
| --- | --- | --- | --- | --- |
| Tool speed is declarative only | `Registry.MULTITOOLS` defines `speed_mult` from 1.0 to 2.05; `Player` uses fixed `tool_chrono` fire rate and `HarvestingEngine` returns no interval | Upgrading the multitool improves yield and damage but not the repeated swing rhythm | The harvest resolver returns a bounded `swing_interval` derived from tool speed and the armor harvesting bonus; the player uses it for tool swings | Six-tier timing monotonicity and player cooldown checks |
| Source metadata is absent | 28 nodes use `mat_keys[i % mat_keys.size()]`; all 12 biomes share the same sequence and nodes have only `mat`, `hp`, `pos` | A high-tier material can appear in a low-risk position with no reason or readable acquisition identity | Material/source definitions carry `source_tier`, biome affinity and acquisition tags. Generated nodes select from a biome-weighted pool and expose source metadata | All 12 biome source matrix and tier reachability test |
| Salvage ignores progression | A `crystal_geode` can drop Quartz, Cobalt and Aether Shard; `_hit_salvage_prop` accepts any damage and no source tier is checked | Early salvage can provide endgame inputs while a player’s tool cannot mine equivalent nodes | Salvage archetypes declare a source tier and require the active tool/drone/vehicle capability. A locked salvage prop remains damaged only to its fracture state and cannot be consumed | Six archetype gating and preservation tests |
| Drone and vehicle harvesting bypass the shared resolver | Collector drones directly award two units, MK-III only auto-smelts Iron, and vehicle drill calls the normal node hit without a capability report | Automated collection has different yields, no source feedback and can diverge from manual rules | Use an acquisition request with actor, capability tier, source kind, yield multiplier and destination. Keep drone battery/radius and vehicle behavior as modifiers | Manual/drone/vehicle parity matrix |
| Full pouch behavior is correct but feedback is narrow | Resource nodes restore HP to 1 and salvage stores pending drops, then show a generic free-space message | The player can recover safely, but cannot see the exact output bundle or whether a source is tool-locked | Report exact required materials and source reason; preserve node/prop and pending drops on failure | Full destination matrix and retry invariants |
| Fishing is not transactional | `FishingMinigame._on_reel` adds catch credits before adding the material and River Fillet; failed capacity does not roll back credits or mark the result | A full pouch can award credits for a catch that was never stored; repeated reel attempts can also produce unclear state | Resolve catch first, validate both material and fillet as one bundle, then commit credits, outputs and trophy once. Failed fit leaves the minigame active and changes nothing | Forced-full fishing, successful retry, duplicate trophy and save-failure tests |
| Fishing uses global random state | Catch roll uses `randi_range`, while the sweet spot adds 18 points to the roll | Tests and future seeded events cannot reproduce a catch; luck and biome do not have a stable extension point | Add a small `FishingEngine` resolver with seed/luck/sweet-spot inputs and bounded catch selection | Seed repeatability and sweet-spot monotonicity |
| Harvest outputs can leave the material pouch | Auto-Smelt returns shaped materials such as `Forged Iron Bar`; ordinary routing treats them as backpack items | The output competes with combat cargo and does not follow material capacity rules | Add an explicit field-material/output classification. Raw materials stay in the pouch; refined harvest outputs use the legal material-output route and retain full-space protection | Auto-smelt destination and extraction tests |

## Acquisition contract

```text
Acquisition request
  actor: manual_tool | drone | vehicle | salvage | fishing
  source_kind: node | salvage | fish
  source_id and biome_id
  capability_tier
  yield_multiplier
  destination policy

Resolution
  ok / reason
  required capability and readable lock text
  output bundle
  timing or battery cost
  source mutation only after bundle validation
```

The contract is additive and data-driven. Existing direct method calls remain compatible through adapters. It does not create per-frame work for every resource: only nearby active sources are resolved, and all generated metadata stays bounded by the existing 28-node/14-prop sector budget.

## Source and progression rules

| Tier | Materials | Manual tool | Typical sources |
| ---: | --- | ---: | --- |
| 1 | Wood, Stone, Coal | T1 | Perimeter nodes, timber/fossil salvage, supply routes |
| 2 | Copper, Iron, Sulfur | T1/T2 | Green/amber nodes, shipping crates and conduits |
| 3 | Silicon, Quartz, Gold | T2/T3 | Amber nodes, tech salvage, deeper containers |
| 4 | Cobalt, Obsidian, Titanium | T3/T4 | Amber/red nodes, derelict frames and geodes |
| 5 | Uranium, Mithril | T4/T5 | Red core, high-tier geodes and late drones |
| 6 | Aether Shard, Rift Core | T5/T6 | Boss/vault vicinity, mythic geodes and MK-III automation |

The table describes the minimum source capability, not a guarantee that every biome contains every material. Every material must have at least one reachable path, and every biome must expose a coherent subset appropriate to its identity. Fishing remains a cross-biome supplementary route for its declared catches and meal ingredients.

## Worked journey

1. Pin a recipe requiring Iron, Copper, Silicon and a refined Iron Bar.
2. Pack the current multitool and enter a fresh tier-one perimeter.
3. Approach a locked or compatible node and read its material, source tier and required tool feedback.
4. Mine a compatible node repeatedly and observe tool-speed timing, partial damage and one-time yield.
5. Fill the material pouch, hit a node and confirm it remains intact with an exact space message.
6. Free one slot, retry and confirm the exact bundle enters once with one XP/contract event.
7. Break a salvage prop in stages. Verify its fracture presentation, source capability and pending bundle survive a failed fit.
8. Deploy MK-I, MK-II and MK-III drones in isolated profiles. Compare radius, battery, capability, salvage support, auto-smelt and no-duplication behavior with manual outputs.
9. Fish outside and inside the sweet spot. A forced-full destination must leave credits, materials and trophies unchanged.
10. Extract with raw and refined outputs, reload, and verify FiR and manufacturing inputs remain correct.

## Context matrix

| Context | Legal actions | State owner | Failure behavior |
| --- | --- | --- | --- |
| Active manual harvest | Swing current multitool at compatible node; repeat until depleted | Player + RaidWorld + HarvestingEngine | Locked source is unchanged; full destination restores source and records exact requirement |
| Active salvage | Damage a compatible prop with tool/vehicle/drone capability | RaidWorld + SalvageEngine | Fracture stage may update; drops stay pending and prop remains recoverable until bundle fits |
| Active drone | Deploy, orbit, harvest at timer, recall | CollectorDrone + DroneEngine | Battery expiry stops automation; uncollectable source remains alive |
| Active vehicle | Drill nearby source under vehicle capability | Contraption + RaidWorld | One bounded source action; no extra yield or XP on repeated overlap |
| Fishing | Open basin, reel once, close or retry after failed fit | FishingMinigame + FishingEngine | Failed bundle is a no-op; successful bundle commits once and trophy is idempotent |
| Extraction | Freeze material pouch, field output and pending sources | RaidSession + GameState | No source mutation after settlement lock |
| Save/reload | Preserve multitool tier, pending salvage, material output and trophy | SaveManager | Legacy save defaults are inferred without losing materials |

## Design principle and trade-off

The relevant harvesting principle is “make the route legible before adding friction.” Subnautica and Deep Rock Galactic make material acquisition memorable by tying resources to places, tools and visible object language. Riftbound should use the existing sector map, survey markers, tool slot and pinned projects to provide that clarity.

The trade-off is controlled automation. Drones and vehicles should remove repetitive swings, but they should not erase the decision to enter a dangerous source zone or make the material pouch irrelevant. Their radius, battery, capability tier and output modifiers remain explicit, and a full destination stops collection without destroying the source.

## Implementation order

1. Add RED coverage for tool timing, source metadata, salvage gating, fishing atomicity and manual/automated parity.
2. Add data-driven material source definitions and the acquisition resolver with compatibility adapters.
3. Apply tool-speed timing and readable source lock/full-space feedback.
4. Gate salvage and vehicle/drone actions through capability resolution while preserving fracture and battery behavior.
5. Introduce deterministic fishing resolution and atomic catch commit.
6. Route refined harvest outputs through a legal field-material destination and preserve FiR accounting.
7. Improve node visuals, HUD/project feedback, map source markers and touch interaction states.
8. Verify all 12 biomes, all 16 materials, six tools, six salvage archetypes, three drones, fishing, save compatibility, mobile UI and performance.
9. Document, push and verify the automatic release before continuing to Sprint 11.

## Acceptance criteria

- All six multitools have monotonic, measurable harvest timing and yield/capability behavior.
- All 16 materials have at least one declared reachable source and source tier.
- All 12 biomes have a coherent source distribution with no unexplained endgame material in a low-risk source.
- Resource nodes, salvage props, drones and vehicle drills share capability and destination rules.
- Locked sources and full destinations are non-destructive and explain the exact requirement.
- Salvage fracture stages and pending bundles remain retryable without duplication.
- Fishing resolves reproducibly, commits credits and outputs atomically, and trophies are idempotent.
- Manual, drone and vehicle outputs preserve FiR, XP and contract accounting exactly once.
- Pinned manufacturing projects identify useful acquisition paths.
- Existing mechanics, F9, manufacturing, mobile UI, performance and schema-v2 save checks remain green.
