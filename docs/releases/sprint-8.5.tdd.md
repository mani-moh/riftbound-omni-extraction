# Sprint 8.5 • Controls, navigation and damage feedback

## Player outcome

Keyboard/mouse, touch and standard controller users share the same gameplay actions. Menus have a visible focus target, a consistent Back path, and a Previous Tab action in the Hub. Incoming damage communicates whether shields or health were affected and points toward a meaningful attacker direction; storm-zone damage can be disabled from Settings without disabling enemy or other non-storm damage.

## Audit findings and changes

The live audit found 37 keyboard/mouse actions in `project.godot` and no joypad events. Player movement already used `Input.get_vector()`, while menu controls frequently set `FOCUS_NONE`. `Main.open_modal()` closed the current modal without preserving a parent route. Hub tabs had `_active_tab` but no history. `EventBus.player_damaged` exposed a source vector, but no UI subscribed to it, and the signal carried incoming amount before armor/shield resolution.

The sprint adds:

- `autoload/ControllerSupport.gd`, registered before the game singletons, adds standard joypad button and axis events to existing actions. It includes left/right stick movement/look, triggers for ADS/fire, face buttons, shoulders for weapon cycling/previous tab, D-pad abilities, Start for Hub, Back for `ui_cancel`, and a quick-heal button. Controller look feeds the existing player look path; there is no parallel combat implementation.
- `Main` keeps a bounded modal history. Opening a child modal records the current modal; Back closes local UI first, then restores the previous legal modal, and finally closes the root modal. The existing settlement/debrief guards remain in front of the route.
- Hub tracks up to eight distinct tabs and exposes `PREVIOUS TAB`; controller Left Bumper maps to the same action. Re-selecting the active tab does not add history.
- Shared button styling now allows focus and adds a high-contrast focus style. Opening/restoring a modal focuses the first visible, enabled Button.
- `EventBus.player_damage_resolved` reports actual shield loss, health loss, source direction and environmental classification after `Player.take_damage()` applies armor, shield and health rules. `ReticleOverlay` maps direction into camera-relative screen coordinates, displays shield/health indicators, treats zero/environment directions separately, and rate-limits new damage audio. New shield, health and environmental cues are synthesized by `AudioManager`.
- `GameState.settings.disable_storm_damage` is saved with existing settings, defaults to false for fresh and legacy profiles, and is exposed as **Disable Rift Storm Zone Damage** in home Settings. `RaidWorld` gates only the collapsing storm-ring call through `_apply_storm_damage`; enemy attacks, directed hazards, acid and other damage still use the normal path.

## Context and ownership rules

| Context | Back / controller behavior | State owner | Failure rule |
| --- | --- | --- | --- |
| Home with no modal | Start/Hub opens the command Hub; Back closes the root modal | `Main` | No stale history entry |
| Nested modal | Back restores the previous legal modal and focuses its first action | `Main` stack; modal owns local selection | Invalid/debrief-blocked parents are skipped |
| Hub tab | Previous Tab returns to the previous distinct tab | `HubCommandModal` | History is bounded to eight tabs and stops safely at its boundary |
| Active raid | Controls remain gameplay controls; Hub/Back routes obey current modal rules | `Player` and `Main` | No implicit abandon or duplicate action |
| Settling/debrief | Existing protected behavior remains | `RaidSession` and `Main` | Back cannot bypass pending save or settle twice |
| Incoming hit | Feedback only after actual shield/health application | `Player` computes; EventBus transports; HUD/audio present | Parried/invulnerable hits produce no normal applied-damage event |
| Rift Storm zone | Optional storm-ring damage only | `RaidWorld` reads saved setting | Setting does not suppress enemy or other environmental damage |

## TDD evidence

| Stage | Commit / command | Evidence |
| --- | --- | --- |
| RED storm setting | `49dbdf6` — `test: add RED coverage for Sprint 8.5 storm damage preference` | Test called the not-yet-existing storm-damage gate and failed with missing `_apply_storm_damage`. |
| GREEN storm setting | `9ce06bd` — `fix: add saved storm-zone damage preference with regression coverage` | Storm gate, legacy default, profile persistence and Settings toggle were implemented. |
| RED controller map | `5563799` — `test: add RED coverage for standard controller action map` | The suite reported missing joypad mappings for core actions and shared Back. |
| GREEN controller/navigation | `c66292b` plus current navigation/feedback changes | Standard joypad mappings, modal restoration, Hub tab history, focus restoration and damage event path pass the integrated suite. |
| Full mechanics | `GODOT="$HOME/.local/bin/godot4.5" tests/run.sh` | **1,291/1,291** mechanics; F9 home/raid **38/38**; manufacturing **104/104**. |
| Mobile UI | `GODOT="$HOME/.local/bin/godot4.5" tests/mobile_ui.sh` | **24/24**. Existing touch movement/look/fire separation and safe-area checks remain green. |
| Performance sanity | `GODOT="$HOME/.local/bin/godot4.5" tests/performance.sh` | Pass: home mean 6.883 ms, raid with 18 enemies mean 7.438 ms in this run. No Sprint 8.5 performance claim is made. |

## Test guarantees

`tests/sprint85_checks.gd`, invoked by `tests/mechanics.gd`, covers:

- joypad mappings for movement, look, fire, ADS, jump, interact, reload, sprint, crouch, heal, abilities, weapon cycling, inventory, Hub, Previous Tab and shared Back;
- nested modal opening and Back restoration;
- Hub Deploy → Armory → Settings → Previous Tab → Armory → Previous Tab → Deploy history;
- directional projection for left, front, zero-vector and rotated-camera sources;
- actual shield/health deltas, environmental classification and ignored invulnerable hits;
- storm immunity, unrelated damage, saved settings, legacy default behavior and the visible home Settings toggle.

## Known limits

- No physical controller is attached, so analog feel, platform button naming, disconnect behavior and controller-specific glyph conventions remain hands-on validation items.
- Xvfb mobile checks simulate touch at logical viewports; they do not replace target-phone testing for audio audibility, cutouts or Android controller drivers.
- Existing ObjectDB shutdown warnings may still appear after the test process; no gameplay test failed because of them.
- The sprint does not add configurable remapping UI, haptics, platform-specific glyph artwork, or broad combat balance changes. Those remain deferred.
