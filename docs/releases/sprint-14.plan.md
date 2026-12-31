# Sprint 14 • Vehicles and contraption engineering

## Player decision

Choose between a fast scout, cargo space, mining and a powered weapon. A fresh pilot can test the seven patterns at Tark’s Garage, adapt a copy, pin the actual material bill and take the design into a raid. Today the Garage accepts a frame-less rig, saves offsets that stop working on reload and sells a second repair for an intact hull. The proposed journey ends with a working saved design, a single charge per assembly or service, and an exact account of cargo and recovered materials.

Baseline [Early Access v0.13.1](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.13.1), `1f22744`. Linux Godot 4.5 GL Compatibility: isolated mechanics 30,403, F9 38/38 in both scenes, 105/105 bills, rendered UI 87/87; P95 8.229 ms home and 12.568 ms raid. Android 15 install/update and public assets verified. Preserve schema v2, RB-BP1 codes, other building and circuit rules, home stock, starter and Soulbound gear, the existing vehicle silhouettes, first-person aim and keyboard/controller/touch actions. Drones belong to 14.5. No persistent fleet, offline production or new vehicle family.

## Live audit

I instantiated Main in a disposable profile, reset stock, measured all seven patterns with the actual solver at 60 Hz for five seconds of straight full throttle, then tested the Garage buttons and field spawner. These measurements exclude terrain and boost. The following table is also the proposed bill and regression matrix. All materials are quantities per rig. Fe = Iron, W = Wood, Cu = Copper, Si = Silicon, S = Sulfur, Q = Quartz, Ti = Titanium, St = Stone.

| Pattern | Bill from BlueprintEngine | Measured / listed m/s | Role and acceptance |
|---|---|---|---|
| Scout | 15 Fe, 4 W, 6 Cu, 2 Si, 2 S | 4.87 / 28 | Four wheels and one thruster; faster than a runner, 22 cruise cap and 28 boosted cap |
| Ram | 20 Fe, 4 W, 2 St, 6 Cu, 2 Si, 4 S | 4.18 / 28 | Two boosters; frontal impacts reach the existing 6.5 m/s gate |
| Hauler | 15 Fe, 6 W, 8 Cu, 4 Si | 4.50 / 22 | Four cargo cells, solar recharge, no phantom boost |
| Sky-Skiff | 7 Fe, 10 W, 1 Q, 6 Cu, 2 Si, 2 S | 4.40 / 18 | Wings reduce descent; power required to climb |
| Sky-Barge | 9 Fe, 10 W, 2 Q, 4 Si, 4 Cu, 2 S | 4.40 / 18 | Cargo, twin lift, hull protection from stored energy |
| Bore-Cat | 18 Fe, 6 W, 1 Ti, 6 Cu, 2 Si | 4.31 / 22 | Drill and cargo; preserve hardness and full-pouch retry |
| Sky-Gunship | 13 Fe, 10 W, 1 Q, 6 Cu, 6 Si, 4 S | 4.40 / 18 | Two turrets, modest cruise, high combined draw |

| Observed behavior | Evidence | Consequence | Proposed rule | Verification |
|---|---|---|---|---|
| IDs 2 and 2 after recalling #1 then creating a third | Reproduced via Home; Raid also uses fleet length | Map pin can silently change targets | Monotonic world IDs, bounded active fleet | Remove first, respawn, verify old and new pins |
| First failed Save Blueprint left one record; successful second save persisted two. Vector3 became string `(0.0, 0.6, 0.0)` and export length was zero | Reproduced Garage → SaveManager → BlueprintEngine | Parts collapse at origin and copies cannot be shared | Write numeric arrays, recover old numeric triples, preserve unknown metadata, roll back on failed writes, only persist library edits at home | Failed and successful button actions, reload, share and reimport |
| Removing the chassis still consumed every material and spawned | Reproduced `RaidWorld.spawn_contraption_from_blueprint`; Home does no validation | Unusable design consumes scarce stock | Validate before charging in both worlds. Require one chassis, one seat and wheels or lift. Support the 11 Vehicle definitions plus the two existing auxiliary modules. Bound geometry and reject overlapping sockets | Invalid frame, unrelated building, repeated seat, nonfinite or detached offsets; all seven originals still deploy |
| Second activation consumed four Iron total for ten damage | Reproduced same Repair control twice | Costs double, old callbacks can affect despawned rigs | Recheck membership, life, world, session and need at execution. Keep 2 Iron full repair and recharge, free at home | Replay, recall, failed payment, settlement lock |
| Vehicles excluded from Pin list and Edit copy | `blueprint_modal`, `GameState.pin_construction`, `workshop.project` inspected | No path from rig decision to manufacturing hints | Enable material tracking and part selection in a copy with fixed chassis origin. Leave rename, share and deletion in the library | Remove booster, recalculate bill, save, reload, track missing stock |
| Drag dominates engine force. Kinematic state usually ignores post-slide velocity | Solver measurements above; root inspected | Slow rigs, false ram and speed through a wall | Separate driven acceleration and coasting; floor snap, synchronize velocity after collision, stop stale movement on dismount | 30/60/120 Hz, reverse, coast and wall checks |
| Tool draws of 8 and 6 ignored; solar and shield are cosmetic. Drill and bumper are at positive Z but strike negative Z | Registry, kit and root inspected | Empty battery still fires; visible tool behind strike | Meter each tool pulse, climb and boost; solar assists regen, shield absorbs a bounded hit share. Align directional visuals with forward travel | Exact battery boundaries, simultaneous draw, shield depletion, inspect mounting points |
| Cargo reads stack count in HUD, four cells per pod in transfer and eight in Registry | Root, HUD, interaction and settlement inspected | A large stack can fill more cells than shown | Keep four physical cells per pod, one capacity calculation, explicit transfer direction and separate storage from backpack | Multi-cell stacks, pouch reservation, full bag, wreck and settlement regressions |

