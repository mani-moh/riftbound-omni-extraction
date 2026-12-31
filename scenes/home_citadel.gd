extends Node3D
## Home Citadel safe floating sky-sanctuary with permanent builds, live power grid & overclock,
## zipline cables, contraption combat/drill testing, target range dummies, Trophy Gallery, and 8 NPCs.

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player.tscn")
const COMPANION_SCENE: PackedScene = preload("res://scenes/CompanionBase.tscn")
const CONTRAPTION_SCENE: PackedScene = preload("res://scenes/ContraptionRoot.tscn")
const StationEffects = preload("res://scenes/station_effects.gd")

var player: CharacterBody3D
var companion: Node3D
var world_env: WorldEnvironment
var interactables: Array[Dictionary] = []
var build_engine: BuildingEngine = BuildingEngine.new()
var vfx_pool: VfxPool = VfxPool.new()
var spatial_grid: SpatialGrid = SpatialGrid.new()
var lod_director: LodDirector = LodDirector.new()

var build_container: Node3D
var conduit_container: Node3D
var zipline_container: Node3D
var contraption_container: Node3D
var fx_container: Node3D
var build_nodes: Dictionary = {} # piece_id -> Node3D
var door_open_state: Dictionary = {} # piece_id -> bool
var zipline_links: Array[Dictionary] = []
var contraptions: Array[Node3D] = []
var _next_contraption_id: int = 1
var best_interactable: Dictionary = {}
var _temp_nodes: Array[Dictionary] = [] # {node: Node3D, life: float, kind: String}
var teleporter_cd: float = 0.0
var _night_vision_on: bool = false
var _base_fog_density: float = 0.00115
var _base_fog_color: Color = Color("#84ccf8")
var _base_ambient_color: Color = Color("#93c5fd")
var _base_ambient_energy: float = 0.48
var _base_exposure: float = 1.10
var _station_keys: Dictionary = {} # transient piece id -> type@persistent workshop id

var power_grid_state: Dictionary = {"total_gen": 0.0, "total_draw": 0.0, "powered_count": 0}
var inspect_target_info: Dictionary = {}

var construction := Construction.new()
var _ghost_active := false
var _ghost_bp := {}
var _ghost_rot_deg := 0
var _ghost_last_val := {}


func _ready() -> void:
	BiomeKits.clear_active_terrain()
	AudioManager.set_music_track("high_orbit")
	world_env = WorldKit.setup_environment(self, "#1b2b44", "Clear", "citadel")
	EventBus.settings_changed.connect(_apply_performance_tier)
	if is_instance_valid(world_env) and world_env.environment != null:
		_base_fog_density = world_env.environment.fog_density
		_base_fog_color = world_env.environment.fog_light_color
		_base_ambient_color = world_env.environment.ambient_light_color
		_base_ambient_energy = world_env.environment.ambient_light_energy
		_base_exposure = world_env.environment.tonemap_exposure

	build_container = Node3D.new()
	build_container.name = "CitadelBuilds"
	add_child(build_container)

	conduit_container = Node3D.new()
	conduit_container.name = "PowerConduits"
	add_child(conduit_container)

	zipline_container = Node3D.new()
	zipline_container.name = "Ziplines"
	add_child(zipline_container)

	contraption_container = Node3D.new()
	contraption_container.name = "Contraptions"
	add_child(contraption_container)

	fx_container = Node3D.new()
	fx_container.name = "AbilityFX"
	add_child(fx_container)

	vfx_pool.attach_to_scene(self)
	interactables = CitadelHubKit.build_citadel(self)
	interactables.append({"kind":"range_reset","label":"[E] Reset Training Targets","pos":Vector3(26.0,1.0,8.5),"range":4.2})

	player = PLAYER_SCENE.instantiate()
	player.position = Vector3(0.0, 1.2, 6.0)
	add_child(player)
	player.fire_requested.connect(_on_player_fire)
	player.interact_requested.connect(_on_player_interact)
	player.build_action_requested.connect(_on_build_action)
	player.ability_world_requested.connect(_on_ability_world)

	companion = COMPANION_SCENE.instantiate()
	companion.position = Vector3(2.2, 0.5, 6.0)
	add_child(companion)

	construction.setup(self,false)

	# Spawn default Rift Scout Buggy on Garage Pad
	spawn_contraption_from_blueprint(Registry.STARTER_BLUEPRINTS[3], Vector3(20.0, 0.5, 16.0))


