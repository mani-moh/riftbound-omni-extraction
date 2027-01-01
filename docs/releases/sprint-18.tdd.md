# Sprint 18 • Early Access v0.18.0

[Live audit and design](sprint-18.plan.md) · baseline [Early Access v0.17.0](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.17.0), `99e5601` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The audit found that `ui_click` was called by player, garage, inventory, HUD and raid interfaces but absent from the 57-cue SFX registry; unknown cues silently played `hit_tick`. Current motion/flash preferences did not reach enemy, boss, station or Citadel decorative animation. VFX pools were fixed and bounded, but requested bursts were not selected by the existing visual tier. Music changed among three procedural loops by replacing the active stream directly.

Initial RED preserved the v0.17.0 mechanics baseline of 30,695 and failed the missing presentation catalog and registered UI cue contracts. The implementation adds:

- `PresentationCatalog` with stable weapon-class fire cues, cue-reference validation, reduced-motion/flash decisions and a bounded burst-count policy;
- a short, quiet procedural `ui_click` cue; a safe unknown-cue fallback that increments a bounded per-ID diagnostics report rather than masking missing IDs as valid; F9 displays the invalid-cue count/report;
- a two-player, 0.72-second sine-eased music crossfade for the three existing tracks (`high_orbit`, `transit`, `aftershock`). There is no new music content. Volume/mute changes cancel and normalize transitions;
- consistent nonessential reduced-motion and reduced-flash handling for player viewmodel, enemy gait/rotor/hit emission, boss pods/pulses/hit emission, station operation/pulse effects and Citadel decorative animation. Critical AI/gameplay timing, HUD state and collision remain owned by their existing systems;
- burst limits for reduced flashes (≤3), reduced motion (≤8), mobile (≤12) and max-FPS (≤6), with a hard request cap of 64. Pool capacities remain 192 particles and 64 each tracers, casings, decals and projectiles;
- cue catalog coverage including literal `AudioManager.play_sfx` callsites, workshop mappings and every current weapon model; policy/bounds tests plus existing mechanics, F9 and manufacturing tests.

The final isolated mechanics run passed **30,747/30,747**, including F9 Home/Raid **38/38** and manufacturing **105/105**. Rendered mobile/responsive UI passed **128/128**.

## Performance and verification

| Check | Result |
|---|---|
| Mechanics | 30,747/30,747; F9 Home/Raid 38/38; manufacturing 105/105 |
| Mobile/responsive UI | 128/128 |
| Headless P95 | Home / raid 8.241 / 12.437 ms; v0.17.0 baseline 8.350 / 12.641 ms; within 5% |
| Rendered llvmpipe P95 | Home / raid 111.327 / 110.349 ms; baseline 109.754 / 115.438 ms; within 5% |
| Rendered mobile visuals P95 | Home / raid 49.218 / 52.941 ms; baseline 51.739 / 50.540 ms |
| Diff | `git diff --check` passed before final documentation/version change |

The renderer reported that changing V-Sync is unsupported. The intermittent Godot ObjectDB shutdown warning remains. Software-rendered P95 is a smoke comparison, not a physical-device frame-time claim.

## Compatibility and limits

No save-schema version, gear identity, equipment protection, economy, damage, enemy sensing, projectiles, extraction state, route timing or progression rule changed. Cue diagnostics are transient runtime state. Audio synthesis and the three existing track definitions are retained. No subagents were used.

The session verified cue IDs, static presentation policy, mechanics, rendered UI and performance. It did not listen through physical speakers/headphones or certify speaker mix, Android audio latency, spatial playback on hardware, screen-reader behavior or accessibility services. Physical Android/controller and audiovisual usability testing remain outstanding.

The next roadmap milestone is Sprint 19, Performance, Optimization & Platform Compatibility. New authored songs/assets, new biome/weapon content and cinematics remain separate post-release expansion work.
