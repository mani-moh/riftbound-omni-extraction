# Sprint 10 • Loot, exploration and discovery

Status: implementation begins under the standing user approval for all remaining polishing sprints.

Source: live audit of public Sprint 9.7 release `b0bf9f906131`. Godot 4.5 stable, GL Compatibility, schema v2. Existing baseline: 3,204 mechanics checks, 58 mobile UI checks, F9 home and raid 38/38, manufacturing 105/105.

## Player promise

Every expedition should offer a readable discovery decision: the player can understand what a location may contain, recognize a valuable find, choose what to carry, and trust that the item’s identity, rarity, Found-in-Raid status and settlement value will survive the journey.

Before: eight container profiles already roll six nominal categories, but a live distribution audit found tier-one supply rolls containing Epic, Legendary and Rift-Mythic output. “Vault Keycard” is defined twice under consumable and intel lists; the name-keyed metadata cache silently resolves the later intel entry. Provisions are emitted with category `provision`, outside the declared category list. Search, pickup and settlement mostly work, but loot definitions do not yet provide a strict canonical identity contract for future expansion.

After: loot definitions have unique stable IDs, one canonical category and explicit source semantics. Tier caps are deterministic, container profiles preserve their signature guarantees, and every generated item can be traced from source to search, exact compartment, FiR ledger, extraction, duplicate handling, sale or loss. Exploration rewards communicate risk and value without leaking endgame rarity into early areas.

## Live content and reachable sources

| Content | Count | Reachable source families |
| --- | ---: | --- |
| Loot container profiles | 8 | Supply crate, weapon case, medical box, tech locker, vault cache, airdrop pod, enemy satchel, boss chest |
| Biomes | 12 | Each biome has threat zones, resource nodes, containers and a boss path |
| Weapons | 24 | Weapon cases, airdrops, vault/boss chests, enemy satchels, direct recovery and recipes |
| Attachments | 10 | Weapon cases, tech lockers, airdrops, crafting and field fitting |
| Armor models | 15 | Gear rolls, tech/weapon cases, airdrops, recovery and loom recipes |
| Contraband models | 6 | Supply/tech/vault/airdrop/satchel/boss profiles |
| Intel models | 4 plus canonical keycard identity | Supply/medical/tech/vault/airdrop/satchel/boss profiles |
| Consumables | 7 plus provisions | Medical boxes, supply crates, satchels, airdrops and crafting |
| Raw materials | 16 | Container material rolls, harvesting, salvage, crafting and biome sources |
| Provisions | 7 | Supply crates, medical boxes and airdrops; fishing supplies additional fillets |

The audit sampled 1,000 seeded rolls per profile at tier one and checked 600 seeded rolls per profile across tiers one through three. These are audit samples, not balance guarantees.

## Audit findings

