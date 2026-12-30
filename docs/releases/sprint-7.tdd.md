# Sprint 7 • Citadel, Construction & Electricity

Source: approved Sprint 7 proposal after a live audit of the Sprint 6 project. The audit reproduced six defects before implementation: disconnected generators shared power, demand underreported, overlapping structures were accepted, nonstructural props supported roofs, floating blueprints were approved and Crystal construction could use a raw Timber bill.

The project now has a single `Construction` transaction boundary. It stages a complete candidate graph, validates sockets, geometry, support, occupancy, estate bounds, access clearance, electrical load and material payment before committing collision bodies or XP. A save failure restores the prior home profile. Field placement uses carried supplies and keeps the same validation path.

| Evidence | Guarantee |
| --- | --- |
| `tests/estate_checks.gd` | Room construction, power rooms, armories, industrial workshops, device displays, exact copy identity, station relocation, lockbox capacity, import/reload, field reconstruction, extraction power loss and restoration, failure rollback, kit billing, estate expansion, catalogue actions and touch-safe navigation. |
| `tests/placement_checks.gd` | Atomic staging, overlap, occupied clearance, ground anchors, two-storey support, ramps and stairs, doors and windows, lights, sockets, rotations, structural cascades, theme bills, upgrades, starter stamps and blueprint payment rejection. |
| `tests/power_checks.gd` | Independent islands, generation versus requested demand, deterministic priorities, relays, switches, manual wiring, batteries, emergency reserves, extraction demand and energy conservation. |
| `tests/geometry_checks.gd` | Actual doorway/window apertures, collision shapes, triangle footprints, ramps, treads, roof clearance, furniture, displays and preview parity. |
| `tests/mechanics.gd` | The prior Sprint 6 journey plus all station, inventory, F9, migration and physical-build checks. |

Local result: **927/927** mechanics, including Sprint 6's **301/301** and **104/104** manufacturing bills. F9 home and raid remain **38/38**. Godot MCP startup reports zero errors. Rendered visual checks cover the construction catalogue, blueprint library, estate power console, build HUD, desktop Citadel and 560×845 narrow layout. Remaining known gaps are physical device traversal on every platform, long-form economy balancing and the pre-existing intermittent ObjectDB shutdown warning.
