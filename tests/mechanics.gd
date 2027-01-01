extends SceneTree

var failures: int = 0
var checks: int = 0

func press_label(parent: Node, prefix: String) -> bool:
	for child: Node in parent.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Button and child.text.begins_with(prefix) and not child.disabled:
			child.pressed.emit()
			return true
		if press_label(child, prefix):
			return true
	return false

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func pointer(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = root.get_final_transform()*at
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)
	await process_frame


func drag(from: Vector2, to: Vector2) -> void:
	await pointer(from,true)
	var last := root.get_final_transform()*from
	for i in 6:
		var e := InputEventMouseMotion.new()
		e.position = root.get_final_transform()*from.lerp(to,float(i+1)/6.0)
		e.global_position = e.position
		e.relative = e.position-last
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		last = e.position
		Input.parse_input_event(e)
		await process_frame
	await pointer(to,false)
	await process_frame

func _initialize() -> void:
	await process_frame
	var profile := OS.get_environment("RIFTBOUND_TEST_PROFILE")
	if profile.is_empty() or not OS.get_user_data_dir().begins_with(profile + "/data/") or FileAccess.file_exists("user://riftbound_save_v2.json"):
		print("Use tests/run.sh with an isolated profile.")
		quit(2)
		return
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var gs = root.get_node("GameState")
	var registry = root.get_node("Registry")
	var saves = root.get_node("SaveManager")
	var event_bus = root.get_node("EventBus")
	load("res://tests/interaction_checks.gd").new().run(expect)
	var diag = main.get_node("UILayer/DiagnosticsOverlay")
	var home_world = main.current_world
	var home_env: Environment = home_world.world_env.environment
	gs.settings["perf_tier"] = "balanced"
	home_world._apply_performance_tier()
	var balanced_shadow: bool = home_world.get_node("SunLight").shadow_enabled
	gs.settings["perf_tier"] = "mobile"
	event_bus.settings_changed.emit()
	expect(not home_env.glow_enabled and not home_world.get_node("SunLight").shadow_enabled, "mobile visual preset disables bloom and sun shadows")
	var mobile_lod = load("res://systems/lod_director.gd").new()
	mobile_lod.set_performance_tier("mobile")
	var mobile_mid: int = mobile_lod.classify_dist_sq(100.0 * 100.0)
	mobile_lod.set_performance_tier("balanced")
	var balanced_mid: int = mobile_lod.classify_dist_sq(100.0 * 100.0)
	expect(mobile_mid == balanced_mid, "mobile visual preset preserves enemy LOD simulation distance")
	gs.settings["perf_tier"] = "balanced"
	event_bus.settings_changed.emit()
	expect(home_env.glow_enabled and home_world.get_node("SunLight").shadow_enabled == balanced_shadow, "balanced visual preset restores bloom and sun shadows")
	main.current_world.player.build_mode = true
	for i in range(5):
		await process_frame
	var panel: Control = main.hud._weapon_panel
	expect(panel.get_global_rect().end.x <= root.get_visible_rect().end.x, "build toolbar keeps weapon panel inside viewport")
	main.hud._build_prefab_btns.prefab_bunker.btn.pressed.emit()
	expect(main.current_world._ghost_active and gs.stash.Wood == 14, "Citadel prefab preview before payment")
	main.current_world._cancel_ghost_stamp()
	main.current_world.player.build_mode = false
	gs.credits = 741
	gs.settings.muted = true
	expect(saves.save_game(), "save sentinel")
	var saved := FileAccess.get_file_as_string(saves.SAVE_PATH)
	var report: Dictionary = diag.run_all_sanity_checks()
	print("F9 home: ", report.passed, "/", report.total)
	for line: String in report.lines:
		if line.contains("FAIL"):
			print(line)
	expect(report.failed == 0 and report.total == diag.TOTAL_CHECKS, "baseline F9")
	expect(FileAccess.get_file_as_string(saves.SAVE_PATH) == saved, "F9 must never replace a player's file with an insurance fixture")
	expect(not FileAccess.file_exists(saves.BACKUP_PATH), "F9 must not rotate backups")
	expect(gs.get_effective_max_health() == 175.0, "full Scavenger set grants 15 HP total")
	expect(gs.get_effective_max_shield() == 120.0, "full Scavenger set grants 10 shield total")
	expect(gs.get_backpack_capacity() == 14, "starter bag gets 2 armor slots")
	expect(gs.get_max_carry_weight() == 32.0, "bag slots are not kilograms")
	var start_kg: float = gs.get_carry_weight_info().weight_kg
	expect(gs.pack_item_from_home("stash", "Iron", 2, "safe_pocket").ok, "pack protected samples")
	expect(is_equal_approx(gs.get_carry_weight_info().weight_kg, start_kg + 0.5), "safe items have weight")
	expect(gs.unpack_item_to_home("safe_pocket", "Iron", 2).ok, "unpack samples")
	gs.kit.issue_weapon("sg_breach", "Crafted")
	gs.equip_weapon_to_slot("sg_breach", 1)
	expect(gs.get_carry_weight_info().weight_kg > start_kg, "equipped guns carry weight")
	gs.equip_weapon_to_slot("", 1)
	expect(not gs.compute_risked_loadout().weapons.has("sg_breach"), "stored weapon excluded from risk")
	gs.hotbar_weapons[1] = "sg_breach"
	gs.active_hotbar_slot = 0
	main.open_modal("hub_command")
	var armory = main.active_modal
	armory._active_tab = "Armory"
	armory.refresh_ui()
	expect(press_label(armory, "[2]"), "select shotgun slot")
	expect(press_label(armory, "Holo Sight"), "fit selected weapon")
	expect(gs.weapon_attachments.get("sg_breach", {}).get("Optic") == "holo_sight" and not gs.weapon_attachments.has("ar_vanguard"), "fit selected gun, not currently held rifle")
	press_label(armory, "Holo Sight")
	expect(gs.weapon_attachments.get("sg_breach", {}).is_empty() and not gs.weapon_attachments.has("ar_vanguard"), "remove installed fitting without paying again")
	expect(press_label(armory, "STORE") and gs.hotbar_weapons[1].is_empty(), "leave gun at home with one action")
	press_label(armory, "[2]")
	expect(not gs.change_attachment(2,"tool_chrono","ext_drum").is_empty(), "no magazine on a tool")
	press_label(armory, "Volt Sidearm")
	expect(gs.hotbar_weapons[1] == "pistol_volt", "new purchase uses selected empty slot")
	gs.equip_weapon_to_slot("", 1)
	main.close_active_modal()
	expect(not gs.pack_item_from_home("stash", "Iron", 1, "tactical_rig").ok, "rig rejects ore")
	expect(not gs.pack_item_from_home("stash", "Ammo Crate", 1, "safe_pocket").ok, "case rejects bulk crates")
	var buggy: Dictionary = registry.STARTER_BLUEPRINTS[3]
	var cost: Dictionary = load("res://systems/blueprint_engine.gd").compute_blueprint_meta(buggy).total_cost
	gs.material_pouch = cost.duplicate()
	gs.material_pouch.Iron -= 1
	main.load_raid()
	await process_frame
	var world = main.current_world
	var carried: Dictionary = gs.material_pouch.duplicate()
	gs.material_pouch = {"Stone":1, "Coal":1, "Copper":1, "Gold":1, "Silicon":1, "Uranium":1, "Quartz":1, "Sulfur":1}
	var ore := {"id":99, "node":null, "mat":"Iron", "alive":true, "pos":Vector3.ZERO, "hp":1.0}
	world._hit_resource_node(ore, {})
	expect(ore.alive and gs.raid_harvests == 0, "full pouch preserves vein and gives no harvest credit")
	gs.material_pouch.erase("Quartz")
	world._hit_resource_node(ore, {})
	expect(not ore.alive and gs.material_pouch.get("Iron") == 2 and gs.raid_harvests == 1, "collect preserved vein once after making space")
	gs.material_pouch.erase("Iron")
	var salvage := {"id":90, "node":null, "mesh":null, "arch":"supply_crate", "alive":true, "pos":Vector3.ZERO, "hp":1.0}
	world._hit_salvage_prop(salvage, 12.0)
	expect(salvage.alive and gs.material_pouch.Copper == 1 and not gs.material_pouch.has("Iron"), "salvage is all or nothing")
	gs.material_pouch.erase("Gold")
	world._hit_salvage_prop(salvage, 12.0)
	expect(not salvage.alive and gs.material_pouch.get("Wood") == 1 and gs.material_pouch.get("Iron") == 2 and gs.material_pouch.Copper == 2, "retry exact salvage bundle")
	var drone = world.drone
	drone.deploy("mk1_quarry", Vector3.ZERO)
	var tree := {"id":102, "node":null, "mat":"Quartz", "alive":true, "pos":world.player.global_position, "hp":15.0}
	drone.tick_drone(2.0, world.player, [tree], [])
	expect(tree.alive and drone.runtime_state.items_collected == 0, "drone leaves uncollectable nodes intact")
	gs.material_pouch = carried
	var drawer = main.get_node("UILayer/LootContainerModal")
	var items := [{"name":"Thermal Breacher", "revealed":true, "qty":1}, {"name":"Iron", "revealed":false, "qty":2}]
	drawer.open_container({"pos":world.player.global_position, "loot_items":items}, world)
	drawer._take_item(1, false)
	drawer._take_item(0, true)
	expect(items.size() == 2 and gs.safe_pocket.is_empty(), "no unrevealed loot or pocketing guns")
	drawer.close_drawer()
	gs.safe_pocket.clear()
	gs.material_pouch = cost.duplicate()
	gs.material_pouch.Iron -= 1
	gs.raid_kills = 4
	gs.raid_ammo_reserve.Kinetic = 17
	gs.active_buffs["stealth"] = 2.0
	gs.raid_has_vault_core = true
	var before := FileAccess.get_file_as_string(saves.SAVE_PATH)
	report = diag.run_all_sanity_checks()
	print("F9 raid: ", report.passed, "/", report.total)
	expect(report.failed == 0, "F9 during active raid")
	expect(gs.raid_kills == 4 and gs.raid_ammo_reserve.Kinetic == 17 and gs.active_buffs.has("stealth") and gs.raid_has_vault_core, "F9 preserves raid kills, reserve, buffs and vault key")
	expect(FileAccess.get_file_as_string(saves.SAVE_PATH) == before, "F9 preserves departure checkpoint")
	var starting_stock: Dictionary = gs.get_combined_inventory()
	main._on_stamp_blueprint(buggy)
	expect(world.contraptions.is_empty() and gs.get_combined_inventory() == starting_stock, "reject underfunded vehicle without partial charge")
	gs.material_pouch = cost.duplicate()
	var prior: int = world.contraptions.size()
	main._on_stamp_blueprint(buggy)
	expect(world.contraptions.size() == prior + 1 and gs.material_pouch.is_empty(), "charge blueprint cost once")
	var rig = world.contraptions.back()
	world.recall_contraption(rig)
	world.recall_contraption(rig)
	for k in cost:
		expect(gs.material_pouch.get(k, 0) == floori(cost[k] * 0.5), "one rounded-down refund for " + k)
	world.request_abandon_raid()
	expect(gs.session.is_debrief() and gs.material_pouch.is_empty(), "abandon settles once")
	main._on_debrief_return_citadel()
	expect(gs.session.is_home() and gs.unlocked_weapons.has("sg_breach"), "undeployed gun survives")
	gs.selected_raid_mode = "high_value_blitz"
	main.load_raid()
	await process_frame
	gs.add_item_to_active_storage("Encrypted Hard Drive", 1, true)
	main.current_world.raid_loop.extract_type = "Perimeter"
	main.current_world._finish_raid(true)
	var post_credits: int = gs.credits
	main.current_world._finish_raid(true)
	expect(gs.session.is_debrief() and gs.credits == post_credits and gs.stash.get("Encrypted Hard Drive") == 1, "successful run can only bank once")
	main._on_debrief_return_citadel()
	saves.load_game()
	expect(gs.stash_fir_items.get("Encrypted Hard Drive") == 1 and gs.credits == post_credits, "Blitz extraction survives profile reload")
	await _inventory(main, gs, saves)
	gs.reset_to_fresh_defaults()
	expect(gs.get("workshop") != null, "manufacturing service available for the drone journey")
	if gs.get("workshop") != null:
		var w = gs.workshop
		var project: Dictionary = w.project("mk2_salvage")
		expect(project.missing == {"Gold":1,"Cobalt":2}, "drone expands both smelts against the starting stash")
		gs.stash.Gold = 1
		gs.stash.Cobalt = 2
		expect(w.parts("mk2_salvage",true).ok, "queue two missing drone components")
		expect(w.fuel("blast_furnace","Coal Coke") == "", "load coal")
		w.tick(30.0)
		w.collect("blast_furnace")
		expect(w.craft("electronics_bench","mk2_salvage").ok, "assemble MK-II drone")
		expect(gs.drones_owned.get("mk2_salvage") == 1 and gs.credits == 270, "one drone, one payment")
		load("res://tests/workshop_checks.gd").new().run(main,gs,expect)
		gs.reset_to_fresh_defaults()
		load("res://tests/workshop_gear_checks.gd").new().run(gs,expect)
		await _physical_benches(main,gs)
		await load("res://tests/estate_checks.gd").new().run(main,gs,expect)
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await process_frame
	load("res://tests/sprint85_checks.gd").new().run(main,gs,expect)
	await load("res://tests/extraction_checks.gd").new().run(main,gs,expect)
	await load("res://tests/armor_checks.gd").new().run(main,gs,expect)
	load("res://tests/armor_checks.gd").new().matrix(gs,expect)
	await load("res://tests/armor_checks.gd").new().outcomes(main,gs,expect)
	await load("res://tests/survival_checks.gd").new().run(main,gs,expect)
	load("res://tests/ballistics_checks.gd").new().run(main,gs,expect)
	load("res://tests/loot_checks.gd").new().run(main,gs,expect)
	load("res://tests/harvesting_checks.gd").new().run(main,gs,expect)
	await load("res://tests/economy_checks.gd").new().run(main,gs,expect)
	await load("res://tests/contract_checks.gd").new().run(main,gs,expect)
	await load("res://tests/tactical_checks.gd").new().run(main,gs,expect)
	await load("res://tests/apex_checks.gd").new().run(main,gs,expect)
	await load("res://tests/event_checks.gd").new().run(main,gs,expect)
	await load("res://tests/vehicle_checks.gd").new().run(main,gs,expect)
	await load("res://tests/support_checks.gd").new().run(main,gs,expect)
	await load("res://tests/ability_checks.gd").new().run(main,gs,expect)
	await load("res://tests/progression_checks.gd").new().run(main,gs,expect)
	load("res://tests/contract_catalog_checks.gd").new().run(expect)
	await load("res://tests/crew_checks.gd").new().run(main,gs,expect)
	await load("res://tests/onboarding_checks.gd").new().run(main,gs,expect)
	load("res://tests/presentation_checks.gd").new().run(gs,expect)
	load("res://tests/performance_checks.gd").new().run(main,expect)
	await load("res://tests/release_certification_checks.gd").new().run(main,gs,expect)
	load("res://tests/save_recovery_checks.gd").new().run(gs,expect)
	main.queue_free()
	await process_frame
	print("PASS mechanics: " if failures == 0 else "FAILED mechanics: ", checks - failures, "/", checks)
	quit(0 if failures == 0 else 1)

