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
	var diag = main.get_node("UILayer/DiagnosticsOverlay")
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
	gs.unlocked_weapons.append("sg_breach")
	gs.equip_weapon_to_slot("sg_breach", 2)
	expect(gs.get_carry_weight_info().weight_kg > start_kg, "equipped guns carry weight")
	gs.equip_weapon_to_slot("", 2)
	expect(not gs.compute_risked_loadout().weapons.has("sg_breach"), "stored weapon excluded from risk")
	gs.hotbar_weapons[2] = "sg_breach"
	gs.active_hotbar_slot = 0
	main.open_modal("hub_command")
	var armory = main.active_modal
	armory._active_tab = "Armory"
	armory.refresh_ui()
	expect(press_label(armory, "[3]"), "select shotgun slot")
	expect(press_label(armory, "Holo Sight"), "fit selected weapon")
	expect(gs.weapon_attachments.get("sg_breach", {}).get("Optic") == "holo_sight" and not gs.weapon_attachments.has("ar_vanguard"), "fit selected gun, not currently held rifle")
	press_label(armory, "Holo Sight")
	expect(gs.weapon_attachments.get("sg_breach", {}).is_empty() and not gs.weapon_attachments.has("ar_vanguard"), "remove installed fitting without paying again")
	expect(press_label(armory, "STORE") and gs.hotbar_weapons[2].is_empty(), "leave gun at home with one action")
	press_label(armory, "[2]")
	expect(not press_label(armory, "Ext Drum"), "no magazine on a tool")
	press_label(armory, "[6]")
	press_label(armory, "Volt Sidearm")
	expect(gs.hotbar_weapons[5] == "pistol_volt", "new purchase uses selected empty slot")
	gs.equip_weapon_to_slot("", 5)
	gs.equip_weapon_to_slot("", 2)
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
	main.queue_free()
	await process_frame
	print("PASS mechanics: " if failures == 0 else "FAILED mechanics: ", checks - failures, "/", checks)
	quit(0 if failures == 0 else 1)
