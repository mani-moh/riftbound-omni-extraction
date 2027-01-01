# Sprint 14.5 • Early Access v0.14.1

[Live audit and design](sprint-14.5.plan.md) · baseline [Early Access v0.14.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.14.0), `af08d53` · Godot 4.5 GL Compatibility · isolated test profiles.

## RED to GREEN

The live support audit used the actual Raid World deployment path and a disposable profile. It reproduced seven intended failures in the first RED run: a second carried drone was consumed and replaced the active runtime, MK-II processed a tier-6 salvage prop, MK-III produced only a toast, a companion attacked through a physical wall, friendly targets were not filtered, companions had no downed/recovery state, and no command state existed. The first run was **30,471/30,478**.

The implementation adds:

- one active drone slot validated before consumption, preserving the original ID, battery and collected count on duplicate input;
- authoritative source-tier checks for resource and salvage automation, with full-storage retry behavior unchanged;
- a single MK-III vault ping per deployment, represented as a run-local `drone_ping` navigation point with six-second expiry and normal Track support, without revealing vault contents;
- shared companion line-of-sight and friendly-timer filtering, bounded health for all five active companion definitions, an eight-second downed recovery at 35% condition, and local FOLLOW/HOLD/FOCUS commands;
- HUD condition/command telemetry, the keyboard `C` action and a touch-sized `SUPPORT` command control. Ability specialization and persistent build modifiers remain Sprint 14.6 work.

The corrected focused and integrated run passed **30,494/30,494** mechanics checks. It exercised all six registered companions, all three collector drones, duplicate deployment, source tier 4/6 boundaries, map tracking and expiry, wall cover, friendly targets, down/recovery and command validation. Existing F9, manufacturing, settlement retry, full-storage preservation, save compatibility and protected equipment checks remained green. No save schema change was made; support health, command, active drone runtime and ping markers are transient raid state.

## UI and performance

`GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` passed **97/97** after adding the SUPPORT control and HUD assertions. The action remains at least 54 logical pixels in the automated touch layout, and existing portrait, landscape, map, HUD, vehicle telemetry and safe-area checks remain green across 1920×1080, 1280×720, 1024×768, 844×390, 390×844 and 360×800.

The final local performance samples were:

| Check | Result |
|---|---|
| Mechanics | 30,494/30,494; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| Mobile and responsive UI | 97/97 |
| Headless performance | Home / raid P95 8.457 / 12.837 ms; within 5% of Sprint 14's 8.200 / 12.297 ms baseline |
| Rendered llvmpipe | Home / raid P95 107.639 / 118.535 ms; mobile visuals 49.977 / 52.812 ms |
| Release checks | Release numbering and `git diff --check` passed; target Early Access v0.14.1 |

The rendered benchmark uses Mesa llvmpipe and is a smoke test, not a phone performance estimate. Physical Android support traversal, controller feel, long battery sessions, companion combat balance and line coverage remain hands-on limits. The intermittent Godot ObjectDB shutdown warning and software-renderer V-Sync warning remain known environment warnings.

## Compatibility and expansion

Collector and companion definitions remain registry-backed by stable IDs. Runtime state is bounded by one drone and one equipped companion per raid, while definitions can grow independently through the existing data-driven catalogs. Durable stock, equipped companion selection, schema-v2 saves, starter protection and Soulbound equipment are unchanged. A failed settlement still uses the existing retry transaction and does not duplicate support rewards or restore a spent deployed consumable.