func _apply_performance_tier() -> void:
	WorldKit.apply_performance_tier(self, world_env)


func _physics_process(delta: float) -> void:
	lod_director.set_performance_tier(str(GameState.settings.get("perf_tier", "balanced")))
	lod_director.record_frame_time(delta)
	vfx_pool.step(delta)
	if teleporter_cd > 0.0:
		teleporter_cd = maxf(0.0, teleporter_cd - delta)
	build_engine.tick_self_repair(delta)
	_sync_night_vision()
	CitadelHubKit.tick_citadel_animations(self, delta)
	if is_instance_valid(companion) and is_instance_valid(player):
		companion.tick_companion(delta, player, [])
	_tick_powered_structures(delta)
	_check_ladder_proximity()
	_tick_temp_nodes(delta)
	construction.power_tick(delta)
	if player.global_position.y < -8:
		player.global_position=Vector3(0,1.2,6)
		player.velocity=Vector3.ZERO
	construction.update_preview(delta)
	_update_best_interactable()


func _sync_night_vision() -> void:
	if not is_instance_valid(world_env) or world_env.environment == null:
		return
	var want_nv: bool = GameState.active_buffs.has("night_vision")
	if want_nv == _night_vision_on:
		return
	_night_vision_on = want_nv
	var env: Environment = world_env.environment
	if want_nv:
		env.fog_density = _base_fog_density * 0.30
		env.fog_light_color = Color("#22c55e").lerp(_base_fog_color, 0.35)
		env.ambient_light_color = Color("#4ade80")
		env.ambient_light_energy = maxf(_base_ambient_energy + 0.55, 1.05)
		env.tonemap_exposure = _base_exposure * 1.25
	else:
		env.fog_density = _base_fog_density
		env.fog_light_color = _base_fog_color
		env.ambient_light_color = _base_ambient_color
		env.ambient_light_energy = _base_ambient_energy
		env.tonemap_exposure = _base_exposure


func _check_ladder_proximity() -> void:
	if not is_instance_valid(player) or is_instance_valid(player.mounted_contraption):
		return
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		if str(p.get("type", "")) != "ladder":
			continue
		var lpos: Vector3 = p["pos"]
		var hdist: float = Vector2(player.global_position.x - lpos.x, player.global_position.z - lpos.z).length()
		if hdist <= 1.15 and player.global_position.y >= lpos.y - 0.5 and player.global_position.y <= lpos.y + 3.4:
			player.set_ladder_zone(true, lpos, lpos.y, lpos.y + 3.2)
			return
	if player.is_climbing_ladder:
		player.set_ladder_zone(false)


func _tick_powered_structures(delta: float) -> void:
	if not is_instance_valid(player):
		return
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		var ptype: String = str(p.get("type", ""))
		var ppos: Vector3 = p["pos"]
		var is_pow: bool = bool(p.get("powered", false))
		if not is_pow and ptype in ["shield_gen","healing_beacon","turret","cryo_turret","laser_tripwire"]: continue
		var dist: float = player.global_position.distance_to(ppos)
		match ptype:
			"shield_gen":
				if dist <= 12.0 and player.shield < player.max_shield:
					var rate: float = 10.0 * (1.40 if is_pow else 1.0)
					player.shield = minf(player.max_shield, player.shield + rate * delta)
			"healing_beacon":
				if dist <= 12.0 and player.health < player.max_health:
					var rate_h: float = 10.0 * (1.40 if is_pow else 1.0)
					player.health = minf(player.max_health, player.health + rate_h * delta)
			"blast_door", "manual_door":
				var was_open: bool = bool(door_open_state.get(pid, false))
				var want_open: bool = dist <= 4.5 if not was_open else dist <= 5.2
				if not is_pow or ptype=="manual_door":
					want_open=bool(p.get("manual_open",false)) or (was_open and player.global_position.distance_to(ppos)<1.4)
				if want_open != was_open:
					door_open_state[pid] = want_open
					AudioManager.play_sfx("blast_door_slide")
				var bnode: StaticBody3D = build_nodes.get(pid) as StaticBody3D
				if is_instance_valid(bnode):
					var spec: Dictionary = Registry.BUILD_PIECES[ptype]
					var sz: Vector3 = spec["size"]
					var base_y: float = ppos.y + sz.y * 0.5
					var tgt_y: float = base_y + (2.85 if want_open else 0.0)
					var slide_spd: float = 10.0 if is_pow else 6.5
					bnode.position.y = lerpf(bnode.position.y, tgt_y, minf(1.0, delta * slide_spd))
					var col: CollisionShape3D = bnode.get_node_or_null("CollisionShape3D") as CollisionShape3D
					if is_instance_valid(col):
						col.disabled = want_open


