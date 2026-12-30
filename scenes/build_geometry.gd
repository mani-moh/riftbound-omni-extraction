extends RefCounted
## One immutable kit per catalog ID, shared by all themes and previews. Bake the
## bevels, inlays and repeated parts into one draw per finish, not per bolt.

const SIDES := [-1.0, 1.0]
var meshes: Dictionary = {}
var _tools: Dictionary = {}
var _shapes: Array[Dictionary] = []
var _display: Vector3
var _size: Vector3
var _half: Vector3


func _init(kind: String, size: Vector3) -> void:
	_size = size
	_half = size * 0.5
	match kind:
		"foundation", "floor", "quarter_floor", "catwalk", "roof":
			_deck(kind)
		"ramp", "stairs", "steps":
			_incline(kind)
		"sloped_roof", "roof_corner", "triangle_foundation":
			_roof_or_corner(kind)
		"doorway", "window":
			_frame(kind == "window")
		"blast_door", "manual_door":
			_door(kind == "blast_door")
		"wall", "half_wall", "partition", "beam":
			_wall(kind)
		"fence", "railing", "ladder":
			_rails(kind)
		"pillar", "zip_anchor", "power_relay":
			_column(kind)
		"glass_dome":
			_dome()
		"bench", "chair", "desk", "cabinet", "shelf", "planter", "rug", "holo_sign", "wall_light", "ceiling_light":
			_furniture(kind)
		"weapon_rack", "armor_stand", "relic_plinth", "trophy_shelf":
			_display_mount(kind)
		"battery_bank", "emergency_reserve", "power_junction", "power_switch", "power_monitor", "solar_panel", "rift_generator":
			_power(kind)
		"workbench", "electronics_bench", "brewing_lab", "anvil_reforger", "arcane_table", "loom_tailor", "loot_crate_storage", "campfire", "blast_furnace":
			_station(kind)
		"turret", "cryo_turret", "shield_gen", "healing_beacon", "teleporter", "laser_tripwire":
			_defense(kind)
		_:
			_box("panel", size)
	if _shapes.is_empty():
		_solid(size)
	for finish: String in _tools:
		var tool: SurfaceTool = _tools[finish]
		meshes[finish] = tool.commit()
	_tools.clear()


func add_collision(body: StaticBody3D) -> void:
	for i: int in _shapes.size():
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D" if i == 0 else "Shape%d" % i
		col.shape = _shapes[i].shape
		col.position = _shapes[i].pos
		col.basis = _shapes[i].get("basis", Basis.IDENTITY)
		body.add_child(col)
	if _display != Vector3.ZERO:
		body.set_meta("display_anchor", _display)


