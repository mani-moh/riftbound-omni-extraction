extends RefCounted


func run(main: Node, game_state: Node, expect: Callable) -> void:
	_assert_controller_actions(expect)
	_assert_damage_direction(expect)
	main.open_modal("hub_command")
	main.open_modal("inventory")
	expect.call(main.active_modal == main.modals["InventoryModal"], "nested navigation opens the requested child modal")
	main.call("_focus_modal_control", main.active_modal)
	var focused: Control = main.get_viewport().gui_get_focus_owner()
	expect.call(is_instance_valid(focused) and focused is Button and focused.get_parent() != null, "controller modal opening focuses a visible actionable control")
	main.close_active_modal()
	expect.call(main.active_modal == main.modals["HubCommandModal"] and main.active_modal.visible, "Back restores the previous modal")
	main.close_active_modal()
	expect.call(main.active_modal == null, "Back closes the root modal when history is empty")
	main.open_modal("hub_command")
	var hub: Control = main.active_modal
	hub.set("_active_tab", "Deploy")
	(hub.get("_tab_history") as Array).clear()
	hub.call("select_tab", "Armory")
	hub.call("select_tab", "Settings & Save")
	hub.call("previous_tab")
	expect.call(str(hub.get("_active_tab")) == "Armory", "Previous Tab returns to the last distinct Hub tab")
	hub.call("previous_tab")
	expect.call(str(hub.get("_active_tab")) == "Deploy", "Previous Tab walks back through Hub tab history")
	main.close_active_modal()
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
		"previous_tab",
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


func _assert_damage_direction(expect: Callable) -> void:
	var reticle_script: Script = load("res://ui/reticle_overlay.gd")
	var screen_dir: Vector2 = reticle_script.source_direction_to_screen(Vector3.LEFT, 0.0)
	expect.call(screen_dir.x < -0.99 and absf(screen_dir.y) < 0.01, "left attacker maps to left screen edge at zero yaw")
	screen_dir = reticle_script.source_direction_to_screen(Vector3(0.0, 0.0, -1.0), 0.0)
	expect.call(screen_dir.y < -0.99 and absf(screen_dir.x) < 0.01, "front attacker maps to top screen edge")
	screen_dir = reticle_script.source_direction_to_screen(Vector3.ZERO, 0.0)
	expect.call(screen_dir.is_zero_approx(), "zero source direction produces no directional marker")
	screen_dir = reticle_script.source_direction_to_screen(Vector3.LEFT, PI * 0.5)
	expect.call(screen_dir.y < -0.99 and absf(screen_dir.x) < 0.01, "damage direction rotates with player camera yaw")
	var calls: Array[Dictionary] = []
	var bus: Node = Engine.get_main_loop().root.get_node("EventBus")
	var callback: Callable = func(shield_damage: float, health_damage: float, source: Vector3, environmental: bool) -> void:
		calls.append({"shield":shield_damage,"health":health_damage,"source":source,"environmental":environmental})
	bus.player_damage_resolved.connect(callback)
	var player: Node = Engine.get_main_loop().current_scene.current_world.player
	var old_health: float = float(player.health)
	player.shield = 2.0
	var old_shield: float = float(player.shield)
	player.take_damage(26.0, Vector3.LEFT, false)
	expect.call(calls.size() == 1, "applied damage emits one resolved feedback event")
	if not calls.is_empty():
		var result: Dictionary = calls.back()
		expect.call(is_equal_approx(float(result.shield), 2.0) and is_equal_approx(float(result.shield), old_shield - float(player.shield)), "resolved feedback reports actual shield loss")
		expect.call(float(result.health) > 0.0 and is_equal_approx(float(result.health), old_health - float(player.health)) and not bool(result.environmental), "resolved feedback reports actual health loss and enemy category")
	player._invuln_timer = 0.2
	player.take_damage(30.0, Vector3.RIGHT, false)
	expect.call(calls.size() == 1, "ignored invulnerable hit emits no applied-damage feedback")
	player._invuln_timer = 0.0
	bus.player_damage_resolved.disconnect(callback)
