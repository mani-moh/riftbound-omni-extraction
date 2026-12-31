# Sprint 9.5 • Armor, damage and equipment protection

Source: approved live audit of Sprint 9 (`47023a7`). Godot 4.5 stable, GL Compatibility, schema v2. Commands use `GODOT=/home/ubuntu/.local/bin/godot4.5` and temporary profile wrappers. The tests use native Godot scenes, synthetic input, controlled resource setup and manual simulation ticks.

## Evidence

| Journey | Failing checkpoint | Passing result |
| --- | --- | --- |
| Manufacture a 280 cr Vanguard chest from fresh stock, preserve a spare, simulate a failed Hub repair, insure for 150 cr, take shield and torso hits, swap, patch, die and reload | `89dae23`: ten failures including shield-only injury, repair rollback and identical receipts | `57e5cbc`: `tests/run.sh` 2,242/2,242. With 20 shield and 60% condition a 50-point torso impact leaves 72.664 of 100 HP. Field repair reaches 75; the other copy remains at 87. |
| Test all 15 models at seven condition levels, compare and stress the catalog | `2e5e43a`: missing comparison, inventory protection and index | `f26241f`: 3,043/3,043. A trial change to kit version 2 broke six import checks. The final field is optional within kit version 1. |
| Inspect the live receipt after abandonment or failed extraction write and retry, change repair condition behind a service menu, browse 80 duplicates | `2abaf14`: four mechanics failures, six missing HUD checks | `894fe1b`: 3,055/3,055 and 48/48. Service controls page at 40; the existing Codex still displays every recipe. The UI test restores real HUD anchors after simulated touch layouts. |
| Check physical height of the armor readout across six desktop and phone layouts | `46edfbf`: four undersized readouts | `09ec273`: `tests/mobile_ui.sh` 54/54 at 1920×1080, 1280×720, 1024×768, 844×390, 390×844, 360×800. |
| Lose and remake a piece; reject negative wear, excessive resistance and malformed level data; test discounted repair and specialist retry | `aea0772`: four failures | `tests/run.sh` 3,068/3,068, including F9 home and raid 38/38 each and manufacturing 104/104. See `tests/armor_checks.gd`. |

## Contracts and tuning

- Unlocated physical attacks hit the torso. Projectile ray hits use local heights from the 1.8 m capsule: below 0.65 m lower body, from 1.45 m head. Out-of-range positions fall back to torso. No extra headshot damage. After defensive abilities and shields, physical wear is 0.1 per point of remaining impact, limited by condition. Local resistance scales linearly from 35% to 100% of the piece rating. HP, shield capacity, environmental protection, set effects and storage remain available at zero. Injury checks require health loss. The storm toggle only suppresses ring damage.
- Vanguard retains 0.85× reload time and regenerates 8.05 shield/s at base. Scavenger increases tool swing and search speed, Shadow boosts critical chance and the stealth attack, Hazmat scales environmental damage, and Chrono-Aegis changes cooldown, hold speed and XP multiplier. Test balance in real raids; bonuses apply only to their supported attack paths.
- Original copies display #0; later copies use the persistent shared serial. Worn condition and stored condition retain their legacy save fields behind kit accessors. `armor_extensions` stores optional progression per ID. Missing model data remains owned, with starter fallback. The specialist estimate sums individual repairs. Bulk quotes apply the minimum charge once to the whole equipped kit. Field patches consume two Iron and one Wood for up to 30 points at a 75% ceiling.
- New families declare production, slots and effect parameters in Registry. Catalog indexes supply loot pools, model lookup and modifier compatibility. Resolving a piece applies linear level growth, then up to 32 installed modifier entries in order (skip duplicates and incompatible entries), then clamps. Current growth/modifier properties cover kinetic protection and wear. Adding new equipment regions, effects or growth types still needs corresponding gameplay and UI support.

## Verification limits

`tests/performance.sh` ran three alternating pairs against `47023a7` and `09ec273` before final identity and validation changes. Seed 914009, 600 frames per scene, randomized Director schedule. Median P95 home: 8.072 → 8.081 ms (samples 7.970/8.072/9.280 → 9.668/8.021/8.081); raid plus 18 enemies: 13.137 → 12.546 ms (13.137/13.969/12.343 → 12.384/12.546/12.718). Both medians met the 5% gate. `tests/performance_rendered.sh` completed using llvmpipe at 640×360. Software rendering averaged only 3.4–6.6 FPS across modes; this is a smoke test.

The synthetic stress fixture registered 5,000 families, 50,000 modifiers and queried 1,000 level values (10,000 lookups in about 0.10 s locally). It excludes game assets, physical-device memory and full-catalog UI costs. Service controls are paginated but building searchable quotes still scales with owned inventory. No measured line coverage, hardware controller or physical Android gameplay result. The pre-existing intermittent Godot ObjectDB exit warning remains. GitHub Actions performs release export, signing, emulator installation and checksum verification after push.
