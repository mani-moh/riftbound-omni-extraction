extends RefCounted


func run(main: Node, game_state: Node, expect: Callable) -> void:
	_assert_controller_actions(expect)
	main.open_modal("hub_command")
	main.open_modal("inventory")
	expect.call(main.active_modal == main.modals["InventoryModal"], "nested navigation opens the requested child modal")
	main.close_active_modal()
	expect.call(main.active_modal == main.modals["HubCommandModal"] and main.active_modal.visible, "Back restores the previous modal")
	main.close_active_modal()
	expect.call(main.active_modal == null, "Back closes the root modal when history is empty")
	expect.call(not bool(game_state.settings.get("disable_storm_damage", false)), "storm damage remains enabled by default")
	var player: Node = main.current_world.player
	game_state.settings["disable_storm_damage"] = true
	var old_health: float = float(player.health)
	var old_shield: float = float(player.shield)
	main.current_world.call("_apply_storm_damage", 40.0, 1.0)
	expect.call(is_equal_approx(float(player.health), old_health) and is_equal_approx(float(player.shield), old_shield), "storm damage setting prevents storm-ring damage")
	player.take_damage(10.0, Vector3.FORWARD, false)
	expect.call(float(player.health) < old_health or float(player.shield) < old_shield, "storm damage setting does not suppress unrelated environmental damage")

	var snapshot: Dictionary = game_state.serialize()
	game_state.settings["disable_storm_damage"] = false
	game_state.hydrate(snapshot)
	expect.call(bool(game_state.settings.get("disable_storm_damage", false)), "storm damage setting survives profile reload")
	var legacy: Dictionary = game_state.serialize()
	legacy.settings.erase("disable_storm_damage")
	game_state.hydrate(legacy)
	expect.call(not bool(game_state.settings.get("disable_storm_damage", true)), "legacy profile defaults storm damage to enabled")
	main.load_citadel()
	main.open_modal("hub_command")
	main.active_modal._active_tab = "Settings & Save"
	main.active_modal.refresh_ui()
	var toggle: CheckButton = main.active_modal.find_child("DisableStormDamage", true, false) as CheckButton
	expect.call(is_instance_valid(toggle) and not toggle.button_pressed and not toggle.disabled, "settings exposes an enabled-by-default home storm toggle")
	if is_instance_valid(toggle):
		toggle.set_pressed_no_signal(true)
		toggle.toggled.emit(true)
		expect.call(bool(game_state.settings.get("disable_storm_damage", false)), "settings toggle enables storm-zone damage immunity")
		var persisted: Dictionary = JSON.parse_string(SaveManager.export_save_json())
		expect.call(bool(persisted.get("settings", {}).get("disable_storm_damage", false)), "storm toggle saves through existing profile settings")
	main.close_active_modal()


func _assert_controller_actions(expect: Callable) -> void:
	for action: String in [
		"move_left", "move_right", "move_forward", "move_back", "fire", "ads", "jump", "interact",
		"reload", "sprint", "crouch", "quick_heal", "ability_move", "ability_tactical",
		"ability_utility", "ability_ultimate", "weapon_next", "weapon_prev", "inventory", "citadel_hub",
		"look_left", "look_right", "look_up", "look_down",
	]:
		var has_controller_event: bool = false
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				has_controller_event = true
				break
		expect.call(has_controller_event, "controller mapping exists • " + action)
	var back_mapped: bool = false
	for event: InputEvent in InputMap.action_get_events("ui_cancel"):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
			back_mapped = true
	expect.call(back_mapped, "controller Back maps to the shared UI cancel action")
