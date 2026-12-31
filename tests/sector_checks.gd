extends RefCounted

func check(w,expect: Callable) -> void:
	var label: String = w.biome.id+" "
	var supplies := 0
	var crates := 0
	var overlaps := []
	var worst := 0.0
	var cache := {}
	for it: Dictionary in w.interactables:
		if it.kind == "crate":
			crates += 1
			if it.container_kind == "supply_crate" and it.pos.length() < 24 and it.threat_tier == 1: supplies += 1
			if it.get("regional",false): cache = it
		if it.kind not in ["extract","extract_breaker","vault","lore","fish_spot"]: continue
		var pos: Vector3 = it.pos
		pos.y = BiomeKits.get_terrain_height(pos.x,pos.z)
		var q := PhysicsPointQueryParameters3D.new()
		q.position = pos+Vector3.UP
		q.exclude = [w.player.get_rid()]
		if not w.get_world_3d().direct_space_state.intersect_point(q).is_empty(): overlaps.append(it.id)
		if it.kind in ["extract","extract_breaker"]:
			for i in 12:
				var v := pos+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/12)*4.0
				worst = maxf(worst,absf(pos.y-BiomeKits.get_terrain_height(v.x,v.z)))
	expect.call(overlaps.is_empty(),label+"clear sites "+str(overlaps))
	expect.call(worst <= 0.25,label+"pad rise "+str(worst))
	expect.call(crates == 10 and supplies > 0 and w.resource_nodes.size() == 28 and w.salvage_props.size() == 14 and w.barrels.size() == 10,label+"safe first crate and conserved stock")
	var key: String = "landmark:"+w.biome.id
	w.track_target(key)
	expect.call(w.waypoint_id == key and not cache.is_empty(),label+"regional landmark and cache")
	if cache.is_empty() or w.waypoint_id != key: return
	var point: Dictionary = w.waypoint
	expect.call(point.pos.distance_to(cache.pos) <= 1 and point.cache == cache.container_kind and cache.threat_tier >= 2,label+"map and regional stock agree")
	var patrol := 0
	for enemy in w.enemies:
		if enemy.faction == point.faction and enemy.spawn_anchor.distance_to(point.pos) < 24: patrol += 1
	expect.call(patrol >= 2 and w.enemies.size() == 18,label+"regional patrol")
	var original: Vector3 = w.player.global_position
	var id: String = "crate:"+cache.id
	w.track_target(id)
	expect.call(w.waypoint_id == "",label+"unseen crate hidden")
	w.player.global_position = cache.pos
	w._survey(1.0)
	w.track_target(id)
	expect.call(w.waypoint_id == id and not w.waypoint.has("loot_items"),label+"surveyed crate, no hidden loot")
	cache.used = true
	w._survey(1.0)
	expect.call(w.waypoint_id == "",label+"spent crate removed")
	cache.used = false
	w.player.global_position = original

func selection(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.open_modal("hub_command")
	var hub = main.active_modal
	hub.select_tab("Deploy")
	var lookup = load("res://tests/economy_checks.gd").new()
	var button: Button = lookup.button(hub,"GLACIER DRIFT STATION")
	var before: String = gs.selected_biome
	SaveManager.simulate_local_write_failure = true
	button.pressed.emit()
	SaveManager.simulate_local_write_failure = false
	expect.call(gs.selected_biome == before,"failed sector selection rolls back")
	await main.get_tree().process_frame
	lookup.button(hub,"GLACIER DRIFT STATION").pressed.emit()
	main.close_active_modal()
	expect.call(SaveManager.load_game() and gs.selected_biome == "glacier_drift_station","saved sector preference")
	gs.reset_to_fresh_defaults()
