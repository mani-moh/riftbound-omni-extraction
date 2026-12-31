# Sprint 9.7 • Advanced gunplay, ballistics and shooting range

Source plan: [Sprint 9.7 audit and plan](sprint-9.7.plan.md). Public baseline: Sprint 9.6 release `c1e376d`. Implementation checkpoint: `6904d59`.

## Evidence

| Journey | RED checkpoint | GREEN result |
| --- | --- | --- |
| Resolve a Vanguard rifle at close, half and maximum range against shield, body and armor | `54b5ceb`: new resolver and target classes were absent; the test produced the intended compile-time RED | `6904d59`: `tests/run.sh` 3,204/3,204. Full damage holds through half range; the rifle reaches its 0.55 falloff floor at 95 m. |
| Compare target armor and weapon penetration, weakpoints and elemental reactions | `54b5ceb` | `6904d59`: actual body damage decreases with armor, increases monotonically with penetration, weakpoints use the existing crit/reaction calculation, and Fire/Ice reaction data remains in the result. |
| Apply every registered weapon model through the shared impact contract | `54b5ceb` | `6904d59`: all 24 models resolve penetration, falloff floor and recoil fields; every model produces bounded finite impact output. |
| Fire at and reset a Citadel target | `54b5ceb` | `6904d59`: `TrainingTarget` tracks shield/body damage, weakpoints, shots and last report; reset restores 500 HP / 100 shield and clears the report. Range hits award no Combat XP, weapon wear or settlement state. Citadel targets expose `[E] Reset Training Targets` and hit notifications include total, shield, body and distance. |
| Preserve raid and platform behavior | Existing Sprint 9.6 baseline | `tests/run.sh` F9 home 38/38, F9 raid 38/38, manufacturing 105/105; `tests/mobile_ui.sh` 58/58; standard performance benchmark passed. |

## Delivered combat rules

- Weapon stats now include stable penetration, falloff floor and recoil fields. Existing definitions use class defaults, so old saves and all current models remain valid while future definitions can override the values.
- Damage is full through half the weapon's declared range and linearly reaches the model floor at maximum range. Penetration reduces target armor absorption with a bounded 20% residual floor. Target shield is resolved before body health.
- Enemy archetypes now expose small data-driven armor values. Standard hostile and boss weapon hits route through `WeaponImpactResolver`; old `apply_hit` callers remain compatible through the resolver adapter.
- Damage events now report actual shield-plus-body damage for the enemy path. Existing event shape and weakpoint/reaction signals remain compatible.
- Recoil camera kick consumes the weapon's resolved recoil field while preserving existing ADS, class and special-weapon presentation. Special weapon paths remain in place and current tests remain green.
- Citadel targets are `TrainingTarget` instances with 500 HP, 100 shield, exact reports and reset behavior. They do not grant XP, consume durable weapon condition or change the save. Hit feedback reports actual shield/body totals and range distance.

## Verification

| Command | Result |
| --- | --- |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/run.sh` | **PASS mechanics: 3,204/3,204**; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` | **PASS mobile UI: 58/58** across six tested layouts |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance.sh` | PASS; home P95 8.430 ms, raid with 18 enemies P95 12.937 ms |
| `tests/performance_rendered.sh` | PASS under llvmpipe; home P95 105.885 ms, raid P95 118.659 ms; Mobile visuals home 50.579 ms and raid 55.067 ms |

## Known limits and deferred work

- Existing firearm behavior remains hitscan. Projectile travel time, bullet drop, material-specific ricochet, network prediction and full ballistic simulation are deferred.
- Special weapons retain their existing bespoke paths. The shared resolver is authoritative for standard enemy and boss hits and for range targets; a later weapon pass can route every splash, beam and homing sub-impact through the same report without changing the public contract.
- The range currently presents compact hit/reset notifications and stores a structured report on each target. A larger framed comparison dashboard, destructible cover and target distance lanes are deferred to the dedicated range polish follow-up.
- Boss-specific phase behavior remains unchanged. Current boss calls adapt to the shared impact result while preserving phase transitions and hazard logic.
- Physical Android gunplay, physical controller aim, long-session thermal behavior and line coverage remain unverified. The existing Godot ObjectDB shutdown warning may still appear.
