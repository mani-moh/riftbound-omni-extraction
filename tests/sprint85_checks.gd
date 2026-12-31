extends RefCounted


func run(main: Node, game_state: Node, expect: Callable) -> void:
	expect.call(not bool(game_state.settings.get("disable_storm_damage", false)), "storm damage remains enabled by default")
	var player: Node = main.current_world.player
	var old_health: float = float(player.health)
	var old_shield: float = float(player.shield)
	main.current_world.call("_apply_storm_damage", 40.0, 1.0)
	expect.call(is_equal_approx(float(player.health), old_health) and is_equal_approx(float(player.shield), old_shield), "storm damage setting prevents storm-ring damage")
	player.take_damage(10.0, Vector3.ZERO, true)
	expect.call(float(player.health) < old_health or float(player.shield) < old_shield, "storm damage setting does not suppress unrelated environmental damage")

	var prior: bool = bool(game_state.settings.get("disable_storm_damage", false))
	game_state.settings["disable_storm_damage"] = true
	var snapshot: Dictionary = game_state.serialize()
	game_state.settings["disable_storm_damage"] = false
	game_state.hydrate(snapshot)
	expect.call(bool(game_state.settings.get("disable_storm_damage", false)), "storm damage setting survives profile reload")
	var legacy: Dictionary = game_state.serialize()
	legacy.settings.erase("disable_storm_damage")
	game_state.hydrate(legacy)
	expect.call(not bool(game_state.settings.get("disable_storm_damage", true)), "legacy profile defaults storm damage to enabled")
	game_state.settings["disable_storm_damage"] = prior
