# Sprint 13.5 • Early Access v0.13.1

[Live event audit and decisions](sprint-13.5.plan.md) · baseline `edc2d0e` · isolated profiles, Linux, Godot 4.5 GL Compatibility.

## Evidence

- `e06e50e` reproduced eight failures in the event checks. The live world retained stale groups, accepted a duplicate drop, lost the convoy reward marker and produced incomplete lockbox rows. Event countdowns, paced admission and terminal receipts were missing. `5a6c0ac` passed 30,381 assertions with the original F9 batch diagnostic intact.
- `1f668fa` reproduced five more failures across burst heat, heavy volleys, weather and replay of rejected proposals in both modes. The second pass reached 30,403/30,403, F9 home and raid 38/38 each and manufacturing 105/105. The drawer test takes real bullion, verifies the partial pickup and checks the exact stash quantity after failed settlement, two retries and reload. It simulates the final empty-box flag separately. A forced duplicate verifies three Ammo Crates at 285 total.
- `tests/mobile_ui.sh` initially failed two new assertions because the test selected a drop while filtering for Exits. It now switches to Intel with the filter button and selects the event row. 87/87 passed including map status, tracked HUD countdown and expiry cleanup.
- Headless home and raid P95: 8.229 / 12.568 ms, within 5% of 8.277 / 12.747. Rendered llvmpipe P95: 103.447 / 110.045 ms, mobile visuals 47.781 / 51.145 ms. Both benchmark scripts, release numbering and `git diff --check` passed.

## Tuning and limits

The first audible firearm volley in each one-second window adds one heat, or two for sniper rifles, launchers and shotguns. Bows and melee add none. Acid Rain reduces the shot hearing radius by 10%; Blizzard and Sandstorm reduce it by 20%. Existing weather damage stays unchanged. Two live signals can overlap, with 12 seconds between accepted starts. Existing signals age during extraction holds. Expiry ends tracking; landed cargo remains available and surviving enemies still fight. The debrief records the incident result separately from the value of extracted cargo. Save schema and protected equipment rules are unchanged.

The automated scenarios use controlled elapsed times and a shortened expiry. Physical controller and Android play, long-session balance and instrumented coverage remain unverified. Intermittent ObjectDB shutdown and software V-sync warnings persist.
