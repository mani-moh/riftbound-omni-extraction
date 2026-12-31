# Sprint 11.5 • Factions, reputation and contracts

[Plan and live audit](sprint-11.5.plan.md) · starting version `v0.11.0` (`7e0f34a`) · branch `polish/sprint-11.5`.

## Evidence

Godot 4.5 GL Compatibility on Linux, using the disposable profiles created by the test wrappers. The tests drive Main, real modal callbacks and field adapters, with deterministic inputs for rare or expensive cases. Simulated kills and settlement requests do not validate live combat difficulty.

| Journey | RED | GREEN |
|---|---|---|
| Establish five faction paths with preserved IDs | Local catalog comparison at `e5ab356` saw 10 flat contracts | `d3cb7e2`: 12 exact definitions, six dependencies and no cycles. The retained suite exercises each ID, including legacy partials. |
| Craft a splint, lose field progress, return safely, retry a failed write | `a658a52`: 12 failures in `tests/contract_checks.gd` | `1c04274`: 29,798/29,798. `c21ccb3` adds all 12 rewards, three runs and rank boundaries. |
| Retry with 140 of 400 loot value | `c7b5c58`: four failures across two runs, repeated haul and missing saved event | `15be8a5`: replay refused and final events after verified local writes. `54d09f4`: real solar placement and vault reopen checked, 29,838/29,838. |
| Pin a Chrono job, preserve a route, survey, track and bank the reward | `54f1254`: five failures in pin, HUD, map and receipt | `3934c14`: `tests/run.sh` 29,845/29,845, F9 38/38 twice, manufacturing 105/105. `tests/mobile_ui.sh` 78/78 including pin bounds in four layouts. |
| Restore input focus after pinning, report field losses and follow the same sponsor | `21d3c2c` reproduced missing keyboard focus; `044d817` reproduced five guidance and loss failures | `669547a` restored focus. `f2aaf54` passed 29,854/29,854 mechanics and 78/78 mobile. The map uses an outline plus JOB text, and field losses are itemized. |

## Rules and limits

- Per-run counters are provisional. The session freezes progress once at successful settlement and retries the same payload. Clean exit and eligible new haul derive from settlement. Home crafting shares the workshop transaction. Active run checkpoints never include the pending credits. Previously earned progression survives migration without reissuing rewards.
- The 12 jobs grant a combined 3,370 credits, 1,985 base XP and 910 reputation across all sponsors. Home splint and field lore each add 100 credits, 60 XP and 50 rep. Each faction offers one specialist daily order at Friendly after a particular job. Prices are subject to existing discounts and minimums.
- Map rows reflect known locations. Kill, manufacture and construction objectives use instructions instead of exposing hidden enemy or placement data. Daily limits use local UTC. The current mission set has no paid resets or rival reputation penalties.
- There is no instrumented line coverage. Physical Android play, hardware gamepads, interrupted cloud sync and long-session balance remain unverified. Software rendering does not measure phone GPUs. The intermittent ObjectDB shutdown warning remains.

## Performance samples

Both `tests/performance.sh` and `tests/performance_rendered.sh` passed under Godot 4.5 on Linux. Times are P95 milliseconds. The second sample includes the radar and follow-up tracking fixes. The later hint and focus refinements are outside these samples.

| Revision | Headless home / 18-enemy raid | llvmpipe home / raid | llvmpipe mobile visuals home / raid |
|---|---|---|---|
| `3934c14` | 8.315 / 12.861 | 104.330 / 116.532 | 48.444 / 53.989 |
| `f2aaf54` | 8.426 / 12.649 | 105.343 / 112.288 | 50.186 / 54.951 |

The second headless P95 values are within 5% of the v0.11.0 reference (8.281 / 12.636). The second mobile-visuals home sample is 4.7% above the v0.11.0 software-rendered sample (47.918). These are short smoke runs, not frame-rate certification on a phone.

## Final review

`df977f7` reproduced three failures covering older count-only receipts and next-action guidance. `8cf2285` restored those cases and keyed the focus target by contract ID. Final isolated results: 29,857/29,857 mechanics, F9 home and raid 38/38 each, manufacturing 105/105, 78/78 rendered mobile checks. The version-selection tests passed for the v0.11.1 release.
