# Sprint 15 • Character progression and specialization

## Player promise

Make long-term progress legible and make the player's development choices matter. Today Riftbound has account XP, six skill counters, passive skill bonuses, 12 boss trophies, four difficulty tiers and seven mutators, but those systems do not form a progression contract. A fresh profile can validate Chaos with every mutator, every skill track grants at the same time, the Hub exposes only a level number and trophy count, and the next-goal resolver can remain on its first-raid objective after trophy state is complete. After this sprint, a player can see the next meaningful milestone, choose a bounded specialization, understand which activities advance each track, unlock challenge content at a readable pace and receive a controlled recovery path after repeated failed raids.

Baseline: public Early Access v0.14.2, commit `fde88b0`, Godot 4.5 GL Compatibility. The release baseline passed 30,538 isolated mechanics checks, F9 Home/Raid 38/38, manufacturing 105/105, mobile UI 97/97, headless P95 8.262/12.748 ms and rendered llvmpipe P95 107.879/114.787 ms. Preserve schema-v2 saves, stable equipment and ability IDs, starter and Soulbound protection, insurance, extraction settlement, contracts, companions, drones, vehicles and all existing skill and trophy effects.

Sprint 15 owns account progression, skill presentation, specialization choices, challenge access, milestone guidance and failure recovery. New content collections, additional weapons, new biomes, new bosses and post-release expansion scale remain outside this sprint.

## Live audit and evidence

The audit used the released code paths and an isolated fresh profile, then followed the progression values through `GameState.add_xp`, `compute_skill_bonuses`, `ProgressionEngine.get_next_goal`, `RaidSession.validate_departure_config`, raid settlement and save hydration. No production behavior was changed before this proposal.

| Observed behavior | Source / reproduction | Player consequence | Proposed rule | Verification |
|---|---|---|---|---|
| Account XP levels automatically but the remainder is the only stored progress view | `add_xp()` rolls `xp` over at `level * 250`, grants fixed credits and Essence, and has no milestone or unlock event payload | A player sees a level number without knowing the next level requirement, reward or purpose | Keep the existing account XP arithmetic for compatibility, add a bounded progress snapshot with current level, current XP, next requirement, total earned XP and milestone state | Fresh level-up, multi-level grant, exact-boundary grant, reload and failed-save rollback preserve the same totals and rewards |
| All six skills advance independently and all six bonuses apply together | `skill_xp` has Combat, Survival, Crafting, Engineering, Tech and Exploration; `compute_skill_bonuses()` always returns every track's modifier | There is no specialization decision or trade-off; every character converges on the same complete passive package | Keep the six activity tracks and their existing level-20 caps, then add data-driven specialization nodes with stable IDs. A profile may equip a bounded set of nodes; each node has a track, rank, prerequisites and additive modifier | Activity XP advances only its intended track, node prerequisites are enforced, choices change the effective build, duplicate nodes cannot stack, and invalid choices fall back without losing XP |
| Fresh profiles can deploy every difficulty and all seven mutators | `RaidSession.validate_departure_config()` checks existence only. The audit returned `ok=true` for Standard, Veteran, Nightmare and Chaos, and for all seven mutators together | A new player can enter a 35.898408984375x combined loot multiplier without progression context; challenge rewards have no unlock rhythm | Add explicit challenge access definitions. Standard is always open; Veteran, Nightmare and Chaos use account-level and trophy/extraction milestones. Mutators use stable unlock IDs and a bounded active-mutator limit. Existing saved selections remain loadable and are preserved; new deployments validate against the current profile access contract | Fresh access matrix, milestone unlocks, invalid combinations, legacy saves with prior selections, and authoritative departure manifests all agree |
| Mutators multiply independently with no cap, compatibility group or readable risk summary | `RaidLoop.compute_total_multiplier()` multiplies each selected `loot_mult`; all seven can be selected simultaneously | The economic risk/reward curve can be inflated beyond the intended challenge range and the briefing does not explain the total | Keep each mutator definition data-driven, add bounded `risk_points`, compatibility groups and reward metadata, and show the computed reward/risk summary before deployment. The validator rejects duplicate groups and excess risk | Every mutator has a stable risk record, legal combinations are deterministic, rejected combinations do not alter the saved selection, and the manifest stores the normalized challenge snapshot |
| The next-goal resolver is a fixed sequence with a stale first condition | `get_next_goal()` checks `raids_completed == 0` before backpack, multitool, boss and trophy goals. The audit set all 12 trophies but left the fresh raid count at zero and still received “Deploy to Shattered Metropolis” | Guidance can contradict the player's actual state and does not direct level, skill, specialization or recovery work | Replace the sequence with a data-driven priority resolver that considers current milestones, available unlocks, active recovery support, specialization choices and endgame challenge readiness. Goals carry stable IDs, progress values and actionable destinations | Fresh profile, partially progressed profile, all trophies, unlocked challenge, pinned project and failure streak each select the correct next goal after reload |
| Hub progression feedback is limited to Level and Trophies | `HubCommandModal.refresh_ui()` renders those two pills; the next-goal widget renders only the fixed resolver output. Skill XP and specialization do not have a player-facing preparation surface | Players cannot compare tracks, choose a development direction or understand why a challenge is locked | Add a compact Progression section to the existing Upgrades/Hub flow: account XP, six skill tracks, specialization slots, selected node effects, next unlock and challenge risk. Keep the mobile layout scrollable and preserve existing controls | Four desktop/mobile sizes show readable XP and skill state, all actions meet existing display-pixel minimums, focus returns correctly and no text is clipped |
| KIA grants a fixed participation reward but repeated failures have no recovery state | Two isolated KIA runs left `raids_completed` at 0 and granted 45 XP each; settlement preserves safe-pocket, Soulbound and insured rules but exposes no failure streak or recovery offer | A player who repeatedly loses can receive the same small XP payment while lacking a deliberate way to stabilize the next attempt | Add a durable, bounded failure streak and one-time Recovery Cache offer after two recent KIA/abandon outcomes. The cache supplies starter-tier medical/ammunition support or a capped insurance discount, is consumed atomically at deployment and never grants credits, loot or XP directly | Repeated KIA/abandon increments the streak once, extraction clears it, the cache appears at the threshold, failed save rolls it back, and repeated claims cannot duplicate supplies or discounts |
| Trophy perks stack globally but are not tied to a choice or milestone presentation | `compute_trophy_perks()` sums all earned trophy stats, including the Sovereign's combined loot/XP perk; no progression panel explains the cumulative result | The permanent reward is real but opaque, and the 12-trophy objective has no intermediate mastery feedback | Preserve all existing trophy arithmetic and add a read-only trophy mastery summary with earned count, active aggregate effects and the next unearned reward. Do not replace or respec existing trophies in this sprint | All 12 trophies, duplicate defeat callbacks, reload and legacy profiles retain one copy and the same computed aggregate |

