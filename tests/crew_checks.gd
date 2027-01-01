extends RefCounted


func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	var baseline_cost: int = gs.get_mystery_crate_cost()
	var baseline_yields: Array[String] = gs.grant_extraction_npc_yields()
	expect.call(Registry.CITADEL_NPCS.size() == 8, "founding roster keeps all eight stable NPCs")
	expect.call(baseline_cost == 238 and baseline_yields.size() == 3, "founding NPC charter retains v0.15.1 benefits")
	expect.call(gs.serialize().has("crew_duties"), "schema-v2 profile has optional crew-duty state")
	for method_name: String in ["get_crew_roster", "preview_crew_duty", "commission_crew_duty", "clear_crew_duty"]:
		expect.call(gs.has_method(method_name), "GameState exposes " + method_name)
	if not gs.has_method("get_crew_roster") or not gs.has_method("preview_crew_duty"):
		return
	var roster: Array = gs.get_crew_roster()
	expect.call(roster.size() == 8 and roster.all(func(row: Dictionary) -> bool: return row.has("npc_id") and row.has("station") and row.has("charter_active")), "roster resolves all residents and active founding services")
	var fresh_preview: Dictionary = gs.preview_crew_duty("kora_batch_kitchen")
	expect.call(fresh_preview.get("ok", false), "fresh profile can preview Kora service order")
	var quote: Dictionary = fresh_preview.get("quote", {})
	if quote.is_empty() or not gs.has_method("commission_crew_duty"): return
	var before_credits: int = gs.credits
	var before_stock: Dictionary = gs.stash.duplicate(true)
	SaveManager.simulate_local_write_failure = true
	var failed: Dictionary = gs.commission_crew_duty("kora_batch_kitchen", quote)
	SaveManager.simulate_local_write_failure = false
	expect.call(not failed.get("ok", false) and gs.credits == before_credits and gs.stash == before_stock and gs.crew_duties.is_empty(), "failed commission restores credits, stock and roster")
	var commissioned: Dictionary = gs.commission_crew_duty("kora_batch_kitchen", quote)
	expect.call(commissioned.get("ok", false) and gs.crew_duties.has("campfire") and SaveManager.load_game(), "commission persists one service assignment")
	var stale: Dictionary = gs.commission_crew_duty("kora_batch_kitchen", quote)
	expect.call(not stale.get("ok", false), "stale crew quote cannot charge twice")
	var same_npc: Dictionary = gs.preview_crew_duty("kora_second_order")
	expect.call(not same_npc.get("ok", false), "one specialist cannot hold two active duties")
	var unknown: Dictionary = gs.preview_crew_duty("future_crew_order")
	expect.call(not unknown.get("ok", false), "unknown future duty stays inactive")
	var legacy: Dictionary = gs.serialize()
	legacy.erase("crew_duties")
	gs.hydrate(legacy)
	expect.call(gs.crew_duties.is_empty() and gs.get_mystery_crate_cost() == 238, "legacy profile retains charter defaults without assignment")
