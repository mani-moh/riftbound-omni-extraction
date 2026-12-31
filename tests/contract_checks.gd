extends RefCounted

func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	gs.record_contract_event("kills",6)
	gs.record_contract_event("harvests",-2)
	expect.call(gs.contract_progress.is_empty() and gs.credits == 650,"no simulated kills or negative progress at home")
	gs.reset_to_fresh_defaults()
	SaveManager.simulate_local_write_failure = true
	var failed: Dictionary = gs.workshop.craft("workbench","field_splint")
	SaveManager.simulate_local_write_failure = false
	expect.call(not failed.ok and gs.credits == 650 and gs.stash.Wood == 14 and gs.completed_contracts.is_empty(),"failed workshop write restores mission and inputs")
	var crafted: Dictionary = gs.workshop.craft("workbench","field_splint")
	expect.call(crafted.ok and gs.completed_contracts.has("c_splint_1") and gs.stash.Wood == 12 and gs.stash.Iron == 9 and gs.stash["Field Splint"] == 1 and gs.credits == 750 and gs.faction_rep.synth_guild == 50,"first splint earns Synth sponsor access")
	gs.workshop.craft("workbench","field_splint")
	expect.call(SaveManager.load_game() and gs.credits == 750 and gs.faction_rep.synth_guild == 50,"craft reward persists once")
	gs.reset_to_fresh_defaults()
	for outcome in ["KIA","ABANDONED","EXTRACTED"]:
		main.load_raid()
		await main.get_tree().process_frame
		var w = main.current_world
		for i in 6: w._on_enemy_killed(i,"grunt","Syndicate",Vector3.ZERO,false)
		expect.call(gs.faction_rep.vanguard == 0 and gs.contract_progress.is_empty() and gs.completed_contracts.is_empty(),"unbanked field credit "+outcome)
		expect.call(SaveManager.get_durable_save_payload().completed_contracts.is_empty(),"interruption leaves objectives unpaid")
		SaveManager.simulate_local_write_failure = outcome == "EXTRACTED"
		w.finish_raid_with_reason(outcome)
		SaveManager.simulate_local_write_failure = false
		if outcome == "EXTRACTED":
			expect.call(gs.session.pending_save and gs.session.get_pending_summary().contract_credits == 540,"frozen result includes both payouts")
			main.post_raid_modal._on_retry_save()
			main.post_raid_modal._on_retry_save()
		var result: Dictionary = gs.session.get_committed_summary()
		if outcome == "EXTRACTED":
			expect.call(result.contract_credits == 540 and result.contract_xp == 320 and gs.faction_rep.vanguard == 135 and result.get("contracts",[]).size() == 2,"named rewards once on retry")
			expect.call(gs.contract_progress.get("c_kill_12",0) == 0 and gs.completed_contracts.size() == 2,"no spill into follow-up")
		else:
			expect.call(gs.completed_contracts.is_empty() and gs.faction_rep.vanguard == 0 and result.get("contracts_lost",0) == 1,"lost attempt disclosed "+outcome)
		if outcome != "EXTRACTED":
			expect.call(main.post_raid_modal._summary_label.text.contains("Eliminate 6 Hostiles") and main.post_raid_modal._summary_label.text.contains("lost 6") and main.post_raid_modal._summary_label.text.contains("kept 0/6"),"per-job failure receipt "+outcome)
			var count_only := result.duplicate(true)
			count_only.erase("contract_losses")
			main.post_raid_modal.show_summary(count_only)
			expect.call(main.post_raid_modal._summary_label.text.contains("Field progress lost"),"count-only summary discloses losses")
		var paid: int = gs.credits
		main._on_debrief_return_citadel()
		expect.call(SaveManager.load_game() and gs.credits == paid,"banked outcome persisted "+outcome)
		if outcome == "EXTRACTED": expect.call(main.hud._get_pinned_contract_text().contains("12 Hostiles"),"automatic same-chain follow-up")
		gs.reset_to_fresh_defaults()
	if not gs.has_method("pin_contract"):
		expect.call(false,"missing contract pin and eligibility")
		return
	await _branches(main,gs,expect)