## Progression contract

### Account progression

`GameState` remains the authoritative owner of durable account progression. Existing `level`, `xp`, `skill_xp`, credits, Essence and trophy fields keep their current semantics. An optional `progression_state` dictionary is added to the schema-v2 payload and normalized on load:

```text
progression_state = {
  total_xp: int,
  selected_specialization: String,
  equipped_nodes: Array[String],
  unlocked_nodes: Array[String],
  recovery_streak: int,
  recovery_cache: Dictionary,
  acknowledged_goals: Array[String]
}
```

Missing fields use deterministic defaults. Unknown future node and goal IDs are retained in optional collections but never enter active calculations. Negative values, duplicate IDs, oversized strings and malformed dictionaries are rejected or normalized without replacing the existing profile. Save failure restores the complete pre-action snapshot.

The existing `xp` remainder and level-up payout remain authoritative for compatibility. `total_xp` is an additive ledger used for display and milestone checks; legacy profiles derive it from their current level and remainder when first loaded. No existing player loses a level, skill XP, credits, Essence, trophy or unlock.

### Skill tracks and specialization

The six existing tracks stay data-driven and capped at level 20. Activity sources retain their current track ownership:

| Track | Existing sources | Base emphasis |
|---|---|---|
| Combat | enemy and boss combat | weapon damage |
| Survival | treatment and survival actions | health and stamina |
| Crafting | manufacturing and craft claims | yield chance |
| Engineering | construction and powered builds | build and turret durability |
| Tech | abilities and technical actions | ability cooldown and drone battery |
| Exploration | extraction, loot and world objectives | movement and loot value |

Specialization definitions use stable IDs and bounded modifiers rather than generated combinations. The first choice unlocks after account level 3 or two successful extractions, whichever comes first. A profile equips one primary discipline and up to three nodes from that discipline; nodes unlock at account levels 3, 6, 10 and 15, with track-level prerequisites where useful. Respeccing is available in the Citadel at a fixed Essence cost, clears only selected nodes and never removes earned XP or content unlocks.

