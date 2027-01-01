extends Node3D
## Autonomous 3D Collector Drone (MK-I Quarry, MK-II Salvage, MK-III Chrono-Swarm).

signal collection_noise(at: Vector3, radius: float)

var runtime_state: Dictionary = {}
var _angle: float = 0.0


func deploy(drone_id: String, start_pos: Vector3) -> void:
	runtime_state = DroneEngine.create_runtime_state(drone_id)
	var sb: Dictionary = GameState.compute_skill_bonuses()
	var bat_mult: float = float(sb["drone_battery_mult"])
	runtime_state["battery"] = float(runtime_state["battery"]) * bat_mult
	runtime_state["max_battery"] = float(runtime_state["max_battery"]) * bat_mult
	global_position = start_pos + Vector3(0.0, 2.4, 0.0)
	for c: Node in get_children():
		c.queue_free()
	var spec: Dictionary = Registry.COLLECTOR_DRONES.get(drone_id, Registry.COLLECTOR_DRONES["mk1_quarry"])
	var col: Color = Color.html(str(spec["color"]))
	var mi: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.45
	mi.mesh = sm
	mi.material_override = ArchitecturalKit.make_mat(col, 0.25, 0.6, col, 0.9)
	add_child(mi)
	visible = true
	EventBus.drone_deployed.emit(drone_id)


func tick_drone(delta: float, player: Node3D, resource_nodes: Array, salvage_props: Array) -> void:
	var world := get_parent()
	if is_instance_valid(world) and world.has_method("tick_drone_pings"):
		world.tick_drone_pings(delta)
	if runtime_state.is_empty() or not visible or not is_instance_valid(player):
		return
	_angle += delta * 2.1
	var orbit: Vector3 = player.global_position + Vector3(cos(_angle) * 3.5, 2.6 + sin(_angle * 2.0) * 0.3, sin(_angle) * 3.5)
	global_position = global_position.lerp(orbit, minf(1.0, delta * 6.0))

	var step: Dictionary = DroneEngine.step_drone(runtime_state, delta)
	if bool(step["expired"]):
		visible = false
		runtime_state.clear()
		EventBus.notification_pushed.emit("Collector Drone battery depleted.", "#f59e0b")
		return

	if bool(step["do_vault_ping"]):
		if is_instance_valid(world) and world.has_method("register_drone_ping"):
			world.register_drone_ping(global_position, float(runtime_state["radius"]))
		runtime_state["pinged"] = true

	if bool(step["do_harvest"]):
		var rad: float = float(runtime_state["radius"])
		var max_t: int = int(runtime_state["max_tier"])
		var double_loot: bool = GameState.has_mutator("Double Loot")
		var craft_chance: float = float(GameState.compute_skill_bonuses()["bonus_yield_chance"])
		for n: Variant in resource_nodes:
			if not (n is Dictionary) or not bool(n.get("alive", false)):
				continue
			if player.global_position.distance_to(n["pos"]) <= rad:
				var mat_name: String = str(n["mat"])
				var mat_tier: int = int(Registry.MATERIALS.get(mat_name, {"tier": 1})["tier"])
				if mat_tier <= max_t:
					var out_item: String = mat_name
					if bool(runtime_state["auto_smelt"]) and mat_name == "Iron":
						out_item = "Forged Iron Bar"
					var out_qty: int = (4 if double_loot else 2) + (1 if (craft_chance > 0.0 and randf() < craft_chance) else 0)
					if not GameState.add_item_to_active_storage(out_item, out_qty, false, true):
						continue
					n["alive"] = false
					if is_instance_valid(n["node"]):
						n["node"].queue_free()
					runtime_state["items_collected"] = int(runtime_state["items_collected"]) + out_qty
					collection_noise.emit(n.pos,16.0)
					EventBus.node_harvested.emit(int(n["id"]), out_item, out_qty, n["pos"])
					return
		if bool(runtime_state["salvage"]):
			for sp: Variant in salvage_props:
				if not (sp is Dictionary) or not bool(sp.get("alive", false)):
					continue
				if player.global_position.distance_to(sp["pos"]) <= rad:
					var source_tier := int(sp.get("source_tier", SalvageEngine.get_source_info(str(sp.get("arch", "supply_crate"))).get("source_tier", 1)))
					if source_tier > max_t:
						continue
					if not sp.has("pending_drops"):
						sp["pending_drops"] = SalvageEngine.apply_damage(str(sp["arch"]), 1.0, 999.0, double_loot).drops
					if not GameState.collect_salvage(sp.pending_drops):
						continue
					sp["alive"] = false
					if is_instance_valid(sp["node"]):
						sp["node"].queue_free()
					for qty: int in sp.pending_drops.values():
						runtime_state["items_collected"] += qty
					collection_noise.emit(sp.pos,18.0)
					EventBus.salvage_broken.emit(int(sp["id"]), str(sp["arch"]), sp["pos"])
					return