| Finding | Evidence | Player consequence | Proposed rule | Verification |
| --- | --- | --- | --- | --- |
| Tier-one rarity leak | 2,000 tier-one supply rolls included Epic, Legendary and Rift-Mythic entries; examples included Zero-Point Artifact, Solar Beam Rifle and Plasma Whip Blade | Early areas can produce endgame items without the intended location risk | Tier one caps at Rare, tier two at Epic, tier three may reach Rift-Mythic. Rarity selection is clamped before category selection | Seeded 2,000-roll cap matrix |
| Duplicate Vault Keycard identity | `CONSUMABLE_ITEMS` and `INTEL_ITEMS` both define the same display name; cache result is the later intel record | Category, packing, sale and extraction behavior depend on cache order | One canonical stable keycard definition; all gadget use accepts its canonical identity and legacy display key | Metadata collision test and extraction/use journey |
| Undeclared provision category | Supply and medical boxes inject `Registry.PROVISIONS` entries with category `provision`, while `CATEGORIES` declares six categories | UI filters and future category logic can omit or misclassify meals | Normalize provisions to the consumable category with a `provision` marker, or add and fully support a seventh category. Recommendation: consumable | Category and inventory filter tests |
| Profile distributions are not fully explicit | Guaranteed provision injections add an item outside profile weight accounting; high-tier guarantees use separate paths | Displayed profile weights do not equal observed output | Treat guarantees as explicit profile rules and expose them in audit data | Observed distribution equals weighted rolls plus declared guarantees |
| Loot identity uses display names in field storage | Search entries are names; weapons and armor are converted to exact IDs at pickup, while ordinary materials remain display-keyed | Future variants with the same name can collide | Stable content ID remains in rolled entry and is converted through one item-instance factory; legacy names stay migration aliases | Same-name variant fixture, save/reload and settlement tests |
| Search is time-based but not threat-aware beyond tier | All containers reveal one item every 0.35 seconds, modified only by Scavenger harvest bonus | Medical and high-risk containers have identical search rhythm; risk feedback is weak | Keep the readable search rhythm for now, but expose container tier, signature and remaining search state in the drawer | Search state, interruption and reopen tests |
| Take-all is capacity-safe but opaque | `_collect` predicts a destination and stops when a stack cannot fit; take-all reports only “No revealed items fit” | Players cannot see which items fit or why an item was skipped | Preview fit destination and per-item rejection reason before take-all | Mixed full-bag matrix |
| Contraband sale is authoritative but discovery value is split | Reference value, duplicate credits, FiR sale bonus and optional sale are separate paths | Players can confuse new-haul value with immediate credits | Keep the split, add an item-level loot card with reference value, FiR state and expected optional sale | Extraction receipt and sale retry tests |
| Duplicate gear resolution is type-specific | Weapon/armor copies are banked or duplicate-salvaged through existing paths; attachments, drones and gadgets use separate owned stores | Duplicate value and discovery behavior are not represented uniformly | Define duplicate policy per stable category and show it at pickup/settlement | Duplicate matrix across all categories |

## Canonical loot contract

```text
Loot definition
  ├── stable id
  ├── display name
  ├── category
  ├── rarity and base value
  ├── stack and footprint rules
  ├── acquisition tags and container eligibility
  ├── typed destination / instance factory
  └── legacy aliases

Rolled entry
  ├── stable definition id
  ├── rolled quantity and rarity
  ├── source container and threat tier
  ├── revealed / returned state
  └── exact ownership instance when applicable

Settlement record
  ├── exact item identity and quantity
  ├── Found-in-Raid quantity
  ├── new-haul versus packed quantity
  ├── duplicate result
  ├── reference value
  └── optional sale quote
```

Existing save fields remain compatible. Legacy display names are accepted as aliases and normalized at the item boundary. No starter, Soulbound, insurance, secure-pocket, packed-FiR or settlement behavior is removed.

## Proposed rarity rules

| Threat tier | Maximum roll rank | Available rarity ceiling | Intended use |
| ---: | ---: | --- | --- |
| 1 | 3 | Rare | Perimeter preparation and recovery |
| 2 | 4 | Epic | Amber POIs and meaningful upgrade opportunities |
| 3 | 6 | Rift-Mythic | Red core, vault, boss and contested high-risk content |

Luck may shift probability toward the tier ceiling. It cannot cross the ceiling. High-tier guarantees remain explicit: weapon cases guarantee a weapon, vault/boss/airdrop containers guarantee contraband, enemy satchels may guarantee a dogtag, and supply/medical/airdrop profiles guarantee a provision. Those guarantees are included in profile accounting and cannot bypass the tier cap.

## Worked fresh-save discovery journey

