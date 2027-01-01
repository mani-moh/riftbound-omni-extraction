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
	expect.call(is_equal_approx(RaidLoop.compute_total_multiplier("Chaos",all_mutators,"Loud",0,0),35.898408984375),"legacy Loud XP factor")
	var modern: Dictionary = gs.serialize()
	modern.selected_difficulty = "Chaos"
	gs.hydrate(modern)
	expect.call(not gs.prepare_departure_commit().ok,"current profile cannot gain access by reload")
	legacy.selected_difficulty = "Nightmare"
	legacy.selected_mutators = ["double_loot"]
	legacy.level = 2
	legacy.xp = 13
	gs.hydrate(legacy)
	gs.hydrate(JSON.parse_string(JSON.stringify(gs.serialize())))
	expect.call(gs.get_progression_snapshot().total_xp == 263 and gs.prepare_departure_commit().ok,"legacy XP and saved challenge remain usable")
	gs.abort_departure_commit()
	gs.reset_to_fresh_defaults()
	expect.call(not gs.select_specialization("Engineer").ok and not access("Standard",["Overcharge"]),"no early discipline or overcharge")
	gs.raids_completed = 2
	expect.call(access("Veteran",["Double Loot"]) and gs.select_specialization("Engineer").ok and gs.equip_specialization_node("engineer_battery").ok,"two extracts open Veteran, Double Loot and first node")
	gs.reset_to_fresh_defaults()
	gs.add_xp(750,"Combat")
	expect.call(gs.level==3 and gs.xp==0 and gs.credits==850 and gs.essence==170 and gs.get_progression_snapshot().total_xp==750 and access("Veteran"),"two level boundaries open Veteran independently")
	SaveManager.simulate_local_write_failure=true
	var failed: Dictionary=gs.select_specialization("Vanguard")
	SaveManager.simulate_local_write_failure=false
	expect.call(not failed.ok and gs.progression_state.selected_specialization=="","failed choice restores discipline")
	expect.call(gs.select_specialization("Vanguard").ok and gs.equip_specialization_node("vanguard_breach").ok and is_equal_approx(gs.compute_skill_bonuses().weapon_dmg_mult,1.19),"combat plus specialization")
	expect.call(not gs.equip_specialization_node("vanguard_breach").ok and not gs.equip_specialization_node("engineer_build").ok and not gs.equip_specialization_node("vanguard_ironwill").ok,"reject duplicates, cross-path and early nodes")
	expect.call(not gs.select_specialization("Engineer").ok,"cannot change discipline for free")
	gs.add_xp(3000,"Survival")
	expect.call(gs.level==6 and gs.equip_specialization_node("vanguard_ironwill").ok,"new node available immediately after levelling")
	var balance: int=gs.essence
	SaveManager.simulate_local_write_failure=true
	failed=gs.respec_specialization()
	SaveManager.simulate_local_write_failure=false
	expect.call(not failed.ok and gs.essence==balance and gs.progression_state.equipped_nodes.size()==2,"respec rollback")
	expect.call(gs.respec_specialization().ok and SaveManager.load_game() and gs.essence==balance-25 and gs.skill_xp.Combat==750 and gs.progression_state.equipped_nodes.is_empty(),"respec costs once and retains XP")
	for skill: String in ProgressionEngine.SKILLS:
		gs.reset_to_fresh_defaults()
		gs.add_xp(3200,skill)
		expect.call(gs.get_skill_level(skill)==20 and gs.skill_xp.values().count(0)==5,"skill cap and source isolation "+skill)
	gs.reset_to_fresh_defaults()
	var malformed: Dictionary=gs.serialize()
	malformed.progression_state.selected_specialization="Vanguard"
	malformed.progression_state.equipped_nodes=["future","vanguard_ironwill","vanguard_ironwill"]
	malformed.progression_state.unlocked_nodes=["future","vanguard_ironwill"]
	malformed.earned_trophies=["trophy_colossus","trophy_colossus","future"]
	malformed.level=8
	gs.hydrate(malformed)
	expect.call(not access("Nightmare") and gs.earned_trophies.count("trophy_colossus")==1 and gs.earned_trophies.has("future"),"only distinct registered trophies grant access")
	gs.earned_trophies.append("trophy_titan")
	expect.call(access("Nightmare") and not access("Chaos") and not access("Standard",["Overcharge","Blade Mastery"]),"trophy gate and incompatible styles")
	var combo: Array=["Infinite Swarm","Blood Moon","Fast Collapse"]
	expect.call(not access("Standard",combo),"seven risk exceeds six")
	for biome: Dictionary in Registry.BIOMES:
		if not gs.earned_trophies.has(biome.boss.trophy.id): gs.earned_trophies.append(biome.boss.trophy.id)
	gs.level=15
	expect.call(not access("Chaos") and access("Nightmare",combo) and not access("Standard",combo+["Low Gravity"]),"higher risk cap still needs S rank and respects three slots")
	expect.call(ProgressionEngine.get_next_goal(gs).id=="chaos_unlock" and is_equal_approx(gs.compute_trophy_perks().extract_xp_mult,1.25),"all trophies lead to S requirement even before first extract")
	gs.progression_state.s_rank_extractions=1
	gs.selected_difficulty="Chaos"
	gs.selected_mutators.assign(combo)
	var prep: Dictionary=gs.prepare_departure_commit()
	expect.call(prep.ok and prep.manifest.risk_points==7 and prep.manifest.mutators==combo,"Chaos unlock and manifest")
	gs.abort_departure_commit()
	malformed.level=1
	gs.hydrate(malformed)
	expect.call(gs.get_effective_max_health()==175.0 and gs.serialize().progression_state.unlocked_nodes.has("future"),"unearned nodes inactive and future ID retained")
	await recovery(main,gs,expect)

