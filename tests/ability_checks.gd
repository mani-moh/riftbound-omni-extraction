extends RefCounted

func _has_property(object: Object, property_name: String) -> bool:
	for entry: Dictionary in object.get_property_list():
		if str(entry.get("name", "")) == property_name:
			return true
	return false


func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	w.player.set_physics_process(false)
	var player = w.player

	expect.call(Registry.ABILITIES.size() == 31,"ability catalog contains all 31 definitions")
	for ab_id: String in Registry.ABILITIES.keys():
		var spec: Dictionary = Registry.ABILITIES[ab_id]
		expect.call(spec.has("energy_cost") and spec.has("tags") and spec.has("effect"),"ability metadata contract: "+ab_id)
	expect.call(_has_property(player,"ability_energy") and _has_property(player,"max_ability_energy"),"player exposes run-local ability energy")
	expect.call(gs.has_method("save_ability_preset") and gs.has_method("load_ability_preset"),"GameState exposes transactional ability presets")

	var vault: Dictionary = {}
	for it: Variant in w.interactables:
		if it is Dictionary and str(it.get("kind", "")) == "vault" and not bool(it.get("used", false)):
			vault = it
			break
	if not vault.is_empty():
		player.global_position = vault.pos
	w._on_ability_world("recon_pulse",player.global_position,Vector3.FORWARD,player.global_position)
	expect.call(w.navigation_points().filter(func(point): return point.kind == "ability_scan").size() > 0,"Recon Pulse creates actionable map intel")

	var saved: Dictionary = gs.serialize()
	gs.hydrate({"equipped_abilities":{"Movement":"orbital_rail","Tactical":"phase_blink","Utility":"recon_pulse","Ultimate":"orbital_rail"}})
	expect.call(str(gs.equipped_abilities.get("Movement", "")) != "orbital_rail" and str(gs.equipped_abilities.get("Tactical", "")) != "phase_blink","invalid ability slots are rejected on load")
	gs.hydrate(saved)

	player.ability_cooldowns["Movement"] = 0.0
	gs.equipped_abilities["Movement"] = "shadow_step"
	w.enemies.clear()
	player.trigger_ability("Movement")
	expect.call(float(player.ability_cooldowns["Movement"]) <= 0.01,"no-target ability does not reserve cooldown")
	player.ability_energy = 0.0
	gs.equipped_abilities["Movement"] = "phase_blink"
	player.ability_cooldowns["Movement"] = 0.0
	player.trigger_ability("Movement")
	expect.call(float(player.ability_cooldowns["Movement"]) <= 0.01,"empty ability energy does not reserve cooldown")
	player._physics_process(1.0)
	expect.call(float(player.ability_energy) > 0.0,"ability energy regenerates during an active raid")
	player.ability_energy = 0.0
	player.health = 0.0
	player._physics_process(1.0)
	expect.call(float(player.ability_energy) <= 0.01,"ability energy does not regenerate while downed")
	player.health = player.max_health

	w._finish_raid(false)
	main._on_debrief_return_citadel()
	var preset_result: Dictionary = gs.save_ability_preset("Test Build")
	expect.call(bool(preset_result.get("ok", false)) and gs.ability_presets.has("Test Build"),"ability preset saves active IDs")
	gs.equipped_abilities["Movement"] = "wall_dash"
	var load_result: Dictionary = gs.load_ability_preset("Test Build")
	expect.call(bool(load_result.get("ok", false)) and gs.equipped_abilities.get("Movement") == "phase_blink","ability preset restores a validated build")
	var legacy: Dictionary = gs.serialize()
	legacy["ability_presets"] = {"Siege": {"Movement": "future_phase_drive", "Tactical": "phase_blink"}}
	gs.hydrate(legacy)
	expect.call(str(gs.ability_presets["Siege"].get("Movement", "")) == "future_phase_drive","unavailable preset IDs remain retained")
	expect.call(str(gs.equipped_abilities.get("Tactical", "")) != "phase_blink","unavailable or wrong-slot IDs never enter the active build")
	gs.hydrate(saved)
	gs.reset_to_fresh_defaults()
