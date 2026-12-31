extends CharacterBody3D
## Modular Ground & Aerial Contraption controller with multi-part animations,
## headlights (L), pulse cannons (LMB), rotary mining drill (RMB), ram bumper impacts,
## and aerial climb/descend (Space/C).

signal weapon_fired(origin: Vector3, dir: Vector3, dmg: float)
signal drill_requested(world_pos: Vector3)
signal ram_impact(world_pos: Vector3, speed: float, ram_mult: float)
signal destroyed(contraption: Node3D)

var contraption_id: int = 1
var blueprint_name: String = "Rift Scout Buggy"
var parts: Array = []
var specs: Dictionary = {}
var state: Dictionary = {"velocity": Vector3.ZERO, "yaw": 0.0, "battery": 100.0, "speed": 0.0}
var mounted: bool = false
var headlight: SpotLight3D

var hp: float = 400.0
var max_hp: float = 400.0
var shield_capacity: float = 0.0
var chassis_theme: String = "Concrete"
var cargo_storage: Dictionary = {} # item_name -> qty
var paid_materials: Dictionary = {} # Empty for Citadel test drives.

var _cannon_cd: float = 0.0
var _drill_cd: float = 0.0
var _ram_cd: float = 0.0
var _thruster_sfx_cd: float = 0.0
var _damage_vfx_cd: float = 0.0
var _anim_t: float = 0.0
var _turret_recoil: float = 0.0


func _ready() -> void:
	add_to_group("contraption")
	if not specs.is_empty():
		max_hp = float(specs.get("max_hp", 400.0))
		hp = max_hp


func build_from_blueprint(bp: Dictionary, cid: int = 1) -> void:
	contraption_id = cid
	blueprint_name = str(bp.get("name", "Custom Rig"))
	parts = bp.get("pieces", []).duplicate(true)
	specs = ContraptionEngine.compute_rig_specs(parts)
	max_hp = float(specs.get("max_hp", 400.0))
	shield_capacity = float(specs.get("shield_capacity", 0.0))
	hp = max_hp
	chassis_theme = str(bp.get("theme", ""))
	if chassis_theme.is_empty():
		for p: Variant in parts:
			if p is Dictionary and not str(p.get("theme", "")).is_empty():
				chassis_theme = str(p["theme"])
				break
	if chassis_theme.is_empty():
		chassis_theme = "Concrete"
	state["battery"] = float(specs["battery_cap"])
	headlight = ContraptionKit.rebuild_contraption_visuals(self, parts)


func take_damage(amount: float) -> void:
	if amount <= 0.0 or hp <= 0.0:
		return
	var absorbed := 0.0
	if shield_capacity > 0.0 and float(state.get("battery", 0.0)) >= 20.0:
		absorbed = minf(amount * 0.5, amount)
		state["battery"] = maxf(0.0, float(state.get("battery", 0.0)) - 20.0)
	hp = maxf(0.0, hp - amount + absorbed)
	_spawn_hull_vfx(Color("#fb923c"), 6)
	if hp <= 0.0:
		_spawn_hull_vfx(Color("#ef4444"), 18)
		destroyed.emit(self)


func repair_full() -> void:
	hp = max_hp
	state["battery"] = float(specs.get("battery_cap", 100.0))
	_spawn_hull_vfx(Color("#4ade80"), 10)


func repaint_theme(theme_name: String) -> void:
	if theme_name.is_empty():
		return
	chassis_theme = theme_name
	for i: int in range(parts.size()):
		if parts[i] is Dictionary:
			parts[i]["theme"] = theme_name
	var hl_on: bool = is_instance_valid(headlight) and headlight.visible
	headlight = ContraptionKit.rebuild_contraption_visuals(self, parts)
	if is_instance_valid(headlight):
		headlight.visible = hl_on
	_spawn_hull_vfx(Color.html(str(Registry.get_build_theme(theme_name).get("color", "#38bdf8"))), 8)


func get_cargo_pod_count() -> int:
	return int(specs.get("cargo_pod_count", 0))


func get_cargo_slot_bonus() -> int:
	return get_cargo_pod_count() * 4


func get_cargo_pod_world_pos() -> Vector3:
	for p: Variant in parts:
		if p is Dictionary and str(p.get("type", "")) == "cargo_pod":
			var off_raw: Variant = p.get("offset", Vector3(0.0, 1.0, -1.0))
			var off: Vector3 = Vector3(0.0, 1.0, -1.0)
			if off_raw is Vector3:
				off = off_raw
			elif off_raw is Array and off_raw.size() >= 3:
				off = Vector3(float(off_raw[0]), float(off_raw[1]), float(off_raw[2]))
			return to_global(off)
	return to_global(Vector3(0.0, 1.0, -1.4))


