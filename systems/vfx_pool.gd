class_name VfxPool
extends RefCounted
const PresentationCatalog=preload("res://systems/presentation_catalog.gd")
## Zero-GC ring-buffer VFX pools backed by MultiMeshInstance3D:
## (1) Particles, (2) Bullet Tracers, (3) Brass Shell Casings,
## (4) Elemental Impact Decals, (5) Active Projectiles.

const CAP_PARTICLES: int = 192
const CAP_TRACERS: int = 64
const CAP_CASINGS: int = 64
const CAP_DECALS: int = 64
const CAP_PROJECTILES: int = 64

var _p_pos: PackedVector3Array = PackedVector3Array()
var _p_vel: PackedVector3Array = PackedVector3Array()
var _p_life: PackedFloat32Array = PackedFloat32Array()
var _p_col: PackedColorArray = PackedColorArray()
var _p_head: int = 0

var _t_from: PackedVector3Array = PackedVector3Array()
var _t_to: PackedVector3Array = PackedVector3Array()
var _t_life: PackedFloat32Array = PackedFloat32Array()
var _t_col: PackedColorArray = PackedColorArray()
var _t_head: int = 0

var _c_pos: PackedVector3Array = PackedVector3Array()
var _c_vel: PackedVector3Array = PackedVector3Array()
var _c_life: PackedFloat32Array = PackedFloat32Array()
var _c_head: int = 0

var _d_pos: PackedVector3Array = PackedVector3Array()
var _d_life: PackedFloat32Array = PackedFloat32Array()
var _d_col: PackedColorArray = PackedColorArray()
var _d_head: int = 0

var _pr_pos: PackedVector3Array = PackedVector3Array()
var _pr_vel: PackedVector3Array = PackedVector3Array()
var _pr_life: PackedFloat32Array = PackedFloat32Array()
var _pr_dmg: PackedFloat32Array = PackedFloat32Array()
var _pr_col: PackedColorArray = PackedColorArray()
var _pr_head: int = 0

var _mm_particles: MultiMeshInstance3D
var _mm_tracers: MultiMeshInstance3D
var _mm_casings: MultiMeshInstance3D
var _mm_decals: MultiMeshInstance3D
var _mm_projectiles: MultiMeshInstance3D

var _hidden_xform: Transform3D = Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0, -9999, 0))


func _init() -> void:
	_p_pos.resize(CAP_PARTICLES)
	_p_vel.resize(CAP_PARTICLES)
	_p_life.resize(CAP_PARTICLES)
	_p_col.resize(CAP_PARTICLES)

	_t_from.resize(CAP_TRACERS)
	_t_to.resize(CAP_TRACERS)
	_t_life.resize(CAP_TRACERS)
	_t_col.resize(CAP_TRACERS)

	_c_pos.resize(CAP_CASINGS)
	_c_vel.resize(CAP_CASINGS)
	_c_life.resize(CAP_CASINGS)

	_d_pos.resize(CAP_DECALS)
	_d_life.resize(CAP_DECALS)
	_d_col.resize(CAP_DECALS)

	_pr_pos.resize(CAP_PROJECTILES)
	_pr_vel.resize(CAP_PROJECTILES)
	_pr_life.resize(CAP_PROJECTILES)
	_pr_dmg.resize(CAP_PROJECTILES)
	_pr_col.resize(CAP_PROJECTILES)


func attach_to_scene(parent: Node3D) -> void:
	_mm_particles = _make_mmi(parent, "VfxParticles", CAP_PARTICLES, Vector3(0.14, 0.14, 0.14), true)
	_mm_tracers = _make_mmi(parent, "VfxTracers", CAP_TRACERS, Vector3(0.04, 0.04, 1.0), true)
	_mm_casings = _make_mmi(parent, "VfxCasings", CAP_CASINGS, Vector3(0.04, 0.04, 0.10), false)
	_mm_decals = _make_mmi(parent, "VfxDecals", CAP_DECALS, Vector3(0.45, 0.04, 0.45), true)
	_mm_projectiles = _make_mmi(parent, "VfxProjectiles", CAP_PROJECTILES, Vector3(0.24, 0.24, 0.55), true)