func _branches(main,gs,expect: Callable) -> void:
	var sponsors := {"vanguard":"c_extract_1","wildkeepers":"c_harvest_5","chrono_order":"c_lore_1","synth_guild":"c_splint_1","black_market":"c_loot_400"}
	for faction in sponsors:
		gs.reset_to_fresh_defaults()
		gs.faction_rep[faction] = 50
		var id: String = "sponsor_"+faction
		expect.call(CitadelMarket.quote(id).error != "","rank alone cannot claim "+id)
		gs.completed_contracts.append(sponsors[faction])
		var q := CitadelMarket.quote(id)
		expect.call(q.error == "" and CitadelMarket.purchase(q).error == "" and CitadelMarket.purchase(q).error != "","one specialist order "+id)
	gs.reset_to_fresh_defaults()
	expect.call(gs.pin_contract("c_boss_1") != "" and gs.pin_contract("unknown") != "","locked and unknown pins denied")
	SaveManager.simulate_local_write_failure = true
	var error: String = gs.pin_contract("c_lore_1")
	SaveManager.simulate_local_write_failure = false
	expect.call(error != "" and gs.pinned_contract == "","pin rollback")
	expect.call(gs.pin_contract("c_lore_1") == "" and SaveManager.load_game() and gs.pinned_contract == "c_lore_1","pin persists")
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	var run_id: int = gs.session.active_run_id
	gs.record_contract_event("kills",3,run_id+1)
	gs.record_contract_event("kills",-8,run_id)
	gs.record_contract_event("extracts",1,run_id)
	expect.call(gs.session.contract_deltas.is_empty() and gs.pin_contract("c_kill_6") != "","invalid events and field pin rejected")
	var terminal: Dictionary = load("res://tests/extraction_checks.gd").new().site(w,"lore")
	w.player.global_position = terminal.pos
	w._update_best_interactable()
	w._on_player_interact()
	expect.call(gs.session.contract_deltas.get("c_lore_1") == 1,"live terminal interaction")
	gs.record_contract_event("harvests",3,run_id)
	gs.record_contract_event("bosses",1,run_id)
	w._finish_raid(true)
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.contract_progress.c_harvest_5 == 3 and gs.completed_contracts.has("c_lore_1") and not gs.completed_contracts.has("c_boss_1"),"partial harvest and terminal bank, boss waits")
	for outcome in ["KIA","EXTRACTED"]:
		main.load_raid()
		await main.get_tree().process_frame
		gs.record_contract_event("harvests",9,gs.session.active_run_id)
		main.current_world.finish_raid_with_reason(outcome)
		main._on_debrief_return_citadel()
		expect.call(gs.contract_progress.c_harvest_5 == (3 if outcome == "KIA" else 5) and not gs.contract_progress.has("c_harvest_9"),"partial bank isolated "+outcome)
	var old: Dictionary = gs.serialize()
	old.erase("pinned_contract")
	old.contract_progress = {"c_deploy_4":2,"c_kill_6":-4,"future":9}
	old.completed_contracts = ["c_extract_1","c_extract_1","future_done"]
	gs.hydrate(old)
	expect.call(gs.pin_contract("c_deploy_4") == "" and gs.contract_progress.c_deploy_4 == 2 and gs.contract_progress.get("c_kill_6",0) == 0 and gs.contract_progress.future == 9 and gs.completed_contracts.count("c_extract_1") == 1 and gs.completed_contracts.has("future_done"),"schema v2 grandfathering and future IDs")
	gs.reset_to_fresh_defaults()
	# Use the actual deployment and settlement path with deterministic event inputs.
	gs.workshop.craft("workbench","field_splint")
	for stage in 3:
		main.load_raid()
		await main.get_tree().process_frame
		var current: int = gs.session.active_run_id
		for event in ["kills","harvests","builds","bosses","vaults","lore"]:
			gs.record_contract_event(event,99,current)
		if stage == 0: gs.add_item_to_active_storage("Gold Bullion Bar",2,true,true)
		main.current_world._finish_raid(true)
		var receipt: Dictionary = gs.session.get_committed_summary()
		var credit_sum := 0
		for entry in receipt.contracts: credit_sum += entry.credits
		expect.call(receipt.contract_credits == credit_sum and receipt.final_balance == receipt.opening_balance + receipt.field_earnings - receipt.field_expenses + receipt.credits,"stage %d balances" % stage)
		expect.call(gs.completed_contracts.size() == [7,12,12][stage],"linked stage count %d: %s" % [stage,gs.completed_contracts])
		main._on_debrief_return_citadel()
		SaveManager.load_game()
	for job: Dictionary in Registry.CONTRACTS:
		expect.call(gs.completed_contracts.count(job.id) == 1 and gs.contract_progress.get(job.id) == job.target,"paid exactly once: "+job.id)
	for pair in [[0,0],[49,0],[50,1],[149,1],[150,2],[299,2],[300,3],[499,3],[500,4]]:
		gs.faction_rep.vanguard = pair[0]
		expect.call(gs.get_faction_rank_index("vanguard") == pair[1],"reputation threshold %d" % pair[0])
	gs.reset_to_fresh_defaults()
	gs.completed_contracts.append("c_extract_1")
	expect.call(CitadelMarket.quote("sponsor_vanguard").error != "","sponsor needs Friendly even with paid job")
	gs.reset_to_fresh_defaults()
	var events := []
	var listener := func(id, progress, target, done): events.append([id,progress,target,done])
	EventBus.contract_updated.connect(listener)
	for attempt in 2:
		main.load_raid()
		await main.get_tree().process_frame
		var world = main.current_world
		gs.add_item_to_active_storage("Encrypted Hard Drive",1,true,true)
		SaveManager.simulate_local_write_failure = true
		world._finish_raid(true)
		SaveManager.simulate_local_write_failure = false
		expect.call(events.is_empty(),"no contract signals before save")
		var prior: int = gs.contract_progress.c_loot_400
		var replay := ContractBoard.settle(140)
		expect.call(replay.is_empty() and gs.contract_progress.c_loot_400 == prior,"partial haul cannot settle twice")
		var kills: int = gs.raid_kills
		world._on_enemy_killed(77,"grunt","Syndicate",Vector3.ZERO,false)
		expect.call(gs.raid_kills == kills and gs.session.contract_deltas.is_empty(),"late kill cannot reopen progress")
		main.post_raid_modal._on_retry_save()
		main.post_raid_modal._on_retry_save()
		expect.call(events.count(["c_loot_400",140*(attempt+1),400,false]) == 1 and events.count(["c_extract_1",1,1,true]) == (1 if attempt == 0 else 0),"partial haul and paid exit notified once after save")
		events.clear()
		main._on_debrief_return_citadel()
		SaveManager.load_game()
	EventBus.contract_updated.disconnect(listener)
	expect.call(gs.contract_progress.c_loot_400 == 280,"two new drives bank 280 reference value")
	gs.reset_to_fresh_defaults()
	# Drive the actual construction and vault adapters with their prerequisites paid.
	gs.completed_contracts.assign(["c_splint_1","c_loot_400"])
	for mat in ["Copper","Silicon"]: gs.pack_item_from_home("stash",mat,2)
	main.load_raid()
	await main.get_tree().process_frame
	var field = main.current_world
	var helpers = load("res://tests/extraction_checks.gd").new()
	helpers.visit(field,"Powered")
	var at: Vector3 = field.player.global_position-Vector3.RIGHT*9
	at.y = BiomeKits.get_terrain_height(at.x,at.z)
	var placement: String = field.construction.place([{"type":"solar_panel","pos":at,"rot":0,"theme":"Timber"}])
	expect.call(placement.is_empty() and gs.session.contract_deltas.get("c_build_3") == 1,"paid placement advances Synth contract")
	var vault: Dictionary = helpers.site(field,"vault")
	field.complete_vault_hack(vault)
	field.complete_vault_hack(vault)
	expect.call(gs.raid_vaults_hacked == 1 and gs.session.contract_deltas.get("c_vault_1") == 1,"a reopened vault advances once")
	field._finish_raid(true)
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.completed_contracts.has("c_vault_1") and gs.contract_progress.get("c_build_3") == 1,"world actions survive reload")
	gs.reset_to_fresh_defaults()
	var lookup = load("res://tests/economy_checks.gd").new()
	main.open_modal("hub_command")
	var hub = main.active_modal
	hub.select_tab("Market & Contracts")
	var pin: Button = lookup.button(hub,"Pin • Decode a Rift Lore terminal")
	expect.call(pin != null and not pin.disabled,"accessible Chrono pin")
	if pin:
		var locked: Button = lookup.button(hub,"Locked • Defeat Sector Apex Boss")
		expect.call(locked != null and locked.disabled,"locked card disabled")
		SaveManager.simulate_local_write_failure = true
		pin.pressed.emit()
		SaveManager.simulate_local_write_failure = false
		expect.call(gs.pinned_contract == "","failed pin stays unselected")
		await main.get_tree().process_frame
		pin = lookup.button(hub,"Pin • Decode a Rift Lore terminal")
		pin.grab_focus()
		pin.pressed.emit()
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var rebuilt: Button = lookup.button(hub,"Unpin • Decode a Rift Lore terminal")
		expect.call(rebuilt != null and rebuilt.has_focus(),"pin action preserves keyboard focus")
		if rebuilt:
			rebuilt.pressed.emit()
			expect.call(gs.pinned_contract == "","unpin restores automatic guidance")
			await main.get_tree().process_frame
			lookup.button(hub,"Pin • Decode a Rift Lore terminal").pressed.emit()
	expect.call(gs.pinned_contract == "c_lore_1","home pin targets terminal")
	main.close_active_modal()
	main.load_raid()
	await main.get_tree().process_frame
	var world = main.current_world
	expect.call(main.hud._get_pinned_contract_text().contains("Survey"),"partial terminal objective suggests a survey")
	var lore: Dictionary = load("res://tests/extraction_checks.gd").new().site(world,"lore")
	world.track_target("Powered")
	lore.surveyed = false
	main.open_modal("tactical_map")
	var map = main.active_modal
	map.refresh_ui()
	expect.call(not map._buttons.has(lore.id),"pin cannot disclose unknown terminals")
	lore.surveyed = true
	map.refresh_ui()
	expect.call(map._buttons[lore.id].text.contains("JOB") and world.waypoint_id == "Powered","mark surveyed terminal without replacing route")
	map.select_point(lore.id)
	expect.call(map._info.text.contains("Pinned") and map._info.text.contains("0/1"),"tracked job detail")
	map.track.pressed.emit()
	expect.call(world.waypoint_id == lore.id,"use existing Track for contract location")
	main.close_active_modal()
	world.player.global_position = lore.pos
	world._update_best_interactable()
	world._on_player_interact()
	expect.call(main.hud._get_pinned_contract_text().contains("Extract") and main.hud._get_pinned_contract_text().contains("1/1"),"HUD calls out required extraction")
	world._finish_raid(true)
	expect.call(main.post_raid_modal._summary_label.text.contains("Decode a Rift Lore terminal") and main.post_raid_modal._summary_label.text.contains("+50 rep"),"debrief names job and standing")
	main._on_debrief_return_citadel()
	gs.reset_to_fresh_defaults()
	expect.call(SaveManager.load_game() and gs.pinned_contract == "c_boss_1","pinned job advances to same sponsor on reload")
	gs.reset_to_fresh_defaults()