func toggle_cargo_transfer() -> Dictionary:
	if not GameState.session.can_use_field_items(): return {"action":"empty","count":0}
	var cap: int = get_cargo_slot_bonus()
	if cap <= 0:
		return {"action": "none", "count": 0}
	# Prefer stashing from Raid Bag when space is available and raid_bag has items
	if not GameState.raid_bag.is_empty():
		var moved: int = 0
		for k: String in GameState.raid_bag.keys().duplicate():
			var qty: int = int(GameState.raid_bag[k])
			if GameState.session.reserved("raid_bag",k,qty): continue
			if qty <= 0:
				continue
			var proposed := cargo_storage.duplicate()
			proposed[k] = int(proposed.get(k,0)) + qty
			if PackGrid.cells(proposed) > cap: continue
			cargo_storage[k] = int(cargo_storage.get(k, 0)) + qty
			GameState.raid_bag.erase(k)
			moved += 1
		if moved > 0:
			EventBus.inventory_changed.emit()
			return {"action": "stashed", "count": moved}
	# Otherwise withdraw all cargo back into Raid Bag (or Stash in Citadel)
	if not cargo_storage.is_empty():
		var returned: int = return_cargo_to_player(not GameState.in_raid)
		return {"action": "withdrawn", "count": returned}
	return {"action": "empty", "count": 0}


func return_cargo_to_player(to_stash: bool = false) -> int:
	if cargo_storage.is_empty():
		return 0
	var count: int = 0
	for k: String in cargo_storage.keys():
		var qty: int = int(cargo_storage[k])
		if qty <= 0:
			continue
		if to_stash or not GameState.in_raid:
			GameState.stash[k] = int(GameState.stash.get(k, 0)) + qty
		else:
			if GameState.session.is_active() and not GameState.compartment_error("raid_bag",k,qty).is_empty():
				continue
			GameState.raid_bag[k] = int(GameState.raid_bag.get(k, 0)) + qty
		cargo_storage.erase(k)
		count += 1
	EventBus.inventory_changed.emit()
	return count


func _spawn_hull_vfx(col: Color, count: int) -> void:
	if not is_inside_tree():
		return
	var p: Node = get_parent()
	while p != null:
		var vp: Variant = p.get("vfx_pool")
		if vp != null and vp.has_method("spawn_burst"):
			vp.call("spawn_burst", global_position + Vector3(0.0, 1.1, 0.0), col, count, 6.5)
			return
		p = p.get_parent()


func toggle_headlights() -> void:
	if is_instance_valid(headlight):
		headlight.visible = not headlight.visible
		AudioManager.play_sfx("contraption_headlight")
		EventBus.notification_pushed.emit("Headlights: %s" % ("ON" if headlight.visible else "OFF"), "#38bdf8")