func _make_mmi(parent: Node3D, node_name: String, cap: int, box_size: Vector3, unshaded: bool) -> MultiMeshInstance3D:
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = cap
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box_size
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mesh.material = mat
	mm.mesh = mesh
	for i: int in range(cap):
		mm.set_instance_transform(i, _hidden_xform)
		mm.set_instance_color(i, Color.WHITE)
	mmi.multimesh = mm
	parent.add_child(mmi)
	return mmi


func spawn_particle(pos: Vector3, vel: Vector3, color: Color, life: float = 0.45) -> void:
	var idx: int = _p_head
	_p_head = (_p_head + 1) % CAP_PARTICLES
	_p_pos[idx] = pos
	_p_vel[idx] = vel
	_p_life[idx] = life
	_p_col[idx] = color


func spawn_burst(pos: Vector3, color: Color, count: int = 8, speed: float = 6.0) -> void:
	var reduced_motion: bool=bool(GameState.accessibility.get("reduced_motion",false))
	var reduced_flashes: bool=bool(GameState.accessibility.get("reduced_flashes",false))
	count=PresentationCatalog.burst_count(count,str(GameState.settings.get("perf_tier","balanced")),reduced_motion,reduced_flashes)
	if reduced_motion: speed*=0.72
	if reduced_flashes: speed*=0.55
	for _i: int in range(count):
		var v: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.2), randf_range(-1.0, 1.0)).normalized() * speed
		spawn_particle(pos, v, color, randf_range(0.25, 0.55))


func spawn_tracer(from_pos: Vector3, to_pos: Vector3, color: Color, life: float = 0.08) -> void:
	var idx: int = _t_head
	_t_head = (_t_head + 1) % CAP_TRACERS
	_t_from[idx] = from_pos
	_t_to[idx] = to_pos
	_t_life[idx] = life
	_t_col[idx] = color


func spawn_casing(pos: Vector3, vel: Vector3) -> void:
	var idx: int = _c_head
	_c_head = (_c_head + 1) % CAP_CASINGS
	_c_pos[idx] = pos
	_c_vel[idx] = vel
	_c_life[idx] = 1.2


func spawn_decal(pos: Vector3, element: String, life: float = 4.0) -> void:
	var idx: int = _d_head
	_d_head = (_d_head + 1) % CAP_DECALS
	_d_pos[idx] = pos
	_d_life[idx] = life
	_d_col[idx] = Registry.get_element_color(element)


func spawn_projectile(pos: Vector3, vel: Vector3, dmg: float, color: Color, life: float = 2.5) -> void:
	var idx: int = _pr_head
	_pr_head = (_pr_head + 1) % CAP_PROJECTILES
	_pr_pos[idx] = pos
	_pr_vel[idx] = vel
	_pr_dmg[idx] = dmg
	_pr_col[idx] = color
	_pr_life[idx] = life


