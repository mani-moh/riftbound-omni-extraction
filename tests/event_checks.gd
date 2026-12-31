extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	w.player.set_physics_process(false)
	var d = w.raid_director
	var loop = w.raid_loop
	var shot := {"range":10.0,"id":"acoustic_test","element":"Kinetic","dmg":1,"class":"Bow"}
	var origin: Vector3 = w.player.global_position + Vector3.UP*30
	loop.heat = 0
	w._on_player_fire(origin,Vector3.FORWARD,shot)
	shot.is_melee = true
	shot["class"] = "Melee"
	w._on_player_fire(origin,Vector3.FORWARD,shot)
	expect.call(loop.heat == 0,"bow and melee stay local")
	shot.is_melee = false
	shot["class"] = "Rifle"
	for i in 3: w._on_player_fire(origin,Vector3.FORWARD,shot)
	expect.call(loop.heat == 1,"one heat per loud burst")
	loop.elapsed += 1.01
	shot["class"] = "Shotgun"
	shot.pellets = 6
	w._on_player_fire(origin,Vector3.FORWARD,shot)
	expect.call(loop.heat == 3,"heavy shot adds two heat once per volley")
	if loop.has_method("shot_radius"):
		for weather in Registry.WEATHER_STATES:
			var factor := 0.8 if weather in ["Sandstorm","Blizzard"] else 0.9 if weather == "Acid Rain" else 1.0
			expect.call(is_equal_approx(loop.shot_radius(40.0,weather),40.0*factor),"acoustic profile "+weather)
	else: expect.call(false,"missing shot weather response")
	for mode in ["tactical_extraction","high_value_blitz"]:
		d.reset(mode,41)
		var threshold := 55 if mode == "tactical_extraction" else 35
		expect.call(d.step_live(1,21,threshold-1,Vector3.ZERO,false).is_empty(),mode+" below heat threshold")
		var reserve: Array = w.enemies.duplicate()
		while w.enemies.size() < EncounterRules.LIMIT: w.enemies.append(reserve.front())
		var denied: Dictionary = d.step_live(1,22,threshold,Vector3.ZERO,false)
		w._handle_director_event(denied)
		expect.call(d.active_events.is_empty() and d._triggered_counts.syndicate_hunter_squad == 0,mode+" no quota loss on rejection")
		w.enemies.assign(reserve)
		var admitted: Dictionary = d.step_live(1,24,threshold,Vector3.ZERO,false)
		w._handle_director_event(admitted)
		expect.call(d.active_events.size() == 1 and d._triggered_counts.syndicate_hunter_squad == 1 and d._event_cooldowns.syndicate_hunter_squad == (75 if threshold == 55 else 50),mode+" retry at threshold and correct cooldown")
		w._handle_director_event(denied)
		expect.call(d.active_events.size() == 1,mode+" stale rejected proposal cannot spawn")
		d.complete_active_event(admitted.uid)
		w._tick_director_events(.1)
	d.reset("tactical_extraction",41)
	var rows: Array = d.step(.01,165,60,Vector3.ZERO).triggered
	expect.call(rows.size() == 3,"batch diagnostics preserved")
	for ev in rows:
		ev.ttl = .1
		w._handle_director_event(ev)
	var entry: Dictionary = w._director_event_crates.front().entry
	w.track_target("event:"+rows.front().uid)
	expect.call(w.waypoint.get("status","").contains("1s"),"map shows event countdown")
	w._handle_director_event(rows.front())
	expect.call(d.active_events.size() == 3 and w._director_event_crates.size() == 1,"one registration per UID")
	d.step(.2,165.2,0,Vector3.ZERO)
	w._tick_director_events(.2)
	expect.call(w._director_hunter_squads.is_empty() and w._director_convoys.is_empty() and w._director_event_crates.is_empty(),"world respects director expiry")
	expect.call(w.waypoint_id.is_empty() and not entry.used and is_instance_valid(entry.node),"marker expires without erasing loot")
	w.track_target("Powered")
	var convoy := {"uid":"test_convoy","event_id":"scavenger_supply_convoy","title":"Convoy","ttl":120.0,"pos":Vector3(70,0,0)}
	w._handle_director_event(convoy)
	var escorts: Array = w._director_convoys.back().escorts
	for enemy in escorts: enemy.apply_hit(50000,"Kinetic")
	w._tick_director_events(.1)
	var box: Dictionary = w.interactables.back()
	expect.call(w.waypoint_id == "Powered" and box.title == "Convoy Lockbox","convoy leaves route untouched")
	w.track_target("event:test_convoy")
	expect.call(w.waypoint.get("status","").contains("LOCKBOX"),"follow convoy reward")
	var names := {}
	var valid := true
	for item in box.loot_items:
		if names.has(item.name) or item.get("definition_id") != item.id or item.get("total_value",-1) != item.qty*item.get("unit_value",0): valid = false
		names[item.name] = item.qty
	expect.call(valid and names.get("Gold Bullion Bar",0) >= 1 and names.get("Ammo Crate",0) >= 2,"canonical lockbox totals")
	var forced: Array[Dictionary] = [LootEngine._make_rolled_entry(LootEngine.get_item_meta("cons_ammo_crate"),1)]
	LootEngine.add_convoy_guarantees(forced)
	expect.call(forced.size() == 2 and forced[1].total_value == 285 and forced[1].source_tier == 3 and forced[0].total_value == 380,"guarantees merge with rolled ammo")
	var drawer = main.loot_container_modal
	w.player.global_position = box.pos
	drawer.open_container(box,w)
	var gold := "Gold Bullion Bar"
	var count: int = gs.stash.get(gold,0)+names[gold]
	for i in box.loot_items.size():
		if box.loot_items[i].name == gold:
			box.loot_items[i].revealed = true
			drawer._take_item(i,false)
			break
	w._tick_director_events(.1)
	expect.call(not box.used and d.active("test_convoy") and gs.session.world_acquired_counts.get(gold) == names[gold],"partial actual pickup keeps objective live")
	drawer.close_drawer()
	box.used = true
	w._tick_director_events(.2)
	expect.call(w.waypoint_id.is_empty(),"completed target removed")
	if d.has_method("step_live"):
		var probe := RaidDirector.new()
		probe.reset("tactical_extraction",41)
		expect.call(probe.step_live(1,165,60,Vector3.ZERO,true).is_empty(),"no starts during hold")
		var first: Dictionary = probe.step_live(1,166,60,Vector3.ZERO,false)
		expect.call(not first.is_empty() and probe._triggered_counts[first.event_id] == 0,"proposals do not spend quota")
		probe.register_active_event(first)
		expect.call(probe._triggered_counts[first.event_id] == 1 and probe.step_live(1,167,60,Vector3.ZERO,false).is_empty(),"confirmed start and spacing")
		var second: Dictionary = probe.step_live(12,179,60,Vector3.ZERO,false)
		probe.register_active_event(second)
		expect.call(probe.step_live(14,193,60,Vector3.ZERO,false).is_empty(),"two live events maximum")
	else: expect.call(false,"missing live admission")
	SaveManager.simulate_local_write_failure = true
	w._finish_raid(true)
	SaveManager.simulate_local_write_failure = false
	expect.call(gs.session.is_settling(),"event settlement blocked on write failure")
	main.post_raid_modal._on_retry_save()
	main.post_raid_modal._on_retry_save()
	expect.call(main.post_raid_modal._summary_label.text.contains("EXPIRED") and main.post_raid_modal._summary_label.text.contains("COLLECTED"),"debrief preserves terminal outcomes")
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.stash.get(gold,0) == count,"event bullion banked once on retry and reload")
	gs.reset_to_fresh_defaults()
