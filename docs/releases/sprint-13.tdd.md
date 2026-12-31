# Sprint 13 • Early Access v0.13.0

[Sector audit and design](sprint-13.plan.md) · baseline `16de33f` · Godot 4.5 GL Compatibility on Linux, isolated profiles.

## Evidence

`31ab0ec` reproduced 77 failures in `tests/sector_checks.gd` through the live extraction matrix. The first implementation left 24 failures because the proposed starter crate was inside the amber radius of a vault. Moving the existing supply to (−6,18) put it in green territory. `1871bd9` passed all 30,367 mechanics assertions including both modes in all 12 biomes, F9 38/38 in each world and manufacturing 105/105. The matrix checks sector selection rollback and persistence, stock counts, guard placement, survey and spent-cache removal, local clearance and original route rules.

A separate Main deployment sweep sampled 12 points at a four-metre radius around each exit, breaker, vault, lore and fishing site. Worst height change fell from 3.22 m to 0.15 m. No center point was obstructed in the second sweep. The nearest crate was 18–19 m away. A point test cannot certify a walkable path through every obstacle or player build.

| Check | Result |
|---|---|
| `tests/mobile_ui.sh` | 82/82 rendered assertions |
| `tests/performance.sh` | Home / raid P95 8.277 / 12.747 ms, within 5% of 8.242 / 12.617 |
| `tests/performance_rendered.sh` | llvmpipe 103.573 / 119.143 ms; mobile visuals 47.463 / 51.027 ms |
| `git diff --check`, `tests/release-version.sh`, read-only version selection | Passed, v0.13.0 |

## Limits

The regional point tracks the cache approach, with its named landmark 13 m farther out. Clearing and relocation affect scenery and pickup placement. The profile format, equipment identities, route payments and supply count are unchanged. Terrain is deterministic; guards can patrol away from their initial positions. The tests do not certify every path, physical Android gameplay, gamepad hardware, line coverage or distant lettering. The intermittent ObjectDB shutdown warning and software V-sync message remain.
