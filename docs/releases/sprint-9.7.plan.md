# Sprint 9.7 • Advanced gunplay, ballistics and shooting range

Status: implementation begins under the standing user approval for all remaining polishing sprints.

Source: live audit of public Sprint 9.6 release `c1e376d`. Godot 4.5 stable, GL Compatibility, schema v2. Existing baseline: 3,096 mechanics checks, 58 mobile UI checks, F9 home and raid 38/38, manufacturing 105/105.

## Player promise

Every weapon should communicate a dependable reason to choose it: distance, handling, penetration, magazine behavior, weakpoint skill and elemental identity should produce measurable outcomes in a real fight and in the Citadel range.

Before: a weapon definition supplies damage, fire rate, spread and range, but ordinary enemy hits pass a raw amount into `EnemyBase.apply_hit`; the enemy consumes shield and health without weapon penetration or distance falloff. `EventBus.damage_dealt` emits the pre-resolution total. Citadel dummies only print a hit notification.

After: the same authoritative weapon impact calculation resolves distance falloff, target armor, penetration, weakpoint and shield/body loss. The player sees actual shield and health damage, range feedback and weakpoint feedback. Citadel targets maintain a resettable state and show a compact damage report.

## Live content and reachability

The registry contains 24 weapon models across Rifle (2), Melee (6), Pistol (2), SMG (2), Shotgun (2), DMR (1), Sniper (2), LMG (1), Energy (2), Launcher (2) and Bow (2). There are 10 attachments across Optic (2), Barrel (2), Mag (2), Ammo (4), four station weapon recipes, and the existing tempering, infusion, reload, insurance, salvage and settlement paths.

All existing weapon definitions remain valid. The new combat fields use stable per-model data with class defaults for old definitions. This keeps existing saves and content compatible while allowing future weapons to declare their own penetration, falloff, recoil and impact behavior.

## Audit findings

| Finding | Evidence | Consequence | Sprint rule | Verification |
| --- | --- | --- | --- | --- |
| No shared ranged impact result | `CombatPipeline.resolve_hit` handles crit and reactions; `EnemyBase.apply_hit` separately consumes shield and HP | Previews and gameplay can disagree; event damage is not actual damage | Add a pure `WeaponImpactResolver` returning distance, falloff, penetration, armor, shield, health, crit and reaction values | Unit matrix across all weapon classes and distances |
| No weapon penetration | `EnemyBase.apply_hit(amount, element, weakpoint, infusion)` has no penetration argument; archetypes have shield but no armor | Heavy armor and anti-materiel choices cannot exist coherently | Add target armor and weapon penetration with bounded residual damage | Target armor and penetration boundary tests |
| No range falloff | `_on_player_fire` raycasts to weapon range and applies unchanged damage | Close-range and long-range weapons have no reliable distance trade-off | Full damage through 50% range, linear falloff to a class/model floor at max range | Distance samples at 0%, 50%, 100% and beyond range |
| Damage event is pre-resolution | `EnemyBase.apply_hit` emits `res.final_dmg` before shield/body consumption | HUD and future contracts cannot show actual shield/body damage | Emit resolved shield and health amounts while retaining the original event signal shape through a new event | Shield/body event assertions |
| Weakpoints are duplicated | Home dummies use a height check; raid hits use another height check; piercing weapons force weakpoints | Weapon-specific hit rules can drift | Centralize region and weakpoint multiplier calculation | Identical seeded weakpoint matrix in raid and range |
| Immediate raycasts have no impact profile | Standard shots use one ray per pellet; special weapons have bespoke paths | Penetration and material interaction cannot be extended consistently | Keep current visuals and special paths, route every hostile hit through the shared resolver | Existing special-weapon regression plus new standard impact tests |
| Citadel dummies are presentation-only | `home_citadel.gd` creates four `target_dummy` StaticBody3D nodes and emits a notification | No repeatable practice loop, reset, score, distance or comparison | Add resettable target state, actual shield/body pools and a range report | Target lifecycle, reset and report tests |
| Weapon handling is mostly hard-coded | `player.gd` applies class recoil and spread bloom directly | Large future weapon catalogs would require controller edits | Add definition-level handling fields with class defaults and preserve current fallback values | All 24 model stats and save compatibility |

## Proposed combat contract

