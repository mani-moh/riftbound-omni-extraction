extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	var home = main.current_world
	var lookup = load("res://tests/economy_checks.gd").new()
	var bp: Dictionary = Registry.STARTER_BLUEPRINTS[3]
	var first = home.contraptions.front()
	var second = home.spawn_contraption_from_blueprint(bp,Vector3(10,4,0))
	home.recall_contraption(first)
	var third = home.spawn_contraption_from_blueprint(bp,Vector3(15,4,0))
	expect.call(third.contraption_id > second.contraption_id,"fleet identities survive earlier recall")
	main.open_modal("contraption_garage")
	var garage = main.active_modal
	SaveManager.simulate_local_write_failure = true
	lookup.button(garage,"SAVE BLUEPRINT").pressed.emit()
	SaveManager.simulate_local_write_failure = false
	expect.call(gs.custom_blueprints.is_empty(),"failed Garage write rolls back")
	lookup.button(garage,"SAVE BLUEPRINT").pressed.emit()
	main.close_active_modal()
	expect.call(SaveManager.load_game() and gs.custom_blueprints.size() == 1,"one durable rig copy")
	var saved: Dictionary = gs.custom_blueprints.back()
	expect.call(saved.pieces[0].offset is Array and not BlueprintEngine.encode_share_code(saved).is_empty(),"Garage geometry round trip")
	var legacy: Dictionary = saved.duplicate(true)
	legacy.pieces[0].offset = "(0.0, 0.6, 0.0)"
	legacy.id = "legacy"
	legacy.extra = {"paint":3}
	gs.custom_blueprints.append(legacy)
	expect.call(SaveManager.save_game() and SaveManager.load_game() and gs.custom_blueprints.back().pieces[0].offset is Array and gs.custom_blueprints.back().extra.paint == 3,"repair legacy triples without dropping future fields")
	var count := 0
	for b in Registry.STARTER_BLUEPRINTS:
		if not b.get("is_vehicle",false): continue
		count += 1
		var spec := ContraptionEngine.compute_rig_specs(b.pieces)
		var speeds := []
		for rate in [30,60,120]:
			var st := {}
			for i in 5*rate: ContraptionEngine.step_kinematics(st,spec,1,0,false,0,1.0/rate)
			speeds.append(st.speed)
			expect.call(st.speed >= 10 and st.speed <= spec.max_speed,b.id+" practical cruise "+str(rate))
			for i in 3*rate: ContraptionEngine.step_kinematics(st,spec,0,0,false,0,1.0/rate)
			expect.call(st.speed < 0.5,b.id+" coast to rest")
		expect.call(speeds.max()-speeds.min() < 0.5,b.id+" consistent speed")
		if spec.is_aerial:
			var empty := {"battery":0.0}
			ContraptionEngine.step_kinematics(empty,spec,0,0,false,1,0.1)
			expect.call((empty.get("velocity",Vector3.ZERO) as Vector3).y <= 0,b.id+" no empty lift")
		if b.id == "bp_hauler": expect.call(spec.battery_regen > 9,"solar feeds chassis battery")
		if b.id == "bp_sky_barge":
			var barge = home.spawn_contraption_from_blueprint(b,Vector3(0,4,12))
			barge.take_damage(40)
			expect.call(barge.hp == barge.max_hp-20 and barge.state.battery == 120,"onboard shield uses charge")
	expect.call(count == 7,"seven original vehicles")
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	w.player.set_physics_process(false)
	for defect in ["frame","seat","structure","distance","overlap"]:
		var bad := bp.duplicate(true)
		match defect:
			"frame": bad.pieces.remove_at(0)
			"seat": bad.pieces.append({"type":"driver_seat","offset":Vector3(0,1,-1)})
			"structure": bad.pieces.append({"type":"foundation","offset":Vector3(1,2,1)})
			"distance": bad.pieces[2].offset = Vector3(99,0,0)
			"overlap": bad.pieces[2].offset = bad.pieces[1].offset
		var bill := BlueprintEngine.action_cost(bad)
		gs.material_pouch = bill.duplicate()
		var invalid = w.spawn_contraption_from_blueprint(bad,Vector3(8,1,8))
		expect.call(not is_instance_valid(invalid) and gs.material_pouch == bill,"reject before payment: "+defect)
		if is_instance_valid(invalid): w.recall_contraption(invalid)
	gs.material_pouch = BlueprintEngine.action_cost(bp)
	var v = w.spawn_contraption_from_blueprint(bp,Vector3(6,1,6))
	v.take_damage(10)
	gs.material_pouch = {"Iron":4}
	main.open_modal("contraption_garage")
	garage = main.active_modal
	var repair = lookup.button(garage,"REPAIR")
	repair.pressed.emit()
	repair.pressed.emit()
	expect.call(gs.material_pouch.get("Iron",0) == 2 and v.hp == v.max_hp,"charge one valid service")
	main.close_active_modal()
	w.recall_contraption(v)
	w.recall_contraption(v)
	expect.call(gs.material_pouch == {"Iron":9,"Wood":2,"Copper":3,"Silicon":1,"Sulfur":1},"one refund after repair")
	w._finish_raid(false)
	main._on_debrief_return_citadel()
	gs.reset_to_fresh_defaults()
