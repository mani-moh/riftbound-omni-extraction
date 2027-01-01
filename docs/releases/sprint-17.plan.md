# Sprint 17 • Onboarding, tutorials and accessibility

## Player promise

Let a new player reach a first successful extraction, keep their equipment, manufacture one useful upgrade and understand their next goal without an external guide; let returning players read, navigate and control the same game with settings that fit their vision, motor, input and motion needs.

Baseline: public Early Access v0.16.0, commit `b0c223a`, Godot 4.5 GL Compatibility. The release passed 30,641 mechanics, F9 Home/Raid 38/38, manufacturing 105/105, mobile/responsive 117/117, headless P95 8.423/12.658 ms, Android 15 signed install/update and all 13 package digests. Preserve schema-v2 saves, player-owned gear and crafting, all current keyboard/mouse and controller bindings, touch input isolation, estate/crew progression, existing screen designs, starter/Soulbound protection, contracts, extraction and every previous regression suite.

This sprint owns the optional first-session guide, contextual instruction, a searchable/ordered Controls & Accessibility center, input rebinding for supported actions, accessible cue/text presentation and configurable touch controls. It does not add a campaign, new mechanics, gate or remove any activity, localize the full game, replace the existing UI or claim certification for a screen reader. All tutorials can be replayed or skipped; gameplay remains available throughout.

## Live audit and evidence

The audit followed a clean-profile boot through the Hub, deployment modal, field input, first interactable, tactical map, extraction receipt, Citadel return and manufacturing journey. It also read the `project.godot` InputMap, `ControllerSupport`, `Main._unhandled_input`, `Player._unhandled_input`, `TouchControls`, Hub Settings, HUD responsive layout, mobile tests, key/tooltip labels and `SaveManager` migration/import paths. Findings below are direct source observations or a fresh isolated profile probe; no implementation changes preceded this proposal.

