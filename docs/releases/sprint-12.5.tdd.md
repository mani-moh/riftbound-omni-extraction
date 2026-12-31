# Sprint 12.5 • Early Access v0.12.1

[Boss audit and tuning](sprint-12.5.plan.md) · baseline `0105190` · isolated Godot 4.5 GL Compatibility on Linux.

## Reproduction and verification

- `650cd61`: 21 failures in `tests/apex_checks.gd`. The tests cover the 23 registered moves at three phases and the 28-hazard cap, plus live lane, pool, projectile, arena exit, phase, death and save retry cases. `caf6cc8` passed 30,137/30,137. The first implementation broke the existing Skiff lethal-tick and cargo assertions. A nearby imminent hit now resolves before disengagement; the original assertions pass unchanged.
- `876042f`: eight failures across two outcomes. The synthetic decoy was above the boss after it fell to the terrain; the fixture now measures 10 m from the actual boss. The mobile fixture moves the arena anchor with the boss so it can cast. `d96953d` passed 30,149/30,149 mechanics including F9 home and raid 38/38 each and manufacturing 105/105. `tests/mobile_ui.sh` passed 82/82. The live mortar cue measured 11.25 display pixels at 360×800.
- `tests/performance.sh`: P95 8.242 ms home, 12.617 ms raid with 18 added enemies, within 5% of 8.348 and 12.664. `tests/performance_rendered.sh`: llvmpipe 103.571 / 117.534 ms, mobile visuals 47.587 / 49.337 ms. Both passed. `git diff --check` and release version checks passed.

## Rules and remaining limits

The sector boss keeps its health across retreat, drops pending warnings and returns toward its anchor. Damage scales with the existing difficulty preset. A tick applies the strongest overlapping hazard. Ground effects use horizontal footprints, including on elevated positions. Projectile cover uses a swept center ray. The 4.5 s pool can strike once per second; a vortex applies a pull impulse at detonation. The Matriarch uses the ordinary reinforcement admission rules, so a stalker can be relocated or refused. Hunters keep their previous stat multipliers and carry an elite label. Defeat trophies persist on settled loss, and unbanked contract work still requires extraction. Existing saves require no migration.

The attack catalog checks cover generation and budget. Only selected moves and the Colossus reward path received controlled live tests. The standard performance scene does not stress a fully populated boss arena. Difficulty feel, mounted combat, physical Android devices and hardware controllers still need hands-on play. No instrumented line coverage. The intermittent exit-time ObjectDB warning and software V-sync warning remain.
