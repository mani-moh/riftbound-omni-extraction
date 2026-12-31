# Sprint 11.5 • Factions, reputation and contracts

## Global Constraints

Godot 4.5 GL Compatibility. Keep schema v2, existing contract IDs, completed rewards, partial counters, first clean extraction, insurance, starter and Soulbound gear. No forced rep loss. Preserve existing non-contract payouts and controls. Use the existing interface style, typed GDScript and isolated profiles. No push by a worker. No parallel agents.

## Phase 1 — Evidence and proposal

**Player promise.** Pick the next faction objective, see the applicable map targets, and know exactly what a safe return unlocks. Before: the ticker jumps from six kills to harvesting while the next kill assignment is already half done. After: bank six kills, see a Vanguard follow-up, and choose whether to pursue it or track a different sponsor. Pinning only changes guidance. All eligible objectives count without an acceptance tax or a mission limit.

Baseline: [v0.11.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.11.0), `7e0f34a`. 29,761/29,761 isolated mechanics checks, F9 home and raid 38/38 each, 105/105 bills, 74/74 mobile UI; signed Android 15 install/update, all 14 files and package digests verified. The master roadmap calls for distinct factions, ordered missions, player choice, waypoint tracking, visible equipment access and recoverable failure. Keep the 12 biomes, five factions and existing gear. Major story and faction expansion stays separate.

### Evidence and consequences

The live probe opened Main in a disposable profile, drove six synthetic enemy kill callbacks on a real deployed world, ended with KIA, returned and loaded disk. It tests the game adapters, not aiming or hardware input. Other findings below are source inspection.

| Observation | Evidence | Consequence | Decision | Verification |
|---|---|---|---|---|
| A home call paid 240 and advanced two counters; −20 then left one at −14 | Reproduced `GameState.record_contract_event` | Invalid calls pay or reverse progress | Allow only known field events from the current run with positive amounts | HOME, old run, negative and post-lock probes |
| Six kills triggered both counters; HUD moved to harvesting | Reproduced Main, `hud_ui.gd` | A player cannot plan the second assignment | Sponsor chains, next stage on the following departure; a home pin with saved fallback | Extract, reload and track follow-up |
| 650 → 990 in field, departure snapshot 650, KIA persisted 990 with zero contract credits and XP in debrief | Reproduced; `raid_session.gd`, `GameState`, `post_raid_modal.gd` | Contract pay can buy a Skiff ride yet disappears on interruption; reward source obscured | Run-local capped deltas. Bank only on successful extraction with one itemized receipt. Retain ordinary combat XP and KIA participation | KIA, abandon, clean exit, failed save and frozen retry |
| Ten flat assignments, two builds and two sets of kill/harvest thresholds advance in parallel | `Registry.CONTRACTS`, construction.place and raid_world hooks | No sequence or visible prerequisite | Link same-event stages, no spill or retroactive credit. Preserve partial legacy work as already available | Six kills near first target; overflow and partial migration |
| No event for crafting or decoding; workshop signal includes repairs and queue submission | `workshop.craft`, `service`, `world_details`, lore interaction | Crafting and exploration lack a distinct mission | Count one concrete immediate workbench recipe inside its save transaction; track successful terminal interaction only | Failed craft write, craft retry, one terminal per raid |
| Ranks at 50/150/300/500 duplicate rank names and index logic. Best rank offers medicine/core for all factions | `ProgressionEngine`, `GameState`, `CitadelMarket` | Little reason to choose a specialist | Share rank thresholds. Keep old perks and add a sponsor supply offer per faction gated on Friendly plus its first job | At boundaries, after contract and after donation; reload stock |
| Market shows ten passive cards, hiding reputation rewards. Map lists only known points and exits | `hub_command_modal`, `tactical_map_modal`, `raid_world.navigation_points` | Cannot select a mission, or distinguish unknown targets | Accessible pin buttons and concise tips; highlight matching disclosed rows, leave Track and extraction ownership explicit | Portrait/landscape, pins don't reveal unsurveyed loot or overwrite player route |

### Decisions and costs

Use STALKER's readable job direction, New Vegas's visible standing consequences and Warframe's targeted progression. Local trade-off: pausing to turn in each mission would slow short expeditions, so eligible work banks automatically. A failed exit now costs the current attempt's contract progress. Earlier banked progress is safe; no paid rerolls, forced rivalry or faction lock. Readable state, sound on selection, error text and a receipt carry feedback without relying on color.