```text
Fire request
  -> weapon definition + owned attachments + condition
  -> aim / spread / projectile path
  -> target region and distance
  -> falloff and penetration
  -> weakpoint / elemental reaction
  -> target shield and body resolution
  -> actual impact report
  -> HUD, sound, damage event and range statistics
```

The first implementation keeps hitscan behavior for existing firearm models. Projectile travel time, bullet drop, material ricochet and network prediction remain deferred. Special weapons retain their current bespoke gameplay behavior, with ordinary enemy applications routed through the shared impact calculation where their paths already expose a target.

### Initial tuning defaults

| Rule | Initial value |
| --- | ---: |
| Full damage range | 50% of weapon range |
| Damage at maximum range | 55% of base after penetration |
| Penetration residual floor | 20% of impact when target armor exceeds penetration |
| Default rifle penetration | 0.20 |
| Default pistol / SMG penetration | 0.12 |
| Default shotgun penetration | 0.10 |
| Default DMR / sniper penetration | 0.42 / 0.60 |
| Default launcher penetration | 0.30 |
| Default bow penetration | 0.28 |
| Weakpoint multiplier | Existing 1.65 plus existing crit bonus |
| Armor damage behavior | Armor reduces health damage; enemy shield remains resolved first |

These values are starting balance, not final economy or combat claims. Existing enemy armor defaults start at zero or a small archetype-specific value, so current fights remain close to their released behavior while the new contract becomes available.

## Shooting range

The current four dummies remain in their existing Citadel positions and visual style. Each becomes a resettable training target with:

- 500 body HP and 100 shield for the initial range fixture.
- A defined weakpoint region.
- Last-hit distance, falloff, penetration and actual shield/body result.
- Total damage, shots, weakpoints, reactions and time-to-reset statistics.
- Reset interaction that restores target state and clears the report.
- No XP, weapon wear, ammunition persistence or progression rewards from range testing.

The range report is a framed tool surface available from the existing Citadel range area. It reuses the weapon stat and impact calculation and does not create a second combat formula.

## Context matrix

| Context | Legal actions | State owner | Failure behavior |
| --- | --- | --- | --- |
| Citadel range | Fire, inspect, reset target, compare weapon behavior | HomeCitadel range session | No XP, no weapon wear and no persistent ammo debit |
| Active raid | Fire, reload, hit enemies, use attachments and infusions | RaidWorld + EnemyBase + GameState kit | Exact magazine and durability behavior remains authoritative |
| Interrupted shot | No partial target debit | Weapon impact service | Ignore invalid target or stale node |
| Settlement | No combat or range mutations | RaidSession | Pending result remains frozen |
| Save/reload | Preserve owned weapon definition references, attachments, condition and magazine | SaveManager + EquipmentKit | Unknown future combat fields remain optional and old copies remain usable |

## Thin end-to-end journey

1. Start with the protected Vanguard Pulse AR.
2. Fire at a range target at close, mid and maximum distance.
3. Verify actual shield and body loss, distance falloff and weakpoint multiplier.
4. Fit an optic, barrel and ammo attachment; compare the resolved stat changes.
5. Reset the target and verify all range totals clear without XP, wear or permanent ammo loss.
6. Deploy, hit an enemy with shield and body health, and compare the combat event with the range result.
7. Reload, extract or die, and verify the existing exact-copy weapon, magazine, attachment, insurance and settlement behavior.
8. Reload the save and verify the combat definition remains compatible.

## Scope

Included: shared ranged impact resolution, model/class penetration and falloff data, actual damage reporting, enemy armor fields, weakpoint centralization, target range state/reset/report, weapon handling definition hooks, existing 24-model regression coverage and responsive range UI.

Deferred: projectile travel time and bullet drop, material-specific ricochet, network rollback, full armor plate ballistics, destructible range cover, recoil customization screens, and additional weapon catalog content for post-release expansions.

## Acceptance criteria

- Every standard hostile weapon impact returns actual shield and body damage.
- Distance falloff is deterministic and bounded at weapon range.
- Target armor and weapon penetration produce monotonic, bounded outcomes.
- Weakpoint calculation is shared between raid and range paths.
- Existing elemental reactions, infusions, special weapons, reloads and exact-copy saves remain intact.
- Range reset clears reports and does not award XP, damage gear or permanently spend ammo.
- All 24 models and 10 attachments resolve valid combat stats.
- Existing F9, mechanics, manufacturing, mobile UI and performance gates remain green.
