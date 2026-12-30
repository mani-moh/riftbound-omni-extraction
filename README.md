# Riftbound: Omni-Extraction

[Download the latest playtest](https://github.com/mani-moh/riftbound-omni-extraction/releases/latest) · [Release builds](https://github.com/mani-moh/riftbound-omni-extraction/actions/workflows/releases.yml)

For a typical Windows PC, download **Riftbound-Windows-x86_64.zip**, extract it and run `Riftbound.exe` beside `Riftbound.pck`. The repository is private, so sign in to GitHub first. Each release also includes Windows x86 and ARM64, Linux x86/x64 and ARM32/ARM64, a universal Mac app, a signed Android playtest APK, a Web build for static hosting, and iOS/iPadOS and visionOS developer projects. Apple device builds require Xcode and your own signing team. Windows exports are unsigned and the Mac app is ad-hoc signed without notarization.

Single-player tactical extraction sandbox. Open `project.godot` in Godot 4.5 (GL Compatibility), then run `scenes/Main.tscn` with F5. The first import generates `.godot/` locally. The `pillowfort-v10` tag preserves the original uploaded source.

## First expedition

- **K → Armory:** select a slot before fitting a weapon. Buy into an empty slot to carry it immediately. With an occupied slot or insured kit, purchases stay home. Buy reserve ammunition here and pack it in the inventory. Your first Vanguard starts with 36 loaded rounds. If you deploy with an empty Vanguard and no spare Kinetic rounds you get one temporary magazine. It cannot be unloaded or sold.
- **Tab:** drag between equipment, carried grids and the Citadel stash. Shift-click for fast transfer. Right-click or select an item for actions. Use **R** to rotate, or **Split** and select a free cell. Set the quantity before selecting a destination button. Search and category filters dim nonmatches without disturbing your layout. Sort consolidates partial stacks. Oversized returns appear below the grid as overflow.
- **1 / 2** select combat weapons, **3** selects the protected tool. Select a carried supply and press **4–9** to bind it. In a raid, press its number to use it. Equipped weapons and armor, fittings, ammunition and all four carried compartments count toward weight. The secure case accepts up to three raw samples, two quick-use supplies or one other eligible item per type. Contents kept on death lose Found-in-Raid status.
- **E** searches nearby containers. Revealed guns can go directly to a combat slot if the displaced gun fits the backpack. Select one to compare, unload or strip fittings. You can drop items in the field and collect them again. Gear insurance follows the specific weapon and armor copies listed at departure. The Citadel shop and storage remain offline during a raid.
- **K → Deploy:** review your exposure, choose a destination and launch. **E** interacts, **H** treats injuries, **M** opens the map and **O** shows exits. **B** toggles construction. Select a prefab to preview it, **R** rotates, left click confirms and right click cancels.
- Field vehicles cost the parts listed on their blueprint. Cargo pods add four local cells each. Recall returns half the paid quantity of each material, rounded down. Home test drives are free. If an ore vein or salvage bundle won't fit, make space and retry.

## Save compatibility

Export a backup from **K → Settings & Save** before updating. The new kit stores per-copy magazines, provenance, armor condition, positions and shortcut assignments within schema v2. Each old owned weapon becomes one copy; excess equipped guns stay in the Citadel. Existing attached parts stay with their weapons. Keep your backup for older builds, which cannot interpret the new per-copy IDs.

## Verification

Run **F9 → Run engine sanity checks** in the Citadel or a raid. For the integration suite, use `GODOT=/path/to/godot tests/run.sh` on Linux. It imports the project and starts Main using temporary user storage. Use the wrapper so tests cannot replace player data.

| Regression suite | Observed on introduction | After fixes |
|---|---:|---:|
| Save isolation, equipment, vehicle costs and recall | 8/25 | 25/25 |
| Armory actions, loot rules and Blitz extraction (cumulative) | 28/37 | 37/37 |
| Harvest, salvage and drone capacity | 37/42 | 42/42 |
| Build toolbar bounds and home prefab preview | 42/44 | 44/44 |

The inventory suite extends those cases with migration, grids, pointer dragging, field exchanges, partial reloads, loss, salvage and returned equipment. F9 separately runs 38 diagnostics. The desktop visual smoke test uses 1280×720. Browser exports, touch devices and a full-length balance playthrough still need independent validation.

## Automatic releases

Every push to `main` triggers **Publish Riftbound playtest**. The workflow tests the game, verifies the pinned Godot downloads, exports a clean copy, checks the packages and runs a headless Linux smoke test. It signs and verifies Android separately. Only the current tip of `main` can become Latest. The previous release remains available if any step fails. A manual run on `main` can retry a failed build; existing published commits are skipped.

The Android application ID is `com.manimoh.riftbound.playtest`. Keep the same signing key for in-place upgrades. Repository Actions secrets `RIFTBOUND_ANDROID_KEYSTORE` (base64 PKCS#12, alias `riftbound`) and `RIFTBOUND_ANDROID_PASSWORD` supply it to the signing step. Back up the original key and password privately. Never put either in the project or a release. Without them publication stops before upload.
