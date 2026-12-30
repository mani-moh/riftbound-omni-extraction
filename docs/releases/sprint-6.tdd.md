# Sprint 6 • Manufacturing

Source: the approved workstation proposal and its eight player journeys. The first reproducer is commit `631dd72`: the isolated runner reported **84/85**, with the missing workshop service as the only failure. The original 38 diagnostics passed in both environments.

Run `GODOT="$HOME/.local/bin/godot4.5" tests/run.sh` with the local Linux editor or point `GODOT` at a 4.5 editor. The wrapper imports the project and runs the real Main scene in a temporary profile. It rejects script errors even if the final count looks successful.

| Evidence | Regression and result |
| --- | --- |
| `tests/workshop_checks.gd` | All 104 bills or variants were submitted with their exact materials, including station tier checks. Dependency paths terminate. Fresh stock lacks two Cobalt and one Gold for the MK-II. The raid journey injects those drops, extracts them, refines components, assembles, packs and deploys the drone. |
| `tests/workshop_gear_checks.gd` | Three integration failures at 275/278 exposed disassembly paying credits, inaccessible field Loom service and incorrect emergency repair. The suite now checks material and attachment recovery, exact repair, infusion and refund costs, copy identity and protection. |
| `tests/mechanics.gd` | All eight facility bounds failed at 278/286 after a layout change. The suite checks bounds, visible recipe lists, UI submission, the Codex, cancellation, upgrades, physical E interactions, profile replacement, damage, power, raid heat and 3×3 field assembly. |
| `ui/diagnostics_overlay.gd` | Existing checks exercise the current furnace and brewing scheduler and legacy queue migration through two JSON round trips. The integration test separately checks that F9 preserves field state. |
| Partial collection and fuel | At 299/300, one collection claimed another product's XP. Per-product rewards now survive partial collection. A hopper filled with cold fuel also blocked high heat; a reserved hot slot resolves that case. |

Final local result: **301/301** mechanics, **104/104** bills, **38/38** F9 home and **38/38** F9 raid. Tested the Compatibility renderer under Xvfb with software OpenGL and dummy audio, including 1280×720 station screens and a 530×890 Codex resize. No instrumented line-coverage measurement. Device input, a full economy playthrough and real-time browser cloud sync still need independent playtesting. An intermittent ObjectDB exit warning predates this work.