func _physical_benches(main,gs) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await process_frame
	for key in gs.workshop.STATIONS:
		expect(main.hud._build_piece_btns.has(key),"construction selector • "+key)
		main.open_modal(key)
		await process_frame
		await process_frame
		expect(main.active_modal._root.get_global_rect().end.y<=main.active_modal.size.y+1,"scroll panels fit viewport • "+key)
		expect(is_instance_valid(main.active_modal) and main.active_modal.visible,"station screen • "+key)
		expect(not main.active_modal.selected.is_empty() and main.active_modal._list.get_child_count()>0,"interactive options on open • "+key)
		main.close_active_modal()
	main.open_modal("codex")
	expect(main.active_modal._list.get_child_count()==gs.workshop.recipes.size(),"J opens unfiltered Codex")
	main.active_modal._choose("mk2_salvage")
	expect(press_label(main.active_modal,"Open  •  Electronics Bench") and main.active_modal.selected=="mk2_salvage" and main.active_modal.key=="electronics_bench","open selected schematic from Codex")
	main.open_modal("codex@Quartz")
	expect(main.active_modal == main.modals.CraftingCodexModal,"inventory reverse lookup opens Codex")
	expect(main.active_modal._list.get_child_count()>2 and not main.active_modal.selected.is_empty(),"Quartz lookup renders downstream choices")
	main.close_active_modal()
	main.open_modal("blast_furnace")
	var console = main.active_modal
	expect(press_label(console,"Queue ×1"),"furnace UI creates a smelt order")
	await process_frame
	expect(press_label(console,"Cancel") and not gs.workshop.state("blast_furnace").queue.is_empty(),"first cancel only previews")
	expect(press_label(console,"Confirm cancel") and gs.workshop.home.blast_furnace.tray.get("Copper")==2,"second cancel resolves exact refund")
	expect(press_label(console,"COLLECT ALL") and gs.stash.Copper==8,"collect UI returns ingredients")
	gs.stash["Reinforced Timber Plank"]=2
	gs.stash["Forged Iron Bar"]=1
	console.refresh_ui()
	expect(press_label(console,"Upgrade") and gs.credits==650,"first upgrade only previews")
	expect(press_label(console,"Confirm upgrade") and gs.credits==530 and gs.workshop.home.blast_furnace.tier==2,"upgrade via UI commits once")
	main.close_active_modal()
	main.open_modal("electronics_bench")
	console = main.active_modal
	console._search("salvage")
	expect(console._list.get_child_count()==1,"search filters by output name")
	console._list.get_child(0).pressed.emit()
	expect(press_label(console,"Pin project") and gs.workshop.pins.front()=="mk2_salvage","pin drone via search result")
	expect(press_label(console,"Queue available parts") and press_label(console,"Confirm smelting"),"project reserves missing parts via UI")
	expect(gs.workshop.home.blast_furnace.queue.size()==1,"project queues only affordable order")
	main.close_active_modal()
	var world = main.current_world
	gs.stash["Tactical Turret Kit"]=1
	world.player.selected_build_piece="turret"
	var iron_before: int = gs.stash.Iron
	world._on_build_action("place",Vector3(32,0,20),0)
	expect(not gs.stash.has("Tactical Turret Kit") and gs.stash.Iron==iron_before,"turret kit replaces raw building cost")
	main.hud._build_piece_btns.blast_furnace.pressed.emit()
	var site := Vector3(28,0,8)
	world._on_build_action("place",site,0)
	world.player.global_position = site+Vector3.UP
	world._update_best_interactable()
	world._on_player_interact()
	expect(main.active_modal==main.modals.FurnaceModal,"E opens placed Citadel furnace")
	main.close_active_modal()
	var installed: String = "blast_furnace@" + str(gs.citadel_builds.back().get("workshop_id",0))
	expect(gs.workshop.craft(installed,"copper_ingot").ok,"newly placed furnace receives order")
	world._on_build_action("dismantle",site,0)
	expect(gs.workshop.has_contents(installed) and world.build_engine.pieces.size()==2,"busy station refuses demolition")
	gs.stash.Silicon=2
	gs.stash.Copper=4
	world.player.selected_build_piece="solar_panel"
	world._on_build_action("place",Vector3(24,0,8),0)
	expect(gs.workshop.state(installed).powered,"placed furnace receives a real grid connection")
	gs.hydrate(JSON.parse_string(JSON.stringify(gs.serialize())))
	main.load_citadel()
	expect(gs.workshop.has_contents(installed),"reload reattaches queue to physical machine")
	var saves = root.get_node("SaveManager")
	var json: String = saves.export_save_json()
	var orphan: Dictionary = JSON.parse_string(json)
	orphan.citadel_builds = []
	expect(not saves.validate_import_candidate(orphan).ok,"prevent orphaned queue on import")
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	expect(saves.import_save_json(json).ok and main.current_world.build_engine.pieces.size()==3,"profile replacement rebinds built stations")
	main.current_world._save_citadel_builds()
	saves.load_game()
	expect(gs.workshop.has_contents(installed),"saving after import preserves the installed queue")
	gs.workshop.webbing=true
	main.load_raid()
	await process_frame
	world = main.current_world
	gs.tactical_rig={"Bandage Roll":31}
	gs.add_item_to_active_storage("Vanguard Composite Boots",1,true)
	var boots: String = gs.raid_bag.keys().back()
	expect(gs.kit.swap_armor(boots)=="" and gs.get_tactical_rig_capacity()==8,"field armor swaps respect fitted webbing")
	var distant := {"kind":"loot_container","pos":world.player.global_position+Vector3(40,0,0),"loot_items":[{"name":"Iron","qty":1,"revealed":true},{"name":"Copper","qty":1,"revealed":false}]}
	world.interactables.append(distant)
	var held: String = gs.get_active_weapon_id()
	gs.weapon_infusions[held]={"name":"Magnet","level":1}
	world._on_ability_world("loot_magnet",Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	expect(distant.loot_items.size()==2,"Magnet I stops at 39m")
	gs.weapon_infusions[held].level=2
	world._on_ability_world("loot_magnet",Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	expect(distant.loot_items.size()==1 and distant.loot_items[0].name=="Copper","Magnet II reaches 42m and respects search")
	gs.material_pouch = {"Iron":6,"Wood":4,"Coal":1}
	main.hud._build_piece_btns.workbench.pressed.emit()
	site = Vector3(225,-50,234)
	world._on_build_action("place",site,0)
	var bench = world.build_engine.pieces.values().back()
	world.player.global_position = bench.pos+Vector3.UP
	world._update_best_interactable()
	world._on_player_interact()
	expect(main.active_modal==main.modals.CraftingGridModal,"E opens placed raid workbench")
	var key := "workbench@"+str(bench.id)
	expect(main.active_modal.key == key,"placed bench preserves instance identity")
	main.active_modal._choose("steel_alloy_plate")
	expect(press_label(main.active_modal,"Edit pattern") and main.active_modal._grid.size()==9,"field workstation opens manual 3×3 pattern")
	expect(press_label(main.active_modal,"Fabricate ×1") and gs.raid_bag.get("Steel Alloy Plate")==1,"physical 3×3 fabrication uses field supplies")
	main.close_active_modal()
	gs.material_pouch = {"Stone":5,"Iron":5,"Coal":1}
	world.player.selected_build_piece="blast_furnace"
	world._on_build_action("place",site+Vector3(8,0,0),0)
	var furnace: Dictionary = world.build_engine.pieces.values().back()
	var furnace_key := "blast_furnace@"+str(furnace.id)
	expect(gs.workshop.craft(furnace_key,"forged_iron_bar").ok and gs.workshop.fuel(furnace_key,"Coal Coke")=="","field order on actual build")
	var heat: float = world.raid_loop.heat
	world._emit_machine_noise()
	expect(world.raid_loop.heat>heat,"running field machinery increases raid heat")
	world.build_engine.damage_piece(furnace.id,5000)
	world._remove_build_node(furnace.id)
	expect(not gs.workshop.access(furnace_key) and gs.workshop.lost.size()==1,"damage destroys only that station and discloses job loss")
	world.request_abandon_raid()
	main._on_debrief_return_citadel()
	expect(not gs.stash.has("Steel Alloy Plate") and gs.workshop.field.is_empty(),"abandon loses fabrication and removes raid benches")


func _inventory(main: Node, gs: Node, saves: Node) -> void:
	gs.reset_to_fresh_defaults()
	var legacy: Dictionary = gs.serialize()
	legacy.erase("equipment_kit")
	legacy.unlocked_weapons.assign(["ar_vanguard","tool_chrono","sg_breach","smg_viper","pistol_volt"])
	legacy.hotbar_weapons.assign(["ar_vanguard","tool_chrono","sg_breach","smg_viper","pistol_volt","","","",""])
	legacy.weapon_attachments = {"sg_breach":{"Optic":"holo_sight"}}
	legacy.weapon_temper = {"sg_breach":2}
	legacy.weapon_durability = {"sg_breach":93.0}
	gs.hydrate(legacy)
	expect(gs.hotbar_weapons == ["sg_breach","smg_viper","tool_chrono"], "old hotbar becomes two combat slots and a tool")
	expect(gs.kit.stock("stash").has("gun:pistol_volt") and gs.kit.stock("stash").has("gun:ar_vanguard"), "surplus guns stored")
	expect(gs.weapon_durability.sg_breach == 93.0 and gs.weapon_temper.sg_breach == 2 and not gs.unlocked_attachments.has("holo_sight"), "migration preserves fitted part once and keeps wear")
	var second: String = gs.kit.issue_weapon("sg_breach","Crafted")
	gs.equip_weapon_to_slot(second,1)
	expect(gs.hotbar_weapons[0] != gs.hotbar_weapons[1] and gs.weapon_durability[second] != 93.0, "identical shotgun models have independent wear")
	gs.kit.magazines[second] = 2
	gs.kit.magazines.sg_breach = 5
	gs.weapon_infusions[second] = {"name":"Soulbound","level":1}
	var armor_a: String = gs.kit.issue_armor("vanguard_Chest")
	var armor_b: String = gs.kit.issue_armor("vanguard_Chest")
	gs.kit.wear(armor_a)
	gs.armor_durability.Chest = 27.0
	gs.kit.wear(armor_b)
	expect(gs.armor_durability.Chest == 100.0, "second vest has its own condition")
	gs.kit.wear(armor_a)
	expect(gs.armor_durability.Chest == 27.0, "re-equipping a damaged vest does not repair it")
	var exported: Dictionary = JSON.parse_string(saves.export_save_json())
	gs.hydrate(exported)
	expect(gs.kit.remaining(second) == 2 and gs.kit.remaining("sg_breach") == 5 and gs.unlocked_weapons.size() == 6, "save roundtrip preserves gun copy IDs and magazines")
	expect(gs.kit.armor_uid("Chest") == armor_a and gs.kit.stored_condition[armor_b] == 100.0, "armor copies survive JSON")
	var grid = load("res://systems/pack_grid.gd")
	var rows: Array = grid.arrange({"Iron":41},"material_pouch",8)
	expect(rows.size() == 3 and rows[0].qty == 20 and rows[2].qty == 1, "large quantities occupy separate cells")
	var split: Array = grid.reposition(rows,0,4,5,false,8,8)
	expect(split.size() == 4 and split[0].qty == 16 and rows[0].qty == 20, "split preserves source until commit")
	expect(grid.reposition(split,3,4,0,false,8,8).size() == 3, "merge matching stacks")
	expect(grid.reposition(rows,1,20,0,false,8,8).is_empty(), "reject over-limit merge")
	var weapons: Array = grid.arrange({"gun:sg_breach":1},"stash",80)
	expect(grid.reposition(weapons,0,1,8,false,10,80).is_empty(), "gun cannot cross right edge")
	var rotated: Array = grid.reposition(weapons,0,1,8,true,10,80)
	expect(rotated.size() == 1 and rotated[0].h == 4, "rotated shotgun fits two-column gap")
	gs.kit.layouts.stash = rotated
	gs.equip_weapon_to_slot("",0)
	gs.hydrate(JSON.parse_string(saves.export_save_json()))
	var restored: Array = gs.kit.grid("stash")
	expect(restored[0].key == "gun:sg_breach" and restored[0].pos == 8 and restored[0].rot, "rotation and position survive save")
	gs.equip_weapon_to_slot("sg_breach",0)
	gs.tactical_rig.clear()
	gs.pack_item_from_home("stash","Shells rounds",2,"tactical_rig")
	gs.purchase_insurance()
	main.load_raid()
	await process_frame
	var player = main.current_world.player
	load("res://tests/weapons_ammo_checks.gd").new().run(gs,player,main.hud,expect)
	expect(gs.kit.spare("Shells") == 2 and gs.kit.spare("Energy") == 0, "no automatic reserves")
	player.select_hotbar_slot(1)
	player.start_reload()
	player.select_hotbar_slot(0)
	expect(player.reload_timer == 0 and gs.kit.spare("Shells") == 2 and gs.kit.remaining(second) == 2, "swap cancels reload without spending")
	expect(gs.kit.load_mag(second) == 2 and gs.kit.remaining(second) == 4 and gs.kit.spare("Shells") == 0, "partial reload conserves rounds")
	var drawer = main.loot_container_modal
	var drops := [{"name":"Thermal Breacher","revealed":true,"qty":1}]
	drawer.open_container({"pos":player.global_position,"loot_items":drops},main.current_world)
	drawer._take_item(0,false)
	var found: String = gs.raid_bag.keys()[0]
	expect(found.begins_with("gun:sg_breach~") and drops.is_empty(), "search retrieves a physical shotgun")
	var uid := found.trim_prefix("gun:")
	expect(gs.kit.exchange_weapon(found,0) == "" and gs.raid_bag.has("gun:sg_breach"), "field swap keeps replaced weapon")
	gs.kit.unload(uid)
	expect(gs.kit.spare("Shells") == 4 and gs.kit.remaining(uid) == 0, "strip ammo from recovered weapon")
	main.current_world._finish_raid(false)
	expect(gs.unlocked_weapons.has("sg_breach") and gs.unlocked_weapons.has(second) and not gs.unlocked_weapons.has(uid), "insurance and Soulbound protect exact copies")
	main._on_debrief_return_citadel()
	main.load_raid()
	await process_frame
	gs.add_item_to_active_storage("Thermal Breacher",1,true)
	var recovered := str(gs.raid_bag.keys()[0]).trim_prefix("gun:")
	main.current_world._finish_raid(true)
	expect(gs.unlocked_weapons.has(recovered) and gs.kit.remaining(recovered) == 4 and gs.session.get_committed_summary().duplicate_credits == 0, "extracted duplicate kept as a separate gun")
	main._on_debrief_return_citadel()
	gs.stash_level = 2
	main.open_modal("inventory")
	var inv = main.active_modal
	var board = inv.boards.stash
	var iron := -1
	for i in board.rows.size():
		if board.rows[i].key == "Iron": iron = i
	inv.select_stack(board,iron,false,false)
	var payload := {"place":"stash", "row":board.rows[iron], "index":iron, "revision":inv.revision}
	expect(not inv.can_drop_stack(payload,"tactical_rig",0), "drag rejects ore on rig")
	inv.drop_stack(payload,"material_pouch",4)
	expect(gs.material_pouch.get("Iron") == 10 and inv.boards.material_pouch.rows[0].pos == 4, "drag places ore at exact destination")
	expect(not inv.can_drop_stack(payload,"material_pouch",5), "reject old drag after refresh")
	for i in 4: await process_frame
	var from: Vector2 = inv.boards.material_pouch.global_position + inv.boards.material_pouch.rect_for(inv.boards.material_pouch.rows[0]).get_center()
	var to: Vector2 = inv.boards.material_pouch.global_position + Vector2(18,18)
	await drag(from,to)
	expect(inv.boards.material_pouch.rows[0].pos == 0, "real pointer drag moves stack")
	inv.select_stack(inv.boards.material_pouch,0,false,false)
	inv._qty = 3
	inv._begin_split()
	inv.click_empty("material_pouch",3)
	expect(inv.boards.material_pouch.rows.size() == 2 and gs.material_pouch.Iron == 10, "split into free cell from actions")
	inv.select_stack(inv.boards.material_pouch,1,false,false)
	inv._move("stash")
	expect(gs.stash.get("Iron") == 3 and gs.material_pouch.Iron == 7, "split quantity alone unpacks")
	main.close_active_modal()
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await process_frame
	var loot := [{"name":"Thermal Breacher","revealed":true,"qty":1}]
	drawer.open_container({"pos":main.current_world.player.global_position,"loot_items":loot},main.current_world)
	drawer.select_stack(drawer.boards.loot,0,false,false)
	drawer._equip(1)
	expect(gs.hotbar_weapons[1].begins_with("sg_breach~") and loot.is_empty() and gs.raid_bag.is_empty(), "direct case equip to free slot")
	var equipped: String = gs.hotbar_weapons[1]
	gs.add_item_to_active_storage("Holo Sight",1,true)
	expect(gs.kit.field_fitting(equipped,"holo_sight",false) == "" and not gs.raid_bag.has("Holo Sight"), "fit a found optic and debit the loose part")
	expect(gs.kit.field_fitting(equipped,"holo_sight",true) == "" and gs.raid_bag.get("Holo Sight") == 1, "strip a field optic once")
	expect(not gs.kit.field_fitting(equipped,"holo_sight",true).is_empty() and gs.raid_bag.get("Holo Sight") == 1, "reject repeat stripping")
	gs.kit.field_fitting(equipped,"holo_sight",false)
	gs.add_item_to_active_storage("Vanguard Composite Chest",1,true)
	var vest: String = gs.raid_bag.keys()[0]
	expect(gs.kit.swap_armor(vest) == "" and gs.equipped_armor.Chest == "vanguard" and gs.armor_durability.Chest == 72.0, "field vest swap applies found condition")
	expect(gs.raid_bag.has("armor:scavenger_Chest"), "old vest becomes physical cargo")
	gs.armor_durability.Chest = 45.0
	gs.kit.swap_armor("armor:scavenger_Chest")
	expect(gs.kit.stored_condition[vest.trim_prefix("armor:")] == 45.0, "removed vest keeps wear")
	gs.add_item_to_active_storage("Enemy Dogtag",1,true)
	main.open_modal("inventory")
	for i in inv.boards.raid_bag.rows.size():
		if inv.boards.raid_bag.rows[i].key == "Enemy Dogtag": inv.select_stack(inv.boards.raid_bag,i,false,false)
	inv._discard()
	var drop: Dictionary = main.current_world.interactables.back()
	expect(drop.container_kind == "dropped" and not gs.raid_bag.has("Enemy Dogtag"), "dropping creates a real recoverable container")
	main.close_active_modal()
	drawer.open_container(drop,main.current_world)
	drawer._on_take_all()
	expect(gs.raid_bag.get("Enemy Dogtag") == 1 and gs.session.world_acquired_counts["Enemy Dogtag"] == 1, "recover once without extra acquisition credit")
	main.current_world._finish_raid(true)
	main._on_debrief_return_citadel()
	expect(gs.unlocked_armor.has(vest.trim_prefix("armor:")) and gs.weapon_attachments[equipped].Optic == "holo_sight", "extraction retains swapped vest and found optic")
	expect(gs.kit.stock("stash").get("part:holo_sight") == 1, "only the original loose sight is in the stash")