func step(delta: float) -> void:
	var mm_p: MultiMesh = _mm_particles.multimesh if is_instance_valid(_mm_particles) else null
	for i: int in range(CAP_PARTICLES):
		var l: float = _p_life[i]
		if l > 0.0:
			l -= delta
			_p_life[i] = l
			if l > 0.0:
				var v: Vector3 = _p_vel[i]
				v.y -= 9.8 * delta
				_p_vel[i] = v
				var p: Vector3 = _p_pos[i] + v * delta
				_p_pos[i] = p
				if mm_p != null:
					var s: float = clampf(l * 2.0, 0.2, 1.0)
					mm_p.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), p))
					mm_p.set_instance_color(i, _p_col[i])
			elif mm_p != null:
				mm_p.set_instance_transform(i, _hidden_xform)

	var mm_t: MultiMesh = _mm_tracers.multimesh if is_instance_valid(_mm_tracers) else null
	for i: int in range(CAP_TRACERS):
		var l: float = _t_life[i]
		if l > 0.0:
			l -= delta
			_t_life[i] = l
			if l > 0.0 and mm_t != null:
				var a: Vector3 = _t_from[i]
				var b: Vector3 = _t_to[i]
				var diff: Vector3 = b - a
				var dist: float = diff.length()
				if dist < 0.02:
					mm_t.set_instance_transform(i, _hidden_xform)
					continue
				var mid: Vector3 = (a + b) * 0.5
				var dir: Vector3 = diff / dist
				var up_v: Vector3 = Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
				var basis: Basis = Basis.looking_at(dir, up_v)
				basis = basis.scaled_local(Vector3(1.0, 1.0, dist))
				mm_t.set_instance_transform(i, Transform3D(basis, mid))
				mm_t.set_instance_color(i, _t_col[i])
			elif mm_t != null:
				mm_t.set_instance_transform(i, _hidden_xform)

	var mm_c: MultiMesh = _mm_casings.multimesh if is_instance_valid(_mm_casings) else null
	for i: int in range(CAP_CASINGS):
		var l: float = _c_life[i]
		if l > 0.0:
			l -= delta
			_c_life[i] = l
			if l > 0.0:
				var v: Vector3 = _c_vel[i]
				v.y -= 12.0 * delta
				_c_vel[i] = v
				var p: Vector3 = _c_pos[i] + v * delta
				if p.y < 0.05:
					p.y = 0.05
					v.y = absf(v.y) * 0.35
					_c_vel[i] = v
				_c_pos[i] = p
				if mm_c != null:
					mm_c.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
					mm_c.set_instance_color(i, Color(0.88, 0.72, 0.28))
			elif mm_c != null:
				mm_c.set_instance_transform(i, _hidden_xform)

	var mm_d: MultiMesh = _mm_decals.multimesh if is_instance_valid(_mm_decals) else null
	for i: int in range(CAP_DECALS):
		var l: float = _d_life[i]
		if l > 0.0:
			l -= delta
			_d_life[i] = l
			if l > 0.0 and mm_d != null:
				mm_d.set_instance_transform(i, Transform3D(Basis.IDENTITY, _d_pos[i]))
				mm_d.set_instance_color(i, _d_col[i])
			elif mm_d != null:
				mm_d.set_instance_transform(i, _hidden_xform)

	var mm_pr: MultiMesh = _mm_projectiles.multimesh if is_instance_valid(_mm_projectiles) else null
	for i: int in range(CAP_PROJECTILES):
		var l: float = _pr_life[i]
		if l > 0.0:
			l -= delta
			_pr_life[i] = l
			if l > 0.0:
				var v_pr: Vector3 = _pr_vel[i]
				var p: Vector3 = _pr_pos[i] + v_pr * delta
				_pr_pos[i] = p
				if mm_pr != null:
					var pr_basis: Basis = Basis.IDENTITY
					if v_pr.length_squared() > 0.001:
						var pr_dir: Vector3 = v_pr.normalized()
						var pr_up: Vector3 = Vector3.UP if absf(pr_dir.y) < 0.98 else Vector3.RIGHT
						pr_basis = Basis.looking_at(pr_dir, pr_up)
					mm_pr.set_instance_transform(i, Transform3D(pr_basis, p))
					mm_pr.set_instance_color(i, _pr_col[i])
			elif mm_pr != null:
				mm_pr.set_instance_transform(i, _hidden_xform)


func get_usage_stats() -> Dictionary:
	var p_act: int = 0
	var t_act: int = 0
	var c_act: int = 0
	var d_act: int = 0
	var pr_act: int = 0
	for i: int in range(CAP_PARTICLES):
		if _p_life[i] > 0.0:
			p_act += 1
	for i: int in range(CAP_TRACERS):
		if _t_life[i] > 0.0:
			t_act += 1
	for i: int in range(CAP_CASINGS):
		if _c_life[i] > 0.0:
			c_act += 1
	for i: int in range(CAP_DECALS):
		if _d_life[i] > 0.0:
			d_act += 1
	for i: int in range(CAP_PROJECTILES):
		if _pr_life[i] > 0.0:
			pr_act += 1
	return {
		"particles": "%d/%d" % [p_act, CAP_PARTICLES],
		"tracers": "%d/%d" % [t_act, CAP_TRACERS],
		"casings": "%d/%d" % [c_act, CAP_CASINGS],
		"decals": "%d/%d" % [d_act, CAP_DECALS],
		"projectiles": "%d/%d" % [pr_act, CAP_PROJECTILES],
	}