func _tick_temp_nodes(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for entry: Dictionary in _temp_nodes:
		entry["life"] = float(entry["life"]) - delta
		var n: Node3D = entry.get("node") as Node3D
		if float(entry["life"]) <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
		else:
			if str(entry.get("kind", "")) == "pad" and is_instance_valid(n) and is_instance_valid(player):
				if player.global_position.distance_to(n.global_position) <= 2.1 and player.velocity.y < 10.0:
					player.velocity.y = 22.0
					AudioManager.play_sfx("zipline_whoosh")
			keep.append(entry)
	_temp_nodes = keep


func _update_best_interactable() -> void:
	if not is_instance_valid(player):
		return
	var all_cands: Array[Dictionary] = interactables.duplicate()
	for v: Node3D in contraptions:
		if is_instance_valid(v):
			all_cands.append({
				"kind": "vehicle",
				"node": v,
				"label": "[E] %s %s" % ["Dismount" if player.mounted_contraption == v else "Mount", v.blueprint_name],
				"pos": v.global_position + Vector3(0, 1.0, 0),
				"range": 4.8,
			})
			if player.mounted_contraption != v and v.has_method("get_cargo_pod_count") and int(v.call("get_cargo_pod_count")) > 0:
				var c_cap: int = int(v.call("get_cargo_slot_bonus"))
				var c_used: int = (v.get("cargo_storage") as Dictionary).size() if v.get("cargo_storage") is Dictionary else 0
				all_cands.append({
					"kind": "vehicle_cargo",
					"node": v,
					"label": "[E] Cargo Pod Transfer (%d/%d)" % [c_used, c_cap],
					"pos": v.call("get_cargo_pod_world_pos"),
					"range": 3.4,
				})
	for zl: Dictionary in zipline_links:
		var a: Vector3 = zl["from"]
		var b: Vector3 = zl["to"]
		var d: float = a.distance_to(b)
		all_cands.append({"kind": "zipline", "from": a, "to": b, "pos": a, "range": 4.8, "label": "[E] Ride Zipline (%.0fm)" % d})
		all_cands.append({"kind": "zipline", "from": b, "to": a, "pos": b, "range": 4.8, "label": "[E] Ride Zipline (%.0fm)" % d})
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		if str(p.get("type", "")) == "teleporter":
			var is_pow: bool = bool(p.get("powered", false))
			var cd_txt: String = "Online" if is_pow else "Offline • needs 15 W"
			all_cands.append({
				"kind": "teleporter",
				"piece_id": pid,
				"powered": is_pow,
				"pos": (p["pos"] as Vector3) + Vector3(0.0, 0.5, 0.0),
				"range": 3.6,
				"label": "[E] Warp Teleporter (%s)" % cd_txt,
			})
		elif _station_keys.has(pid):
			all_cands.append(StationEffects.candidate(p, _station_keys[pid]))
		elif str(p.get("type", "")) == "loot_crate_storage":
			all_cands.append(StationEffects.candidate(p, "estate@%d" % pid))
		elif construction.interactive(p):
			all_cands.append(StationEffects.candidate(p,"estate@%d" % pid))
	best_interactable = StationEffects.with_status(InteractionEngine.resolve_best_target(player.global_position, all_cands))


func _on_player_interact() -> void:
	var mounted_var: Variant = player.get("mounted_contraption")
	if is_instance_valid(mounted_var):
		var v: Node3D = mounted_var
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.5, 0.0)
		AudioManager.play_sfx("contraption_mount")
		EventBus.contraption_dismounted.emit(v.contraption_id)
		return
	if player.build_mode:
		construction.inspect()
		return
	if construction.toggle_door(best_interactable): return
	if best_interactable.is_empty():
		return
	var kind: String = str(best_interactable.get("kind", ""))
	if kind == "vehicle":
		var v_var: Variant = best_interactable.get("node")
		if is_instance_valid(v_var):
			var v: Node3D = v_var
			v.mounted = true
			player.mounted_contraption = v
			AudioManager.play_sfx("contraption_mount")
			EventBus.contraption_mounted.emit(v.contraption_id)
	elif kind == "vehicle_cargo":
		var vc_var: Variant = best_interactable.get("node")
		if is_instance_valid(vc_var) and vc_var.has_method("toggle_cargo_transfer"):
			var res: Dictionary = vc_var.call("toggle_cargo_transfer")
			var act: String = str(res.get("action", "empty"))
			var cnt: int = int(res.get("count", 0))
			if act == "stashed":
				AudioManager.play_sfx("pickup_chime")
				EventBus.notification_pushed.emit("Stashed %d stack(s) into Cargo Pod!" % cnt, "#38bdf8")
			elif act == "withdrawn":
				AudioManager.play_sfx("pickup_chime")
				EventBus.notification_pushed.emit("Withdrew %d stack(s) from Cargo Pod!" % cnt, "#4ade80")
			else:
				EventBus.notification_pushed.emit("Cargo Pod is empty.", "#fbbf24")
	elif kind == "zipline":
		player.start_zipline(best_interactable["from"], best_interactable["to"])
	elif kind == "teleporter":
		_use_teleporter(int(best_interactable.get("piece_id", -1)), bool(best_interactable.get("powered", false)))
	elif kind == "range_reset":
		reset_training_targets()
	elif kind in ["station", "portal", "npc"]:
		EventBus.station_opened.emit(str(best_interactable.get("id", "hub_command")))