| Observed behavior | Source / reproduction | Player consequence | Proposed rule | Verification |
|---|---|---|---|---|
| A fresh launch loads the Citadel and exposes 8 NPCs, shops, 6 Hub tabs, construction, inventory and estate controls at once | `Main._ready()` registers modals then calls `load_citadel()`; no onboarding/tutorial state or first-run sequence exists | A new player sees a large system surface and must infer where to begin; the game can be played successfully but does not teach a first path | Add an optional six-step guide: Citadel essentials → pack the starter rig → choose/confirm a Standard deployment → collect/search a surveyed cache → track and hold Perimeter → return and craft/claim one useful upgrade. Each step is a small non-modal card anchored to its real UI action | Fresh profile reaches each step through normal signals; skip and pause remain immediate; no rewards are granted by a lesson; checkpoint/reload resumes at the last acknowledged step |
| Main next-objective widget shows an extraction objective, but hides whenever the canvas height is below 460 | `hud_ui.gd::_apply_responsive_layout()` sets `_next_goal.visible = sz.y >= 460`; `ProgressionEngine.get_next_goal()` has existing starter objectives | On short or portrait layouts, the only persistent next action disappears exactly where guidance is most useful | Add a compact, expandable Objective / Guide affordance to the existing touch Menu page and leave the desktop HUD behavior intact. Tutorial cards and controls are placed inside existing scroll areas | 844×390, 390×844 and 360×800 renders expose the objective access affordance; each action remains visible, focusable and at least 44 display pixels |
| Default keyboard shortcuts live in `project.godot` and logic, while most buttons do not show all bindings | InputMap defines WASD, Shift, Space, E, H, R, I, Z/X/Q/F/G, B/U/P/M/K, 1–9 and mouse buttons; `Main` separately handles J/Escape and D-pad previous-tab; README lists selected shortcuts | Players cannot discover the whole control set in the game; different layers can drift and a remap UI would be unsafe if it mutated only InputMap or only code paths | Add a single `ControlCatalog` of stable action IDs, labels, contexts, default events and remap eligibility. Initialize/restore InputMap from the saved overrides before scenes use it. Show keyboard, mouse, gamepad and touch layouts | Catalog entries match live InputMap and hard-coded supplemental actions; changed and default bindings dispatch the same action exactly once; reload/import restores safely |
| There is no input-rebinding interface or conflict explanation | Settings has FOV, gameplay sliders, volume, sprint/touch toggles and performance presets only. Controller bindings are added by `ControllerSupport._enter_tree()` | Players who cannot use a default key/controller layout have no in-game alternative | Rebind eligible keyboard/mouse/gamepad actions in a dedicated Controls section. Capture one event, reject reserved system actions and collisions with an exact message, offer “swap” for safe pairs, support restore-defaults and store overrides as optional schema-v2 settings | Duplicate, reserved, unsupported and stale events are rejected without changing either action; swap is atomic; reset and old-save hydration restore defaults |
| Touch layout is fixed except sprint modes and global visibility | `TouchControls` constructs fixed action arrays/sizes and responsive anchors; Settings has `show_touch_controls`, `touch_auto_sprint`, `toggle_sprint` only | Button size/side/opacity cannot be adapted to reach, dexterity or visual clutter preferences | Add saved control scale, opacity and left/right handed layout presets, preserving the existing default. Reset returns the known 54+ px control floor; hold and toggle sprint remain independent | Six existing screen sizes plus edge safe areas verify bounds, 44-display-pixel minimum, non-overlapping primary actions, press/release cleanup, handedness, reopen and reload |
| Global text size is hardcoded in theme and many screens override sizes locally | `UiTheme.get_theme()` sets size 15; HUD/modal labels use scattered explicit 9–24 values; some labels truncate/clip and some tooltips carry the full string | A user can enlarge system text, but the game has no global size setting and local overrides may remain too small | Add a persisted text scale with conservative 0.85–1.5 multiplier applied through shared theme and helper functions; preserve touch-target sizing, wrap labels and make dense content scrollable | Representative Hub, inventory, debrief, map, crew, workshop and touch render checks at four text scales show no clipped essential actions; size minimums remain |
| Core meaning is sometimes distinguished with color alone or labels assume color categories are recognizable | Difficulty, rarity, elemental reactions, map points, faction and event status use color; some states also have words/icons, others rely mainly on a tint | Color-vision differences or grayscale output can hide state, objective category or urgency | Add a high-contrast presentation option and a non-color cue rule: all actionable status uses a word, shape/icon or pattern as well as color. Provide a color-vision-independent mode for rarity/map badges using short text/symbols rather than a color filter | Render representative alerts, rarity rows, map markers, objective states, error/success and faction controls in normal/high contrast/grayscale screenshots; tests assert accessible labels include the status word |
| Motion and flash reduction are not exposed as accessibility preferences | UI and gameplay spawn particles, warning pulses, damage flash, enemy telegraphs, notification fades and camera/weapon effects; current settings contain visual quality tier but no reduced-motion or reduced-flash flag | A user sensitive to movement/flashing cannot reduce it without using a broad performance preset or abandoning visual information | Add `reduced_motion` and `reduced_flashes` settings; gate nonessential camera shake, screen-space pulses and high-frequency flashes while retaining gameplay telegraph timing, text and collision feedback | With preferences on/off, simulation/damage timing is identical; reduced settings suppress only documented presentation events; saved values survive restart |
| Objective completion and tooltip detail are fragmented across README, NPC prompts, Hub and the map | Starter objectives have a title/detail, but many controls and terms have no in-game glossary or “why blocked” link | A player can be blocked by a missing bill, quest prerequisite or route condition without a consistent explanation or return path | Add a searchable Guidebook with short, data-driven explanations for existing UI, extraction, inventory, crafting, NPC, estate, contract and combat terms. The Guidebook is non-authoritative and links to existing screens | Every current tutorial step has one guide entry; entries contain no alternate cost/rule values; blocked actions link to the relevant tab and explain the exact existing requirement |
| Accessibility and tutorial state are absent from profile versioned state | Settings are optional dictionaries, and save migration preserves unknown settings fields but does not define onboarding progress | A restart cannot resume a teaching flow, and adding preferences risks incompatible profiles or applying input overrides too late | Add optional `onboarding_state` and `accessibility` dictionaries in schema v2 with deterministic defaults, bounded known settings and inert future keys. Input overrides hydrate before player/world actions; unknown action IDs remain stored but inactive | Old v2 save and backup import; malformed values normalize safely; fresh profile begins once; skipped/completed/replay state persists; failed save restores previous state; two-profile hydration has no leakage |

## Thin player journey and tutorial state

```text
First Citadel landing
  → learn interact / Hub / inventory / objective
  → pack familiar medical + ammo supplies
  → deploy Standard in Shattered Metropolis
  → survey/search the nearby green cache
  → open map, track Perimeter and complete hold
  → debrief explains kept haul and next action
  → return home, use existing manufacturing/upgrade screen
  → mark First Expedition complete; allow replay in Guidebook
```

Tutorial state is a compact stable-ID record: `status` (not_started / active / skipped / complete), `step_id`, and a set of completed lesson IDs. Each lesson declares a trigger, target control/signal and optional dismissal action. It never grants items, XP or credits, never gates deployment and never replays after “finish” unless the player chooses Guidebook → Replay. “Skip” closes immediately; “Pause lessons” keeps all current goals and controls available.

