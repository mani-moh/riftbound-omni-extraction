extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_raid()
	await main.get_tree().process_frame
	var w = main.current_world
	w.set_physics_process(false)
	w.player.set_physics_process(false)
	gs.raid_bag = {"MK-I Quarry Micro-Drone": 2, "MK-II Salvage Scavenger Drone": 1, "MK-III Chrono-Swarm Harvester": 1}
	w.deploy_collector_drone("mk1_quarry")
	var first_id: String = str(w.drone.runtime_state.id)
	w.drone.tick_drone(2.0,w.player,w.resource_nodes,w.salvage_props)
	var first_battery: float = float(w.drone.runtime_state.battery)
	w.deploy_collector_drone("mk1_quarry")
	expect.call(gs.raid_bag.get("MK-I Quarry Micro-Drone",0) == 1 and w.drone.runtime_state.id == first_id and is_equal_approx(float(w.drone.runtime_state.battery), first_battery),"second drone deploy preserves active unit and stock")
	w.drone.deploy("mk2_salvage",w.player.global_position)
	var high := {"id":77,"arch":"supply_crate","source_tier":6,"alive":true,"pos":w.player.global_position,"node":null,"hp":1.0}
	w.drone.tick_drone(1.81,w.player,[],[high])
	expect.call(high.alive and int(w.drone.runtime_state.items_collected) == 0,"drone respects salvage capability tier")
	var ping_vault: Dictionary = {}
	for it: Variant in w.interactables:
		if it is Dictionary and it.get("kind","") == "vault" and not it.get("used",false):
			ping_vault = it
			break
	if not ping_vault.is_empty():
		w.player.global_position = ping_vault.pos
	w.drone.deploy("mk3_chrono",w.player.global_position)
	var before_points: int = w.navigation_points().filter(func(p): return p.kind == "drone_ping").size()
	w.drone.tick_drone(6.5,w.player,w.resource_nodes,w.salvage_props)
	var ping_points: Array = w.navigation_points().filter(func(p): return p.kind == "drone_ping")
	expect.call(ping_points.size() == before_points + 1,"chrono drone creates one map ping")
	if not ping_points.is_empty():
		var ping: Dictionary = ping_points.back()
		w.track_target(str(ping.id))
		expect.call(w.waypoint_id == str(ping.id) and ping.pos.distance_to(w.player.global_position) <= 48.0,"drone ping is trackable and bounded")
		w.drone.tick_drone(7.0,w.player,w.resource_nodes,w.salvage_props)
		expect.call(w.navigation_points().filter(func(p): return p.kind == "drone_ping").is_empty(),"expired drone ping clears")
	var target = w._spawn_enemy(w.player.global_position+Vector3.RIGHT*4,"grunt","Raiders",1,1)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4,4,0.5)
	shape.shape = box
	wall.add_child(shape)
	w.add_child(wall)
	wall.global_position = w.player.global_position+Vector3.RIGHT*2
	w.companion.set_command("hold")
	w.companion.global_position = w.player.global_position+Vector3.LEFT*2
	await w.get_tree().process_frame
	var hp: float = target.hp
	w.companion.tick_companion(2.0,w.player,[target])
	expect.call(is_equal_approx(target.hp,hp),"companion cannot attack through cover")
	wall.free()
	target.friendly_timer = 4.0
	w.companion.tick_companion(2.0,w.player,[target])
	expect.call(is_equal_approx(target.hp,hp),"companion skips friendly targets")
	target.friendly_timer = 0.0
	w.companion.tick_companion(2.0,w.player,[target])
	expect.call(target.hp < hp,"companion attacks visible hostile")
	expect.call(w.companion.has_method("take_damage"),"companion exposes bounded runtime health")
	if w.companion.has_method("take_damage"):
		w.companion.take_damage(999.0)
		expect.call(bool(w.companion.get("downed")) and not w.companion.visible,"companion enters downed state")
		w.companion.tick_companion(8.1,w.player,[])
		expect.call(not bool(w.companion.get("downed")) and w.companion.visible and float(w.companion.get("health")) > 0.0,"companion recovers in raid")
	expect.call(w.companion.has_method("set_command"),"companion exposes command state")
	if w.companion.has_method("set_command"):
		expect.call(w.companion.set_command("hold") and w.companion.get("command_mode") == "hold","companion hold command")
		expect.call(w.companion.set_command("focus") and w.companion.get("command_mode") == "focus","companion focus command")
		expect.call(not w.companion.set_command("invalid"),"invalid companion command rejected")
	for cid: String in Registry.COMPANIONS.keys():
		gs.equipped_companion = cid
		w.companion.rebuild_companion()
		expect.call(not w.companion.visible if cid == "none" else w.companion.visible and float(w.companion.health) > 0.0,"companion catalog state: "+cid)
	for did: String in Registry.COLLECTOR_DRONES.keys():
		var dstate := DroneEngine.create_runtime_state(did)
		expect.call(str(dstate.id) == did and int(dstate.max_tier) >= 1 and float(dstate.battery) > 0.0,"drone catalog state: "+did)
	w._finish_raid(false)
	main._on_debrief_return_citadel()
	gs.reset_to_fresh_defaults()
