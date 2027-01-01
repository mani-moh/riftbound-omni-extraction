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
	expect.call(roster.all(func(row: Dictionary) -> bool: return row.charter_active and row.duty.is_empty()), "fresh residents retain the founding charter without duty assignment")
	var fresh_preview: Dictionary = gs.preview_crew_duty("kora_batch_kitchen")
	expect.call(fresh_preview.get("ok", false), "fresh profile can preview Kora service order")
	var quote: Dictionary = fresh_preview.duplicate(true)
	if quote.is_empty() or not gs.has_method("commission_crew_duty"): return
	var before_credits: int = gs.credits
	var before_stock: Dictionary = gs.stash.duplicate(true)
	SaveManager.simulate_local_write_failure = true
	var failed: Dictionary = gs.commission_crew_duty("kora_batch_kitchen", quote)
	SaveManager.simulate_local_write_failure = false
	expect.call(not failed.get("ok", false) and gs.credits == before_credits and gs.stash == before_stock and gs.crew_duties.is_empty(), "failed commission restores credits, stock and roster")
	var commissioned: Dictionary = gs.commission_crew_duty("kora_batch_kitchen", quote)
	expect.call(commissioned.get("ok", false) and gs.crew_duties.has("campfire") and SaveManager.load_game(), "commission persists one service assignment")
	expect.call(is_equal_approx(WorkshopJobs.speed(WorkshopJobs.machine(),"campfire"),1.05), "Kora duty applies bounded home Campfire queue speed")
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
	gs.earned_trophies.assign(["trophy_colossus","trophy_colossus","future_trophy"])
	var trophy_record: Dictionary=gs.get_trophy_record()
	expect.call(trophy_record.earned==1 and trophy_record.total==12 and is_equal_approx(trophy_record.perks.max_shield_mult,1.06), "trophy record counts registered trophies once and uses existing aggregate")
	var vex_quote: Dictionary=gs.preview_crew_duty("vex_precision_service")
	expect.call(vex_quote.ok and gs.commission_crew_duty("vex_precision_service",vex_quote).ok and gs.specialist_price(60)==68, "Vex duty adds five percent repair discount")
	gs.estate_rooms.armory=true
	expect.call(gs.specialist_price(60)==61, "Armory and Vex compose within fifteen percent cap")
	gs.estate_rooms.armory=false
	var clear_quote: Dictionary=gs.preview_clear_crew_duty("armory")
	expect.call(gs.clear_crew_duty("armory",clear_quote).ok and gs.credits==before_credits-180-220, "clearing staff order spends no refund")
	var tark_quote: Dictionary=gs.preview_crew_duty("tark_field_engineering")
	expect.call(tark_quote.ok and gs.commission_crew_duty("tark_field_engineering",tark_quote).ok, "Tark duty commissions from existing garage role")
	var departure: Dictionary=gs.prepare_departure_commit()
	expect.call(departure.ok and departure.manifest.crew_duties.get("garage")=="tark_field_engineering", "crew duties freeze into departure manifest")
	gs.confirm_departure_commit()
	expect.call(gs.get_field_vehicle_repair_iron_cost()==1 and not gs.get_crew_duty("garage").is_empty(), "Tark duty uses committed field snapshot")
	gs.abort_departure_commit()
	gs.reset_to_fresh_defaults()
	gs.crew_duties={"future_station":"future_duty", "campfire":"kora_batch_kitchen", "brewing_lab":"kora_batch_kitchen"}
	gs.hydrate(gs.serialize())
	expect.call(gs.crew_duties.has("future_station") and is_equal_approx(gs.get_crew_modifier("queue_speed","campfire"),0.05) and is_equal_approx(gs.get_crew_modifier("queue_speed","brewing_lab"),0.0), "future duty remains inert and duplicate NPC assignment cannot activate twice")
	gs.reset_to_fresh_defaults()
	var home_goal: Dictionary=CrewEngine.endgame_goal(gs)
	expect.call(home_goal.id=="estate:raids","endgame guidance tracks the next successful-raid gate")
	gs.estate.level=5
	expect.call(CrewEngine.endgame_goal(gs).id.begins_with("crew:"),"maximum estate offers a reachable existing crew service")
	await _settlement_outcomes(main,gs,expect)


func _settlement_outcomes(main,gs,expect: Callable) -> void:
	for reason: String in ["KIA","ABANDONED","EXTRACTED"]:
		gs.reset_to_fresh_defaults()
		gs.crew_duties={"campfire":"kora_batch_kitchen"}
		var meals_before:=_sum(gs.meals_owned)
		var potions_before:=_sum(gs.potions_owned)
		var medkit_before:=int(gs.stash.get("Field Medkit",0))
		var wood_before:=int(gs.stash.get("Wood",0))
		var greens_before:=int(gs.stash.get("Rift Greens",0))
		main.load_raid()
		await main.get_tree().process_frame
		var world=main.current_world
		world.finish_raid_with_reason(reason)
		if reason=="EXTRACTED": world.finish_raid_with_reason(reason)
		var receipt: Dictionary=gs.session.get_committed_summary()
		expect.call(receipt.get("crew_duties",{}).get("campfire","")=="kora_batch_kitchen", "settlement receipt freezes crew order "+reason)
		if reason=="EXTRACTED":
			var yields_ok: bool=_sum(gs.meals_owned)==meals_before+1 and _sum(gs.potions_owned)+int(gs.stash.get("Field Medkit",0))-potions_before-medkit_before==2 and int(gs.stash.get("Wood",0))==wood_before+2+int(receipt.get("hydro_yield",0)) and int(gs.stash.get("Rift Greens",0))==greens_before+2 and receipt.get("npc_yields",[]).size()==3
			expect.call(yields_ok,"founding yields settle exactly once after extraction")
		else:
			expect.call(_sum(gs.meals_owned)==meals_before and _sum(gs.potions_owned)==potions_before and int(gs.stash.get("Field Medkit",0))==medkit_before and int(gs.stash.get("Wood",0))==wood_before and int(gs.stash.get("Rift Greens",0))==greens_before and receipt.get("npc_yields",[]).is_empty(), "failed outcome produces no founding yield "+reason)
		main._on_debrief_return_citadel()


func _sum(values: Dictionary) -> int:
	var total:=0
	for value in values.values(): total+=int(value)
	return total