func access(difficulty: String, mods: Array=[]) -> bool:
	return RaidSession.validate_departure_config("shattered_metropolis",difficulty,"tactical_extraction",mods).ok

func recovery(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	gs.stash={"Kinetic rounds":12}
	for reason in ["KIA","ABANDONED","KIA","EXTRACTED"]:
		main.load_raid()
		await main.get_tree().process_frame
		var w=main.current_world
		expect.call(gs.session.is_active() and not gs.claim_recovery_cache().ok,"cache locked in raid")
		if reason=="EXTRACTED": gs.raid_kills=32
		SaveManager.simulate_local_write_failure=reason=="ABANDONED"
		w.finish_raid_with_reason(reason)
		SaveManager.simulate_local_write_failure=false
		if reason=="ABANDONED":
			expect.call(gs.session.pending_save and gs.progression_state.recovery_streak==2,"pending result freezes second failure")
			main.post_raid_modal._on_retry_save()
			main.post_raid_modal._on_retry_save()
		var receipt: Dictionary=gs.session.get_committed_summary()
		expect.call(receipt.get("recovery_streak",-1)==gs.progression_state.recovery_streak and receipt.xp==(45 if reason=="KIA" else (0 if reason=="ABANDONED" else receipt.xp)),"recovery and XP receipt "+reason)
		main._on_debrief_return_citadel()
		expect.call(SaveManager.load_game(),"reload settled progression")
		if reason=="ABANDONED":
			expect.call(ProgressionEngine.get_next_goal(gs).id=="recovery","cache takes priority")
			SaveManager.simulate_local_write_failure=true
			var failed: Dictionary=gs.claim_recovery_cache()
			SaveManager.simulate_local_write_failure=false
			expect.call(not failed.ok and int(gs.stash.get("Kinetic rounds",0))==12 and int(gs.stash.get("Field Medkit",0))==0 and gs.progression_state.recovery_cache.available,"failed cache preserves offer")
			var claimed: Dictionary=gs.claim_recovery_cache()
			var duplicate: Dictionary=gs.claim_recovery_cache()
			expect.call(claimed.ok and not duplicate.ok and SaveManager.load_game() and int(gs.stash.get("Kinetic rounds",0))==30 and int(gs.stash.get("Field Medkit",0))==1 and gs.stash_fir_items.is_empty(),"one bounded non-FiR cache")
		elif reason=="KIA": expect.call(not gs.progression_state.recovery_cache.available,"single claim per streak")
		else: expect.call(gs.progression_state.recovery_streak==0 and gs.progression_state.s_rank_extractions==1,"S extraction resets recovery")
