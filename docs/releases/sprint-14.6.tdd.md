# Sprint 14.6 • Early Access v0.14.2

[Live audit and design](sprint-14.6.plan.md) · baseline [Early Access v0.14.1](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.14.1), `e8e9417` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The audit traced all 31 ability definitions through the Hub, player input, cooldown update, Raid World adapters, map and save hydration. The RED suite confirmed 36 intended failures in the released code: definitions had no energy/tags/effect metadata, no run-local energy existed, presets had no API, Recon Pulse created no map intel, invalid slot IDs survived hydration, and a no-target ability reserved its cooldown. The first integrated RED checkpoint was **30,495/30,531**.

The implementation adds:

- stable `energy_cost`, `tags` and `effect` fields for all 31 existing ability IDs, with `AbilityEngine` providing default metadata, slot validation and a shared bounded elemental reaction contract;
- run-local 100-point Ability Energy with 12/s active regeneration, atomic target and cost validation before XP/cooldown/effect mutation, and HUD energy/cost feedback;
- Recon Pulse `ability_scan` map points for nearby vaults, crates and lore, with eight-second expiry and normal Track behavior while keeping loot contents and progression untouched;
- validated `Expedition`, `Siege` and `Custom` preset storage plus transactional save/load/delete methods. Old schema-v2 saves receive optional defaults, invalid active slot IDs fall back to the current legal build, and unavailable preset IDs do not enter the active runtime;
- representative Fire, Shock and Acid ability branches routed through the shared elemental resolver while retaining existing effect magnitudes and friendly-target protections;
- Hub controls for loading presets and saving the active four-slot build as Custom. Existing keyboard, controller and touch ability actions remain unchanged.

The final integrated run passed **30,538/30,538** mechanics checks. New assertions cover all 31 definitions, four slots, empty-energy rejection, active and downed regeneration, no-target atomicity, Recon scan lifecycle, invalid hydration, future-ID preset retention, preset save/load and existing F9, manufacturing, settlement retry, equipment protection and save compatibility paths.

## UI and performance

`GODOT=/home/ubuntu/.local/bin/godot4.5 tests/mobile_ui.sh` passed **97/97**. The existing six-layout touch suite remains green, including portrait and landscape bounds, the SUPPORT command, HUD/map readability, vehicle telemetry and safe-area checks. Ability energy is a compact bottom-center readout and does not alter the existing touch target minimums.

| Check | Result |
|---|---|
| Mechanics | 30,538/30,538; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| Mobile and responsive UI | 97/97 |
| Headless performance | Home / raid P95 8.262 / 12.748 ms; within 5% of Sprint 14's 8.200 / 12.297 ms baseline |
| Rendered llvmpipe | Home / raid P95 107.879 / 114.787 ms; mobile visuals 50.779 / 56.081 ms |
| Release checks | Release numbering and `git diff --check` passed; target Early Access v0.14.2 |

The rendered benchmark uses Mesa llvmpipe and is a smoke test, not a phone performance estimate. Physical Android ability feel, controller timing, long-session energy balance, input-device traversal and instrumented line coverage remain hands-on limits. The intermittent Godot ObjectDB shutdown warning and software-renderer V-Sync warning remain known environment warnings.

## Compatibility and expansion

The 31 ability definitions retain their stable IDs and existing costs, elements, cooldowns and effect behavior. New metadata is optional and defaults through `AbilityEngine`; future variants can add tags and bounded parameters without changing the player boundary. Ability Energy, cooldowns, Recon markers and active target state are transient raid data. Presets store only validated slot-to-ID maps in the existing profile payload, with no schema-version bump. Starter and Soulbound equipment, armor protection, companions, drones and vehicle ownership are unchanged.
