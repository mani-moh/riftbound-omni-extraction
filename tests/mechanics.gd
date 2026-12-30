extends SceneTree

var failures: int = 0
var checks: int = 0

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func _initialize() -> void:
	await process_frame
	if not OS.get_environment("XDG_DATA_HOME").ends_with("/data") or FileAccess.file_exists("user://riftbound_save_v2.json"):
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
	gs.credits = 741
	gs.settings.muted = true
	expect(saves.save_game(), "save sentinel")
	var saved := FileAccess.get_file_as_string(saves.SAVE_PATH)
	var report: Dictionary = diag.run_all_sanity_checks()
	print("F9 home: ", report.passed, "/", report.total)
	expect(report.failed == 0 and report.total >= 30, "baseline F9")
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
	var buggy: Dictionary = registry.STARTER_BLUEPRINTS[3]
	var cost: Dictionary = load("res://systems/blueprint_engine.gd").compute_blueprint_meta(buggy).total_cost
	gs.material_pouch = cost.duplicate()
	gs.material_pouch.Iron -= 1
	main.load_raid()
	await process_frame
	var world = main.current_world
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
	main.queue_free()
	await process_frame
	print("PASS mechanics: " if failures == 0 else "FAILED mechanics: ", checks - failures, "/", checks)
	quit(0 if failures == 0 else 1)
