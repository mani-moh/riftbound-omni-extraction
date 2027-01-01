# Sprint 14.6 • Abilities, elements and character builds

## Player promise

Make the ability choice on the loadout screen matter in the field. Today Riftbound exposes 31 definitions across four slots and displays cooldown cards, but every cast is effectively free once its cooldown is ready, effects use scattered hard-coded element values, Recon Pulse reports a count without creating map intel, and the saved loadout is one unvalidated dictionary with no reusable preset. After this sprint, a build has a bounded energy budget, abilities carry stable effect metadata, elemental interactions are resolved through one shared contract, scans become trackable run-local intel, and players can save and restore validated ability presets without changing schema-v2 compatibility.

Baseline [Early Access v0.14.1](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.14.1), `e8e9417`. Godot 4.5 GL Compatibility: 30,494 mechanics, F9 38/38 in Home and Raid, manufacturing 105/105, mobile 97/97; headless P95 8.457/12.837 ms. Preserve the six companions, three drones, armor and vehicle protection, starter/Soulbound gear, existing ability IDs and all current raid effects. Sprint 15 owns broad skill progression and specialization; this sprint owns the ability execution contract and four-slot build preparation.

## Live audit and evidence

I traced the real Hub ability tab through saved loadout data, the player input path, cooldown ticking and the Raid World ability adapter. I counted every registered ability by slot, inspected all 31 match branches, followed Recon Pulse into tactical-map data, and checked old-save hydration and failed Market writes. The audit used the released build and isolated profiles; no production changes were made before this proposal.

| Observed behavior | Source / reproduction | Player consequence | Proposed rule | Verification |
|---|---|---|---|---|
| All casts use cooldown only; no ability resource exists | `Player.trigger_ability()` computes cooldown and immediately emits the effect; no player or save field tracks ability energy | Four abilities can be chained without a preparation or conservation decision | Add run-local 100-point Ability Energy with data-driven per-ability costs and 12/s regeneration. A failed energy check has no cooldown, XP, event or effect | Cost succeeds once, empty energy rejects atomically, regen is bounded, extraction/death clears transient energy |
| Definitions have element labels but effects use hard-coded values and no shared interaction resolver | `Registry.ABILITIES` has `element`; `_on_ability_world()` uses literal Fire, Shock, Ice, Acid and Void values across separate branches | Armor, weapon infusion and ability choices cannot form a readable elemental build; tuning drifts by branch | Add stable tags/effect parameters and one `ElementalEngine` contract for priming, shield interaction, slow/stun and compatible infusion modifiers. Keep current values as defaults | All 31 definitions resolve through the contract; element-specific reactions are deterministic and friendly targets remain protected |
| Recon Pulse only emits `"%d Hostiles within 65m"` | `RaidWorld._on_ability_world("recon_pulse")` counts enemies and never changes `navigation_points()` or scan state | The advertised scan of vaults and loot cannot be acted on after the cast | Create run-local `ability_scan` points for nearby surveyed-relevant vaults, crates and lore with a short expiry, no hidden loot contents, and normal Track support | Nearby points appear once, are trackable, expire, and do not alter loot or contract progress |
| The Hub stores one `equipped_abilities` dictionary with no preset model | `GameState.serialize()` stores four slots; `hub_command_modal` renders equip buttons only | Switching between combat, harvesting and boss builds requires manual replacement and invites stale state | Add three named, validated presets with stable slot maps, active preset ID and transactional save/restore. Presets store IDs only and remain optional in schema-v2 saves | Save/load, failed writes, invalid IDs, cross-slot IDs and duplicate preset names are rejected or rolled back without changing the active build |
| Save hydration accepts any string in any slot | `GameState.hydrate()` copies `equipped_abilities[slot]` without checking existence or the definition's slot | A malformed or future save can put an Ultimate in Movement or reference removed content; HUD and cooldown behavior then disagree | Centralize ability-loadout validation and preserve unavailable IDs in presets as inactive entries while keeping the active runtime legal | Legacy saves load, invalid active slots fall back deterministically, unavailable preset entries remain visible and no ability fires outside its slot |
| Ability cards show only name and cooldown | HUD card update reads `ability_cooldowns` and definition `cd`; no energy or cost feedback is present | Players cannot know whether a build can afford its next action | Add an energy readout and cost/ready state to the existing four cards, retaining compact responsive layout and touch actions | Desktop and phone renders show current energy and do not shrink below existing control/readout thresholds |
| Abilities that need a target still consume cooldown before the adapter can do useful work | `trigger_ability()` writes cooldown and XP before target selection in Shadow Step and Kinetic Lift | A miss can waste the build's scarce window and makes failures hard to understand | Keep cooldown reservation transactional for valid casts; target-required abilities return a rejection before cost, cooldown and XP when no legal target exists | No-target Shadow Step/Lift preserve energy, cooldown and XP; valid casts consume once and emit once |