Five distinct paths: Vanguard offers clean extraction independently and six then twelve hostile eliminations. Wildkeepers requires five then nine manually collected nodes. Black Market requires 400 new-haul value then one vault (either successful hack or keycard). Synth-Guild wants one Field Splint made in the Citadel, then three paid field modules, then four more. Chrono-Order wants one decoded field terminal, then the sector boss. First steps unlock sponsor supplies, with the Vanguard extraction counting as its first step. No need to reserve inventory, spend the product or deliver it twice. Existing jobs and totals stay intact; two new 100 cr / 60 base XP / 50 rep first steps create production and exploration links. Preserve XP multipliers. New sales use existing daily, capacity, price and save rules; offerings are additional sources for stock already obtainable elsewhere.

Worked example: fresh 650 cr, 14 Wood, 10 Iron, 60 Kinetic rounds, 0 Synth rep. Workbench → Field Splint consumes two Wood and one Iron, no fee or queue. 12 Wood, 9 Iron, one new splint, 15 crafting XP plus 60 contract XP, 750 cr and Friendly 50. The splint can treat a fracture; enough remains for tool upgrades. A second craft grants ordinary XP only. A failed write restores resources and mission. Vanguard six-kill example: before extraction six kills give 210 combat XP with no contract cash. Bank +240 cr/140 XP/60 rep and clean extraction +300/180/75, i.e. +540 contract cash, +320 base contract XP, +135 rep. Level bonuses and exit fee are separate. A death instead gives no new contract pay. No shared inventory debit, no payouts for purchased loot or returned packed units.

| Context | Legal operations and destination | Owner / failure |
|---|---|---|
| Home | Review, select, donate or trade, craft splint | Pin and craft each save once. Roll back on failure. No kills or haul. |
| Active | Current-run callbacks count into a capped field delta; no contract credits or rep spendable | Session; checkpoint contains only banked state. HUD shows provisional work. |
| Interrupted, KIA or abandoned | Discard current deltas; keep banked partials | Existing departure recovery or loss settlement, no ready-to-claim flag |
| Settling | Only extracted runs combine deltas, clean exit and new haul; use eligible IDs from before payout | GameState and frozen session payload. Failed save retries same result, no second payout |
| Debrief/reload | Present per-contract changes and retained/lost progress, rep and equipment access | Existing debrief sale remains separate. Hydrate positive bounded known counts, preserve unknowns without enabling them |

### Delivery and acceptance

Thin path: pin → six kills → fail exit → retry → successful extraction → inspect debrief → buy sponsor stock → reload. Then test all branches, failed local saves, stale callbacks, rewards and use of tracked map points. Run isolated mechanics, F9, manufacturing, mobile and both performance suites, verify public Early Access build before Sprint 12. Hardware controllers, physical Android play and cloud interruption remain separate validation. Large new campaigns, faction AI and generated daily missions remain outside this change.

## Task 1: Encode the faction chains

Mechanical definition edit only, in `autoload/Registry.gd`. The controller owns the runtime, tests, validation and UI. In `CONTRACTS` add optional `requires` (String predecessor ID) to these existing rows: `c_kill_12` requires `c_kill_6`; `c_harvest_9` requires `c_harvest_5`; `c_vault_1` requires `c_loot_400`; `c_build_3` requires `c_splint_1`; `c_deploy_4` requires `c_build_3`; `c_boss_1` requires `c_lore_1`. Keep all other fields and ordering unchanged. Append two rows in the same format: `c_splint_1`, `Craft a Field Splint at home`, type `splints`, faction `synth_guild`; `c_lore_1`, `Decode a Rift Lore terminal`, type `lore`, faction `chrono_order`. Both have target 1, credits 100, xp 60, rep 50. No extra fields. Run `python3 /tmp/opencode/r115-catalog.py` from repository root (the controller recorded RED), `git diff --check`, review the diff, commit just that file and report evidence. The controller will run the full Godot suite after integration.

## Task 2: Integrate progression and settlement

Controller-owned: index the catalog by ID and event; retain saved IDs, pin, partial counters and paid flags. Track run-local progress without premature payment. Share rank and reward calculation. Attach field, lore and workshop events, settle once and expose daily sponsor stock. Test all mission paths and failures with isolated profiles.

## Task 3: Connect guidance and verification

Controller-owned: present stage, reward, authorized access, next action, pin state and progress in the Hub, HUD, existing tactical map and debrief. Keep tracking opt-in. Test rendered buttons and existing controls, verify the release gates and publish after review.
