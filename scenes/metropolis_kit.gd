class_name MetropolisKit
extends RefCounted
## Builds tactical cover barricades and low-profile sci-fi structures snapped to the 3D terrain heightmap.


static func build_urban_props(parent: Node3D, accent: Color, seed_val: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var concrete: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("concrete", Color("#475569"), 0.82, 0.12, Color.BLACK, 0.0, 0.45)
	var metal: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#283446"), 0.38, 0.72, Color.BLACK, 0.0, 0.5)
	var trim: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", accent, 0.22, 0.35, accent, 0.95)

	var sites := SectorLayout.sites(BiomeKits._active_biome_id)
	for i: int in range(18):
		var ang: float = float(i) * (TAU / 18.0)
		var r: float = rng.randf_range(26.0, 115.0)
		var wx: float = cos(ang) * r
		var wz: float = sin(ang) * r
		if SectorLayout.reserved(Vector2(wx,wz),sites,12.0):
			continue
		var wy: float = BiomeKits.get_terrain_height(wx, wz)

		var body: StaticBody3D = StaticBody3D.new()
		var sz: Vector3 = Vector3(rng.randf_range(4.0, 8.5), rng.randf_range(2.0, 5.0), rng.randf_range(1.6, 2.8))
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = concrete if i % 3 != 0 else metal
		body.add_child(mi)

		# Beveled top cap + glowing accent strip
		var cap: MeshInstance3D = MeshInstance3D.new()
		var cbm: BoxMesh = BoxMesh.new()
		cbm.size = Vector3(sz.x + 0.18, 0.24, sz.z + 0.18)
		cap.mesh = cbm
		cap.position = Vector3(0.0, sz.y * 0.5 + 0.1, 0.0)
		cap.material_override = metal
		body.add_child(cap)

		if i % 2 == 0:
			var strip: MeshInstance3D = MeshInstance3D.new()
			var sbm: BoxMesh = BoxMesh.new()
			sbm.size = Vector3(sz.x * 0.78, 0.16, sz.z + 0.08)
			strip.mesh = sbm
			strip.position = Vector3(0.0, sz.y * 0.25, 0.0)
			strip.material_override = trim
			body.add_child(strip)

		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: BoxShape3D = BoxShape3D.new()
		sh.size = sz
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(wx, wy + sz.y * 0.5 - 0.15, wz)
		body.rotation_degrees.y = rng.randf_range(0.0, 180.0)
		parent.add_child(body)