## Ability contract

Each definition remains keyed by its current stable ID and gains optional data fields:

| Field | Meaning | Compatibility |
|---|---|---|
| `energy_cost` | Integer cost from 5 to 45, tuned by slot and effect reach | Missing values use a slot default |
| `tags` | Sorted effect capabilities such as `movement`, `scan`, `shield`, `summon`, `prime_fire` | Unknown tags are ignored by old consumers |
| `effect` | Shared resolver key and bounded parameter dictionary | Existing match adapters remain as compatibility shims |
| `element` | Existing Kinetic, Fire, Ice, Shock, Acid or Void element | Existing values remain unchanged |

Ability Energy is transient raid state. It starts at 100, regenerates at 12 per second while the player is alive and active, and never appears in a save or debrief reward. A cast validates slot, target, session phase and energy before mutating cooldowns, XP, buffs or world state. Energy is deducted once at the authoritative player boundary.

The elemental resolver remains intentionally bounded: Fire primes and damages health, Ice slows, Shock can stun or chain, Acid strips shields/armor, Void pulls or bypasses a portion of shield and Kinetic moves or staggers. Existing effect magnitudes remain the defaults. Friendly or hacked actors are excluded by the shared target predicate. Future variants add tags and parameters through registry definitions instead of adding one branch per content item.

## Build presets and preparation

The Hub keeps the current four-slot active build and adds three optional presets: `Expedition`, `Siege` and `Custom`. Presets can be renamed within a bounded length, saved from the active build, loaded transactionally and deleted except for the active fallback. A preset can contain an unlocked ability ID in its correct slot or an unavailable ID retained as a greyed entry for future content. Loading a preset never spends credits, changes companions, alters weapons or removes abilities; it only swaps the four validated ability IDs and saves the profile. Existing saves without presets receive empty optional presets and the current active build remains intact.

Worked example: a player saves `Expedition` with Recon Pulse, Loot Magnet, Tether Surge and Orbital Rail, then saves `Siege` with Aegis Dome, Arc Overload, Bullet-Time and Supernova. In a raid, Recon Pulse costs its listed energy, creates a temporary map row for nearby vaults and leaves the vault contents hidden. The player can still use a second ability only if the remaining energy covers its cost. A failed energy check leaves the cooldown and build unchanged; returning home preserves only the selected preset and ability IDs.

## Delivery sequence and gates

1. Add RED coverage for missing energy, per-definition metadata, no-target atomicity, element dispatch, Recon Pulse map lifecycle, invalid hydration and preset rollback.
2. Implement the shared ability catalog/resolver and transactional player cast boundary while preserving every current effect adapter.
3. Add run-local energy and HUD feedback, map scan points, validated preset storage and Hub controls; keep the existing keyboard, controller and touch ability actions.
4. Verify all 31 definitions, four slots, six elements, full/empty energy, every preset path, old saves, failed writes, F9, manufacturing, mobile rendered controls, headless/rendered performance and publish v0.14.2. Physical Android ability feel, controller timing, long-session energy balance and instrumented line coverage remain hands-on limits.