1. Start with the current fresh profile and pack the existing starter medical supplies.
2. Enter a tier-one perimeter and search one supply crate.
3. Observe the search timer, revealed count, profile tier and item categories.
4. Take a material bundle, a provision and one contraband item into legal compartments.
5. Attempt take-all with a deliberately full backpack and inspect per-item rejection reasons.
6. Find a tier-two weapon case and compare its weapon/attachment ceiling with the tier-one crate.
7. Open a tier-three vault after the existing keycard or Chrono-Hack path.
8. Verify that a tier-one path cannot produce Epic, Legendary or Rift-Mythic output, while the tier-three path can.
9. Extract with split stacks, secure-pocket items and packed home items.
10. Verify the receipt separates new haul, packed return, FiR quantity, reference value, duplicate resolution and optional sale.
11. Retry a failed sale/save and reload the profile.
12. Repeat with a duplicate weapon, armor, attachment, drone, gadget and canonical Vault Keycard.

## Context matrix

| Context | Legal actions | State owner | Failure behavior |
| --- | --- | --- | --- |
| Active search | Reveal, inspect, take exact item, take-all, close and reopen | LootContainerModal + authoritative container dictionary | Out of range or stale index closes/rejects without removing loot |
| Active pickup | Route to exact legal compartment or equipment slot | GameState + EquipmentKit | No space leaves the item revealed and untouched |
| Active drop/recover | Create a real dropped container and mark world acquisition only once | RaidWorld + GameState | Recovery cannot duplicate world-loot credit |
| Active extraction | Freeze all compartments and FiR ledger | RaidSession + GameState | Pending settlement is immutable and retryable |
| Successful settlement | Bank instances, stack materials, compute duplicates and optional sale quote | GameState + LootEngine | Save failure rolls back the settlement transaction |
| KIA / abandonment | Resolve safe pocket, Soulbound and insurance, lose other field loot | GameState | No post-outcome pickup or sale mutation |
| Citadel | Search stash, compare, sell eligible contraband/intel and inspect discovery history | GameState + UI | Sales re-quote and reject stale stock/price |
| Save/reload | Preserve stable identities, FiR tags, discovery and unknown expansion fields | SaveManager | Legacy display aliases migrate without duplicate ownership |

## Local design principles and trade-off

The useful local principle is “risk makes value legible.” High-risk containers should visibly communicate their tier, signature guarantee and likely ceiling before the player commits time and cargo capacity. This borrows the clarity of extraction games while preserving Riftbound’s fast searches and readable sci-fi presentation.

The trade-off is controlled generosity. A tier-three vault can still produce a low-rarity consumable or material because its profile has multiple categories, but its guaranteed contraband and tier ceiling create a reliable reason to contest it. Making every slot high rarity would erase the decision to search ordinary locations and inflate the economy.

## Implementation order

1. Add RED tests for identity collisions, rarity caps, provision classification, deterministic rolls and complete category processing.
2. Normalize canonical definitions and legacy aliases without changing player-facing names.
3. Clamp rarity selection and make guarantees explicit in container profile metadata.
4. Add rolled-entry source metadata and improve take-all fit/rejection reporting.
5. Reconcile duplicate policy, FiR and extraction receipt fields across all categories.
6. Add discovery history and container/tier feedback to the search drawer and inventory details.
7. Audit biome source tables, vault/airdrop/director events and container placement for all 12 biomes.
8. Run economy, capacity, duplicate, save compatibility, mobile UI and performance checks.
9. Document, push and verify the automatic release before continuing to Sprint 11.

## Acceptance criteria

- Tier-one rolls never exceed Rare; tier-two rolls never exceed Epic; tier-three rolls may reach Rift-Mythic.
- No duplicate stable loot name silently changes category or metadata based on cache order.
- Provisions have a declared supported category and consistent inventory, extraction and sale behavior.
- Every rolled entry retains a stable definition identity and source tier.
- Search, pickup, take-all, drop and recovery do not duplicate or silently destroy loot.
- Exact FiR quantities survive split stacks, secure-pocket rules, extraction and reload.
- Duplicate weapons, armor, attachments, drones, gadgets and canonical keycards have deterministic policies and visible settlement results.
- Existing container guarantees remain intact and are included in distribution accounting.
- All 12 biomes retain reachable resources, containers, vault paths and boss rewards.
- Existing F9, mechanics, manufacturing, mobile UI and performance gates remain green.
