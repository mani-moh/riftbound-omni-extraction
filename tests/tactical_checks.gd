extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	var pl = w.player
	pl.set_physics_process(false)
	var base := Vector3(0,40,0)
	pl.global_position = base+Vector3.FORWARD*12
	var e = w._spawn_enemy(base,"grunt","Raiders",1,1)
	e.rotation.y = 0
	e.patrol_wait = 2
	await main.get_tree().physics_frame
	expect.call(e._has_line_of_sight(pl),"test area clear")
	for hz in [30,60,120]:
		e.global_position = base
		e.velocity = Vector3.ZERO
		e.rotation.y = 0
		e.ai_state = 0
		e.patrol_wait = 2
		var fired := false
		for i in int(hz*0.6):
			var result: Dictionary = e.tick_ai(1.0/hz,pl)
			fired = fired or result.fired_projectile
		expect.call(not fired and e.ai_state == 0,"quiet rear approach %d Hz" % hz)
		e.global_position = base
		e.velocity = Vector3.ZERO
		e.rotation.y = PI
		e.attack_cd = 0
		e.ai_state = 0
		var first := 0.0
		for i in hz:
			if e.tick_ai(1.0/hz,pl).fired_projectile:
				first = float(i+1)/hz
				break
		expect.call(first >= 0.34 and first <= 0.55,"front confirmation %d Hz" % hz)
	pl.global_position = base+Vector3.RIGHT*65
	var last: Vector3 = e.investigate_pos
	e.tick_ai(0.02,pl)
	expect.call(e.ai_state == 1 and e.investigate_pos == last,"search last visual after range break")
	e.hear_noise(e.global_position+Vector3.RIGHT*1.5,20)
	e.tick_ai(0.02,pl)
	expect.call(e.ai_state == 1 and e._alert_label.visible,"inspect sound on arrival")
	e.tick_ai(8,pl)
	expect.call(e.ai_state == 0,"abandon stale sound")
	var h = w._spawn_enemy(base+Vector3.RIGHT*20,"hound","Wildlife",1,1)
	pl.global_position = h.global_position+Vector3(0,9,1.5)
	h.ai_state = 4
	await main.get_tree().physics_frame
	expect.call(not h.tick_ai(0.01,pl).melee_hit,"no vertical hound strike")
	pl.global_position = h.global_position+Vector3.BACK*2
	h.attack_cd = 0
	expect.call(h.tick_ai(0.01,pl).melee_hit,"near hound strike")
	var sn = w._spawn_enemy(base+Vector3.RIGHT*40,"sniper","Syndicate",1,1)
	pl.global_position = sn.global_position+Vector3.BACK*14
	sn.ai_state = 3
	await main.get_tree().physics_frame
	sn.tick_ai(0.01,pl)
	sn.tick_ai(0.49,pl)
	expect.call(sn._laser_mesh.visible,"sniper telegraph visible")
	sn.stun_timer = 1.1
	sn.tick_ai(1.11,pl)
	expect.call(sn.sniper_telegraph_t == 0 and not sn.tick_ai(0.07,pl).fired_projectile,"stun cancels charged shot")
	sn.attack_cd = 0
	sn.tick_ai(0.01,pl)
	sn.tick_ai(0.45,pl)
	var locked: Vector3 = sn.sniper_aim_pos
	pl.global_position.x += 3
	var shot: Dictionary = sn.tick_ai(0.12,pl)
	expect.call(shot.fired_projectile and shot.dir.is_equal_approx(shot.origin.direction_to(locked)),"sniper commits before release")
	sn.attack_cd = 0
	sn.tick_ai(0.01,pl)
	sn.tick_ai(0.5,pl)
	var decoy := Node3D.new()
	w.add_child(decoy)
	decoy.global_position = pl.global_position+Vector3.RIGHT
	expect.call(not sn.tick_ai(0.1,decoy).fired_projectile,"switching target resets aim")
	var pos: Vector3 = pl.global_position
	var hunter = w._spawn_enemy(pos+Vector3.RIGHT*55,"rusher","Syndicate",1,1)
	hunter.hear_noise(pos,320)
	w._director_hunter_squads.append({"members":[hunter],"uid":"test","retarget_cd":0.01})
	pl.global_position += Vector3.BACK*20
	w._tick_director_events(0.1)
	expect.call(hunter.investigate_pos == pos,"hunters cannot trace silent movement")
	var old: int = e.entity_id
	e.apply_hit(5000,"Kinetic")
	expect.call(not w.spatial_grid._entity_pos.has(old),"dead enemies leave spatial index")
	expect.call(gs.raid_kills == 1 and gs.session.contract_deltas.get("c_kill_6") == 1,"one real death one pending kill")
	w._finish_raid(false)
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.session.is_home() and gs.contract_progress.is_empty(),"loss clears tactical work")
	gs.reset_to_fresh_defaults()
