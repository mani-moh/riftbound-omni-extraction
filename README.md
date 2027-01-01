# Riftbound: Omni-Extraction

[Download the latest Early Access build](https://github.com/mani-moh/riftbound-omni-extraction/releases/latest) · [Release builds](https://github.com/mani-moh/riftbound-omni-extraction/actions/workflows/releases.yml)

For a typical Windows PC, [download Riftbound-Windows-x86_64.zip](https://github.com/mani-moh/riftbound-omni-extraction/releases/latest/download/Riftbound-Windows-x86_64.zip), extract it and run `Riftbound.exe` beside `Riftbound.pck`. Downloads are public. No GitHub account is required. Each release also includes Windows x86 and ARM64, Linux x86/x64 and ARM32/ARM64, a universal Mac app, a signed Android APK, a Web build for static hosting, and iOS/iPadOS and visionOS developer projects. Apple device builds require Xcode and your own signing team. Windows exports are unsigned and the Mac app is ad-hoc signed without notarization.

Single-player tactical extraction sandbox. Open `project.godot` in Godot 4.5 (GL Compatibility), then run `scenes/Main.tscn` with F5. The first import generates `.godot/` locally. The `pillowfort-v10` tag preserves the original uploaded source.

## Early Access versions

Starting with Sprint 11, releases use **v0.11.0**, **v0.11.1**, and so on. The middle number identifies the main sprint series. Follow-up builds, including fractional sprints, advance the last number. The release page links the source commit. Earlier `playtest-…` downloads keep their original tags. Use **Latest** for the newest public build.

## Android installation

Download **[Android ARM64](https://github.com/mani-moh/riftbound-omni-extraction/releases/latest/download/Riftbound-Android-arm64.apk)** for most recent phones. For 32-bit ARM or Intel devices, or if unsure, use **[Android universal](https://github.com/mani-moh/riftbound-omni-extraction/releases/latest/download/Riftbound-Android-universal.apk)**. Each download is a complete APK. Both use the same app ID and signing certificate. Install one, and choose **Update** if prompted. Keep your existing install and export a save backup before updating. Android 7.0 or later and OpenGL ES 3.0 are required.

## First expedition, controls and accessibility

- A new profile can follow a skippable Citadel-to-extraction guide. It pauses behind menus and the debrief; **I KNOW THIS** advances a lesson, **PAUSE** keeps it for later and **SKIP GUIDE** dismisses the first-session sequence. Open **K → Controls & Guide** to replay it.
- **K → Controls & Guide** lists movement, combat, interface and engineering bindings. Choose **REBIND** and press a keyboard key, mouse button or controller input. Conflicts identify the occupied action and offer a safe swap. **RESTORE DEFAULT CONTROLS** returns the project layout.
- The same page includes searchable explanations, text size, high contrast, reduced motion/flashes, touch scale and opacity, left/right touch layout and a switch for showing touch controls on a desktop.
- On a phone, **MORE → GOAL** exposes the next objective and **MORE → HELP** opens the guide. Touch changes affect layout/input only; reduced effects do not change damage, movement rules, telegraphs or extraction timers.

See [Sprint 17 audit and verification](docs/releases/sprint-17.tdd.md) for save compatibility, supported controls and platform limits.

## Sprint 18 • Presentation, sound and immersion

- Existing procedural sound cues now have stable checked IDs, including a distinct UI click. Unknown IDs keep a safe fallback and appear in F9 diagnostics. The three existing Citadel/raid/result loops crossfade; no music or licensed asset pack was added.
- Reduced motion/flashes now cover player viewmodel, enemy/boss hit presentation, station effects and Citadel decoration without changing simulation, attacks, damage or extraction timing. Decorative bursts are capped by accessibility and the existing mobile/max-FPS tiers.
- Presentation checks cover weapon-class cues, workshop sound mappings, biome profiles, bounded effect rings and render/performance smoke results.

See [Sprint 18 audit and verification](docs/releases/sprint-18.tdd.md) for the exact cue and performance checks, and for audio/device validation limits.

## Sprint 19 • Performance and platform verification

- F9 reports live FPS/draw calls, static memory, node/resource counts, LOD/threshold state and VFX occupancy. Sustained frame-time pressure produces a diagnostics recommendation with hysteresis; it does not switch settings automatically.
- **Mobile** reduces glow/shadows and decorative effect cost while keeping Balanced simulation distances. **Max FPS** also reduces distant enemy update frequency; critical-near enemies remain full rate.
- For isolated profiling use `tests/performance.sh`, `tests/performance_rendered.sh` and `tests/performance_soak.sh`. The soak holds a 40-enemy cap-pressure raid for ten simulated minutes and checks memory/node/resource growth while reopening the map. Rendered llvmpipe is a software-renderer comparison, not a physical-device benchmark.
- GitHub release runs publish a per-target verification table in the job summary and machine-readable `platform-verification.json` in the CI workspace. Exports, Linux headless smoke, Web static HTTP assets, Android 15 emulator install/update and physical-device runtime are reported separately.

See [Sprint 19 audit, results and platform limits](docs/releases/sprint-19.tdd.md).

## Trading at the Citadel

Open **K → Market & Contracts**. Selling exchanges all listed contraband and intel for credits. Donating transfers those goods to the selected faction for reputation. Check the recipient and totals first. Only Found-in-Raid units get the 35% premium. To sell fewer, select a stack and quantity in Inventory.

- Each daily bundle restocks at 00:00 UTC using your device clock. Friendly and Honored unlock extra offers. Mystery crates need enough stash space for any possible prize.
- Out of credits? Trade 1 Copper and 1 Coal for 30 Kinetic rounds, or 2 Wood and 1 Stone for a Field Medkit. Barter uses stash materials. Pack supplies before deploying.
- Compare selling a spare weapon with dismantling it. The buyback price accounts for wear and caps the full-condition price of craftable models at 80% of the fabrication fee. Make room for returned rounds and fittings. Insurance refunds the premium paid when you cancel before departure.
- Each cast pays once. After a successful catch, allow two seconds for the next cast. If storage is full, free space and retry in the same world to collect the held catch.

## Sector events

Choose **Intel** or **All** on the tactical map and track a signal to see its countdown on the HUD. Clear a convoy’s escorts before departure to reveal its lockbox. When a signal expires, any landed loot stays in the world. The debrief lists event outcomes separately from extracted cargo.

Gunfire adds heat once per second: one point for ordinary firearms and two for shotguns, launchers and sniper rifles. Bows and melee stay quiet enough to avoid adding heat. Acid Rain shortens the distance enemies hear shots by 10%; Sandstorm and Blizzard shorten it by 20%. Hunters become eligible at 55 heat in Tactical Extraction and 35 in High-Value Blitz.

[Event timing and rewards](docs/releases/sprint-13.5.plan.md) · [Verification and limits](docs/releases/sprint-13.5.tdd.md)

## Vehicles and contraptions

Use Tark's Contraption Garage to test the seven starter rigs, inspect their material bills and save custom copies. In a raid, deploy only a valid design with one chassis and seat plus wheels or lift. A mounted rig reports hull, speed, altitude and battery. Cargo pods provide four physical cells each; recall checks room before returning cargo and half of the paid materials. Repair costs two Iron in a raid and cannot be charged twice for the same service.

[Sprint 14 vehicle rules](docs/releases/sprint-14.plan.md) · [Verification and limits](docs/releases/sprint-14.tdd.md)

## Drones and companions

Pack one collector drone and deploy it in a raid. A second deployment is rejected without consuming the carried unit. MK-II refuses salvage above source tier 4; MK-III can process tier 6 material and emits one short-lived, trackable vault signal without revealing its contents. Full storage leaves a resource or salvage source in the world for a later attempt.

The equipped companion reports condition and command state on the HUD. Use **C** or the touch **SUPPORT** action to cycle **FOLLOW**, **HOLD** and **FOCUS**. Companions require line of sight, skip friendly or hacked hostiles, stop while downed and recover after eight seconds at 35% condition. Support state is run-local and does not add a repair or durability economy.

[Sprint 14.5 support rules](docs/releases/sprint-14.5.plan.md) · [Verification and limits](docs/releases/sprint-14.5.tdd.md)

## Abilities and builds

The four ability cards show the equipped Movement, Tactical, Utility and Ultimate actions, their element, cooldown and Ability Energy cost. Energy starts at 100 in a raid and regenerates at 12 per second. A cast that cannot pay its cost or find a required target leaves the cooldown and build unchanged.

Open **K → Market & Contracts → Abilities** to load one of the saved build presets or save the active four-slot build as **Custom**. Presets store stable ability IDs, validate their slot on load and remain optional in schema-v2 saves. Recon Pulse places short-lived, trackable map signals for nearby vaults, crates and lore without revealing their contents.

[Sprint 14.6 ability rules](docs/releases/sprint-14.6.plan.md) · [Verification and limits](docs/releases/sprint-14.6.tdd.md)

## Progression and specialization

Open **K → Upgrades** to see account XP, all six skill tracks, the next objective and the specialization panel. After level 3 or two successful extractions, choose **Vanguard**, **Pathfinder** or **Engineer**, then equip up to three unlocked nodes. Resetting a discipline costs 25 Essence and keeps all earned XP.

Standard is always available. Veteran opens at level 3 or two successful extractions, Nightmare needs level 8 and two distinct boss trophies, and Chaos needs level 15, six distinct trophies and an S-rank extraction. Up to three mutators can be active within their risk and compatibility limits; the deployment brief shows the current risk before commit. Existing legacy selections remain usable through migration, while new profiles receive the progression gates.

Two consecutive KIA or abandoned raids unlock one bounded Recovery Cache in the Hub. It tops up missing starter medical or kinetic supplies once, rolls back cleanly on a failed save and never creates Found-in-Raid loot. A successful extraction clears the failure streak.

[Sprint 15 progression rules](docs/releases/sprint-15.plan.md) · [Verification and limits](docs/releases/sprint-15.tdd.md)

## Citadel crew and endgame

Open **K → Crew & Endgame** to see the eight founding residents, their unchanged charter benefits and optional Duty Orders. A duty shows its commissioning credits/materials and its exact existing service effect before payment. Orders are stable save data, one per resident and service slot. Clearing an order returns no commissioning cost. If a save fails, stock, credits and assignments roll back together.

The founding charter remains active for existing profiles. Jett still reveals vault locations, Nyx still discounts mystery crates, and Kora, Mirel and Sora retain their successful-extraction yields. Optional duties improve only their named service. The Garage panel shows Tark's one-Iron field repair quote after his order is commissioned.

The Trophy Record lists earned and missing boss trophies and their existing aggregate bonuses. Trophy shelf mounts remain cosmetic. Estate Mastery displays the next existing tier's raid, credit and material requirements, active specialist rooms and one available home goal. No new NPC, gear tier or faction campaign is required.

[Sprint 16 Citadel and endgame rules](docs/releases/sprint-16.plan.md) · [Verification and limits](docs/releases/sprint-16.tdd.md)

## Exploring a sector

Check **Deploy** for the selected sector’s landmark, local guards, cache type and weather. Each of the 12 sectors has a supply crate about 19 metres from arrival in the green zone. Open the tactical map and use **Track** on the named landmark to approach a guarded cache. Survey nearby crates to reveal their type and threat tier. Search them to see the contents.

[Sprint 13 sector guide](docs/releases/sprint-13.plan.md) · [Verification and limits](docs/releases/sprint-13.tdd.md)

## Sector bosses

The boss panel shows phase, shield, health and the current attack countdown. Leave marked lanes and ground blasts, avoid lingering pools and put solid cover between you and travelling shots. A nearby Holo Decoy can draw a cast. Aim for the glowing front core during phase changes. Hunters marked **ELITE** carry their designation on their satchels.

Defeating an apex opens the Rift exit and drops a Sanctum Chest. The unique trophy stays with you on a settled loss. Extract to bank field contracts and recover ordinary chest loot.

[Sprint 12.5 audit](docs/releases/sprint-12.5.plan.md) · [Verification and limits](docs/releases/sprint-12.5.tdd.md)

## Tactical encounters

Crouch to slip behind patrols. A **?** means an enemy is checking a sound or its last sighting. **!** marks visual confirmation. Nearby allies can investigate that position. Move behind solid cover and change direction before the search reaches you. A Holo Decoy can draw attention; collector drones also make noise when gathering resources.

Watch for **FLANK** on closing attackers and **PINNED** when a ranged opponent reacts to a hit. A sniper commits to its aim near the end of the laser warning. Break sight or stun it to interrupt the shot. Search fallen enemies for faction-labelled satchels with role-specific supplies.

[Sprint 12 audit](docs/releases/sprint-12.plan.md) · [Verification and limits](docs/releases/sprint-12.tdd.md)

## Faction contracts

Open **K → Market & Contracts** and scroll to **Faction Contracts**. Pin a job for guidance or unpin it to return to automatic guidance. Finishing a pinned stage moves the pin to its follow-up when one is available. All available jobs can progress. In a raid, look for **JOB** beside relevant surveyed points on the tactical map and use **Track** to set a waypoint. When an objective is met, head for an exit.

**Extract to keep field progress.** Death or abandonment discards this attempt's progress. Previous extractions stay banked. The debrief shows credit, XP and reputation awards. A failed save can be retried without repeating the mission. Home crafting saves immediately. Old profiles retain previously completed jobs and partial counters.

| Sponsor | Path | Daily stock with Friendly standing and the indicated job |
|---|---|---|
| Vanguard | Extract once; separately, defeat 6 hostiles and then 12 more | 60 Kinetic rounds after extracting |
| Synth-Guild | Craft a Field Splint at home, then place 3 and later 4 more field modules | 2 Nano-Shield Cells after crafting |
| Wildkeepers | Harvest 5 nodes, then 9 more | 2 Field Splints after the first 5 |
| Black Market | Extract 400 new loot value, then open a vault | 16 shells after the first 400 |
| Chrono-Order | Decode a lore terminal, then defeat a sector boss | 40 Energy rounds after decoding |

See the [Sprint 11.5 audit](docs/releases/sprint-11.5.plan.md) and [verification](docs/releases/sprint-11.5.tdd.md).

## First expedition

- **K → Armory:** select a slot before fitting a weapon. Buy into an empty slot to carry it immediately. With an occupied slot or insured kit, purchases stay home. Buy reserve ammunition here and pack it in the inventory. Your first Vanguard starts with 36 loaded rounds. If you deploy with an empty Vanguard and no spare Kinetic rounds you get one temporary magazine. It cannot be unloaded or sold.
- **Tab:** drag between equipment, carried grids and the Citadel stash. Shift-click for fast transfer. Right-click or select an item for actions. Use **R** to rotate, or **Split** and select a free cell. Set the quantity before selecting a destination button. Search and category filters dim nonmatches without disturbing your layout. Sort consolidates partial stacks. Oversized returns appear below the grid as overflow.
- **1 / 2** select combat weapons, **3** selects the protected tool. Select a carried supply and press **4–9** to bind it. In a raid, press its number to use it. Equipped weapons and armor, fittings, ammunition and all four carried compartments count toward weight. The secure case accepts up to three raw samples, two quick-use supplies or one other eligible item per type. Contents kept on death lose Found-in-Raid status.
- **E** searches nearby containers. Revealed guns can go directly to a combat slot if the displaced gun fits the backpack. Select one to compare, unload or strip fittings. You can drop items in the field and collect them again. Gear insurance follows the specific weapon and armor copies listed at departure. The Citadel shop and storage remain offline during a raid.
- **K → Deploy:** review your exposure, choose a destination and launch. **E** interacts, **H** treats injuries, **M** opens the map and **O** shows exits. **B** toggles construction. Select a prefab to preview it, **R** rotates, left click confirms and right click cancels.
- Field vehicles cost the parts listed on their blueprint. Cargo pods add four local cells each. Recall returns half the paid quantity of each material, rounded down. Home test drives are free. If an ore vein or salvage bundle won't fit, make space and retry.

## Sprint 9.5 • Armor and protection

- Shields absorb ordinary hits first. A blocked hit leaves armor intact and cannot inflict bleeding or a fracture. Projectiles wear the struck region. Attacks without a location hit the chest. The three percentages above the shield show helmet, chest and boots. At zero, a piece still supplies 35% of its physical rating and retains its carrying capacity.
- Select armor in Inventory to compare effective and maximum kinetic protection, condition, capacity and set changes. The original copy is #0. Insurance follows the covered serial through a swap. Check the Armor Report after the raid for each piece’s outcome and estimated individual repair price.
- Use **Hub → Repair Armor** for the equipped kit or **Loom / Anvil → Service** for one copy. A deployed field station uses two Iron and one Wood to repair up to 30 points, capped at 75%. A failed permanent repair restores the original balance and condition.

See [Sprint 9.5 verification and tuning](docs/releases/sprint-9.5.tdd.md).

## Sprint 9.6 • Medical, injuries, survival and movement

- Medical treatment is exact-copy and run-bound. Bandages clear bleeding, medkits clear bleeding and fractures, shield cells restore shields, and Field Splints clear fractures. Cancelling, dying or invalidating a treatment preserves the item. Treatment feedback reports actual restoration after health and shield caps.
- Carrying is divided into Light, Loaded, Heavy and Overweight. Sprint has an explicit exhaustion recovery threshold, sliding and double jumping use stamina, and fractures affect movement and extraction estimates. The survival HUD shows bleeding rate, fracture state and exhaustion.
- Touch controls include Sprint. **Hub → Settings** includes Touch Auto Sprint and Toggle Sprint. **Hub → Deployment** reports whether medical care is packed.

See [Sprint 9.6 verification and tuning](docs/releases/sprint-9.6.tdd.md).

## Sprint 9.7 • Advanced gunplay and shooting range

- Weapon impacts now share distance falloff, penetration, target armor, weakpoint and actual shield/body reporting. Weapon definitions resolve penetration, falloff and recoil fields while preserving the existing 24-model catalog, attachments and special weapons.
- The Citadel target range has resettable targets with 500 HP and 100 shield. Hits report actual shield/body damage and distance; `[E] Reset Training Targets` clears the range state. Range testing does not award XP, wear weapons or affect saves.

See [Sprint 9.7 verification and tuning](docs/releases/sprint-9.7.tdd.md).

## Sprint 10 • Loot and discovery

- Loot entries retain stable definitions, source container and threat tier. Tier 1 caps at Rare, Tier 2 at Epic and Tier 3 reaches Rift-Mythic. The search drawer displays the ceiling and explains blocked take-all items.
- Provisions are consumable loot with canonical identities. Vault Keycards normalize to the usable Vault Bypass Keycard identity while preserving legacy saves and Found-in-Raid accounting.

See [Sprint 10 verification and tuning](docs/releases/sprint-10.tdd.md).

## Sprint 10.5 • Harvesting and salvage

- Multitool speed now affects the live harvest rhythm. Resource nodes and salvage expose source tiers and biome metadata, with readable capability locks and preserved full-pouch retry behavior.
- Fishing uses a deterministic catch resolver and validates its complete material/fillet bundle before awarding credits or trophies, so full storage leaves the catch unchanged.

See [Sprint 10.5 verification and tuning](docs/releases/sprint-10.5.tdd.md).

See [Sprint 11 trading and Early Access verification](docs/releases/sprint-11.tdd.md).

## Sprint 9 • Extraction and navigation

Choose **Plan Exit** in the deployment brief to start with a waypoint. You can change it in the field. Open **M / Map** for the live sector or **O / Exfils** for just the routes and breaker. Drag to pan, scroll or pinch to zoom, and select a marker or list entry to track it. Tap empty ground to place a personal pin. **Fit** shows the sector; **Center** returns to your position. The world keeps moving. On a controller use View for the map, the left stick to pan, triggers to zoom, and right-stick click to recenter. East interacts in play and goes back in menus. South confirms; LB goes to the previous Hub tab.

| Route | Base hold | Fee factor | Access |
| --- | ---: | ---: | --- |
| Perimeter | 12 s | 1.00× | Free |
| Powered Transit | 15 s | 1.25× | Supply 20 W via a source or relay within 24 m, or flip the noisy breaker |
| Sky-Skiff | 10 s | 1.20× | Choose 150 credits or one token from your rig or backpack |
| Siege: Loud | 32 s | 1.50× | Always available at Siege |
| Siege: Rift | 24 s | 1.80× | Open a vault or defeat the boss |

**E / USE** at the site starts an available free route or opens the route choices. The previously inactive hold slider now scales all base times: 12 is normal, 24 doubles them. Armor and Fast Collapse also affect the preview. The minimum is 4 s. Travel and storm margins are straight-line estimates; allow time for obstacles, combat and restoring power. The ring stops at 36 m. Turning off ring damage keeps the visual boundary and other hazards.

Stay within the marked 12 m radius. Leaving or losing Transit power pauses progress and extraction waves. Return and restore power to resume. To try another route, open Exfils and confirm **Cancel extraction**. **Abandon raid** in the Hub ends the expedition. Skiff fares are charged at start and never refunded. A lethal hit wins even on the last tick.

On success the fee is `round((80 + 15 × min(kills, 10) + boss bonus) × route × mode)`. The boss bonus is 100 on defeat, otherwise zero. Tactical uses 1.0; High-Value Blitz uses 1.35. The receipt separates packed returns, new loot, reference value and paid credits. Surviving vehicles return cargo on success even with a full backpack. Recover any remaining cargo from wrecks before leaving. Home test drives cannot hold stock. If saving fails, keep the game open and retry: pending results exist only in memory. An optional sale that fails to save leaves your extraction intact.

See [Sprint 9 verification](docs/releases/sprint-9.tdd.md) for the test journeys and hardware limitations.

## Workshops and projects

Press **J** to open the manufacturing Codex. Start with **MK-II Salvage Scavenger Drone** and pin the recipe. The HUD follows your most recently pinned project. A cyan **P** on a revealed stack means a project needs it. Select an ingredient in the inventory and choose **Show uses** to see what else it can make. A carried item counts toward your expedition target; the Citadel can spend it only once it reaches the stash.

1. A fresh stash supplies the drone's basic materials. Extract **2 Cobalt** and **1 Gold**. Keep **380 credits** for assembly. Gold can also come from cable conduits; look for Cobalt in geodes.
2. Queue the available project parts or visit the **Blast Furnace** and order one **Silicon Wafer** and one **Conductive Gold Wire**. Load a Coal Coke. One Coal covers both orders. The furnace skips cold fuel when the next job requires high heat.
3. Collect the tray and assemble the drone at **Electronics**. In **Tab**, transfer it to your backpack and bind a shortcut. Deploy it during your next expedition.

**Workshop rules**

- Press **E** at a facility. Hand crafting fits a 2×2 pattern. A placed workbench enables 3×3 fabrication in raids. Press **B** for construction. Field workshops spend materials from your pouch, backpack and rig. Secure samples stay protected. Pick up finished products before extracting.
- Batch orders reserve ingredients immediately. Cancellation returns outstanding ingredients to that machine's tray. Burned fuel stays spent. Make room and retry collection if an output does not fit. Each machine has a separate queue. Busy machines must be cleared before dismantling. Destroyed field machines and abandoned trays count as losses.
- Citadel queues run while you play, including during expeditions. While you're away, products wait in trays; automatic collection resumes on return. Closing the game pauses production. Connecting a player-built furnace or lab to the grid increases processing speed. Industrial upgrades start with **2 Reinforced Timber Planks, 1 Forged Iron Bar and 120 credits**. The fourth furnace tier processes two orders in parallel.
- Manufactured guns arrive unloaded. Pack or load ammunition before launch. The Loom makes independent armor copies, backpack upgrades and permanent rig webbing. Salvage a spare weapon to recover its fittings and rounds. Inspect the exact copy and refund before confirming.
- Quartz boosts a brew's duration by 35%; Aether Shards boost it by 65%. A shorter buff cannot cut a longer one short. Find provisions in supply crates, medical boxes and airdrops. Fishing also supplies fillets. Carry and use meals in a raid for longer buffs.

## Save compatibility

Export a backup from **K → Settings & Save** before updating. The new kit stores per-copy magazines, provenance, armor condition, positions and shortcut assignments within schema v2. Each old owned weapon becomes one copy; excess equipped guns stay in the Citadel. Existing attached parts stay with their weapons. Keep your backup for older builds, which cannot interpret the new per-copy IDs.

Workshop state is an additive schema v2 field. Existing profiles start with tier III permanent facilities to preserve access. Legacy paid orders keep progress and finish normally; they cannot be cancelled because those saves lack the original material bill. Existing concentrated bottles use the Quartz grade. Old brewing jobs that still record Aether duration retain the higher grade. Older game builds cannot read new workshop reservations or trays.

If the primary save is damaged, the game validates and can restore its `.bak` copy without rotating damaged bytes over that backup. If both local copies are invalid, routine saves stop and preserve their bytes until you import a valid profile. If the primary or backup uses a schema newer than this build, Riftbound preserves it and blocks writes until opened with a compatible newer build.

See [Sprint 20 certification evidence](docs/releases/sprint-20.tdd.md) for the integrated fresh/legacy/outcome journey and the exact recovery and release gates.

## Citadel construction

Press **B** or choose **Build [B]** to enter construction. Press **G** for the searchable construction catalogue, **P** for the Blueprint Library and **M** in the Citadel for the Estate Operations map. Construction uses the six saved quick slots, quarter-turn rotation, compatible sockets, structural support and a live power overlay. **U** selects repair or upgrade, **X** selects dismantling and **R** rotates. Right click or Escape cancels a preview. On touch devices, use the visible Build and catalogue controls.

## Touch controls

Drag with your left thumb to move; drag on the right half of the screen to look. The translucent **MOVE** pad shows the movement touch area. **FIRE**, **JUMP**, **USE**, **RELOAD** and **ADS** remain visible; tap **MORE** for combat abilities or switch to **MENU** for Bag, Map, Craft, Hub, Exfils and diagnostics. Movement and look gestures do not fire the weapon; firing is assigned to the **FIRE** button. The portrait HUD keeps the next objective visible. Desktop keyboard/mouse shortcuts remain available on desktop.

The estate starts as the Sanctuary core. Successful raids and the required materials unlock four outer wings: Foundry, Engineering, Habitat and Observatory. Place foundations and floors before upper walls, roofs, doors or machinery. A doorway needs a clear approach. A roof needs structural support. Workstations, defenses, storage, displays and power equipment cannot act as load-bearing supports. Invalid placement never charges materials.

Power is divided into physical networks. Automatic source links require proximity; relays extend them. Use **Estate Operations → Grid** to isolate a circuit, choose a source, set device priority and inspect demand. Batteries store surplus power. Shields, beacons, turrets, tripwires, teleporters, advanced electronics and transit draw electricity. Basic emergency services remain available where the facility design permits them. A powered extraction requires a real 20 W network or its nearby breaker alternative.

The Estate Operations map recognizes enclosed rooms. A powered workshop is formed from a supported enclosure with a doorway, roof, workbench, furnace and storage. Armories recognize a weapon rack, armor mannequin and anvil. Power rooms recognize a battery bank, monitor and relay. Display racks reference exact owned gear copies and clear themselves if that copy leaves the profile.

Blueprints contain a design, wiring preferences and material requirements. They never contain equipment, fuel, jobs or ownership. Captured designs can be filtered, mirrored, rotated, edited, pinned as construction projects, imported through `RB-BP1` share codes and rebuilt in a raid. Construction records keep actual paid bills so dismantling can return the correct materials without inventing Found-in-Raid provenance.

## Verification

Run **F9 → Run engine sanity checks** in the Citadel or a raid. F9 also reports current FPS/draw calls, static memory, node/resource counts, effect-pool occupancy, spatial-grid and LOD summaries, and invalid audio-cue IDs. Sustained frame time above 28 ms for 1.5 seconds shows a suggestion for **PERF: MAX FPS**; it clears after frame time stays under 22 ms for 3 seconds. The advisory never changes gameplay settings. **PERF: MOBILE** lowers visual/decorative effect cost while keeping Balanced enemy simulation distances; **PERF: MAX FPS** also reduces distant enemy update frequency, while near simulation remains full rate. **Disable Rift Storm Zone Damage** affects only the collapsing storm ring; enemy and other hazard damage remain active.

For isolated checks use `GODOT=/path/to/godot tests/run.sh`, `tests/performance.sh`, `tests/performance_rendered.sh` and `tests/performance_soak.sh` on Linux. Each wrapper uses temporary user storage. The soak holds a cap-pressure 40-enemy raid for ten simulated minutes and samples memory/object/pool counts while reopening the tactical map. The rendered check uses llvmpipe and is a software-renderer comparison, not physical-device performance. See [Sprint 19 evidence and limits](docs/releases/sprint-19.tdd.md) and [Sprint 7.6](docs/releases/sprint-7.6.tdd.md) for details.

| Regression suite | Observed on introduction | After fixes |
|---|---:|---:|
| Save isolation, equipment, vehicle costs and recall | 8/25 | 25/25 |
| Armory actions, loot rules and Blitz extraction (cumulative) | 28/37 | 37/37 |
| Harvest, salvage and drone capacity | 37/42 | 42/42 |
| Build toolbar bounds and home prefab preview | 42/44 | 44/44 |

The inventory suite extends those cases with migration, grids, pointer dragging, field exchanges, partial reloads, loss, salvage and returned equipment. F9 separately runs 38 diagnostics. Sprint 7.5 adds `tests/mobile_ui.sh` for portrait/landscape touch behavior and `tests/performance.sh` for repeatable home/18-enemy-raid script-loop samples; see `docs/releases/sprint-7.5.tdd.md` for measured results and renderer limits. Physical Android touch and release-build performance still need independent validation.

## Automatic releases

Every push to `main` triggers **Publish Riftbound Early Access**. The workflow tests the game, verifies the pinned Godot downloads, exports a clean copy, checks the packages and runs a headless Linux smoke test. Android uses the matching Gradle template. It signs both APKs separately, checks the manifest, certificate, native libraries and alignment, and runs Android 15 emulator installation tests before publication. Only the current tip of `main` can become Latest. The previous release remains available if any step fails. A manual run on `main` can retry a failed build; existing published commits are skipped.

The Android application ID is `com.manimoh.riftbound.playtest`. Keep the same signing key for in-place upgrades. Repository Actions secrets `RIFTBOUND_ANDROID_KEYSTORE` (base64 PKCS#12, alias `riftbound`) and `RIFTBOUND_ANDROID_PASSWORD` supply it to the signing step. Back up the original key and password privately. Never put either in the project or a release. Without them publication stops before upload.
