# Sprint 15.5 • Contract catalog and mission integrity audit

## Player promise

Make every faction contract that the Hub offers traceable to one reachable action, one settlement and one durable receipt. This intermediate audit rechecks the only confirmed DeepSeek-authored production change before Sprint 16: the Sprint 11.5 contract definitions in `d3cb7e2`.

Baseline: public Early Access v0.15.0, commit `6f69899`, Godot 4.5 GL Compatibility. The release passed 30,595/30,595 mechanics, F9 Home/Raid 38/38, manufacturing 105/105, mobile 105/105, headless P95 8.344/12.692 ms, Android 15 signed install/update and all 13 package digests. Preserve all 12 contracts and stable IDs, their rewards and prerequisites, five factions, schema-v2 compatibility, old partial contract progress, pin behavior, extraction banking, failed-save retry and post-release expansion boundaries.

This audit scope covers the DeepSeek-authored data only and the boundary code that makes those definitions safe: definition validation, event route classification, dependency graph integrity, sponsor references and test reproducibility. It does not reopen the released contract design or change any current reward, requirement, event source, UI workflow or economic value without a reproduced defect.

## Provenance and previous review

The session history records one confirmed DeepSeek-authored production commit: `d3cb7e2`, which edited only `autoload/Registry.gd`'s `CONTRACTS` array. It added six `requires` edges and two starter jobs. The exact original data check was a temporary Python script outside the repository. A separate read-only reviewer confirmed all 12 definitions, six dependencies, prerequisite identity and acyclicity; its only nit was key order in the two appended rows. Key order has no runtime effect and is not a player-facing defect.

Later controller-owned implementation added `ContractBoard`, schema-v2 restore, settlement, world-event guards, named debrief rows, map guidance, UI pinning and sponsor offers. A later reviewer identified missing build/vault coverage, stale-event checks, multi-run partial-loot coverage, the completed-job/below-Friendly sponsor branch, settlement notifications, self-idempotency and an event denylist. Those runtime requests have since been implemented and covered in `tests/contract_checks.gd`; this sprint rechecks that evidence and focuses on the permanent catalog-integrity gap.

## Live audit and evidence

The audit compared the released catalog rows with commit `d3cb7e2`, read the full 12-entry `Registry.CONTRACTS`, followed all nine contract types through the event index, inspected all event call sites and traced payouts through `_bank`, `settle`, debrief save retry, migration, Hub prerequisites and sponsor stock. The committed runtime suite already contains live loot, build, vault, lore, partial-across-runs, repeat-settlement, lock-guard, sponsor and reload journeys. This is code/test inspection; no claim of manual playtesting is made.

| Observed behavior | Source / reproduction | Player consequence | Audit rule | Verification |
|---|---|---|---|---|
| The exact definition check that accepted `d3cb7e2` lived in a temporary `/tmp/opencode` script | History records “12 exact definitions, six dependencies, no cycles”; repository has no persistent function that validates a supplied contract catalog | A future typo, duplicate ID, unknown sponsor, wrong event route, broken prerequisite or cycle can enter the game without a deterministic definition-level failure | Add a pure reusable validator over a supplied array; it reports all definition errors without mutating live registry data | Current 12 rows validate; synthetic duplicate, unknown prerequisite, cycle, illegal event, non-positive target, malformed reward and unknown faction fixtures fail for the precise reason |
| Contract state is indexed once into static dictionaries | `ContractBoard.prepare()` builds `by_id`, `by_event` and `next_stage`; startup asserts duplicate IDs but does not validate the completed graph or route contract types | A bad definition can be silently unreachable or strand its branch; graph errors may appear later as a missing UI hint or payout | Catalog validation runs before indexes are built and returns stable error codes; index construction remains a bounded one-time operation | Every catalog job has exactly one canonical ID, a supported route, valid faction, positive target and finite non-negative rewards; graph is acyclic |
| Nine route types have different owners and settlement moments | `FIELD_EVENTS`, `bank_splint()`, `settle()` and `MAP_KIND`; world call sites emit kills, builds, harvests, vaults, lore, bosses; extract and loot value settle at extraction; splints bank at home | A valid-looking job with a mismatched event type could never progress, or a field-only job could progress in the wrong context | Define route ownership explicitly: six field events, two extraction-settled types and one Citadel workshop action | Validator rejects any future type without a declared route; tests show each current type has one matching owner and existing live path |
| Six dependency links form distinct chains while six jobs are roots | `Registry.CONTRACTS`; current links are loot→vault, lore→boss, splint→build-3→deploy-4, kill-6→kill-12, harvest-5→harvest-9 | Dependency mistakes can block all access to a branch or allow rewards out of order | Preserve all IDs and edges; validate missing/self edges and cycles using a stable topological walk | Exact snapshot asserts all 12 IDs and six edges, all roots and maximum depth 3 |
| Sponsor deals depend on both one completed job and Friendly standing | `CitadelMarket.EXTRA`, `quote()` and `contract_checks.gd` | Faction progress could appear complete while a sponsor deal remains unavailable, or a catalog row could reference no offer/job | Validate every sponsor offer's job exists, faction matches and rank requirement remains separate from job completion | Five sponsor jobs resolve to the intended faction; completed job below Friendly and Friendly without completion both remain blocked |
| Extraction contract receipts are stored in a frozen settlement payload | `GameState.resolve_raid_outcome`, `RaidSession.confirm_saved`, `ContractBoard.notify_saved`, retry-save modal and current tests | A repeated callback or failed write must not double-bank, lose a signal or advance a follow-up early | Keep settlement authoritative, idempotent and save-gated; add no new reward path | Existing end-to-end suite proves extracted, KIA and abandoned results, failed write/retry twice, exactly-once payout and notification after save |
| Legacy saves may contain partial progress in a later stage | `ContractBoard.restore()` intentionally permits a dependency-locked job with positive old progress | Tightening current eligibility could erase valid player work from schema-v2 saves | Keep this grandfathering behavior explicit and test current definitions independently from migration | Future partial progress remains preserved; new contracts still require their declared predecessor before fresh progress |

