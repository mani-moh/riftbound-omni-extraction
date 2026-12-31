extends RefCounted


func run(game_state: Node, player: Node, expect: Callable) -> void:
	var expected_families: Dictionary = {
		"Shotgun": "Shells",
		"Launcher": "Heavy",
		"Sniper": "Heavy",
		"Energy": "Energy",
		"Bow": "Energy",
		"Rifle": "Kinetic",
		"Pistol": "Kinetic",
		"SMG": "Kinetic",
		"DMR": "Kinetic",
		"LMG": "Kinetic",
		"Melee": "",
	}
	for weapon_id: String in Registry.WEAPONS:
		var weapon: Dictionary = Registry.WEAPONS[weapon_id]
		var expected: String = "" if bool(weapon.get("is_melee", false)) else str(expected_families.get(str(weapon.get("class", "Rifle")), ""))
		expect.call(game_state.get_ammo_class_for_weapon(weapon_id) == expected, "ammo family mapping • " + weapon_id)
		expect.call(game_state.get_ammo_class_for_weapon(weapon_id + "~copy-8") == expected, "ammo family mapping • copied " + weapon_id)
	expect.call(game_state.get_ammo_class_for_weapon("tool_chrono") == "", "multitool has no reload family")

	var vanguard: String = "ar_vanguard"
	var current_mag: int = game_state.kit.remaining(vanguard)
	var current_kinetic: int = int(game_state.raid_ammo_reserve.get("Kinetic", 0))
	var current_rig_rounds: int = int(game_state.tactical_rig.get("Kinetic rounds", 0))
	var current_bag_rounds: int = int(game_state.raid_bag.get("Kinetic rounds", 0))
	var preview: Dictionary = game_state.kit.reload_preview(vanguard)
	expect.call(bool(preview.get("ok", false)), "deployed weapon has a reload preview")
	expect.call(int(preview.get("capacity", -1)) == game_state.kit.mag_capacity(vanguard), "reload preview uses attachment-adjusted magazine capacity")
	expect.call(int(preview.get("available", -1)) == current_kinetic + current_rig_rounds + current_bag_rounds, "reload preview counts reserve and accessible carried rounds")
	expect.call(int(preview.get("transfer", -1)) == mini(int(preview.get("capacity", 0)) - current_mag, int(preview.get("available", 0))), "reload preview predicts the exact partial transfer")
	var loaded: int = game_state.kit.load_mag(vanguard)
	expect.call(loaded == int(preview.get("transfer", -1)), "reload commit matches the fresh preview")
	expect.call(game_state.kit.remaining(vanguard) == current_mag + loaded, "reload transfers exact rounds to the selected copy")
	expect.call(game_state.kit.spare("Kinetic") == current_kinetic + current_rig_rounds + current_bag_rounds - loaded, "reload removes exact rounds from accessible sources")

	var second_copy: String = game_state.kit.issue_weapon("sg_breach", "Crafted")
	game_state.hotbar_weapons[1] = second_copy
	game_state.kit.magazines[second_copy] = 2
	game_state.raid_ammo_reserve["Shells"] = 5
	player.select_hotbar_slot(1)
	var shotgun_preview: Dictionary = game_state.kit.reload_preview(second_copy)
	expect.call(str(shotgun_preview.get("family", "")) == "Shells" and int(shotgun_preview.get("transfer", -1)) == 5, "shotgun preview uses shells and allows partial load")
	var shotgun_before: int = game_state.kit.remaining(second_copy)
	player._try_fire_weapon()
	expect.call(game_state.kit.remaining(second_copy) == shotgun_before - 1, "one shotgun shot spends one shell, not one per pellet")
	var after_shot: int = game_state.kit.remaining(second_copy)
	player.start_reload()
	expect.call(player.reload_timer > 0.0, "reload starts when shell reserve exists")
	player.select_hotbar_slot(0)
	expect.call(is_zero_approx(player.reload_timer) and game_state.kit.remaining(second_copy) == after_shot and game_state.raid_ammo_reserve["Shells"] == 5, "weapon swap interrupts reload without spending shells")
	player.select_hotbar_slot(1)
	var transfer: int = game_state.kit.load_mag(second_copy)
	expect.call(transfer == 5 and game_state.kit.remaining(second_copy) == after_shot + 5 and game_state.raid_ammo_reserve["Shells"] == 0, "partial shotgun load conserves exact rounds")
	game_state.kit.magazines[second_copy] = 2
	game_state.raid_ammo_reserve["Shells"] = 0
	game_state.raid_bag["Shells rounds"] = 1
	var empty_preview: Dictionary = game_state.kit.reload_preview(second_copy)
	expect.call(int(empty_preview.get("available", -1)) == 1 and int(empty_preview.get("transfer", -1)) == 1, "reload preview includes backpack reserve when raid reserve is empty")
	game_state.raid_bag.erase("Shells rounds")
	game_state.hotbar_weapons[1] = ""
	game_state.unlocked_weapons.erase(second_copy)
	game_state.clear_lost_weapon_state(second_copy)
