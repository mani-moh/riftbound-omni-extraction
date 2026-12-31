# Sprint 14 • Early Access v0.14.0

[Vehicle audit and design](sprint-14.plan.md) · baseline `1f22744` · Godot 4.5 GL Compatibility, isolated profiles.

## RED to GREEN

The live audit first reproduced five defects: reused vehicle IDs after recall, a failed Garage blueprint write that left a library entry, Vector3 offsets serialized as strings and producing an empty share code, a frame-less vehicle consuming its bill, and a second repair activation charging again. The same probe measured all seven starter rigs at only 4.18–4.87 m/s after five seconds against listed caps of 18–28 m/s. A sky rig could also climb from an empty battery, solar panels did not feed the rig battery, and shield generators were cosmetic.

`bf701a2` added 45 focused assertions and reproduced those failures. The implementation in `355d9dd` added shared vehicle validation and offset migration, monotonic instance identities in Home and Raid, display-scaled Garage controls, powered lift and shield behavior, solar recharge, useful coasting, and guarded transactional repair and blueprint writes. `tests/run.sh` then passed **30,470/30,470** mechanics checks, including:

- all seven starter blueprints, their calculated bills, 30/60/120 Hz speed stability and coast-down;
- chassis, seat, wheel/lift, mounting-envelope and overlap rejection before payment;
- legacy string offsets, future dictionary fields, share-code round trip and failed-save rollback;
- one-time repair, recall refund, shield battery use, empty-battery lift rejection and F9/F9-style existing checks.

`tests/mobile_ui.sh` passed **94/94**, including Garage test-drive buttons at 1280×720, 390×844 and 360×800, mounted rig telemetry and the existing HUD/map checks. Vehicle buttons are sized with the existing display-scale rule and remain at least 44 display pixels in the phone checks.

## Performance and limits

| Check | Result |
|---|---|
| Mechanics | 30,470/30,470; F9 home 38/38; F9 raid 38/38; manufacturing 105/105 |
| Mobile and responsive UI | 94/94 |
| Headless performance | Home / raid P95 8.200 / 12.297 ms; passed the 5% comparison gate |
| Rendered llvmpipe | Home / raid P95 106.382 / 109.218 ms; mobile visuals 47.108 / 50.501 ms |
| Version and diff checks | Passed; Early Access v0.14.0 |

The vehicle solver remains a bounded CharacterBody3D model with deterministic data-driven part definitions. It uses driven acceleration, strong coasting drag, terrain collision and battery-gated lift. A solar panel adds onboard recharge. A shield generator spends 20 battery to absorb half of an incoming hit. Four cargo cells remain the unit per pod; exact cargo and existing settlement behavior are unchanged. Eight active rigs remain the intended future bound, while the library can grow independently.

No schema migration is required. The loader repairs old `(x, y, z)` offset strings into numeric arrays and preserves unknown blueprint fields. The existing exit-time ObjectDB leak and software V-sync warning remain. Physical Android steering, hardware controllers, long aerial sessions, collision feel and line coverage remain unverified.