## Catalog route contract

| Route type | Owner and time | Reachable current source | Valid target |
|---|---|---|---|
| `kills`, `harvests`, `builds`, `bosses`, `vaults`, `lore` | Current active raid; pending until clean extraction | Enemy death, accepted node collection, paid placed modules, boss death, completed vault, interacted surveyed lore terminal | Positive integer; fresh stage progress is capped at its target |
| `extracts`, `loot_value` | Locked extraction settlement only | One clean exit; newly acquired loot reference value that remains in the extracted haul | Positive integer; packed goods and failed runs do not count |
| `splints` | Citadel home transaction | Successful Field Splint craft, after payment and save success | Positive integer; reward and progress roll back with the workshop write |

No new route type, contract content, payout or unlock is proposed. A one-off validator test can supply synthetic definitions without mutating `Registry.CONTRACTS` or the static runtime index.

## Context and transaction matrix

| Context | Legal action | State owner / cost | Destination and failure behavior |
|---|---|---|---|
| Citadel | Pin or unpin a legal job; craft the one home contract; browse all offers | `GameState`/`ContractBoard`; only the defined workshop bill is consumed | Save once; restore pin, stock, XP and rewards on failure |
| Active raid | Positive current-run field events; inspect and track surveyed objectives | `RaidSession.contract_deltas`; no reward until extraction | Pending values are bounded by target and active run ID; stale, post-lock, unknown or non-positive events do nothing |
| Extract settlement | Bank pending field work, one clean-extract event and eligible new-haul value | One locked result through `ContractBoard.settle()` | Freeze payload, save once, then notify; retry repeats the same payload without a second reward |
| KIA / abandoned | No contract progress is banked | Existing loss receipt | Disclose per-job lost/kept counts; retain old banked progress and migration-compatible partial stages |

## Design trade-off

Keep the catalog validator pure and strict while preserving the runtime's existing schema-v2 grandfathering for already-earned partial work. New content definitions receive early diagnostics; old profiles retain the progress their version was allowed to record. Validation owns structural facts only and does not decide balance or rewrite rewards.

## Thin acceptance journey

1. Load the public v0.15.0 profile and validate the live 12-definition catalog.
2. Validate each job's supported event route, sponsor and dependency; verify the six current edges and acyclic graph.
3. Inject synthetic malformed definitions into the pure validator and verify duplicate ID, invalid type/faction, missing/self prerequisite, cycle, target and reward errors.
4. Run the existing real contract journey: craft Field Splint, extract partial kill/harvest/lore/build/vault work, reload, complete follow-ups, test Friendly stock and retry one failed settlement save twice.
5. Verify KIA/abandon do not bank field progress, active-run guards reject late events and all player-facing map/debrief guidance still uses the same stable IDs.

## RED/GREEN and release gates

1. Add `tests/contract_catalog_checks.gd` and wire it into mechanics; RED must show the missing persistent validator and enforce the catalog route/graph guarantees.
2. Implement the pure validator, route-owner metadata and one-time validation at `ContractBoard.prepare()`; preserve `Registry.CONTRACTS` byte-for-byte and preserve schema-v2 hydration semantics.
3. Run parser and isolated mechanics, F9 Home/Raid, manufacturing, rendered mobile and performance checks. Keep headless P95 within 5% of v0.15.0: 8.344/12.692 ms.
4. Record results and limits in `docs/releases/sprint-15.5.tdd.md`; update README only if the player-facing behavior changes.
5. Publish patch release Early Access v0.15.1, verify successful automatic workflow, Android 15 install/update, all 14 files and 13 digests before Sprint 16.

Physical controller play, real Android session timing, rare concurrent cloud saves and future added contract content still require hands-on or later-sprint verification. No subagents will be used.
