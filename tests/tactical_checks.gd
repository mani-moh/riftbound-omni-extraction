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
	await _encounters(main,gs,expect)

func _encounters(main,gs,expect: Callable) -> void:
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	var pl = w.player
	w.set_physics_process(false)
	pl.set_physics_process(false)
	var roles := {}
	var sides := {}
	var compatible := true
	for enemy in w.enemies:
		roles[enemy.archetype] = true
		sides[enemy.faction] = true
		if enemy.faction == "Wildlife" and enemy.archetype != "hound": compatible = false
	expect.call(w.enemies.size() == 18 and roles.size() == 7 and sides.size() == 5 and compatible,"coherent opening roster")
	var origin := Vector3(0,55,0)
	pl.global_position = origin+Vector3.BACK*14
	var guard = w._spawn_enemy(origin,"grunt","Raiders",1,1)
	var mate = w._spawn_enemy(origin+Vector3.RIGHT*6,"rusher","Raiders",1,1)
	var other = w._spawn_enemy(origin+Vector3.LEFT*6,"grunt","Syndicate",1,1)
	var far = w._spawn_enemy(origin+Vector3.RIGHT*35,"grunt","Raiders",1,1)
	var hound = w._spawn_enemy(origin+Vector3.RIGHT*45,"hound","Wildlife",1,1)
	hound.hear_noise(hound.global_position+Vector3.BACK*11,10)
	expect.call(hound.ai_state == 1,"hound hears beyond ordinary patrol")
	await main.get_tree().physics_frame
	guard.tick_ai(0.02,pl)
	guard.tick_ai(0.4,pl)
	expect.call(mate.ai_state == 1 and mate.investigate_pos == pl.global_position and other.ai_state == 0 and far.ai_state == 0,"local allied investigation only")
	guard.attack_cd = 0
	guard.apply_hit(2,"Kinetic")
	expect.call(not guard.tick_ai(0.02,pl).fired_projectile and guard._alert_label.visible,"ranged hit delays fire and signals suppression")
	var barrier := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6,7,0.5)
	collision.shape = box
	barrier.add_child(collision)
	w.add_child(barrier)
	barrier.global_position = origin+Vector3.BACK*5
	await main.get_tree().physics_frame
	guard.tick_ai(0.1,pl)
	expect.call(guard.ai_state == 1 and not guard._has_line_of_sight(pl),"wall breaks contact")
	mate.friendly_timer = 5
	var hp: float = mate.hp
	w.build_engine.pieces[888] = {"type":"laser_tripwire","pos":mate.global_position,"powered":true}
	w.build_engine.pieces[889] = {"type":"turret","pos":origin+Vector3.BACK*9,"powered":true}
	var initial: float = guard.hp
	w._tick_powered_structures(0.02)
	expect.call(mate.hp == hp,"hacked ally spared by tripwire")
	expect.call(guard.hp == initial,"turret blocked by physical wall")
	w.build_engine.pieces.erase(888)
	w.build_engine.pieces.erase(889)
	guard.apply_hit(5000,"Kinetic")
	var drop: Dictionary = w.interactables.back()
	expect.call(drop.get("source_role") == "grunt" and drop.title.contains("Raiders"),"satchel shows role and faction")
	if w.has_method("_reinforcement_position"):
		var chosen: Vector3 = w._reinforcement_position(pl.global_position)
		expect.call(chosen.is_finite() and chosen.distance_to(pl.global_position) >= 18,"reinforcements outside immediate contact")
	else: expect.call(false,"missing reinforcement admission")
	var samples: Array[Dictionary] = [LootEngine._make_rolled_entry(LootEngine.get_item_meta("cons_medkit"),1)]
	EncounterRules.favor_supply(samples,"grunt",1)
	expect.call(samples.size() == 1 and samples[0].definition_id == "cons_ammo_crate" and samples[0].source_tier == 1,"rifle supplies replace one slot")
	for role: String in EncounterRules.SUPPLIES:
		for tier in [1,2,3]:
			var rolled := LootEngine.roll_container_loot("enemy_satchel",tier,1.0,41+tier)
			var count := rolled.size()
			EncounterRules.favor_supply(rolled,role,tier)
			var used := {}
			for row in rolled:
				if not used.has(row.name) and row.source_tier == tier and LootEngine._tier_legal(row,tier): used[row.name] = true
			expect.call(used.size() == count and rolled.size() == count,"legal satchel %s T%d" % [role,tier])
	var observer = w._spawn_enemy(pl.global_position+Vector3.RIGHT*4,"grunt","Raiders",1,1)
	w.drone.deploy("mk1_quarry",pl.global_position)
	var ore := {"alive":true,"id":1012,"pos":pl.global_position,"mat":"Iron","node":null}
	w.drone.tick_drone(1.81,pl,[ore],[])
	expect.call(not ore.alive and observer.ai_state == 1,"successful drone harvest heard")
	observer.ai_state = 0
	w.drone.tick_drone(1.81,pl,[ore],[])
	expect.call(observer.ai_state == 0,"idle drone silent")
	observer.global_position.y = BiomeKits.get_terrain_height(observer.global_position.x,observer.global_position.z)+1.0
	w._on_ability_world("holo_decoy",pl.global_position,Vector3.BACK,pl.global_position)
	expect.call(observer.ai_state == 1 and observer.investigate_pos == w._holo_decoys.back().node.global_position,"decoy broadcasts its actual location")
	var reserve = w.enemies.duplicate()
	while w.enemies.size() < 40: w.enemies.append(other)
	var rejected = w._spawn_enemy(origin,"grunt","Raiders",1,1)
	expect.call(rejected == null,"bound enemy roster at 40")
	var reported := []
	var watch := func(id,title,subtitle,color,pos): reported.append(id)
	EventBus.raid_event_triggered.connect(watch)
	w._handle_director_event({"event_id":"syndicate_hunter_squad","pos":origin,"uid":"over-limit"})
	EventBus.raid_event_triggered.disconnect(watch)
	expect.call(reported.is_empty() and w._director_hunter_squads.is_empty(),"no announcement for rejected squad")
	w.enemies.assign(reserve)
	w._finish_raid(false)
	main._on_debrief_return_citadel()
	gs.reset_to_fresh_defaults()
