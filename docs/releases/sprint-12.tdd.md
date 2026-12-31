# Sprint 12 • Tactical encounters • Early Access v0.12.0

[Audit, tuning and acceptance](sprint-12.plan.md) · baseline `5ad6114` · Godot 4.5 GL Compatibility on Linux. No profile migration. The tests use isolated game data.

## Evidence

| Journey | RED checkpoint | GREEN checkpoint |
|---|---|---|
| Approach behind a guard at 30/60/120 Hz, draw attention, lose sight, evade a sniper, leave a failed raid | `43838d8`: 11 failures including vertical melee, instant reacquisition, silent hunter updates and stale grid ID | `4ef5ad7`: 29,877/29,877 |
| Encounter a mixed patrol, provoke a local report, hit a guard, break contact with a physical wall, hack a tripwire target and inspect a drop | `8a4898e`: nine failures including turret occlusion, roster, cap, faction hearing and suppression | `70f0141`: 29,887/29,887 |
| Distract a patrol, collect ore, check rejected events and role supplies across all tiers | `d9cb956`: three failures. The decoy fixture initially placed the listener 55 m above the ground; the listener was moved to terrain height to exercise the 24 m broadcast. | `1c82921`: `tests/run.sh` 29,913/29,913, F9 38/38 twice and 105/105 manufacturing. `tests/mobile_ui.sh` 80/80, including investigation and flank label state in the rendered run. |

`tests/tactical_checks.gd` uses real deployed agents, synthetic positions and explicit AI steps for controlled encounters. It checks shield-independent suppression, shot timing, target swaps, loss and reload. The cap probe fills roster slots with references; the performance run actually spawns 18 additional agents. Mobile checks inspect controls and label state; they do not prove distant text legibility.

| P95 ms | Home | Raid with 18 additional enemies |
|---|---:|---:|
| `tests/performance.sh` | 8.348 | 12.664 |
| Prior headless sample | 8.426 | 12.649 |
| `tests/performance_rendered.sh` llvmpipe | 104.192 | 114.164 |
| llvmpipe mobile visuals | 47.397 | 51.134 |

Both benchmarks passed. Headless results were within 5% of the prior sample. `git diff --check`, release numbering tests and read-only version selection passed. The version floor is 0.12.0.

## Decisions and limits

- Contact reports travel up to 24 m and start investigation. Awareness depends on the faction, facing, crouch and existing stealth mechanics. A hunter starts with a single position report. Suppression lasts 0.55 s with 2.5 s between cover probes. Static cover is sampled on two sides; normal investigation resumes when sight is broken. Complex obstacle routing, guaranteed peeks and explicit formation planning remain outside this local steering solution.
- Reinforcement admission tries the proposed point and up to eight alternatives. A visible or occupied area can reduce the squad size or move guards away from their objective. Current limit: 40 ordinary roster entries plus the sector boss. Standard opening: 18. Role supply swaps only apply to eligible consumable slots; neither dogtags nor additional gear are guaranteed.
- No instrumented line coverage. Physical Android play, hardware gamepad use, long-session balance, obstacle-heavy layouts and full vehicle combat still need playtesting. The existing intermittent ObjectDB shutdown warning and llvmpipe V-sync warning remain. Boss mechanics are scheduled for Sprint 12.5.
