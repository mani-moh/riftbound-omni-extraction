# Riftbound: Omni-Extraction

Single-player tactical extraction sandbox. Open `project.godot` in Godot 4.5 (GL Compatibility), then run `scenes/Main.tscn` with F5. The first import generates `.godot/` locally. The `pillowfort-v10` tag preserves the original uploaded source.

## First expedition

- **K → Armory:** select a slot before fitting a weapon. Buy into an empty slot to carry it immediately. With an occupied slot or insured kit, purchases stay home. Choose **Store at home** to leave a nonstarter weapon behind. Installed parts can be removed and reused.
- **Tab:** select supplies to pack. Your displayed load includes armor, equipped weapons, fitted parts and all four carried compartments. The Safe Pocket keeps small items on death but removes their Found-in-Raid status. It accepts up to three raw samples, two quick-use supplies or one other eligible item per type. Weapons, armor, drones and sealed ammo packs stay outside it.
- **K → Deploy:** review your exposure, choose a destination and launch. **E** interacts, **H** treats injuries, **M** opens the map and **O** shows exits. **B** toggles construction. Select a prefab to preview it, **R** rotates, left click confirms and right click cancels.
- Field vehicles cost the parts listed on their blueprint. Recall returns half the paid quantity of each material, rounded down. Home test drives are free. If an ore vein or salvage bundle won't fit, make space and retry.

## Verification

Run **F9 → Run engine sanity checks** in the Citadel or a raid. For the integration suite, use `GODOT=/path/to/godot tests/run.sh` on Linux. It imports the project and starts Main using temporary user storage. Use the wrapper so tests cannot replace player data.

| Regression suite | Observed on introduction | After fixes |
|---|---:|---:|
| Save isolation, equipment, vehicle costs and recall | 8/25 | 25/25 |
| Armory actions, loot rules and Blitz extraction (cumulative) | 28/37 | 37/37 |
| Harvest, salvage and drone capacity | 37/42 | 42/42 |
| Build toolbar bounds and home prefab preview | 42/44 | 44/44 |

These are behavioral assertions, not a line-coverage measurement. F9 separately runs 34 diagnostics. The desktop visual smoke test uses 1280×720. Browser exports, touch devices and a full-length balance playthrough still need independent validation.