## Ownership, costs and interruption

| Context | Legal operations and destination | Authority and failure |
|---|---|---|
| Citadel | Garage pad or construction menu → free test drive, paint, service, recall. Library copy and manufacturing pin save to profile. | No material debit or test-drive cargo. A failed save restores previous list; invalid legacy designs stay recoverable. |
| Deployment | Library or Hangar → same parts and quote → material consumption → live instance | Current raid owns paid bill; shortages leave all stock untouched. No separate manufactured token or double payment. |
| Field | Movement, fire, drill, lights, dismount, cargo, paint, repair and recall | Battery belongs to rig. No shared estate power. Recall checks backpack and pouch, then returns cargo and floor(half) of each paid material once. No refunds on destruction. |
| Interrupted | Menu blocks controls. Interrupted raid reloads durable departure checkpoint. | No home changes from stale field controls. Store geometry and library metadata only. |
| Settling | Stop actions. Intact cargo recovers on success or is lost on failed exit. Excess wreck cargo stays in the recoverable satchel until taken or lost. | Existing settlement snapshot and save retry remain authoritative. No automatic payout for live chassis. |

Fresh stock is 14 Wood, 12 Stone, 8 Coal, 8 Copper, 10 Iron, 4 Sulfur, 4 Silicon and 4 Quartz plus provisions and ammo. The Scout needs five more Iron; seven more covers one repair. Wood and base ores come through harvesting, refined and recovered inputs through the existing workshop and salvage routes. Reserve 17 Iron, 4 Wood, 6 Copper, 2 Silicon, 2 Sulfur. Assemble for 15 Iron plus all other inputs, spend the remaining two on service and recall for 7 Iron, 2 Wood, 3 Copper, 1 Silicon and 1 Sulfur. Each recall loses material; test drives have an empty paid bill. A project pin forecasts dependencies using stash and pending trays; it grants no field stock. The Sky-Skiff already fits fresh stock if packed. A Bore-Cat also requires scarce Titanium, shared with equipment crafting and available from the Market.

## Tuning, feedback and delivery

Use Trailmakers’ immediately testable part changes, Crossout’s weight and power trade-off and the short experimentation loop of modular adventure vehicles. Fixed chassis and optional module selection trade free-form physics for predictable controls and readable failures. Use the existing character-body hull, wheel animation and terrain snap. No articulated suspension simulation. Preserve the existing 40 energy base, +100 per battery and 2.5 + 6.5/s regen. Target 14/s per booster, 8/s per firing turret and 6/s per active drill prorated for pulse intervals, 10/s climb. Solar adds on-board recharge, shield spends battery to absorb up to half of incoming damage. Show power, depleted state, hull and capacity using text plus bars, existing motor, drill and repair sounds. Keep positive failure reasons visible. Bound active rigs per world at eight, outside of the saved design library.

1. Reproduce the failures first. Test saved Scout → reload → field → service → recall. Then cover every sibling, invalid designs and legacy offsets.
2. Share validation and bill calculation, connect library editing, pinning and Garage lifecycle. Verify world/session guards, identity and refunds.
3. Test solver and live mounted actions; check energy under simultaneous input, floor and collision feedback, cargo status and touch sizes. Run full isolated regressions, rendered controls and both benchmarks within 5% headless target. Verify v0.14.0 CI, Android install/update and public package checksums before 14.5.

Hands-on Android steering, physical controllers, long aerial sessions and subjective terrain feel require separate validation. Existing tests simulate input and include isolated physics measurements; they cannot certify hardware behavior.