func _use_teleporter(from_pid: int, is_powered: bool) -> void:
	var pads: Array[int] = []
	for pid: int in build_engine.pieces.keys():
		if str(build_engine.pieces[pid].get("type", "")) == "teleporter" and build_engine.pieces[pid].get("powered",false):
			pads.append(pid)
	pads.sort()
	if pads.size() < 2 or from_pid not in pads:
		EventBus.notification_pushed.emit("Power both teleporters to travel.", "#fbbf24")
		return
	if not is_powered and teleporter_cd > 0.0:
		EventBus.notification_pushed.emit("Teleporter recharging (%.1fs)" % teleporter_cd, "#fb7185")
		return
	var idx: int = pads.find(from_pid)
	var dest_pid: int = pads[(idx + 1) % pads.size()]
	var dest_pos: Vector3 = build_engine.pieces[dest_pid]["pos"]
	vfx_pool.spawn_burst(player.global_position + Vector3(0.0, 1.0, 0.0), Color("#22d3ee"), 14, 8.0)
	player.global_position = dest_pos + Vector3(0.0, 0.9, 0.0)
	player.velocity = Vector3.ZERO
	vfx_pool.spawn_burst(player.global_position + Vector3(0.0, 1.0, 0.0), Color("#c084fc"), 16, 9.0)
	AudioManager.play_sfx("arcane_chime")
	teleporter_cd = 0.0 if is_powered else 8.0
	EventBus.notification_pushed.emit("Warped to Teleporter #%d (%s)" % [dest_pid, "Powered: 0s CD" if is_powered else "8s CD"], "#22d3ee")


