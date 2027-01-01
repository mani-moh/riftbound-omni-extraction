# Sprint 15.5 • Early Access v0.15.1

[Live audit and design](sprint-15.5.plan.md) · baseline [Early Access v0.15.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.15.0), `6f69899` · Godot 4.5 GL Compatibility · isolated profiles.

## Audit result

The confirmed DeepSeek-authored commit `d3cb7e2` changed only `Registry.CONTRACTS`: six dependency links and two starter jobs. The prior independent reviewer confirmed exact IDs/rewards, six existing edges and an acyclic graph; it noted only dictionary-key order. The temporary catalog validator used during that task was outside the repository. This sprint adds a persistent pure validator and rechecks the existing runtime journeys without changing the contract catalog rows or payouts.

The RED run reached **30,595/30,596**: all previous checks passed and the new test failed on the missing persistent validator. The implementation adds `ContractBoard.ROUTE_OWNERS`, `validate_catalog(definitions)` and a one-time validation gate in `prepare()`. The validator reports stable error codes for malformed rows/IDs, duplicate IDs, unsupported routes, unknown factions, invalid targets/rewards, invalid or missing prerequisites, self-edges and cycles. It also checks the five sponsor-job/faction references and returns catalog size, dependency count and maximum edge depth.

`tests/contract_catalog_checks.gd` validates the current 12 jobs and six stable edges and injects synthetic duplicate, unknown route, unknown faction, zero-target, negative-reward, missing prerequisite, self-edge and cycle cases. `tests/contract_checks.gd` remains the live journey coverage for workshop completion, field event routes, vault/build/lore integration, legacy partial progress, sponsor standing, failed settlement writes, retry idempotency, saved notifications and debrief guidance.

## Verification

| Check | Result |
|---|---|
| Parser | Godot 4.5 headless editor scan passed without script errors |
| Mechanics | **30,608/30,608**; F9 Home 38/38, Raid 38/38, manufacturing 105/105 |
| Mobile and responsive UI | **105/105** |
| Headless performance | Home / raid P95 8.424 / 12.798 ms; within 5% of v0.15.0's 8.344 / 12.692 ms |
| Rendered llvmpipe | Home / raid P95 152.408 / 115.185 ms; mobile visuals 48.632 / 52.940 ms |
| Whitespace and release numbering | `git diff --check` and Early Access numbering tests passed |

The rendered home sample is noisy across llvmpipe runs; this final sample completed successfully and does not estimate physical-device performance. Physical Android contract feel, hardware controller play and future catalog additions remain hands-on or later-sprint checks. The pre-existing ObjectDB exit and llvmpipe V-Sync warnings remain environment limits.

## Compatibility and roadmap

No contract IDs, prerequisites, rewards, event types or save fields changed. Schema v2, existing partial-progress grandfathering, extraction-only field banking, sponsor rank requirements, protected equipment and settlement retry behavior remain intact. No subagents were used. Next is Sprint 16 from the revised roadmap; massive content expansion remains post-release work.