## Control and accessibility contract

| Context | Legal action | Owner / persisted cost | Result and failure |
|---|---|---|---|
| Citadel controls | View layout; capture/remap eligible key, mouse or gamepad action; swap, clear or restore defaults | ControlCatalog validates; optional settings override is saved atomically; no credit/material cost | InputMap is updated only after validation; exact conflicting action is named; failed save restores prior mapping and focus |
| Active raid controls | Use currently committed bindings; open Guide/Controls read-only | `Main`/Player consume the same stable action IDs | Changing a binding during an active raid is disabled; guide dismissal never pauses gameplay |
| Tutorial card | Continue, hide, pause or skip | `onboarding_state` saves only acknowledgements | Save failure leaves the prior tutorial cursor and shows a recoverable message; game actions remain available |
| Accessibility settings | Adjust text scale, contrast, reduced motion/flashes, touch scale/opacity/handedness | Saved preferences are display/input configuration; no gameplay stat or challenge change | Preview updates immediately; applying/canceling follows atomic profile save; reset to readable defaults is one action |
| Guidebook | Search category or term, replay a lesson, navigate to an existing screen | Read-only definitions and existing modal navigation | Unknown terms return searchable categories; no duplicated costs or ownership state is stored |

Text scale updates shared defaults plus app-specific size helper calls; screens with fixed local overrides must read the same scale. High-contrast uses theme tokens, while each state retains text/icon status even in default mode. Reduced-motion never changes extraction timers, enemy telegraphs, movement, damage, tutorial trigger timing or controls. Touch customizations affect presentation and reach only.

## Design references, local adaptation and trade-off

Adapt the short contextual teaching and explicit control explanations common to games with multi-system onboarding, then fit them to Riftbound's self-paced single-player expeditions. A short card appears next to the current action, gives one sentence and one visible button, then recedes. The Guidebook is searchable and replayable for returning players. Accessiblity settings stay grouped with controls rather than a hidden diagnostics surface. Keep instruction skippable and use an end-to-end first extraction rather than front-loading an encyclopedia.

Trade-off: reduce tutorial breadth in the first session and rely on an optional Guidebook for specialist systems. This preserves play flow and prevents long mandatory exposition; it requires the existing Next Objective and blocked-action reasons to remain accurate and accessible.

## RED coverage and acceptance

1. Fresh v0.16.0 profile starts the tutorial only once; legacy profile remains unforced until acknowledged; replay and skip persist.
2. First-session triggers follow actual station, inventory, deployment, map, search, extraction, debrief and home-craft events; stale/rejected actions do not advance the lesson.
3. Tutorial cards never cover the active control, consume input accidentally, pause combat or modify inventory/rewards; keyboard, controller, touch and mouse can dismiss/continue.
4. ControlCatalog enumerates all current actions and supplements J/Escape and controller-only paths; defaults match `project.godot`, ControllerSupport and Main event handling.
5. Rebind capture, reserved-action rejection, conflict reporting/swap, reset, serialization, migration and failed-save rollback are deterministic; gameplay shortcuts still isolate correctly from menus.
6. Text scale (0.85–1.5), high-contrast, reduced motion/flashes and touch size/opacity/handedness persist and have sane defaults; none alter gameplay simulation.
7. Non-color labels/shapes remain meaningful for key rarity, map point, faction, difficulty, alert, success and blocked-state visuals.
8. The first-extraction journey has a valid objective/action at each step for desktop, 844×390, 390×844 and 360×800 layouts; no important control falls below 44 display pixels or offscreen.
9. Full mechanics, F9, manufacturing, regression/mobile, rendered UI and performance within 5% of v0.16.0 headless baseline 8.423/12.658 ms.

## Delivery and platform limits

1. Add RED `tests/onboarding_checks.gd` and mechanics wiring before production changes; add keybinding and four-layout rendered assertions.
2. Implement tutorial/guide definitions and optional save state, then central control catalog/remapping, then shared accessibility preferences and touch customization.
3. Wire contextual tutorials to existing canonical events and screens; maintain existing visual identity, mechanics, input handling and schema v2.
4. Document actual tests/limits; set Early Access v0.17.0 in project and Android; push and verify CI, Android 15 update, all 14 assets and 13 digests before Sprint 18.

Physical screen reader behavior, every third-party controller variant, native mobile keyboard/accessibility service differences, localization expansion and ergonomic preference testing require hands-on platform validation. No line-coverage claims will be made without instrumentation. No subagents will be used.