func _on_player_fire(origin: Vector3, dir: Vector3, stats: Dictionary) -> void:
	var rng: float = float(stats["range"])
	var pellets: int = int(stats.get("pellets", 1))
	var spread: float = float(stats.get("effective_spread", float(stats.get("spread", 0.015)) * (0.45 if player.is_ads else 1.0)))
	var elem: String = str(stats["element"])
	var col: Color = Registry.get_element_color(elem)
	var special: String = str(stats.get("special", ""))
	var is_melee: bool = bool(stats.get("is_melee", false))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var muzzle_pos: Vector3 = stats.get("muzzle_pos", origin + dir * 0.6)
	var cam_right: Vector3 = stats.get("cam_right", dir.cross(Vector3.UP))
	if cam_right.length_squared() < 0.001:
		cam_right = Vector3.RIGHT
	else:
		cam_right = cam_right.normalized()
	var cam_up: Vector3 = stats.get("cam_up", cam_right.cross(dir))
	if cam_up.length_squared() < 0.001:
		cam_up = Vector3.UP
	else:
		cam_up = cam_up.normalized()

	var shot_count: int = 2 if special == "akimbo" else pellets
	if not is_melee and str(stats.get("class", "")) in ["Rifle", "Pistol", "SMG", "Shotgun", "DMR", "LMG", "Sniper"]:
		vfx_pool.spawn_casing(muzzle_pos - dir * 0.35 + cam_right * 0.06, cam_right * randf_range(2.2, 3.6) + cam_up * randf_range(1.6, 2.8))

	for p_i: int in range(shot_count):
		var spread_ang: float = randf() * TAU
		var spread_rad: float = sqrt(randf()) * spread
		var sdir: Vector3 = (dir + cam_right * (cos(spread_ang) * spread_rad) + cam_up * (sin(spread_ang) * spread_rad)).normalized()
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + sdir * rng)
		q.exclude = [player.get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		var end_pos: Vector3 = hit["position"] if not hit.is_empty() else (origin + sdir * rng)
		if not is_melee:
			var tracer_from: Vector3 = muzzle_pos + (cam_right * (-0.22 if p_i == 0 else 0.22) if special == "akimbo" else Vector3.ZERO)
			vfx_pool.spawn_tracer(tracer_from, end_pos, col, 0.14 if special == "pierce_beam" else 0.08)
		if not hit.is_empty():
			vfx_pool.spawn_burst(end_pos, col, 8 if special in ["ground_slam", "flak_bounce"] else 6, 5.0)
			if not is_melee:
				vfx_pool.spawn_decal(end_pos, elem)
			if special == "ricochet":
				var refl: Vector3 = sdir.bounce(hit["normal"]).normalized()
				var q2: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(end_pos + refl * 0.15, end_pos + refl * 36.0)
				q2.exclude = [player.get_rid()]
				var h2: Dictionary = space.intersect_ray(q2)
				var end2: Vector3 = h2["position"] if not h2.is_empty() else (end_pos + refl * 36.0)
				vfx_pool.spawn_tracer(end_pos, end2, Color("#fbbf24"), 0.12)
				if not h2.is_empty():
					vfx_pool.spawn_burst(end2, Color("#fbbf24"), 6, 5.0)
			var collider: Object = hit["collider"]
			if collider is Node and collider.is_in_group("target_dummy"):
				var target: TrainingTarget = collider.get_meta("training_target") as TrainingTarget
				var dummy_y: float = (collider as Node3D).global_position.y if collider is Node3D else 0.0
				var is_wp: bool = end_pos.y > dummy_y + 1.35
				var impact := WeaponImpactResolver.resolve(stats, origin.distance_to(end_pos), target.armor, target.shield, target.health, is_wp, elem)
				var actual := target.apply_impact(impact)
				AudioManager.play_sfx("weakpoint_ping" if is_wp else "hit_tick")
				EventBus.damage_dealt.emit(collider.get_instance_id(), actual.actual_damage, elem, is_wp, end_pos, false)
				EventBus.notification_pushed.emit("Target Dummy %s: %.0f total • %.0f shield / %.0f body • %.0fm" % ["CRIT" if is_wp else "Hit", actual.actual_damage, actual.shield_damage, actual.health_damage, origin.distance_to(end_pos)], "#fbbf24" if is_wp else "#e2e8f0")

func reset_training_targets() -> void:
	for node: Node in get_tree().get_nodes_in_group("target_dummy"):
		if node.has_meta("training_target"):
			(node.get_meta("training_target") as TrainingTarget).reset_target()
	EventBus.notification_pushed.emit("Training targets reset.", "#38bdf8")


func _on_ability_world(ab_id: String, origin: Vector3, dir: Vector3, aim_pos: Vector3) -> void:
	var flat_dir: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.001 and is_instance_valid(player):
		flat_dir = Vector3(-player.global_transform.basis.z.x, 0.0, -player.global_transform.basis.z.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
	match ab_id:
		"cryo_wall":
			var wall: StaticBody3D = StaticBody3D.new()
			var mi: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(6.0, 3.2, 0.8)
			mi.mesh = bm
			mi.material_override = ArchitecturalKit.make_energy_mat(Color("#38bdf8"), Color("#e0f2fe"), 8.0, 0.4, 0.72, 1.4)
			wall.add_child(mi)
			var cs: CollisionShape3D = CollisionShape3D.new()
			var bs: BoxShape3D = BoxShape3D.new()
			bs.size = Vector3(6.0, 3.2, 0.8)
			cs.shape = bs
			wall.add_child(cs)
			wall.position = player.global_position + flat_dir * 4.5 + Vector3(0.0, 1.6, 0.0)
			wall.rotation.y = atan2(flat_dir.x, flat_dir.z)
			fx_container.add_child(wall)
			_temp_nodes.append({"node": wall, "life": 9.0, "kind": "cryo_wall"})
		"holo_decoy":
			var decoy: MeshInstance3D = MeshInstance3D.new()
			var cm: CapsuleMesh = CapsuleMesh.new()
			cm.radius = 0.42
			cm.height = 1.85
			decoy.mesh = cm
			decoy.material_override = ArchitecturalKit.make_energy_mat(Color("#22d3ee"), Color("#facc15"), 12.0, 1.4, 0.58, 1.8)
			decoy.position = player.global_position + flat_dir * 5.0 + Vector3(0.0, 1.0, 0.0)
			fx_container.add_child(decoy)
			_temp_nodes.append({"node": decoy, "life": 6.0, "kind": "decoy"})
		"portable_pad":
			var pad: MeshInstance3D = MeshInstance3D.new()
			var pm: CylinderMesh = CylinderMesh.new()
			pm.top_radius = 1.4
			pm.bottom_radius = 1.6
			pm.height = 0.28
			pad.mesh = pm
			pad.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.15, 0.4, Color("#22d3ee"), 1.6)
			pad.position = player.global_position + Vector3(0.0, 0.14, 0.0)
			fx_container.add_child(pad)
			_temp_nodes.append({"node": pad, "life": 25.0, "kind": "pad"})
		"orbital_rail":
			vfx_pool.spawn_tracer(aim_pos + Vector3(0.0, 65.0, 0.0), aim_pos, Color("#38bdf8"), 0.45)
			vfx_pool.spawn_burst(aim_pos + Vector3(0.0, 1.0, 0.0), Color("#facc15"), 20, 12.0)
		_:
			vfx_pool.spawn_burst(origin + dir * 2.5, Color("#38bdf8"), 8, 6.0)


func _on_build_action(action: String, world_pos: Vector3, rot_deg: int) -> void:
	if action == "place" and not _ghost_active:
		var terrain := BiomeKits.get_terrain_height(world_pos.x,world_pos.z) if construction.field else 0.0
		world_pos.y=maxf(terrain,world_pos.y)
	construction.action(action,world_pos,rot_deg)


func stamp_blueprint(bp: Dictionary) -> void:
	if bp.get("is_vehicle",false):
		spawn_contraption_from_blueprint(bp,player.get_build_aim_point()+Vector3.UP)
		return
	construction.cancel()
	_ghost_bp=bp.duplicate(true)
	_ghost_active=true
	_ghost_rot_deg=player.build_rot_deg
	if not DisplayServer.is_touchscreen_available(): Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _cancel_ghost_stamp(_notify: bool = false) -> void:
	construction.cancel()


func spawn_contraption_from_blueprint(bp: Dictionary, spawn_pos: Vector3) -> Node3D:
	var validation := BlueprintEngine.validate_vehicle_blueprint(bp)
	if not validation.is_empty():
		EventBus.notification_pushed.emit(validation, "#fb7185")
		return null
	var c: CharacterBody3D = CONTRAPTION_SCENE.instantiate()
	c.position = spawn_pos
	contraption_container.add_child(c)
	c.build_from_blueprint(bp, _next_contraption_id)
	_next_contraption_id += 1
	c.weapon_fired.connect(_on_contraption_fire)
	c.drill_requested.connect(_on_contraption_drill)
	c.ram_impact.connect(_on_contraption_ram)
	c.destroyed.connect(_on_contraption_destroyed)
	contraptions.append(c)
	return c


func recall_contraption(v: Node3D) -> void:
	if not is_instance_valid(v):
		return
	var vname: String = str(v.get("blueprint_name"))
	if is_instance_valid(player) and player.mounted_contraption == v:
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.5, 0.0)
		EventBus.contraption_dismounted.emit(int(v.get("contraption_id")))
	if v.has_method("return_cargo_to_player"):
		v.call("return_cargo_to_player", true)
	contraptions.erase(v)
	v.queue_free()
	AudioManager.play_sfx("garage_action")
	EventBus.notification_pushed.emit("Recalled %s to Citadel Hangar." % vname, "#38bdf8")


