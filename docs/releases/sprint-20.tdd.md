# Sprint 20 • Early Access v0.20.0

[Live audit and certification plan](sprint-20.plan.md) · baseline [Early Access v0.19.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.19.0), `90f3f2d` · Godot 4.5 GL Compatibility · isolated test profiles.

## RED to GREEN

The audit traced a clean profile through authoritative Standard departure, settlement save retry, extraction/KIA/abandonment reloads, legacy import, and next-run access. Existing component suites covered pricing and balance boundaries, contracts, progression, combat, equipment, insurance and outcomes; no numeric balance defect was reproduced, so existing rewards and balance values remain unchanged.

The first on-disk recovery RED run passed **30,774/30,777** and reproduced three failures: valid-backup recovery did not repair the primary, and later writes could rotate a corrupt primary over the good backup. The second RED run passed **30,781/30,786** and reproduced five more future-schema failures: schema-v3 primary data could load over a v2 backup, unsupported status was absent, regular writes could overwrite v3 primary bytes, a future backup could hydrate, and its bytes could be replaced.

The implementation adds:

- quiet, validated primary/backup inspection so expected corruption does not emit engine parse errors;
- promotion of a validated backup into the damaged primary without rotating the backup, and normal-save backup rotation only from a validated primary;
- truthful recovery state when backup hydration succeeds but primary repair cannot write; a later successful supported save clears that recovery warning;
- fail-closed on-disk handling for schema versions newer than v2. Future-schema primary/backup files are preserved byte-for-byte, prevent regular writes from modifying either copy, and surface a startup warning. A future primary is never replaced by an older backup;
- normal writes are also blocked when no validated copy exists and a primary/backup file is malformed. The damaged bytes remain available for manual recovery; an explicit validated current-schema import is the deliberate replacement path;
- Web retains its existing cloud-read fallback after malformed local data. Only a structurally valid cloud profile can hydrate; local recovery is verified before the primary is replaced, and a failed repair remains visible while a later supported save can retry;
- regression coverage for valid backup recovery, failed repair-write preservation, subsequent save/reload, v1 import and v2 continuation, malformed copies, future-schema files, and status reset after compatible data is restored;
- a sequential fresh-profile certification route: Standard deployment, checkpoint isolation, extraction with one simulated write failure and repeated callback/retry, followed by KIA and abandonment with durable reload boundaries, exact starter armor identity, cargo/loss receipts, monotonic run IDs, and next legal deployment;
- rendered mobile/responsive UI as a required release-workflow step before the cap-pressure soak and export.

The final integrated mechanics suite passed **30,797/30,797**, including F9 Home/Raid **38/38** and manufacturing **105/105**. It covers primary/backup recovery, failed repair writes, v1 migration/reload, unsupported future-schema preservation, damaged-copy write blocking, explicit import and validated cloud-profile recovery, and the sequential extraction-retry/KIA/abandonment journey. Mobile/responsive UI passed **128/128**. The final-code cap-pressure soak passed **36,000 physics frames / 10 simulated minutes** at 40 enemies, with 19 tactical-map reopens, 60 checkpoints, 611.3 seconds wall time, static memory 103.1→107.5 MiB, +3 nodes, +0 resources, particle peak 59/192 and all pools at zero at the final checkpoint. The intermittent ObjectDB shutdown warning has appeared in earlier soak runs; it did not appear in this final run.

## Performance

The standard headless benchmark measures 600 frames after warmup for Home and an 18-enemy raid. Final P95 was **8.227/12.542 ms** against the v0.19.0 baseline **8.285/12.680 ms** (−0.7%/−1.1%), within 5%. Static memory was stable at 89.0 MiB in Home and 104.8→104.9 MiB in raid; node peak was 2,696 and resources remained at 157. Citadel/raid ready samples were 1,186/321 ms. All 12 terrain-build samples ranged 157–213 ms in the headless runner.

The final rendered benchmark passed within 5% of the matched v0.19.0 Linux X11/GL Compatibility/llvmpipe 640×360 baseline:

| Scene/tier | v0.19.0 P95 | v0.20.0 P95 | Change |
|---|---:|---:|---:|
| Home balanced | 108.663 ms | 111.791 ms | +2.9% |
| Raid, 18 enemies balanced | 112.514 ms | 109.665 ms | −2.5% |
| Home mobile visuals | 50.104 ms | 49.735 ms | −0.7% |
| Raid mobile visuals | 52.262 ms | 52.323 ms | +0.1% |

The rendered sample reported Citadel/raid ready timings of 1,220/2,727 ms. Terrain build samples covered all 12 biomes, with Sunken Coral Atoll the slowest at 966 ms. These are one-run software-renderer samples, not physical-device targets. V-Sync changes are unsupported under llvmpipe.

## Compatibility and release scope

Save schema remains v2. Legacy v1 profiles still migrate to v2 and can be saved/reloaded. Unknown supported-profile fields remain retained by the existing hydration contract. A newer schema is deliberately not interpreted by this build; its files remain untouched and normal writes are blocked until compatible software handles them. No starter, Soulbound, insured or exact-copy equipment rule changed. No balance, economy, damage, progression gate or reward value changed.

The release workflow now includes the existing rendered mobile/responsive suite as a hard gate. Export/package validation, Linux host smoke, Web static HTTP asset smoke, Android signing/manifest/ABI/alignment checks, Android 15 emulator install/update, current-main guard, all 14 public release assets and the 13 package digests remain required. Physical-device runtime, frame time, thermal, battery, controller, screen-reader and native iOS/visionOS gameplay remain untested.

The Sprint 20 gameplay and certification release is **Early Access v0.20.0**, published at `beed29c`. Automatic workflow `53214651128` succeeded; `main` and tag `v0.20.0` matched that commit, all 14 assets were present, all 13 package digests matched the published checksum file, and v0.20.0 was Latest. The Android 15 workflow step successfully installed and updated the signed APK variants. This record correction is published as documentation-only **Early Access v0.20.1**; it does not change gameplay or save data. Massive content expansions and schema-v3 feature work remain post-release scope.
