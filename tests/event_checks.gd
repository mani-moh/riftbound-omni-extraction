extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	w.player.set_physics_process(false)
	var d = w.raid_director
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
	w._finish_raid(false)
	expect.call(main.post_raid_modal._summary_label.text.contains("EXPIRED") and main.post_raid_modal._summary_label.text.contains("COLLECTED"),"debrief preserves terminal outcomes")
	main._on_debrief_return_citadel()
	gs.reset_to_fresh_defaults()
