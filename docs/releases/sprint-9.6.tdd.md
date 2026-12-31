# Sprint 9.6 • Medical, injuries, survival and movement

Source: approved Sprint 9.6 audit of release `b6b21aa`. Godot 4.5 stable, GL Compatibility, schema v2. The user has pre-approved the remaining polishing roadmap; this sprint followed the same audit, regression, implementation and release process.

## Evidence

| Journey | Failing checkpoint | Passing result |
| --- | --- | --- |
| Manufacture and pack a medkit, shield cell, bandages and splint; apply treatment; reject stale and useless actions; settle and reload | `e2f38a9`: 18 failures including missing splint, incorrect capped-heal events, stale run treatment, source substitution, potion refresh waste, unstable weight and sprint | `74141a5`: `tests/run.sh` 3,094/3,094. `139c5e5` adds explicit Sprint settings, injury presentation and exhaustion assertions; final `tests/run.sh` is 3,096/3,096. |
| Treat a bleeding and fractured player, cancel safely, choose partial treatment, splint the fracture and preserve exact supplies | `e2f38a9` live audit reproduced lethal same-frame treatment, source and stale-run defects | `74141a5` and `survival_checks.gd`: lethal bleeding wins before completion, cancellation preserves the source, exact compartments are consumed, actual healing values are emitted, and a splint clears fracture without restoring health. |
| Run while loaded, become exhausted, recover, and estimate travel with a fracture | Audit reproduced four coarse weight thresholds and stamina oscillation; fractured route preview ignored the 22% speed penalty | `74141a5`: `Mobility` centralizes bands and route speed, explicit exhaustion returns at 25 stamina, slide and double-jump costs are bounded, and extraction previews consume the shared walking calculation. |
| Use treatment and sprint controls on touch devices across six layouts | `e2f38a9` baseline had no touch Sprint action | `139c5e5`: `tests/mobile_ui.sh` 58/58, including touch Sprint press/release, visible injury status, bleeding rate, screen bounds and the existing map matrix. |

## Delivered rules

- Medical actions are actor-bound, run-bound and source-bound. A pending treatment reserves its exact carried item until completion or cancellation. Moving or dropping the reserved item is rejected. Lethal injury terminates treatment before completion. A treatment that no longer has a useful effect preserves the item and grants no Survival XP.
- Treatment events report actual health and shield changes after caps. Field Medkit clears bleeding and fracture, Bandage Roll clears bleeding, Nano-Shield Cell restores shield, and Field Splint clears fracture without healing. Existing meals remain available through the established automatic selector.
- Explicit potion selection consumes the selected compartment. Potion refreshes preserve an item when the existing effect is already as long or longer, unless the potion has a separate immediate useful effect. The existing potion grades and durations remain intact.
- Bleeding remains 2.5 HP/s. Injury chance now derives from actual bodily impact severity, and shield-only impacts cannot create injuries. Fracture retains the 22% movement penalty and now affects route estimates.
- Carrying bands are Light below 65%, Loaded through 85%, Heavy through 100%, and Overweight above capacity. Sprint cost, speed and noise vary by band while walking remains possible. The displayed maximum is the actual Overweight boundary.
- Sprint has an explicit exhausted state. Exhaustion starts at zero stamina, delays recovery for 0.85 seconds and re-enables sprint at 25 stamina. Sliding costs 12 stamina and has a 0.65-second re-entry lock. Double-jump costs 8 stamina; ordinary jumping remains available.
- Touch controls expose Sprint, automatic sprint can be disabled, and Toggle Sprint is available in Hub settings. The HUD shows injury labels, actual bleeding rate and `EXHAUSTED` stamina status. Deployment readiness reports whether medical care is packed.
- The proposed Field Splint uses the diagonal recipe `Wood + Iron + Wood`, yields one item, weighs 0.35 kg, stacks to three, and is available through the existing field-craft recipe path. Its pattern remains distinct from Reinforced Timber Plank.

## Verification

| Command | Result |
| --- | --- |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/run.sh` | **PASS mechanics: 3,096/3,096**; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` | **PASS mobile UI: 58/58** across 1920×1080, 1280×720, 1024×768, 844×390, 390×844 and 360×800 |
| `GODOT=/home/ubuntu/.local/bin/godot4.5 tests/performance.sh` | PASS; home P95 8.345 ms, raid with 18 enemies P95 12.801 ms |
| `tests/performance_rendered.sh` | Required final smoke check; software-rendered performance remains a low-FPS environment test rather than a device-performance claim |

## Known limits

- The final implementation keeps injuries expedition-local. Armor condition, consumed supplies, XP and settled cargo remain persistent; persistent injuries and long-term medical recovery are deferred to a future survival expansion.
- Medical catalog definitions currently cover the core treatments and existing meal paths. A larger data-driven injury and treatment catalog can extend the same `Survival` service, but detailed diseases, surgery, limb simulation, infection and radiation are deferred.
- Movement estimates use the shared direct walking profile and current condition. Terrain, combat, route obstacles and future traversal-specific modifiers remain uncertainty factors.
- No compulsory hunger or thirst meters were added. Food remains preparation and recovery content for the short-session extraction loop.
- Physical Android gameplay, physical controller handling, long-duration device thermals and measured source-line coverage remain unverified. The existing intermittent Godot ObjectDB exit warning remains.
