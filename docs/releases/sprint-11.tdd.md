# Sprint 11 • Early Access v0.11.0

[Audit and plan](sprint-11.plan.md) · baseline `4ef7d6d` · Godot 4.5 GL Compatibility. Tests use disposable profiles. No equipment or account reset is needed. The optional market stock record in schema v2 contains a UTC day and offer IDs. Older profiles start with available stock.

| Player journey | Evidence | Result |
| --- | --- | --- |
| Open the Hub, buy, sell, donate, upgrade or insure; simulate storage failure; reload | `tests/economy_checks.gd` through `tests/run.sh` | `cbb1117` reproduced 16 failures plus a Market formatting error. Insurance already restored its state. `1f979a0` passed 29,712/29,712 after fixing quotes, rollback, craft prices and fishing. |
| Buy Titanium twice; reload, advance and rewind the stock day; barter with no credits | Same suite, including `9682800` | One purchase per offer per UTC day. Test covers older saves and refusal when the stock would overflow. |
| Compare workshop and Armory, check stale coverage, return fittings, choose a faction and recruit | Same suite | All priced retail weapons sell below purchase price. Four craftable models share the capped price with dismantle previews. Tests check returned item projections and protected gear. New prices require a fresh offer. |
| Use daily, barter, sale and donation buttons in portrait and landscape | `tests/mobile_ui.sh`, Mesa llvmpipe | 66/74 at `9682800`, including 10.69-pixel sale buttons on a 360-wide display; 74/74 at `4d49051` after sizing to 44 display pixels at 1280×720, 844×390, 390×844 and 360×800. |
| Identify the newest build and update Android without changing app identity | `bash tests/release-version.sh`, `bash -n` on scripts and a read-only GitHub version selection | `fba4e82` lacked the resolver; `a08024b` passes legacy transition, patch rollover, new minor, rerun and invalid input checks. Live selection returned 0.11.0. |

## Publishing

Set `config/version` in `project.godot` to the floor of a new series (e.g. 0.12.0 for Sprint 12). The serialized main workflow reads the latest public tag, increments the patch for additional builds within the series and reuses the version when rerunning the latest published commit. The export copy carries that version. APK versionCode still follows the workflow run number. Keep app ID, signing identity, existing tags and latest download filenames stable. Releases are public and marked Latest so existing links continue to resolve. Before the official 1.0 release, update the Early Access version validator and labels.

## Limits

The clock is local. Forward clock manipulation and restoring an earlier save can affect stock. An uncollected catch is held in the current world only. Local write tests do not simulate network interruptions. No instrumented line-coverage percentage is available. Controller hardware, physical Android performance and long-term balance remain unverified. Godot intermittently reports ObjectDB instances at shutdown.

## Final isolated verification

With `GODOT=/home/ubuntu/.local/bin/godot4.5` on Linux:

| Command | Result |
| --- | --- |
| `tests/run.sh` | PASS 29,761/29,761; F9 home 38/38 and raid 38/38; manufacturing 105/105 |
| `tests/mobile_ui.sh` | PASS 74/74 |
| `tests/performance.sh` | PASS home P95 8.281 ms and raid with 18 enemies 12.636 ms (Sprint 10.5: 8.362 and 12.886 ms) |
| `tests/performance_rendered.sh` | PASS llvmpipe home/raid P95 103.765/115.523 ms; mobile visuals 47.918/52.741 ms |
| `git diff --check 4ef7d6d` | PASS; shell syntax checks and the simulated version selection/export copy checks also passed |