Initial disciplines:

| Discipline | Intended play | Example bounded nodes |
|---|---|---|
| Vanguard | direct combat and survival | resolved weapon damage, shield recovery after a kill, capped KIA medical retention |
| Pathfinder | movement, extraction and discovery | route stamina, scan duration, extraction payout choice |
| Engineer | construction, drones and abilities | build durability, drone battery, ability energy regeneration |

The listed modifiers are examples of the first catalog, not hard-coded branches. Each node declares its target stat, rank, cap, prerequisites and UI text. Multiple disciplines may be added later without changing the save boundary. Existing skill bonuses remain the base layer; specialization is an additive, bounded layer with one authoritative stat aggregation function.

### Challenge access and risk

Challenge access is represented by stable definitions, not UI-only conditions:

| Content | Fresh access | Unlock requirement |
|---|---|---|
| Standard | Open | None |
| Veteran | Locked | Account level 3 or two successful extractions |
| Nightmare | Locked | Account level 8 and two boss trophies |
| Chaos | Locked | Account level 15, six boss trophies and one S-rank extraction |

Mutators become available by account level and successful extraction milestones, with all seven definitions retained. A deployment may select at most three mutators and at most one mutator per compatibility group. Each challenge definition declares risk points; the default cap is 6, with a level-15 extension to 8. A legacy profile that already has a higher valid selection is not silently stripped during hydration. New edits and deployment validation report the required unlock or risk reason and leave the old selection intact when rejected.

The release preserves the existing difficulty and mutator multipliers as the base reward values. The briefing adds the aggregate multiplier, risk points, selected exit bonus and expected failure pressure. No challenge reward is paid before the existing authoritative extraction settlement.

### Failure recovery

`recovery_streak` increments once for KIA or explicit abandonment after settlement and resets on a successful extraction. At two consecutive failed outcomes, the Citadel presents one Recovery Cache claim. The cache is one of two deterministic, bounded offers chosen from the current missing supplies: starter medical/ammunition stock up to a fixed cap, or a capped insurance discount on the next eligible deployment. Claiming consumes the cache transactionally and resets only the offer, not the failure streak. A successful extraction clears both. Soulbound, safe-pocket and insurance behavior remain unchanged.

## Player-facing flow

1. A fresh player sees the first objective, current account XP, the first available specialization milestone and the next challenge requirement in the Hub.
2. After the first successful extraction or level milestone, the player chooses Vanguard, Pathfinder or Engineer and sees the selected nodes' exact effects.
3. The next-goal widget prioritizes an actionable objective: an available unlock, a selected specialization node, a pinned project/contract, a challenge requirement or the recovery cache.
4. Before deployment, the briefing shows locked challenge reasons, mutator risk, aggregate reward multiplier and the resulting progression forecast.
5. After KIA, the debrief reports the updated failure streak and the recovery threshold without changing the existing loss receipt. After the threshold, the Citadel offers exactly one atomic recovery action.

## RED coverage and acceptance

The RED suite will reproduce the following before implementation:

1. Fresh challenge access rejects Veteran, Nightmare, Chaos and locked mutators while Standard remains valid.
2. Existing saved challenge selections hydrate without being lost; new invalid edits roll back.
3. Risk points, compatibility groups, maximum mutators and reward multipliers are deterministic and stored in the departure manifest.
4. Account XP boundary, multi-level XP, total-XP derivation and level-up rewards remain exact.
5. Each of the six activity sources advances only its declared skill track and caps at level 20.
6. Specialization selection, node prerequisites, duplicate rejection, stat aggregation, respec cost and failed-save rollback are atomic.
7. Legacy schema-v2 saves without `progression_state` receive valid defaults; future node IDs remain preserved but inactive.
8. The next-goal resolver handles fresh, partial, all-trophy, challenge-ready, pinned-project and recovery states without stale priority.
9. KIA, abandonment and extraction update recovery streaks exactly once; cache claims cannot duplicate supplies, credits or insurance changes.
10. Trophy aggregation and duplicate boss settlement remain unchanged.
11. Hub progression controls render and remain usable across desktop, landscape phone and portrait phone sizes with existing touch minimums.
12. Existing F9, mechanics, manufacturing, armor/equipment protection, settlement retry, mobile, rendered and performance gates remain green.