func _solid(size: Vector3, pos: Vector3 = Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_shapes.append({"shape":shape, "pos":pos})


func _mesh(finish: String, mesh: Mesh, pos: Vector3, angles: Vector3 = Vector3.ZERO) -> void:
	if not _tools.has(finish):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[finish] = st
	var tool: SurfaceTool = _tools[finish]
	tool.append_from(mesh, 0, Transform3D(Basis.from_euler(angles), pos))


func _box(finish: String, dims: Vector3, pos: Vector3 = Vector3.ZERO, angles: Vector3 = Vector3.ZERO) -> void:
	_mesh(finish, HqAssetKit.make_beveled_box(dims), pos, angles)


# Proportional fittings: X/Z centered, Y measured from bottom, all in fractions
# of the piece envelope. Structural openings and walk surfaces use metres.
func _at(x: float, y: float, z: float) -> Vector3:
	return _size * Vector3(x, y - 0.5, z)


func _fit(finish: String, w: float, h: float, d: float, x: float, y: float, z: float, angles: Vector3 = Vector3.ZERO) -> void:
	_box(finish, _size * Vector3(w, h, d), _at(x, y, z), angles)


func _disc(finish: String, radius: float, height: float, y: float, top_ratio: float = 1.0) -> void:
	var r := radius * minf(_size.x, _size.z)
	var h := height * _half.y
	var profile := PackedVector2Array([Vector2(r, -h), Vector2(r * top_ratio, h)])
	_mesh(finish, HqAssetKit.make_lathe_mesh(profile, 16), _at(0, y, 0))


func _ring(finish: String, radius: float, y: float, width: float, upright: bool = false) -> void:
	var ring := HqAssetKit.make_portal_ring_mesh(radius - width, radius, width, 20)
	_mesh(finish, ring, _at(0, y, 0), Vector3.RIGHT * PI * 0.5 if upright else Vector3.ZERO)


func _round_hit(radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = _size.y
	_shapes.append({"shape":shape, "pos":Vector3.ZERO})


# Closed triangular or quadrilateral slab. Rendering and collision share the
# exact vertices, including the empty half of a triangle and space under eaves.
func _slab(finish: String, top: PackedVector3Array, bottom: PackedVector3Array) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = top + bottom
	_shapes.append({"shape":hull, "pos":Vector3.ZERO})
	if finish.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: PackedVector3Array in [top, bottom]:
		var normal := (face[1] - face[0]).cross(face[2] - face[0]).normalized()
		if (normal.y < 0) == (face == top):
			normal = -normal
		for i: int in range(1, face.size() - 1):
			HqAssetKit._emit_tri(st, face[0], face[i], face[i+1], normal, normal, normal, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, normal)
	for i: int in top.size():
		var j := (i + 1) % top.size()
		var outward := (bottom[i] - top[i]).cross(top[j] - top[i])
		if outward.dot(top[i] - top[(i + 2) % top.size()]) < 0:
			outward = -outward
		HqAssetKit._emit_quad_flat(st, top[i], top[j], bottom[j], bottom[i], outward)
	st.index()
	_mesh(finish, st.commit(), Vector3.ZERO)


func _dome() -> void:
	var profile := PackedVector2Array()
	for i: int in 11:
		var angle := i * PI / 20.0
		profile.append(Vector2(maxf(0, cos(angle)) * _half.x, sin(angle) * _size.y - _half.y))
	var bubble := HqAssetKit.make_lathe_mesh(profile, 24, true, false)
	_mesh("field", bubble, Vector3.ZERO)
	_ring("panel", _half.x, 0.03, 0.12)
	_ring("trim", _half.x, 0.065, 0.04)
	var shell := bubble.create_trimesh_shape()
	shell.backface_collision = true
	_shapes.append({"shape":shell, "pos":Vector3.ZERO})


func _deck(kind: String) -> void:
	_fit("frame", 1, 0.86, 1, 0, 0.43, 0)
	var strips := 4 if kind == "catwalk" else 2
	for i: int in strips:
		_fit("panel", 0.99, 0.25, 0.99 / strips, 0, 0.875, (i + 0.5) / strips - 0.5)
	for side: float in SIDES:
		_fit("trim", 0.02, 0.08, 0.92, side * 0.463, 0.966, 0)
		if kind == "foundation":
			for end: float in SIDES:
				_fit("panel", 0.13, 0.84, 0.13, side * 0.432, 0.42, end * 0.432)
		elif kind == "roof":
			_fit("trim", 0.96, 0.12, 0.035, 0, 0.055, side * 0.39)


func _incline(kind: String) -> void:
	# The player rides one smooth 38.66° (22.62° for entry steps) face. No
	# vertical lip at the foot, no hidden wall blocking the space underneath.
	var a := _at(-0.5, 0, 0.5)
	var b := _at(-0.5, 1, -0.5)
	var c := _at(0.5, 1, -0.5)
	var d := _at(0.5, 0, 0.5)
	var drop := Vector3.DOWN * minf(0.24, _size.y * 0.3)
	var toe := Vector3.FORWARD * (-drop.y * _size.z / _size.y)
	_slab("panel" if kind == "ramp" else "", [a,b,c,d], [a+toe,b+drop,c+drop,d+toe])
	var pitch := Vector3.RIGHT * atan2(_size.y, _size.z)
	if kind == "ramp":
		for i: int in range(1, 9):
			var t := i / 9.0
			_box("frame", Vector3(3.6, 0.025, 0.07), _at(0, t, 0.5 - t), pitch)
	else:
		var count := 3 if kind == "steps" else 16
		var run := _size.z / count
		var rise := _size.y / count
		for i: int in count:
			var pos := _at(0, (i + 0.5) / count, 0.5 - (i + 0.5) / count)
			_box("panel", Vector3(_size.x, rise, run), pos)
			_box("trim", Vector3(_size.x - 0.24, 0.035, 0.04), pos + Vector3(0, rise * 0.36, run * 0.465))
	for side: float in SIDES:
		var span := a.distance_to(b)
		var brace := _at(side * 0.47, 0.5, 0) + (drop + toe) * 0.25
		var brace_length := span * (1.0 - toe.length() / _size.z)
		_box("frame", Vector3(0.18, -drop.y * 0.62, brace_length), brace, pitch)
		if kind == "ramp":
			_box("trim", Vector3(0.1, 0.035, span * 0.98), _at(side * 0.47, 0.5, 0), pitch)


func _roof_or_corner(kind: String) -> void:
	var flat := kind == "triangle_foundation"
	var hip := kind == "roof_corner"
	var low := 1.0 if flat else 0.125
	var down := Vector3.DOWN * _size.y * low
	var a := _at(-0.5, 1, -0.5)
	var b := _at(-0.5, low, 0.5)
	var c := _at(0.5, low, 0.5)
	var d := _at(0.5, low if hip else 1.0, -0.5)
	if flat or hip:
		_slab("panel", [a,b,c], [a+down,b+down,c+down])
		if hip:
			_slab("panel", [a,c,d], [a+down,c+down,d+down])
		var axis := (c - a).normalized()
		var angles := Vector3(-asin(axis.y), PI * 0.25, 0)
		var offset := Vector3(-0.05, -0.015, 0.05) if flat else Vector3.ZERO
		_box("trim", Vector3(0.1, 0.045, a.distance_to(c) - 0.22), (a+c) * 0.5 + offset, angles)
	else:
		_slab("panel", [a,b,c,d], [a+down,b+down,c+down,d+down])
		for i: int in range(-2, 3):
			var pos := (a + c) * 0.5 + Vector3.RIGHT * i * 0.94
			_box("trim", Vector3(0.065, 0.055, a.distance_to(b) - 0.06), pos, Vector3.RIGHT * atan2(a.y-b.y, _size.z))
	_box("frame", Vector3(4, 0.12, 0.1), (b+c+down) * 0.5 + Vector3.FORWARD * 0.035)
	if hip:
		_box("frame", Vector3(0.1, 0.12, 4), (c+d+down) * 0.5 + Vector3.LEFT * 0.035)


func _frame(window: bool) -> void:
	# Clear span 3.20 x 3.00 for both sliding doors. Window openings are
	# intentional firing ports, not glass or invisible body-sized colliders.
	var width := 2.8 if window else 3.2
	var jamb := (_size.x - width) * 0.5
	var lintel := 0.55 if window else 0.2
	for side: float in SIDES:
		var post := Vector3(jamb, _size.y, _size.z)
		var center := Vector3.RIGHT * side * (width + jamb) * 0.5
		_box("panel", post, center)
		_solid(post, center)
		_box("frame", Vector3(0.085, _size.y - 0.08, _size.z + 0.015), Vector3.RIGHT * side * (width * 0.5 + 0.05))
		_box("trim", Vector3(0.07, 0.74, _size.z + 0.022), center)
	var header := Vector3(width, lintel, _size.z)
	var offset := Vector3.UP * (_half.y - lintel * 0.5)
	_box("panel", header, offset)
	_box("trim", Vector3(width - 0.2, 0.045, _size.z + 0.022), offset)
	_solid(header, offset)
	if window:
		var base := Vector3(width, 1.05, _size.z)
		var sill := Vector3.DOWN * (_half.y - base.y * 0.5)
		_box("panel", base, sill)
		_box("frame", Vector3(width, 0.08, _size.z + 0.05), sill + Vector3.UP * 0.485)
		_solid(base, sill)


func _door(blast: bool) -> void:
	_box("frame", _size * Vector3(0.996, 0.996, 0.79))
	for side: float in SIDES:
		_fit("panel", 0.47, 0.88, 0.92, side * 0.246, 0.5, 0)
		_fit("trim", 0.97, 0.04, 0.97, 0, 0.5 + side * 0.47, 0)
		if blast:
			for end: float in SIDES:
				_fit("frame", 0.42, 0.065, 0.97, side * 0.25, 0.5 + end * 0.24, 0, Vector3.BACK * side * end * 0.46)
			_fit("indicator", 0.025, 0.18, 1, side * 0.035, 0.5, 0)
		else:
			_fit("frame", 0.05, 0.18, 0.97, side * 0.08, 0.43, 0)
			_fit("brass", 0.025, 0.125, 1.09, side * 0.08, 0.43, 0)


func _wall(kind: String) -> void:
	_fit("frame", 1, 1, 0.78, 0, 0.5, 0)
	if kind == "beam":
		_fit("panel", 0.98, 0.65, 1, 0, 0.5, 0)
		for x: float in [-0.45, 0.0, 0.45]:
			_fit("trim", 0.03, 1.01, 1.02, x, 0.5, 0)
		return
	for side: float in SIDES:
		_fit("panel", 0.483, 0.91, 0.97, side * 0.245, 0.5, 0)
		_fit("trim", 0.98, 0.025, 1, 0, 0.5 + side * 0.468, 0)
		if kind != "partition":
			_fit("frame", 0.032, 0.94, 1, side * 0.443, 0.5, 0)
			_fit("trim", 0.022, 0.18, 1.02, side * 0.443, 0.69, 0)


func _rails(kind: String) -> void:
	var ladder := kind == "ladder"
	var count := 10 if ladder else (3 if kind == "fence" else 2)
	var post := Vector3(0.11, _size.y, _size.z)
	for side: float in SIDES:
		var pos := Vector3.RIGHT * side * (_half.x - 0.055)
		_box("panel", post, pos)
		if not ladder:
			_solid(post, pos)
			_box("trim", Vector3(0.15, 0.125, _size.z + 0.01), pos + Vector3.DOWN * (_half.y - 0.07))
	for i: int in count:
		var y := (i + 0.5) / count if ladder else 0.95 - 0.43 * i
		var bar := Vector3(_size.x - 0.18, 0.07 if ladder else 0.115, _size.z * 0.66)
		_box("trim" if i == 0 or ladder else "panel", bar, _at(0, y, 0))
		if not ladder:
			_solid(bar, _at(0, y, 0))
	if kind == "fence":
		for i: int in range(-3, 4):
			_fit("frame", 0.022, 0.88, 0.74, i * 0.125, 0.5, 0)


func _column(kind: String) -> void:
	var relay := kind == "power_relay"
	var accent := "cyan" if relay else "trim"
	_mesh("frame" if relay else "panel", HqAssetKit.make_pillar_mesh(_size.x * 0.4, _size.y, 12), Vector3.ZERO)
	for y: float in [0.1, 0.9]:
		_disc(accent, 0.475, 0.033, y)
	if relay:
		for i: int in 4:
			var spin := PI * 0.5 * i
			var dir := Vector3.BACK.rotated(Vector3.UP, spin)
			_box("steel", Vector3(0.11, 1.6, 0.11), dir * 0.31, Vector3.UP * spin)
			_box("cyan", Vector3(0.045, 1.26, 0.03), dir * 0.37, Vector3.UP * spin)
	elif kind == "zip_anchor":
		_fit("frame", 1, 0.15, 0.83, 0, 0.91, 0)
		_fit("trim", 0.71, 0.055, 0.98, 0, 0.91, 0)
	_round_hit(_size.x * 0.44)


func _furniture(kind: String) -> void:
	match kind:
		"chair":
			_disc("frame", 0.43, 0.075, 0.0375, 0.64)
			_disc("steel", 0.105, 0.32, 0.21)
			_fit("frame", 0.93, 0.12, 0.96, 0, 0.38, 0)
			_fit("leather", 0.86, 0.095, 0.79, 0, 0.46, 0.08)
			_fit("frame", 0.91, 0.58, 0.16, 0, 0.7, -0.36, Vector3(-0.11, 0, 0))
			_fit("leather", 0.76, 0.48, 0.17, 0, 0.73, -0.26, Vector3(-0.11, 0, 0))
			_fit("brass", 0.46, 0.035, 0.13, 0, 0.84, -0.21)
			_solid(_size * Vector3(0.94, 0.5, 0.95), _at(0, 0.25, 0))
			_solid(_size * Vector3(0.91, 0.5, 0.31), _at(0, 0.75, -0.34))
		"desk", "bench":
			for side: float in SIDES:
				_fit("frame", 0.065, 0.85, 0.78, side * 0.413, 0.425, 0)
				_fit("brass", 0.073, 0.08, 0.8, side * 0.413, 0.11, 0)
			_fit("walnut", 1, 0.16, 1, 0, 0.88 if kind == "bench" else 0.92, 0)
			if kind == "desk":
				_fit("frame", 0.23, 0.36, 0.82, 0.28, 0.665, 0.04)
				for y: float in [0.585, 0.75]:
					_fit("walnut", 0.21, 0.144, 0.06, 0.28, y, 0.45)
					_fit("brass", 0.08, 0.03, 0.045, 0.28, y, 0.48)
			else:
				for x: float in [-0.32, 0.0, 0.32]:
					_fit("leather", 0.3, 0.125, 0.86, x, 0.9375, 0)
		"cabinet", "shelf":
			for side: float in SIDES:
				_fit("frame", 0.05, 1, 0.94, side * 0.47, 0.5, 0)
			for i: int in 4:
				_fit("walnut", 0.99, 0.04, 0.9, 0, 0.04 + i * 0.31, 0)
			if kind == "cabinet":
				_fit("frame", 0.94, 0.92, 0.1, 0, 0.5, -0.44)
				for side: float in SIDES:
					_fit("ceramic", 0.44, 0.6, 0.09, side * 0.228, 0.35, 0.45)
					_fit("brass", 0.036, 0.18, 0.1, side * 0.07, 0.43, 0.48)
					_mesh("cyan", HqAssetKit.make_flask_mesh(0.104, 0.36), _at(side * 0.21, 0.78, 0.08))
		"rug":
			_fit("leather", 1, 0.76, 1, 0, 0.38, 0)
			for side: float in SIDES:
				_fit("brass", 0.015, 0.19, 0.91, side * 0.46, 0.835, 0)
				_fit("brass", 0.905, 0.19, 0.022, 0, 0.835, side * 0.444)
				_fit("brass", 0.095, 0.22, 0.142, side * 0.328, 0.88, 0, Vector3.UP * PI * 0.25)
			_box("brass", Vector3(1.03, 0.005, 1.03), _at(0, 0.82, 0), Vector3.UP * PI * 0.25)
			_box("frame", Vector3(0.89, 0.005, 0.89), _at(0, 0.91, 0), Vector3.UP * PI * 0.25)
		"planter":
			_fit("frame", 0.91, 0.42, 0.82, 0, 0.21, 0)
			_fit("ceramic", 1, 0.16, 1, 0, 0.32, 0)
			_fit("indicator", 0.31, 0.035, 1.01, 0, 0.32, 0)
			for i: int in range(-1, 2):
				for j: int in 5:
					var angles := Vector3(0.1 + 0.19*j, TAU*j*0.4 + i, 0)
					var pos := _at(i * 0.28, 0.38, 0) + Basis.from_euler(angles).y * 0.31
					_mesh("mint" if j == 0 else "leather", HqAssetKit.make_blade_mesh(0.66, 0.19, 0.075), pos, angles)
			_solid(_size * Vector3(1, 0.42, 1), _at(0, 0.21, 0))
		"holo_sign":
			_fit("frame", 1, 0.09, 1, 0, 0.045, 0)
			_fit("field", 0.97, 0.85, 0.045, 0, 0.56, 0)
			for side: float in SIDES:
				for end: float in SIDES:
					_fit("cyan", 0.38, 0.035, 0.13, side * 0.14, 0.56 + end * 0.14, 0, Vector3.BACK * side * end * 0.75)
			_fit("cyan", 0.155, 0.165, 0.13, 0, 0.56, 0, Vector3.BACK * PI * 0.25)
		"wall_light":
			_fit("frame", 1, 1, 0.72, 0, 0.5, -0.14)
			_fit("lamp", 0.89, 0.69, 0.5, 0, 0.5, 0.25)
			for side: float in SIDES:
				_fit("steel", 0.045, 0.98, 0.97, side * 0.415, 0.5, 0.02)
		"ceiling_light":
			_disc("frame", 0.5, 0.72, 0.64)
			_disc("lamp", 0.38, 0.39, 0.195)
			_ring("steel", 0.445, 0.315, 0.062)
			_round_hit(_half.x)


func _display_mount(kind: String) -> void:
	if kind == "relic_plinth":
		_round_hit(_half.x * 0.95)
		_disc("frame", 0.5, 0.15, 0.075, 0.8)
		_disc("brass", 0.415, 0.045, 0.168)
		_disc("frame", 0.385, 0.61, 0.49, 0.61)
		_disc("steel", 0.25, 0.16, 0.84, 1.7)
		_disc("violet", 0.405, 0.05, 0.935)
		_disc("frame", 0.45, 0.042, 0.979)
		_display = _at(0, 1.28, 0)
		return
	_fit("frame", 1, 0.09, 1, 0, 0.045, 0)
	_fit("brass", 0.38, 0.038, 0.07, 0, 0.053, 0.48)
	if kind == "armor_stand":
		_fit("steel", 0.12, 0.79, 0.17, 0, 0.47, -0.09)
		_fit("frame", 0.68, 0.085, 0.25, 0, 0.72, -0.085)
		_fit("frame", 0.35, 0.06, 0.22, 0, 0.4, -0.085)
		_disc("brass", 0.14, 0.1, 0.9, 0.82)
		_display = _at(0, 0.61, 0.055)
		return
	_fit("walnut", 0.91, 0.87, 0.13, 0, 0.52, -0.412)
	_fit("frame", 1, 0.065, 0.86, 0, 0.9675, -0.07)
	_fit("cyan", 0.86, 0.018, 0.2, 0, 0.93, 0.2)
	for side: float in SIDES:
		_fit("frame", 0.055, 0.87, 0.74, side * 0.466, 0.52, -0.095)
		if kind == "weapon_rack":
			_fit("steel", 0.045, 0.82, 0.11, side * 0.235, 0.51, -0.325)
			_fit("brass", 0.045, 0.045, 0.65, side * 0.235, 0.47, -0.014)
	if kind == "trophy_shelf":
		_fit("frame", 0.9, 0.066, 0.925, 0, 0.33, 0)
		_fit("brass", 0.53, 0.028, 0.48, 0, 0.376, 0.065)
	_display = _at(0, 0.57 if kind == "weapon_rack" else 0.64, 0.065)


func _power(kind: String) -> void:
	match kind:
		"solar_panel":
			_fit("frame", 0.59, 0.11, 0.71, 0, 0.055, 0)
			_fit("steel", 0.19, 0.53, 0.31, 0, 0.37, 0)
			var pitch := Vector3(0.54, 0, 0)
			var center := _at(0, 0.615, 0)
			var surface := Basis.from_euler(pitch)
			_box("steel", Vector3(2.8, 0.12, 2.14), center, pitch)
			for i: int in 4:
				for j: int in 3:
					var pos := center + surface * Vector3((i - 1.5) * 0.678, 0.057, (j - 1) * 0.68)
					_box("solar", Vector3(0.653, 0.045, 0.65), pos, pitch)
			_solid(_size * Vector3(0.59, 0.6, 0.7), _at(0, 0.3, 0))
			var slab := BoxShape3D.new()
			slab.size = Vector3(2.8, 0.15, 2.14)
			_shapes.append({"shape":slab, "pos":center, "basis":surface})
		"rift_generator":
			_round_hit(1.08)
			_disc("frame", 0.5, 0.19, 0.095, 0.82)
			_ring("steel", 1.02, 0.2, 0.13)
			_disc("violet", 0.29, 0.075, 0.21)
			_ring("frame", 1.075, 0.58, 0.175, true)
			_ring("violet", 0.89, 0.58, 0.055, true)
			_ring("steel", 0.78, 0.58, 0.064)
			_mesh("cyan", HqAssetKit.make_blade_mesh(1.1, 0.58, 0.58), _at(0, 0.58, 0))
		"battery_bank", "emergency_reserve":
			var bank := kind == "battery_bank"
			var accent := "cyan" if bank else "amber"
			_fit("frame", 1, 0.16, 1, 0, 0.08, 0)
			_fit("steel" if bank else "brass", 1, 0.16, 1, 0, 0.92, 0)
			_fit("frame", 0.92, 0.71, 0.42, 0, 0.5, -0.25)
			var count := 4 if bank else 2
			for i: int in count:
				var x := (i + 0.5) / count - 0.5
				_fit("steel" if bank else "ceramic", 0.88/count, 0.78, 0.52, x, 0.5, 0.19)
				_fit("frame", 0.47/count, 0.53, 0.07, x, 0.5, 0.445)
				_fit(accent, 0.2/count, 0.42, 0.04, x, 0.5, 0.475)
		_:
			_fit("frame", 1, 0.13, 1, 0, 0.065, 0)
			_fit("steel", 0.52, 0.5, 0.48, 0, 0.34, -0.1)
			_fit("frame", 0.94, 0.51, 0.74, 0, 0.735, -0.09)
			if kind == "power_switch":
				for side: float in SIDES:
					_fit("brass", 0.09, 0.26, 0.12, side * 0.189, 0.747, 0.31, Vector3(0.58, 0, 0))
				_fit("indicator", 0.63, 0.078, 0.115, 0, 0.848, 0.44)
			elif kind == "power_monitor":
				_fit("solar", 0.83, 0.36, 0.11, 0, 0.75, 0.298)
				for i: int in 5:
					var h := 0.08 + 0.04 * ((i * 3) % 5)
					_fit("cyan", 0.086, h, 0.04, (i - 2) * 0.14, 0.61 + h * 0.5, 0.36)
			else:
				for side: float in SIDES:
					for y: float in [0.64, 0.83]:
						var jack := _at(side * 0.21, y, 0.34)
						_mesh("brass", HqAssetKit.make_nozzle_mesh(0.105, 0.175, 8), jack, Vector3.RIGHT * PI * 0.5)
						_box("cyan", Vector3(0.064, 0.064, 0.035), jack + Vector3.BACK * 0.09)


func _station(kind: String) -> void:
	match kind:
		"loot_crate_storage":
			_fit("frame", 0.94, 0.98, 0.93, 0, 0.49, 0)
			_fit("steel", 1, 0.21, 1, 0, 0.895, 0)
			for side: float in SIDES:
				_fit("steel", 0.09, 0.89, 1, side * 0.385, 0.445, 0)
				_fit("brass", 0.09, 0.25, 1.01, side * 0.24, 0.77, 0)
			_fit("cyan", 0.21, 0.035, 0.07, 0, 0.69, 0.46)
		"campfire":
			_round_hit(0.75)
			_disc("frame", 0.37, 0.37, 0.185, 1.28)
			_ring("steel", 0.8, 0.39, 0.12)
			_disc("amber", 0.406, 0.15, 0.44)
			for i: int in 6:
				var spin := TAU * i / 6.0
				var pos := _at(0, 0.68, 0) + Vector3.BACK.rotated(Vector3.UP, spin) * 0.24
				_mesh("amber", HqAssetKit.make_blade_mesh(0.52, 0.22, 0.26), pos, Vector3(-0.6, spin, 0))
		"blast_furnace":
			_round_hit(1.01)
			_disc("frame", 0.5, 0.65, 0.325, 0.97)
			_disc("steel", 0.49, 0.23, 0.75, 0.56)
			_disc("frame", 0.27, 0.14, 0.93)
			_ring("amber", 0.54, 0.986, 0.06)
			_fit("brass", 0.51, 0.39, 0.12, 0, 0.34, 0.425)
			_fit("amber", 0.425, 0.29, 0.07, 0, 0.34, 0.46)
			for i: int in range(-2, 3):
				_fit("frame", 0.032, 0.32, 0.065, i * 0.083, 0.34, 0.48)
		"anvil_reforger":
			_disc("frame", 0.49, 0.46, 0.23, 0.72)
			_disc("brass", 0.42, 0.055, 0.45)
			_fit("steel", 0.58, 0.12, 0.71, 0, 0.52, 0)
			_fit("frame", 0.31, 0.25, 0.56, 0, 0.69, 0)
			_fit("steel", 0.74, 0.24, 0.63, -0.13, 0.88, 0)
			_mesh("steel", HqAssetKit.make_nozzle_mesh(0.174, 0.55, 10), _at(0.345, 0.85, 0), Vector3(0, 0, -PI*0.5))
		"arcane_table":
			_round_hit(0.82)
			_disc("frame", 0.48, 0.66, 0.33, 0.51)
			_disc("violet", 0.28, 0.1, 0.665)
			_disc("frame", 0.29, 0.26, 0.845, 1.72)
			_ring("violet", 0.68, 0.967, 0.082)
			_ring("brass", 0.465, 0.97, 0.043)
		_:
			_bench_station(kind)


func _bench_station(kind: String) -> void:
	var level := 0.81 if kind == "workbench" else 0.59
	for side: float in SIDES:
		_fit("frame", 0.19, level, 0.87, side * 0.368, level * 0.5, 0)
		_fit("steel", 0.204, 0.1, 0.9, side * 0.368, 0.055, 0)
	_fit("steel", 1, 0.105, 1, 0, level - 0.0525, 0)
	_fit("brass", 0.39, 0.035, 0.038, 0, level - 0.047, 0.49)
	_solid(_size * Vector3(1, level, 1), _at(0, level * 0.5, 0))
	match kind:
		"workbench":
			_fit("walnut", 0.95, 0.048, 0.92, 0, 0.832, 0)
			_fit("frame", 0.24, 0.12, 0.32, 0.28, 0.89, 0.22)
			for x: float in [0.19, 0.36]:
				_fit("brass", 0.052, 0.1, 0.31, x, 0.95, 0.22)
			_fit("leather", 0.46, 0.032, 0.6, -0.16, 0.859, 0.02)
		"loom_tailor":
			for side: float in SIDES:
				_fit("frame", 0.064, 0.43, 0.15, side * 0.4, 0.785, -0.23)
			_fit("brass", 0.87, 0.052, 0.12, 0, 0.95, -0.23)
			for i: int in range(-4, 5):
				_fit("leather" if abs(i) != 3 else "ceramic", 0.068, 0.35, 0.045, i*0.073, 0.774, -0.221, Vector3(-0.24, 0, 0))
		"electronics_bench":
			_fit("frame", 0.85, 0.415, 0.13, 0, 0.785, -0.365)
			_fit("solar", 0.77, 0.31, 0.045, 0, 0.795, -0.3)
			for i: int in range(3):
				_fit("cyan", 0.36 - i * 0.07, 0.019, 0.018, -0.144 - i*0.035, 0.87-i*0.075, -0.269)
			_fit("frame", 0.47, 0.055, 0.35, -0.07, 0.618, 0.18)
			_fit("cyan", 0.38, 0.022, 0.23, -0.07, 0.646, 0.18)
		"brewing_lab":
			for i: int in 3:
				var height := 0.64 - i * 0.115
				var pos := _at((i-1) * 0.265, level, 0) + Vector3.UP * height * 0.5
				_mesh("violet" if i == 1 else "mint", HqAssetKit.make_flask_mesh(0.195, height), pos)
	if kind in ["loom_tailor", "electronics_bench"]:
		_solid(_size * Vector3(0.84, 1-level, 0.14), _at(0, (1+level)*0.5, -0.29))


func _defense(kind: String) -> void:
	if kind == "laser_tripwire":
		for side: float in SIDES:
			var post := _size * Vector3(0.09, 1, 1)
			var pos := _at(side * 0.455, 0.5, 0)
			_box("frame", post, pos)
			_solid(post, pos)
			_fit("steel", 0.095, 0.19, 1, side * 0.451, 0.895, 0)
		_fit("amber", 0.83, 0.052, 0.064, 0, 0.655, 0)
		return
	_round_hit(_half.x * 0.93)
	if kind == "teleporter":
		_disc("frame", 0.5, 0.81, 0.405, 0.91)
		_ring("indicator", 0.96, 0.875, 0.1)
		_disc("field", 0.37, 0.062, 0.842)
		return
	_disc("frame", 0.5, 0.23, 0.115, 0.77)
	_disc("indicator", 0.38, 0.04, 0.25)
	_mesh("steel", HqAssetKit.make_nozzle_mesh(_size.x * 0.33, _size.y * 0.4, 14), _at(0, 0.47, 0))
	match kind:
		"turret", "cryo_turret":
			var cryo := kind == "cryo_turret"
			var accent := "cyan" if cryo else "amber"
			_fit("ceramic" if cryo else "frame", 0.76, 0.39, 0.62, 0, 0.795, 0.115)
			for side: float in SIDES:
				_fit(accent, 0.046, 0.41, 0.642, side * 0.292, 0.795, 0.115)
				_mesh("steel", HqAssetKit.make_barrel_mesh(0.76, 0.095, 10), _at(side * 0.148, 0.794, -0.26), Vector3.RIGHT * PI * 0.5)
		"healing_beacon":
			_disc("ceramic", 0.365, 0.4, 0.79)
			_fit("mint", 0.51, 0.093, 0.68, 0, 0.8, 0)
			_fit("mint", 0.147, 0.296, 0.76, 0, 0.8, 0)
		"shield_gen":
			_disc("field", 0.41, 0.266, 0.804, 0.39)
			_ring("cyan", 0.78, 0.674, 0.105)
			_ring("steel", 0.51, 0.847, 0.072)
			_disc("frame", 0.18, 0.086, 0.957, 0.78)
