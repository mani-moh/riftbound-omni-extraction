class_name ContraptionKit
extends RefCounted
## Builds detailed multi-part 3D ground/aerial contraption meshes and SpotLight3D headlights
## with animated sub-part metadata (wheels, thruster flames, rotary drills, turrets, batteries).


static func rebuild_contraption_visuals(root: Node3D, parts: Array) -> SpotLight3D:
	for c: Node in root.get_children():
		if c.name == "CollisionShape3D":
			continue
		c.queue_free()

	var wheels: Array[Node3D] = []
	var thruster_flames: Array[Node3D] = []
	var drills: Array[Node3D] = []
	var turrets: Array[Node3D] = []
	var batteries: Array[MeshInstance3D] = []

	var default_hull_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#64748b"), 0.34, 0.58)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#263447"), 0.44, 0.65)
	var default_trim_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#94a3b8"), 0.28, 0.68)
	var tire_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("concrete", Color("#1e293b"), 0.85, 0.12)
	var cyan_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#22d3ee"), 0.12, 0.2, Color("#22d3ee"), 1.65)
	var amber_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#f59e0b"), 0.32, 0.6, Color("#f59e0b"), 0.35)
	var flame_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#fb923c"), 0.08, 0.0, Color("#f97316"), 2.4)
	var balloon_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color("#38bdf8"), 0.3, 0.15, Color("#0ea5e9"), 0.45)

	var theme_mat_cache: Dictionary = {}
	var theme_trim_cache: Dictionary = {}

	for entry: Variant in parts:
		if not (entry is Dictionary):
			continue
		var ptype: String = str(entry.get("type", "dynamic_chassis"))
		var ptheme: String = str(entry.get("theme", ""))
		var hull_mat: StandardMaterial3D = default_hull_mat
		var trim_mat: StandardMaterial3D = default_trim_mat
		if not ptheme.is_empty():
			if not theme_mat_cache.has(ptheme):
				var tspec: Dictionary = Registry.get_build_theme(ptheme)
				var tcol: Color = Color.html(str(tspec.get("color", "#64748b")))
				var emiss: float = 0.55 if ptheme in ["Neon", "Crystal"] else (0.18 if ptheme == "Clockwork" else 0.0)
				var preset: String = ArchitecturalKit._theme_to_preset(ptheme)
				theme_mat_cache[ptheme] = ArchitecturalKit.make_pbr_mat(preset, tcol, 0.32, 0.56, tcol, emiss)
				theme_trim_cache[ptheme] = ArchitecturalKit.make_pbr_mat("brushed_metal", tcol.lightened(0.22), 0.26, 0.72, tcol, emiss * 0.8)
			hull_mat = theme_mat_cache[ptheme]
			trim_mat = theme_trim_cache[ptheme]
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, Registry.BUILD_PIECES["dynamic_chassis"])
		var size: Vector3 = spec.get("size", Vector3(1.2, 0.8, 1.2))
		var off_raw: Variant = entry.get("offset", Vector3.ZERO)
		var off: Vector3 = Vector3.ZERO
		if off_raw is Vector3:
			off = off_raw
		elif off_raw is Array and off_raw.size() >= 3:
			off = Vector3(float(off_raw[0]), float(off_raw[1]), float(off_raw[2]))

		var pivot: Node3D = Node3D.new()
		pivot.position = off
		root.add_child(pivot)

		match ptype:
			"dynamic_chassis":
				_add_box(pivot, size, Vector3.ZERO, hull_mat)
				_add_box(pivot, Vector3(size.x + 0.12, 0.14, size.z + 0.12), Vector3(0.0, size.y * 0.45, 0.0), dark_mat)
				_add_box(pivot, Vector3(size.x * 0.82, 0.1, size.z * 0.88), Vector3(0.0, size.y * 0.55, 0.0), trim_mat)
				# Headlight housings on chassis front (-Z is forward in Godot CharacterBody3D)
				_add_box(pivot, Vector3(0.36, 0.22, 0.16), Vector3(-0.95, 0.22, -size.z * 0.5), cyan_mat)
				_add_box(pivot, Vector3(0.36, 0.22, 0.16), Vector3(0.95, 0.22, -size.z * 0.5), cyan_mat)

			"power_wheel":
				var spin_hub: Node3D = Node3D.new()
				pivot.add_child(spin_hub)
				_add_cyl(spin_hub, 0.46, 0.46, 0.36, Vector3.ZERO, tire_mat, 14, Vector3(0.0, 0.0, 90.0))
				_add_cyl(spin_hub, 0.26, 0.26, 0.40, Vector3.ZERO, trim_mat, 10, Vector3(0.0, 0.0, 90.0))
				_add_box(spin_hub, Vector3(0.42, 0.62, 0.10), Vector3.ZERO, cyan_mat)
				_add_box(spin_hub, Vector3(0.42, 0.10, 0.62), Vector3.ZERO, dark_mat)
				wheels.append(spin_hub)

			"rocket_thruster":
				_add_cyl(pivot, 0.28, 0.36, 1.15, Vector3.ZERO, dark_mat, 12, Vector3(90.0, 0.0, 0.0))
				_add_cyl(pivot, 0.34, 0.34, 0.24, Vector3(0.0, 0.0, 0.35), amber_mat, 12, Vector3(90.0, 0.0, 0.0))
				var flame_pivot: Node3D = Node3D.new()
				flame_pivot.position = Vector3(0.0, 0.0, 0.62)
				pivot.add_child(flame_pivot)
				_add_cyl(flame_pivot, 0.02, 0.28, 1.15, Vector3(0.0, 0.0, 0.58), flame_mat, 10, Vector3(90.0, 0.0, 0.0))
				flame_pivot.scale = Vector3(0.55, 0.55, 0.35)
				thruster_flames.append(flame_pivot)

			"rift_battery":
				_add_box(pivot, size, Vector3.ZERO, dark_mat)
				var core: MeshInstance3D = _add_box(pivot, Vector3(size.x * 0.72, size.y * 0.62, size.z * 1.06), Vector3.ZERO, cyan_mat)
				batteries.append(core)

			"ram_bumper":
				_add_box(pivot, size, Vector3.ZERO, amber_mat)
				_add_box(pivot, Vector3(size.x * 1.06, size.y * 0.65, 0.42), Vector3(0.0, -0.1, -0.35), dark_mat, Vector3(24.0, 0.0, 0.0))
				for sx: float in [-1.1, 0.0, 1.1]:
					_add_cyl(pivot, 0.03, 0.16, 0.65, Vector3(sx, 0.0, -0.58), trim_mat, 6, Vector3(-90.0, 0.0, 0.0))

			"lift_balloon":
				var sph: MeshInstance3D = MeshInstance3D.new()
				var sm: SphereMesh = SphereMesh.new()
				sm.radius = 1.32
				sm.height = 2.35
				sm.radial_segments = 16
				sm.rings = 10
				sph.mesh = sm
				sph.material_override = balloon_mat
				pivot.add_child(sph)
				var ring: MeshInstance3D = MeshInstance3D.new()
				var tm: TorusMesh = TorusMesh.new()
				tm.inner_radius = 1.24
				tm.outer_radius = 1.38
				ring.mesh = tm
				ring.material_override = amber_mat
				pivot.add_child(ring)
				# Tether struts down to chassis
				for sx: float in [-0.45, 0.45]:
					_add_cyl(pivot, 0.04, 0.04, 1.8, Vector3(sx, -1.45, 0.0), dark_mat, 6)

			"glider_wing":
				_add_box(pivot, size, Vector3.ZERO, trim_mat)
				_add_box(pivot, Vector3(size.x * 0.96, 0.08, size.z * 0.42), Vector3(0.0, 0.05, 0.25), dark_mat)
				var tip_x: float = (size.x * 0.5) if off.x >= 0.0 else (-size.x * 0.5)
				_add_box(pivot, Vector3(0.14, 0.48, size.z * 0.85), Vector3(tip_x, 0.18, 0.0), cyan_mat)

			"mining_drill":
				_add_box(pivot, Vector3(0.92, 0.86, 0.72), Vector3(0.0, 0.0, 0.32), dark_mat)
				var drill_spin: Node3D = Node3D.new()
				drill_spin.position = Vector3(0.0, 0.0, -0.35)
				pivot.add_child(drill_spin)
				_add_cyl(drill_spin, 0.04, 0.48, 1.45, Vector3(0.0, 0.0, -0.65), trim_mat, 8, Vector3(-90.0, 0.0, 0.0))
				_add_box(drill_spin, Vector3(0.76, 0.12, 0.95), Vector3(0.0, 0.0, -0.45), amber_mat, Vector3(0.0, 0.0, 45.0))
				_add_box(drill_spin, Vector3(0.12, 0.76, 0.95), Vector3(0.0, 0.0, -0.45), cyan_mat, Vector3(0.0, 0.0, 45.0))
				drills.append(drill_spin)

			"vehicle_turret":
				_add_cyl(pivot, 0.44, 0.52, 0.48, Vector3(0.0, -0.1, 0.0), dark_mat, 10)
				var turret_head: Node3D = Node3D.new()
				turret_head.position = Vector3(0.0, 0.22, 0.0)
				pivot.add_child(turret_head)
				_add_box(turret_head, Vector3(0.72, 0.46, 0.82), Vector3.ZERO, hull_mat)
				_add_cyl(turret_head, 0.08, 0.1, 1.15, Vector3(-0.2, 0.04, -0.78), trim_mat, 8, Vector3(90.0, 0.0, 0.0))
				_add_cyl(turret_head, 0.08, 0.1, 1.15, Vector3(0.2, 0.04, -0.78), trim_mat, 8, Vector3(90.0, 0.0, 0.0))
				_add_cyl(turret_head, 0.11, 0.11, 0.16, Vector3(-0.2, 0.04, -1.35), cyan_mat, 8, Vector3(90.0, 0.0, 0.0))
				_add_cyl(turret_head, 0.11, 0.11, 0.16, Vector3(0.2, 0.04, -1.35), cyan_mat, 8, Vector3(90.0, 0.0, 0.0))
				turrets.append(turret_head)

			"driver_seat":
				_add_box(pivot, Vector3(0.88, 0.22, 0.92), Vector3(0.0, -0.35, 0.0), dark_mat)
				_add_box(pivot, Vector3(0.84, 0.96, 0.20), Vector3(0.0, 0.12, 0.36), hull_mat, Vector3(-12.0, 0.0, 0.0))
				_add_box(pivot, Vector3(0.68, 0.34, 0.10), Vector3(0.0, 0.24, -0.45), cyan_mat, Vector3(-28.0, 0.0, 0.0))

			"cargo_pod":
				_add_box(pivot, size, Vector3.ZERO, hull_mat)
				_add_box(pivot, Vector3(size.x + 0.08, 0.18, size.z + 0.08), Vector3(0.0, 0.0, 0.0), amber_mat)

			"solar_panel":
				_add_box(pivot, Vector3(size.x, 0.14, size.z), Vector3(0.0, 0.2, 0.0), cyan_mat, Vector3(12.0, 0.0, 0.0))
				_add_cyl(pivot, 0.12, 0.16, 0.5, Vector3(0.0, -0.1, 0.0), dark_mat, 8)

			"shield_gen":
				_add_cyl(pivot, 0.45, 0.65, 1.1, Vector3.ZERO, dark_mat, 10)
				_add_cyl(pivot, 0.26, 0.26, 0.55, Vector3(0.0, 0.65, 0.0), cyan_mat, 10)

			_:
				_add_box(pivot, size, Vector3.ZERO, hull_mat)

	root.set_meta("wheels", wheels)
	root.set_meta("thruster_flames", thruster_flames)
	root.set_meta("drills", drills)
	root.set_meta("turrets", turrets)
	root.set_meta("batteries", batteries)

	var headlight: SpotLight3D = SpotLight3D.new()
	headlight.name = "Headlight"
	headlight.position = Vector3(0.0, 1.15, -2.25)
	headlight.light_color = Color("#e0f2fe")
	headlight.light_energy = 1.4
	headlight.spot_range = 36.0
	headlight.spot_angle = 40.0
	headlight.visible = false
	root.add_child(headlight)
	return headlight


static func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	p.add_child(mi)
	return mi


static func _add_cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	p.add_child(mi)
	return mi