func _on_contraption_destroyed(v: Node3D) -> void:
	if not is_instance_valid(v):
		return
	var vname: String = str(v.get("blueprint_name"))
	if is_instance_valid(player) and player.mounted_contraption == v:
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.8, 0.0)
		EventBus.contraption_dismounted.emit(int(v.get("contraption_id")))
	if v.has_method("return_cargo_to_player"):
		v.call("return_cargo_to_player", true)
	vfx_pool.spawn_burst(v.global_position + Vector3(0.0, 1.0, 0.0), Color("#f97316"), 20, 11.0)
	AudioManager.play_sfx("barrel_explosion")
	contraptions.erase(v)
	v.queue_free()
	EventBus.notification_pushed.emit("%s destroyed! Auto-dismounted safely." % vname, "#fb7185")


func _on_contraption_fire(origin: Vector3, dir: Vector3, dmg: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 110.0)
	var hit: Dictionary = space.intersect_ray(q)
	var end_pos: Vector3 = hit["position"] if not hit.is_empty() else (origin + dir * 110.0)
	vfx_pool.spawn_tracer(origin, end_pos, Color("#22d3ee"), 0.10)
	if not hit.is_empty():
		vfx_pool.spawn_burst(end_pos, Color("#22d3ee"), 8, 6.0)
		var col: Object = hit["collider"]
		if col is Node and col.is_in_group("target_dummy"):
			AudioManager.play_sfx("weakpoint_ping")
			EventBus.notification_pushed.emit("Turret Hit Dummy: %.0f DMG" % dmg, "#22d3ee")


func _on_contraption_drill(world_pos: Vector3) -> void:
	vfx_pool.spawn_burst(world_pos, Color("#f59e0b"), 6, 4.5)


func _on_contraption_ram(_world_pos: Vector3, _speed: float, _ram_mult: float) -> void:
	pass


func _remove_build_node(pid: int) -> void:
	if not build_engine.pieces.has(pid) and _station_keys.has(pid):
		var w = GameState.workshop
		w.remove_piece(_station_keys[pid])
		_station_keys.erase(pid)
	door_open_state.erase(pid)
	if build_nodes.has(pid):
		var n: Node = build_nodes[pid]
		if is_instance_valid(n):
			n.queue_free()
		build_nodes.erase(pid)


func _find_nearest_build(pos: Vector3) -> int:
	var best_id: int = -1
	var best_d: float = 5.5
	for pid: int in build_engine.pieces.keys():
		var d: float = pos.distance_to(build_engine.pieces[pid]["pos"])
		if d < best_d:
			best_d = d
			best_id = pid
	return best_id


func _save_citadel_builds() -> bool:
	GameState.citadel_builds=EstateData.serialize_pieces(build_engine.pieces)
	return SaveManager.save_game()
