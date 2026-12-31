extends RefCounted

const DRIVE := "Encrypted Hard Drive"
const TOKEN := "Extraction Beacon Token"
const HOLDS := {"Perimeter":12,"Powered":15,"Skiff":10,"Loud":32,"Rift":24}
const FACTORS := {"Perimeter":1.0,"Powered":1.25,"Skiff":1.2,"Loud":1.5,"Rift":1.8}

func site(w, route: String) -> Dictionary:
	for it in w.interactables:
		if it.get("beacon_type") == route or it.kind == route: return it
	return {}

func visit(w, route: String) -> void:
	w.player.global_position = site(w,route).pos
	w.player.velocity = Vector3.ZERO
	w._update_best_interactable()

func key(tree, code: int, pad := false) -> void:
	for down in [true,false]:
		var event = InputEventJoypadButton.new() if pad else InputEventKey.new()
		if pad: event.button_index = code
		else:
			event.keycode = code
			event.physical_keycode = code
		event.pressed = down
		tree.root.push_input(event,true)

func tap(tree, button) -> void:
	var at: Vector2 = button.get_global_rect().get_center()
	for down in [true,false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.index = 4
		e.pressed = down
		tree.root.push_input(e,true)

func run(main,gs,expect: Callable) -> void:
	var tree = main.get_tree()
	tree.root.size = Vector2i(1280,720)
	gs.reset_to_fresh_defaults()
	var vehicle = load("res://scenes/contraption_root.gd").new()
	vehicle.specs.cargo_pod_count = 1
	gs.raid_bag[DRIVE] = 1
	vehicle.toggle_cargo_transfer()
	expect.call(gs.raid_bag.has(DRIVE) and vehicle.cargo_storage.is_empty(),"test drive cannot orphan packed stock")
	vehicle.free()
	gs.safe_pocket["part:holo_sight"] = 1
	var before: int = gs.unlocked_attachments.count("holo_sight")
	gs.unpack_item_to_home("safe_pocket","part:holo_sight",1)
	expect.call(gs.unlocked_attachments.count("holo_sight") == before+1,"protected fitting unpacks to usable stock")
	var loop := RaidLoop.new()
	loop.start_extraction("Powered",false,15)
	var waves := 0
	for i in 100:
		if loop.step(1,Vector3.RIGHT*13,false).spawn_wave: waves+=1
	expect.call(waves==0,"paused transit does not produce endless waves")
	expect.call(not loop.start_extraction("Loud",true).ok,"cannot replace active hold")
	gs.reset_to_fresh_defaults()
	gs.xp=100
	gs.stash["Chrono-Capacitor"]=1
	gs.settings.extract_hold=24
	gs.selected_mutators.assign(["Fast Collapse"])
	gs.settings.show_touch_controls=true
	EventBus.settings_changed.emit()
	main.open_modal("deploy")
	await tree.process_frame
	await tree.process_frame
	var choice=main.active_modal.find_child("PlanPowered",true,false)
	if choice: print("Preflight: ",choice.text)
	expect.call(choice!=null and choice.text.contains("26.09"),"preflight includes scaled Transit")
	if choice: choice.pressed.emit()
	main.load_raid()
	for i in 4: await tree.process_frame
	var w = main.current_world
	expect.call(w.waypoint_id=="Powered","deployment carries selected plan without starting")
	var loop_eta: float=w.raid_loop.storm_eta(Vector3(398,0,0))
	expect.call(is_equal_approx(loop_eta+w.raid_loop.elapsed,w.raid_loop.storm_duration/2) and is_inf(w.raid_loop.storm_eta(Vector3(36,0,0))),"storm ETA linear to permanent 36m core")
	visit(w,"Perimeter")
	tap(tree,main.touch_controls.get_node("PrimaryActions/Action_interact"))
	expect.call(w.raid_loop.extracting,"screen USE reaches extraction")
	if not w.raid_loop.extracting: w._on_player_interact()
	expect.call(is_equal_approx(w.raid_loop.extract_hold_time,24.0/1.15),"departure hold scales before Fast Collapse")
	gs.add_item_to_active_storage(DRIVE,1,true)
	w._finish_raid(true)
	var summary: Dictionary=gs.session.get_committed_summary()
	var other: Dictionary = gs.commit_stash_sale({"Chrono-Capacitor":1},-1,false)
	expect.call(not other.ok,"debrief cannot sell unrelated stock")
	expect.call(summary.contract_credits==300 and summary.level_up_credits==100,"contract XP level bonus attributed separately")
	var balance: int=gs.credits
	SaveManager.simulate_local_write_failure=true
	main.post_raid_modal._on_sell_all_contraband()
	SaveManager.simulate_local_write_failure=false
	expect.call(gs.credits==balance and gs.stash_fir_items.get(DRIVE)==1 and not main.post_raid_modal._sell_contraband_btn.disabled,"sale save failure rolls back FiR, balance and button")
	main.post_raid_modal._on_sell_all_contraband()
	main._on_debrief_return_citadel()
	SaveManager.load_game()
	expect.call(gs.credits>balance and not gs.stash.has(DRIVE),"retry sale persisted once")
	gs.reset_to_fresh_defaults()
	for material in ["Silicon","Copper"]:
		expect.call(gs.pack_item_from_home("stash",material,2).ok,"pack solar "+material)
	main.load_raid()
	await tree.process_frame
	w=main.current_world
	key(tree,JOY_BUTTON_BACK,true)
	var map=main.modals.TacticalMapModal
	expect.call(main.active_modal==map,"View opens field map")
	if main.active_modal!=map: main.open_modal("tactical_map")
	var previous: Vector3=map._radar.player_pos
	w.player.global_position+=Vector3.RIGHT*9
	gs.raid_has_vault_core=true
	for i in 4: await tree.process_frame
	if map.has_method("select_point"): map._process(0.5)
	expect.call(map._radar.player_pos!=previous,"map follows live movement")
	expect.call(map.has_method("select_point"),"selectable tactical map")
	if map.has_method("select_point"):
		map.select_point("Rift")
		expect.call(map._info.text.contains("READY"),"live Rift unlock")
		map.select_point("Powered")
		var initial: int=map._list.get_child_count()
		var initial_memory: int=Performance.get_monitor(Performance.MEMORY_STATIC)
		for i in 12:
			main.close_active_modal()
			main.open_modal("tactical_map")
			await tree.process_frame
		expect.call(map._list.get_child_count()==initial and map._selected=="Powered", "reopening retains selection and reuses rows")
		print("12 map reopens • static bytes delta: ",int(Performance.get_monitor(Performance.MEMORY_STATIC))-initial_memory)
		var mouse:=InputEventMouseButton.new()
		mouse.pressed=true
		mouse.position=map._radar.get_global_rect().get_center()
		mouse.button_index=MOUSE_BUTTON_WHEEL_UP
		var width: float=map._radar.half
		print("map bounds: ",map.size," radar ",map._radar.get_global_rect())
		tree.root.push_input(mouse,true)
		expect.call(map._radar.half<width,"mouse wheel zoom through viewport")
		Input.action_press("fire")
		Input.joy_connection_changed.emit(0,false)
		expect.call(not Input.is_action_pressed("fire"),"disconnect clears held trigger")
		tap(tree,map.track)
		expect.call(w.waypoint_id=="Powered","screen Track sets Transit waypoint")
	key(tree,JOY_BUTTON_B,true)
	expect.call(main.active_modal==null and not w.raid_loop.extracting,"east backs out without interacting")
	main.close_all_modals()
	gs.raid_has_vault_core=false
	visit(w,"Powered")
	var pos: Vector3=w.player.global_position-Vector3.RIGHT*9
	pos.y=BiomeKits.get_terrain_height(pos.x,pos.z)
	var err: String=w.construction.place([{"type":"solar_panel","pos":pos,"rot":0,"theme":"Timber"}])
	w._update_best_interactable()
	expect.call(err=="" and w.best_interactable.label.contains("ONLINE"),"solar updates world prompt: "+err)
	key(tree,KEY_E)
	expect.call(w.raid_loop.extracting and w.power_grid_state.total_draw==20,"E reserves 20 W")
	w.raid_loop.step(1,pos,true)
	w.construction.configure(1,"enabled",false)
	w.raid_loop.step(1,pos,false)
	w.raid_loop.step(1,pos-Vector3.RIGHT*8,false)
	expect.call(w.raid_loop.pause_reason()=="RETURN + RESTORE POWER" and w.raid_loop.extract_progress==1,"combined pause preserves progress")
	var rows: Array=w.get_extraction_status_list()
	expect.call(rows.any(func(r): return r.status=="PAUSED"),"power loss visible")
	expect.call(rows.any(func(r): return r.status=="BUSY"),"other routes blocked")
	if not w.has_method("start_route"):
		expect.call(false,"explicit route/payment revalidation available")
		return
	w.track_target("breaker_powered_transit")
	visit(w,"extract_breaker")
	key(tree,JOY_BUTTON_B,true)
	w.construction.power_tick(0.3)
	w.raid_loop.step(2,w.player.global_position,not w.construction.outage)
	expect.call(w.waypoint_id=="Powered" and not w.construction.outage and w.raid_loop.extract_progress==1,"alarm redirects to Transit without advancing outside radius")
	visit(w,"Powered")
	w.raid_loop.extract_progress=14.99
	w._physics_process(0.02)
	expect.call(gs.session.is_debrief() and gs.session.get_committed_summary().success_fee==100,"return resumes into Transit settlement")
	main._on_debrief_return_citadel()
	SaveManager.load_game()
	expect.call(gs.stash.Silicon==2 and gs.stash.Copper==6,"solar materials paid once after reload")
	await matrix(main,gs,expect)
	await outcomes(main,gs,expect)

func matrix(main,gs,expect: Callable) -> void:
	var sectors = load("res://tests/sector_checks.gd").new()
	await sectors.selection(main,gs,expect)
	for biome in Registry.BIOMES:
		for mode in ["tactical_extraction","high_value_blitz"]:
			gs.reset_to_fresh_defaults()
			gs.selected_biome=biome.id
			gs.selected_raid_mode=mode
			main.load_raid()
			await main.get_tree().process_frame
			var w=main.current_world
			var label: String=biome.id+" "+mode+" "
			await main.get_tree().physics_frame
			sectors.check(w,expect)
			var rows: Array=w.get_extraction_status_list()
			expect.call(rows.size()==5 and rows.filter(func(r):return r.status=="LOCKED").size()==1,label+"four locations plus locked Rift")
			var cash: int=gs.credits
			expect.call(not w.start_route("Skiff","credits").ok and gs.credits==cash,label+"no remote fare")
			for route in HOLDS:
				visit(w,"Loud" if route=="Rift" else route)
				if route=="Powered":
					expect.call(not w.start_route(route).ok,label+"offline transit")
					site(w,route).breaker_flipped=true
				if route=="Skiff":
					gs.safe_pocket[TOKEN]=1
					expect.call(not w.start_route(route,"token").ok and not w.start_route(route).ok,label+"pocket excluded; choice required")
					gs.raid_bag[TOKEN]=1
				if route=="Loud":
					expect.call(not w.start_route("Rift").ok,label+"Rift gate")
					gs.raid_has_vault_core=true
				var row: Dictionary=w.route_preview(route)
				expect.call(row.arrival>=0 and is_equal_approx(row.margin,row.arrival-row.travel-row.hold),label+route+" storm margin")
				var payment: String="token" if mode=="high_value_blitz" else "credits"
				var result: Dictionary=w.start_route(route,payment if route=="Skiff" else "")
				expect.call(result.ok and is_equal_approx(row.hold,HOLDS[route]) and row.hold==w.raid_loop.extract_hold_time,label+route+" preview and start")
				expect.call(not w.start_route(route,payment).ok,label+route+" duplicate rejected")
				var mult:=1.35 if mode=="high_value_blitz" else 1.0
				expect.call(row.fee==roundi(80*FACTORS[route]*mult),label+route+" projected fee")
				w.raid_loop.step(1,w.raid_loop.extract_pos+Vector3(12,40,0))
				w.raid_loop.step(1,w.raid_loop.extract_pos+Vector3(12.01,0,0))
				expect.call(w.raid_loop.extract_progress==1,label+route+" horizontal boundary")
				w.cancel_extraction()
				expect.call(not w.raid_loop.extracting and w.raid_loop.extract_progress==0 and w.construction.transit.is_empty(),label+route+" cancel releases load")
			expect.call(gs.credits==cash-(150 if mode=="tactical_extraction" else 0) and gs.raid_bag.get(TOKEN,0)==(1 if mode=="tactical_extraction" else 0),label+"exact fare retained")
			w.request_abandon_raid()
			main._on_debrief_return_citadel()

func outcomes(main,gs,expect: Callable) -> void:
	var tree=main.get_tree()
	for reason in ["EXTRACTED","KIA","ABANDONED","WRECK"]:
		gs.reset_to_fresh_defaults()
		gs.settings.show_touch_controls=true
		EventBus.settings_changed.emit()
		main.load_raid()
		for i in 3: await tree.process_frame
		var w=main.current_world
		var vehicle=load("res://scenes/contraption_root.gd").new()
		vehicle.specs.cargo_pod_count=1
		w.add_child(vehicle)
		w.contraptions.append(vehicle)
		gs.add_item_to_active_storage(DRIVE,1,true)
		vehicle.toggle_cargo_transfer()
		expect.call(vehicle.cargo_storage.get(DRIVE)==1,reason+" vehicle took drive")
		gs.raid_bag["Wood"]=PackGrid.limit("Wood")*gs.get_backpack_capacity()
		if reason=="WRECK": w._on_contraption_destroyed(vehicle)
		visit(w,"Skiff")
		key(tree,KEY_E)
		var map=main.modals.TacticalMapModal
		for i in 3: await tree.process_frame
		expect.call(map.visible and map._selected=="Skiff" and gs.credits==650,"Skiff menu is a preview")
		tap(tree,map.start)
		expect.call(not map.visible and gs.credits==500 and w.raid_loop.extracting,"touch credit choice starts once")
		key(tree,KEY_O)
		for i in 3: await tree.process_frame
		tap(tree,map.cancel)
		expect.call(map._confirm and w.raid_loop.extracting,"cancel asks first")
		key(tree,JOY_BUTTON_B,true)
		expect.call(map.visible and not map._confirm and w.raid_loop.extracting,"Back dismisses cancel only")
		key(tree,JOY_BUTTON_B,true)
		if reason=="KIA":
			main.diagnostics_overlay.run_all_sanity_checks()
			expect.call(gs.session.field_expenses==150 and gs.session.field_earnings==0,"F9 preserves raid balance breakdown")
			w.player.health=1
			w.player.shield=0
			w.player._invuln_timer=0
			w.boss.global_position=w.player.global_position+Vector3.RIGHT*8
			w.boss.active_hazards.append({"pos":w.player.global_position,"dmg":9999.0,"telegraph":0.01})
			w.raid_loop.extract_progress=9.99
			w._physics_process(0.02)
			expect.call(gs.session.get_committed_summary().get("reason")=="KIA","lethal boss tick wins")
		elif reason=="EXTRACTED":
			SaveManager.simulate_local_write_failure=true
			w._finish_raid(true)
			var frozen: Dictionary=gs.session.get_pending_settlement_payload()
			expect.call(gs.session.is_settling() and SaveManager.get_durable_save_payload().credits==650,"failure keeps departure durable")
			w._finish_raid(false)
			expect.call(gs.session.get_pending_settlement_payload()==frozen,"pending settlement immutable")
			SaveManager.simulate_local_write_failure=false
			main.post_raid_modal._on_retry_save()
		elif reason=="WRECK": w._finish_raid(true)
		else: w.request_abandon_raid()
		var summary: Dictionary=gs.session.get_committed_summary()
		expect.call(summary.opening_balance==650 and summary.field_expenses==150 and summary.final_balance==500+summary.credits,reason+" balance reconciles")
		if reason=="EXTRACTED":
			expect.call(summary.cargo_recovered.get(DRIVE)==1 and gs.stash_fir_items.get(DRIVE)==1,"full bag still recovers remote FiR")
		else: expect.call(summary.lost_items.get(DRIVE)==1 and not gs.stash.has(DRIVE),reason+" cargo accounted once")
		main._on_debrief_return_citadel()
		SaveManager.load_game()
		expect.call(gs.credits==summary.final_balance,reason+" reload keeps ledger")
