# Sprint 15 • Early Access v0.15.0

[Live audit and design](sprint-15.plan.md) · baseline [Early Access v0.14.2](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.14.2), `fde88b0` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The live audit reproduced fresh access to every difficulty and all seven mutators, simultaneous unchosen skill bonuses, stale first-raid guidance after complete trophy state, and repeated-failure settlement with no recovery offer. The first integrated RED checkpoint was **30,540/30,550**. The expanded RED checkpoint was **30,577/30,595** after adding save, specialization, challenge, recovery and repeated-settlement cases.

The implementation adds:

- optional `progression_state` in schema-v2 saves with deterministic defaults, total-XP derivation, future-ID retention, distinct registered trophy counting and failed-save rollback;
- six visible skill tracks with source guidance, three stable specializations, bounded node definitions, prerequisites, three equipped-node slots, additive stat aggregation and a 25-Essence respec;
- authoritative difficulty and mutator access checks shared by Hub selection and departure commit, with explicit risk points, compatibility groups, a three-mutator cap and legacy selection migration;
- stable next-goal IDs covering first extraction, specialization, upgrades, boss mastery, Chaos access, active recovery and Zero-Rift mastery;
- one Recovery Cache after two KIA/abandon outcomes, exact rollback on failed claims, starter-supply top-up without FiR creation and streak reset on successful extraction;
- Hub progression presentation for account XP, all six skills, discipline choices, nodes, respec and recovery, plus deployment-brief risk and lock feedback;
- focused regression coverage wired into the existing mechanics runner and responsive control coverage for all progression actions.

The final integrated run passed **30,595/30,595** mechanics checks. It includes F9 Home/Raid, manufacturing, six-track source isolation and cap, specialization selection/respec, invalid and future IDs, old saves with pre-existing challenge selections, difficulty and mutator risk, departure-manifest snapshots, S-rank state, KIA/abandon/extraction recovery, failed settlement save and one-time cache claims.

## UI and performance

`GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` passed **105/105**. The suite covers six layouts, the existing touch actions, Hub Market and Garage controls, progression discipline buttons, respec sizing, HUD/map readability and safe-area bounds.

| Check | Result |
|---|---|
| Mechanics | 30,595/30,595; F9 Home 38/38; F9 Raid 38/38; manufacturing 105/105 |
| Mobile and responsive UI | 105/105 |
| Headless performance | Home / raid P95 8.344 / 12.692 ms; within 5% of Sprint 14.6's 8.262 / 12.748 ms baseline |
| Rendered llvmpipe | Home / raid P95 144.442 / 113.525 ms; mobile visuals 50.363 / 54.506 ms |
| Release checks | Parser and `git diff --check` passed; target Early Access v0.15.0 |

The rendered benchmark is a Mesa llvmpipe smoke test and does not estimate physical-phone performance. The home P95 varies materially between software-renderer samples; the final run completed without errors. Physical Android progression feel, controller timing, long-session economy balance, complete accessibility review and instrumented line coverage remain hands-on limits. The intermittent Godot ObjectDB shutdown warning and software-renderer V-Sync warning remain known environment warnings.

## Compatibility and roadmap boundary

Existing level, XP, skill, trophy, equipment, ability, contract and settlement semantics remain authoritative. New progression state is optional and does not bump schema version. Unknown future specialization and goal IDs remain stored but inactive. Starter and Soulbound equipment, insurance, safe-pocket rules, companions, drones, vehicles and prior public-release behavior remain unchanged.

No subagents were used for this sprint. The next roadmap step is an intermediate audit sprint that rechecks and improves prior work implemented by DeepSeek subagents before Sprint 16 begins. Massive post-release content expansions remain outside both sprints.