## Delivery and release gates

1. Add `tests/progression_checks.gd` and wire it into `tests/mechanics.gd` with failing access, specialization, goal, recovery and compatibility assertions.
2. Implement data-driven progression definitions and authoritative normalization in `ProgressionEngine`/`GameState` without changing schema version.
3. Integrate departure validation, briefing/debrief receipts, Hub progression controls and next-goal presentation while preserving existing input and modal behavior.
4. Run isolated parser, RED-to-GREEN mechanics, F9 Home/Raid, manufacturing, mobile/responsive render, headless and llvmpipe performance checks. Compare headless P95 with the v0.14.2 baseline within 5%.
5. Update the README and add `docs/releases/sprint-15.tdd.md` with exact evidence and known limits.
6. Set Early Access version `v0.15.0` in the GitHub title, tag and Android version name. Push `main`, wait for the automatic workflow, verify Android 15 install/update, all 14 public assets and all package digests before beginning Sprint 16.

Physical Android progression feel, hardware-controller traversal, long-session balance, accessibility with every future localization and post-release content scale remain hands-on limits. Massive expansion catalogs and new progression families remain post-release work, while this sprint's definitions and save boundary are designed to accept them.

## Integration decisions and evidence boundaries

The standalone audit printed results alongside autoload compilation errors. Its numbers require confirmation in the integrated runner. The initial isolated regression run independently reproduced the access failures. The 35.898× combination is the old **extraction XP** factor for Loud on Chaos with all seven modifiers, before armor and trophies. `resolve_raid_outcome` uses a separate credit fee. Skills each advance from their own activities; the simultaneous bonuses in the probe came from explicitly assigning 150 XP per track. These are scripted scenarios, with no human balance verdict.

Adapt the visible next-rank thresholds of a skill tree and the explicit risk budget of a challenge board to short expeditions. Keep all 12 sectors accessible. Preserve the four starting modifiers including Blood Moon and Fast Collapse, open Double Loot at level 3 or two extracts, Overcharge at 5 and Infinite Swarm at 8. Risk 1 for Low Gravity, 3 for Swarm, otherwise 2. Overcharge and Blade Mastery compete for the same slot. Older selections retain individual access, but a conflicting or oversized list requires editing or a one-step reset before launch. Current profiles cannot acquire access by reloading an illegal selection.

| Context | Authority and cost | Result / failure |
|---|---|---|
| Citadel | Hub → Progression → GameState; one free discipline, four possible nodes per discipline at 3/6/10/15, three equipped, 25 Essence to reset | Two extracts also unlock the first node. Level 15 options require one relevant skill rank. Save before showing success. Restore affected fields on write failure. |
| Deploy | Hub and portal → RaidSession; legal selection only | Commit difficulty, mode, risk, nodes and route-independent rules. Obsolete selections can be cleared without cost. |
| Active / interrupted | Existing actions → GameState skill and account XP; no build changes | Live XP and equipment effects apply. Closing restores the paid departure checkpoint. |
| Settlement / debrief | One locked result → frozen save payload | Retry the same outcome. Count S only on extraction; remember a Chaos Zero-Rift S separately. KIA gives 45 base XP, abandonment zero participation XP. |
| Recovery | One claim per losing streak after two losses | Top up to one medkit and 30 kinetic rounds across prepared and stored stock, or reserve up to 40 cr off insurance when stocked (40 cr premium floor). Reserve on claim, apply at purchase, refund actual premium on cancellation, expire on insured departure or successful extraction. This avoids reminting plunder on repeated abandon. |

Worked journey: 650 cr, 120 Essence, 0 XP → 750 Combat XP crosses 250 + 500, yielding level 3, 850 cr and 170 Essence. Choose Vanguard and equip Breach: Combat 5 gives 1.15× plus 0.04 = 1.19× before other layers. A reset leaves 145 Essence and the same Combat XP. At the Loom the Trail Pack competes for 420 cr, 6 Iron and 4 Copper, leaving 430 cr, 4 Iron and 4 Copper from untouched starter stock. Buying it does not change skill prerequisites. At two losses with 12 rounds and no medical stock the single cache adds 18 rounds and one kit, never FiR. Verify the actual stash including physical equipment before either item moves. Use text reasons, existing save chime and restored focus, plus 44-display-pixel actions. Keeping earned base skills while limiting the equipped choices gives players a reason to plan without forcing them to regrind their toolkit.
