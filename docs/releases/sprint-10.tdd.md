# Sprint 10 • Loot, exploration and discovery

Source plan: [Sprint 10 audit and plan](sprint-10.plan.md). Public baseline: Sprint 9.7 release `b0bf9f906131`. The project continues under the standing user approval for the remaining polishing roadmap.

## Evidence

| Journey | RED checkpoint | GREEN result |
| --- | --- | --- |
| Audit canonical loot identity, duplicate display names and provision categories | `2d4e44b`: new loot checks failed on the duplicate Vault Keycard name and undeclared provisions | Final `tests/run.sh`: **29,562/29,562**. Vault Keycard has one canonical intel definition and provisions use the declared consumable category. |
| Sample tier-one, tier-two and tier-three seeded container rolls | Live audit found tier-one Epic/Legendary/Rift-Mythic leaks, including a Zero-Point Artifact and Solar Beam Rifle | Final suite checks 1,500 seeded supply rolls and all eight profiles. Tier one caps at Rare, tier two at Epic, tier three may reach Rift-Mythic. |
| Preserve source identity through search and pickup | RED checks found rolled entries lacked stable source metadata | Rolled entries carry `definition_id`, `source_container` and `source_tier`; search displays the tier ceiling and pickup resolves exact definition metadata. |
| Pack, extract and reload a canonical Vault Keycard | RED check found the legacy display key did not route through the active field path | Keycard pickup normalizes to `Vault Bypass Keycard`, preserves its FiR quantity, and extraction banks exactly one usable gadget without duplication. |
| Keep previous gameplay and platform contracts green | Sprint 9.7 baseline | F9 home 38/38, F9 raid 38/38, manufacturing 105/105, mechanics **29,562/29,562**, mobile UI 58/58 and standard performance passed. |

## Delivered rules

- Rarity selection is capped before category selection: tier one maximum Rare, tier two maximum Epic, tier three maximum Rift-Mythic. Luck shifts probability within that ceiling.
- Loot entries carry stable definition IDs and source container/tier metadata. The search drawer shows the tier ceiling and gives per-item take-all rejection feedback when space or legality blocks a transfer.
- Provisions are canonical consumable definitions with `provision_id` metadata. The duplicate display-name Vault Keycard consumable entry was removed; Intel owns the canonical `intel_vault_keycard` definition, while legacy gadget use accepts the display alias and normalizes it to `vault_bypass_keycard`.
- High-value container guarantees remain: weapon cases produce a weapon, vault/boss/airdrop containers produce contraband, enemy satchels can produce dogtags, and supply/medical/airdrop containers produce a provision. Replacements for over-cap rolls remain bounded and duplicate visible entries are skipped.
- Existing search, capacity, exact equipment copy, FiR, secure-pocket, insurance, duplicate, extraction and optional-sale behavior remains in place. The new metadata is additive and does not alter save schema.

## Verification

| Command | Result |
| --- | --- |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/run.sh` | **PASS mechanics: 29,562/29,562**; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` | **PASS mobile UI: 58/58** |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance.sh` | PASS; home P95 8.177 ms, raid with 18 enemies P95 12.305 ms |

## Known limits

- The loot catalog remains display-oriented for ordinary stackable materials; the stable definition metadata is retained on rolled entries and used at the search boundary. Full per-instance variants for every stackable resource remain an expansion concern.
- The search rhythm remains a short timed reveal with Scavenger speed support. Container-specific search durations, destructible cover and a larger discovery dashboard are deferred.
- Duplicate policy remains category-specific through existing weapon, armor, attachment, drone, gadget and stash paths. A unified duplicate valuation screen is deferred.
- The distribution audit samples seeded rolls and verifies caps and guarantees; it is not a long-term economy simulation. Future economy work should use these source and identity contracts.
- Physical Android loot interaction, controller browsing and long-session device behavior remain unverified. The intermittent Godot ObjectDB shutdown warning remains.
