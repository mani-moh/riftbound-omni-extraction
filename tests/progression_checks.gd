extends RefCounted


func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	var standard: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Standard", "tactical_extraction", [])
	expect.call(bool(standard.get("ok", false)), "Standard remains available on a fresh profile")
	for difficulty: String in ["Veteran", "Nightmare", "Chaos"]:
		var locked: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", difficulty, "tactical_extraction", [])
		expect.call(not bool(locked.get("ok", false)), "fresh profile locks " + difficulty)
	var all_mutators: Array = Registry.MUTATORS.keys()
	var overstacked: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Standard", "tactical_extraction", all_mutators)
	expect.call(not bool(overstacked.get("ok", false)), "fresh profile rejects over-cap mutators")
	expect.call(gs.has_method("get_progression_snapshot"), "GameState exposes progression snapshot")
	expect.call(gs.has_method("select_specialization") and gs.has_method("respec_specialization"), "specialization choices have an authoritative API")
	expect.call(gs.has_method("claim_recovery_cache"), "failure recovery has an authoritative claim API")
	expect.call(gs.serialize().has("progression_state"), "schema-v2 saves carry optional progression state")

	for biome: Dictionary in Registry.BIOMES:
		gs.earned_trophies.append(str(biome.boss.trophy.id))
	gs.bosses_defeated_count = Registry.BIOMES.size()
	gs.raids_completed = Registry.BIOMES.size()
	gs.backpack_level = 4
	gs.multitool_tier = 6
	var end_goal: Dictionary = ProgressionEngine.get_next_goal(gs)
	expect.call(not str(end_goal.get("progress", "")).begins_with("Lv."), "endgame goal reports challenge readiness instead of only level")
	expect.call(not str(end_goal.get("id", "")).is_empty(), "progression goals have stable IDs")

	gs.reset_to_fresh_defaults()
	var legacy: Dictionary = gs.serialize()
	legacy.erase("progression_state")
	gs.hydrate(legacy)
	expect.call(gs.serialize().has("progression_state"), "legacy save receives deterministic progression defaults")