func _physics_process(delta: float) -> void:
	_anim_t += delta
	_turret_recoil = lerpf(_turret_recoil, 0.0, minf(1.0, delta * 14.0))

	# Emit smoke/spark VFX when hull durability is below 40%
	if hp > 0.0 and hp < max_hp * 0.40:
		_damage_vfx_cd -= delta
		if _damage_vfx_cd <= 0.0:
			_damage_vfx_cd = 0.35
			_spawn_hull_vfx(Color("#64748b") if randi() % 2 == 0 else Color("#f97316"), 3)

	if not mounted:
		if not is_on_floor() and not bool(specs.get("is_aerial", false)):
			velocity.y -= 18.0 * delta
			move_and_slide()
		_animate_parts(delta, 0.0, false, false)
		return

	var main := get_tree().current_scene
	var blocked: bool = main != null and main.has_method("gameplay_blocked") and main.gameplay_blocked()
	var throttle: float = 0.0 if blocked else Input.get_axis("move_back", "move_forward")
	var steer: float = 0.0 if blocked else Input.get_axis("move_left", "move_right")
	var boost: bool = not blocked and Input.is_action_pressed("sprint")
	var climb: float = 0.0
	if not blocked and Input.is_action_pressed("jump"):
		climb = 1.0
	elif not blocked and Input.is_action_pressed("crouch"):
		climb = -1.0

	ContraptionEngine.step_kinematics(state, specs, throttle, steer, boost, climb, delta)
	rotation.y = float(state["yaw"])
	velocity = state["velocity"]
	move_and_slide()
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = 0.0
		state["velocity"] = velocity

	# Clamp inside sector bounds
	global_position.x = clampf(global_position.x, -Registry.MAP_HALF + 4.0, Registry.MAP_HALF - 4.0)
	global_position.z = clampf(global_position.z, -Registry.MAP_HALF + 4.0, Registry.MAP_HALF - 4.0)

	var spd: float = float(state.get("speed", 0.0))
	var boosting_live: bool = boost and float(specs.get("thruster_force", 0.0)) > 0.0 and float(state.get("battery", 0.0)) > 2.0
	_thruster_sfx_cd = maxf(0.0, _thruster_sfx_cd - delta)
	if boosting_live and _thruster_sfx_cd <= 0.0:
		_thruster_sfx_cd = 0.24
		AudioManager.play_sfx("contraption_thruster")

	var can_combat := not blocked and (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or DisplayServer.is_touchscreen_available())
	var drilling: bool = can_combat and Input.is_action_pressed("ads") and int(specs.get("drill_count", 0)) > 0

	_cannon_cd = maxf(0.0, _cannon_cd - delta)
	_drill_cd = maxf(0.0, _drill_cd - delta)
	_ram_cd = maxf(0.0, _ram_cd - delta)

	if can_combat and Input.is_action_pressed("fire") and int(specs.get("turret_count", 0)) > 0 and _cannon_cd <= 0.0:
		_cannon_cd = 0.24
		_turret_recoil = 0.26
		AudioManager.play_sfx("contraption_cannon")
		var fwd: Vector3 = -global_transform.basis.z
		weapon_fired.emit(global_position + Vector3(0.0, 1.5, 0.0) + fwd * 1.8, fwd, 42.0 * float(specs["turret_count"]))

	if drilling and _drill_cd <= 0.0:
		_drill_cd = 0.30
		AudioManager.play_sfx("contraption_drill")
		drill_requested.emit(global_position + (-global_transform.basis.z) * 3.6)

	# Speed-scaled ram bumper impacts
	if spd >= 6.5 and _ram_cd <= 0.0:
		_ram_cd = 0.16
		var ram_mult: float = float(specs.get("ram_mult", 1.0))
		ram_impact.emit(global_position + (-global_transform.basis.z) * 2.5, spd, ram_mult)

	var signed_spd: float = spd * (-1.0 if throttle < -0.1 else 1.0)
	_animate_parts(delta, signed_spd, boosting_live, drilling)


func _animate_parts(delta: float, signed_spd: float, boosting: bool, drilling: bool) -> void:
	var wheels: Variant = get_meta("wheels", [])
	if wheels is Array:
		for w: Variant in wheels:
			if w is Node3D and is_instance_valid(w):
				(w as Node3D).rotation.x -= signed_spd * delta * 2.2

	var flames: Variant = get_meta("thruster_flames", [])
	if flames is Array:
		for f: Variant in flames:
			if f is Node3D and is_instance_valid(f):
				var fn: Node3D = f
				fn.visible = mounted
				if boosting:
					var flick: float = 1.15 + sin(_anim_t * 42.0) * 0.25
					fn.scale = Vector3(1.1, 1.1, 1.45 * flick)
				elif mounted:
					fn.scale = Vector3(0.55, 0.55, 0.40 + sin(_anim_t * 16.0) * 0.08)

	var drills: Variant = get_meta("drills", [])
	if drills is Array:
		var d_rate: float = 24.0 if drilling else (2.5 if mounted else 0.0)
		for d: Variant in drills:
			if d is Node3D and is_instance_valid(d):
				(d as Node3D).rotation.z += delta * d_rate

	var turrets: Variant = get_meta("turrets", [])
	if turrets is Array:
		for t: Variant in turrets:
			if t is Node3D and is_instance_valid(t):
				(t as Node3D).position.z = _turret_recoil

	var bats: Variant = get_meta("batteries", [])
	if bats is Array:
		var bat_ratio: float = clampf(float(state.get("battery", 0.0)) / maxf(1.0, float(specs.get("battery_cap", 100.0))), 0.0, 1.0)
		for b: Variant in bats:
			if b is MeshInstance3D and is_instance_valid(b):
				var bm: StandardMaterial3D = (b as MeshInstance3D).material_override as StandardMaterial3D
				if bm != null:
					bm.emission_energy_multiplier = 0.45 + bat_ratio * (1.25 + sin(_anim_t * 4.5) * 0.2)
