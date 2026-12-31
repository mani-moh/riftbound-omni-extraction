class_name BiomeKits
extends RefCounted
## Real 3D heightmap ArrayMesh + HeightMapShape3D terrain with FastNoiseLite,
## exact get_terrain_height(x, z) ground snapping, and distinct multi-part landmarks for all 12 biomes.

const TERRAIN_RES: int = 112
const TERRAIN_SPAN: float = 1520.0 # Matches Registry.MAP_HALF * 2.0

static var _active_biome_id: String = ""
static var _height_grid: PackedFloat32Array = PackedFloat32Array()
static var _noise_main: FastNoiseLite = null
static var _noise_detail: FastNoiseLite = null
static var _terrain_style: Dictionary = {}

static var _clearings: Array[Dictionary] = []

const BIOME_TERRAIN_PROFILES: Dictionary = {
	"shattered_metropolis": {"amp": 7.5, "freq": 0.0055, "ridge": false, "crater": false, "preset": "concrete", "grid": 0.07},
	"neon_undercity": {"amp": 5.5, "freq": 0.0065, "ridge": false, "crater": false, "preset": "metal", "grid": 0.11},
	"verdant_canopy": {"amp": 12.5, "freq": 0.006, "ridge": false, "crater": false, "preset": "rock", "grid": 0.03},
	"sunken_coral_atoll": {"amp": 8.5, "freq": 0.007, "ridge": false, "crater": false, "preset": "sand", "grid": 0.03, "water_y": -0.35, "water_col": "#0ea5e9"},
	"cinder_spire_caldera": {"amp": 16.0, "freq": 0.0065, "ridge": true, "crater": true, "preset": "obsidian", "grid": 0.04, "water_y": -0.65, "water_col": "#f97316", "water_em": 1.6},
	"glacier_drift_station": {"amp": 13.5, "freq": 0.0055, "ridge": true, "crater": false, "preset": "snow", "grid": 0.05},
	"rustbelt_badlands": {"amp": 15.0, "freq": 0.006, "ridge": true, "crater": false, "preset": "rock", "grid": 0.035},
	"gilded_sand_sea": {"amp": 11.0, "freq": 0.005, "ridge": false, "crater": false, "preset": "sand", "grid": 0.03},
	"astral_monolith": {"amp": 14.0, "freq": 0.0065, "ridge": false, "crater": true, "preset": "obsidian", "grid": 0.09},
	"whispering_mire": {"amp": 6.8, "freq": 0.0075, "ridge": false, "crater": false, "preset": "rock", "grid": 0.04, "water_y": -0.45, "water_col": "#65a30d", "water_em": 0.55},
	"clockwork_citadel": {"amp": 9.5, "freq": 0.0058, "ridge": true, "crater": false, "preset": "metal", "grid": 0.08},
	"zero_rift": {"amp": 17.0, "freq": 0.007, "ridge": true, "crater": true, "preset": "crystal", "grid": 0.12},
	"the_zero_rift": {"amp": 17.0, "freq": 0.007, "ridge": true, "crater": true, "preset": "crystal", "grid": 0.12},
}


static func clear_active_terrain() -> void:
	_active_biome_id = ""
	_height_grid = PackedFloat32Array()


static func get_terrain_height(x: float, z: float) -> float:
	if _height_grid.is_empty():
		return 0.0
	var verts_per_side: int = TERRAIN_RES + 1
	var half: float = TERRAIN_SPAN * 0.5
	var cell: float = TERRAIN_SPAN / float(TERRAIN_RES)
	var fx: float = clampf((x + half) / cell, 0.0, float(TERRAIN_RES) - 0.001)
	var fz: float = clampf((z + half) / cell, 0.0, float(TERRAIN_RES) - 0.001)
	var x0: int = int(floor(fx))
	var z0: int = int(floor(fz))
	var x1: int = mini(x0 + 1, TERRAIN_RES)
	var z1: int = mini(z0 + 1, TERRAIN_RES)
	var tx: float = fx - float(x0)
	var tz: float = fz - float(z0)
	var h00: float = _height_grid[z0 * verts_per_side + x0]
	var h10: float = _height_grid[z0 * verts_per_side + x1]
	var h01: float = _height_grid[z1 * verts_per_side + x0]
	var h11: float = _height_grid[z1 * verts_per_side + x1]
	var hx0: float = lerpf(h00, h10, tx)
	var hx1: float = lerpf(h01, h11, tx)
	return lerpf(hx0, hx1, tz)


static func _sample_raw_height(x: float, z: float) -> float:
	var amp: float = float(_terrain_style.get("amp", 10.0))
	var n1: float = _noise_main.get_noise_2d(x, z)
	var n2: float = _noise_detail.get_noise_2d(x, z) * 0.28
	var h: float = (n1 + n2) * amp
	if bool(_terrain_style.get("ridge", false)):
		h = (1.0 - absf(n1)) * amp * 0.85 - amp * 0.28 + n2 * amp * 0.45
	if bool(_terrain_style.get("crater", false)):
		var d: float = Vector2(x, z).length()
		var ring: float = exp(-pow((d - 165.0) / 48.0, 2.0)) * amp * 0.75
		h += ring
	# Gentle perimeter elevation rise near outer edges
	var edge_d: float = maxf(absf(x), absf(z))
	if edge_d > 380.0:
		h += smoothstep(380.0, 720.0, edge_d) * 18.0

	# Smoothly flatten clearings for spawn, boss arena, extraction pads, and POIs
	var mask: float = 1.0
	var p2: Vector2 = Vector2(x, z)
	for cl: Dictionary in _clearings:
		var cpos: Vector2 = cl["pos"]
		var d2: float = p2.distance_to(cpos)
		var inner_r: float = float(cl["inner"])
		var outer_r: float = float(cl["outer"])
		if d2 < outer_r:
			var t: float = clampf((d2 - inner_r) / maxf(0.01, outer_r - inner_r), 0.0, 1.0)
			var smooth_t: float = t * t * (3.0 - 2.0 * t)
			mask = minf(mask, smooth_t)
	return h * mask


static func build_biome_terrain(parent: Node3D, biome: Dictionary) -> void:
	var bid: String = str(biome.get("id", "shattered_metropolis"))
	_active_biome_id = bid
	_clearings = [{"pos":Vector2.ZERO,"inner":18.0,"outer":34.0},{"pos":SectorLayout.ARENA,"inner":22.0,"outer":38.0}]
	for site: Vector2 in SectorLayout.sites(bid):
		var pad := site in SectorLayout.EXITS.values() or site == SectorLayout.BREAKER
		_clearings.append({"pos":site,"inner":24.0 if pad else 14.0,"outer":38.0 if pad else 25.0})
	_terrain_style = BIOME_TERRAIN_PROFILES.get(bid, BIOME_TERRAIN_PROFILES["shattered_metropolis"])
	var seed_val: int = bid.hash() & 0x7fffffff

	_noise_main = FastNoiseLite.new()
	_noise_main.seed = seed_val
	_noise_main.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_main.frequency = float(_terrain_style.get("freq", 0.006))
	_noise_main.fractal_octaves = 4
	_noise_main.fractal_type = FastNoiseLite.FRACTAL_FBM

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = seed_val + 733
	_noise_detail.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_detail.frequency = 0.022
	_noise_detail.fractal_octaves = 2

	var ground_col: Color = Color.html(str(biome.get("ground_color", "#3d4654")))
	var accent_col: Color = Color.html(str(biome.get("accent_color", "#38bdf8")))
	var rock_col: Color = ground_col.darkened(0.32)

	var verts_per_side: int = TERRAIN_RES + 1
	var half: float = TERRAIN_SPAN * 0.5
	var cell: float = TERRAIN_SPAN / float(TERRAIN_RES)

	_height_grid = PackedFloat32Array()
	_height_grid.resize(verts_per_side * verts_per_side)
	for gz: int in range(verts_per_side):
		var wz: float = -half + float(gz) * cell
		for gx: int in range(verts_per_side):
			var wx: float = -half + float(gx) * cell
			_height_grid[gz * verts_per_side + gx] = _sample_raw_height(wx, wz)

	# Build ArrayMesh directly with smooth central-difference normals
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var vcount: int = verts_per_side * verts_per_side
	verts.resize(vcount)
	normals.resize(vcount)
	uvs.resize(vcount)

	for gz: int in range(verts_per_side):
		var wz: float = -half + float(gz) * cell
		for gx: int in range(verts_per_side):
			var wx: float = -half + float(gx) * cell
			var idx: int = gz * verts_per_side + gx
			var h: float = _height_grid[idx]
			verts[idx] = Vector3(wx, h, wz)
			uvs[idx] = Vector2(float(gx) / float(TERRAIN_RES), float(gz) / float(TERRAIN_RES))
			var hl: float = _height_grid[gz * verts_per_side + maxi(0, gx - 1)]
			var hr: float = _height_grid[gz * verts_per_side + mini(TERRAIN_RES, gx + 1)]
			var hu: float = _height_grid[maxi(0, gz - 1) * verts_per_side + gx]
			var hd: float = _height_grid[mini(TERRAIN_RES, gz + 1) * verts_per_side + gx]
			normals[idx] = Vector3(hl - hr, 2.0 * cell, hu - hd).normalized()

	indices.resize(TERRAIN_RES * TERRAIN_RES * 6)
	var ii: int = 0
	for gz: int in range(TERRAIN_RES):
		for gx: int in range(TERRAIN_RES):
			var a: int = gz * verts_per_side + gx
			var b: int = a + 1
			var c: int = a + verts_per_side
			var d: int = c + 1
			indices[ii] = a
			indices[ii + 1] = b
			indices[ii + 2] = c
			indices[ii + 3] = b
			indices[ii + 4] = d
			indices[ii + 5] = c
			ii += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var arr_mesh: ArrayMesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "BiomeGround"
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = arr_mesh
	mi.material_override = ArchitecturalKit.make_terrain_mat(
		ground_col,
		rock_col,
		accent_col,
		str(_terrain_style.get("preset", "rock")),
		0.075,
		float(_terrain_style.get("grid", 0.055))
	)
	floor_body.add_child(mi)

	# Exact matching HeightMapShape3D collision
	var hm_shape: HeightMapShape3D = HeightMapShape3D.new()
	hm_shape.map_width = verts_per_side
	hm_shape.map_depth = verts_per_side
	hm_shape.map_data = _height_grid
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = hm_shape
	cs.scale = Vector3(cell, 1.0, cell)
	floor_body.add_child(cs)
	parent.add_child(floor_body)

	# Optional biome liquid / lava / bog plane
	if _terrain_style.has("water_y"):
		var water_mi: MeshInstance3D = MeshInstance3D.new()
		water_mi.name = "BiomeLiquidPlane"
		var wpm: PlaneMesh = PlaneMesh.new()
		wpm.size = Vector2(TERRAIN_SPAN, TERRAIN_SPAN)
		water_mi.mesh = wpm
		water_mi.position = Vector3(0.0, float(_terrain_style["water_y"]), 0.0)
		var wcol: Color = Color.html(str(_terrain_style.get("water_col", "#0ea5e9")))
		var wem: float = float(_terrain_style.get("water_em", 0.35))
		if wem > 1.0:
			water_mi.material_override = ArchitecturalKit.make_pbr_mat("obsidian", wcol, 0.25, 0.15, wcol, wem, 0.04)
		else:
			var wmat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color(wcol.r, wcol.g, wcol.b, 0.72), 0.12, 0.25, wcol, wem, 0.05)
			wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			water_mi.material_override = wmat
		parent.add_child(water_mi)

	# Build biome-specific multi-part landmarks snapped to terrain height
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + 17
	var landmarks: Node3D = Node3D.new()
	landmarks.name = "BiomeLandmarks"
	parent.add_child(landmarks)
	_populate_biome_landmarks(landmarks, bid, ground_col, accent_col, rng)


static func _populate_biome_landmarks(landmarks: Node3D, bid: String, ground_col: Color, accent_col: Color, rng: RandomNumberGenerator) -> void:
	var stone_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("concrete", ground_col.lerp(Color("#64748b"), 0.25), 0.78, 0.14, Color.BLACK, 0.0, 0.28)
	var metal_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#566c87"), 0.34, 0.56, Color.BLACK, 0.0, 0.35)
	var rock_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("rock", ground_col.darkened(0.22), 0.88, 0.1, Color.BLACK, 0.0, 0.22)
	var wood_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("timber", Color("#784824"), 0.78, 0.05, Color.BLACK, 0.0, 0.35)
	var accent_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", accent_col, 0.16, 0.3, accent_col, 1.55, 0.5)
	var energy_mat: ShaderMaterial = ArchitecturalKit.make_energy_mat(accent_col, accent_col.lightened(0.35), 8.0, 0.7, 0.68, 1.65, 0.35)

	var sites := SectorLayout.sites(bid)
	var feature := SectorLayout.feature(bid)
	for i: int in range(36):
		var angle: float = float(i) * (TAU / 36.0) + rng.randf_range(-0.07, 0.07)
		var dist: float = rng.randf_range(44.0, 255.0)
		var wx: float = cos(angle) * dist
		var wz: float = sin(angle) * dist
		if i == 0:
			var anchor: Vector2 = feature.xz + feature.xz.normalized()*13.0
			wx = anchor.x
			wz = anchor.y
		elif SectorLayout.reserved(Vector2(wx,wz),sites,16.0):
			continue
		var wy: float = get_terrain_height(wx, wz)
		var root: StaticBody3D = StaticBody3D.new()
		root.position = Vector3(wx, wy, wz)
		root.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		landmarks.add_child(root)
		if i == 0:
			root.name = "RegionalLandmark"
			var signpost := Label3D.new()
			signpost.text = feature.name
			signpost.position.y = 7.5
			signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			signpost.font_size = 72
			signpost.outline_size = 10
			root.add_child(signpost)

		match bid:
			"shattered_metropolis":
				if i % 3 == 0:
					_build_subway_arch(root, stone_mat, accent_mat)
				else:
					_build_broken_skyscraper(root, rng, stone_mat, metal_mat, accent_mat)
			"neon_undercity":
				if i % 2 == 0:
					_build_server_rack(root, rng, metal_mat, accent_mat, ArchitecturalKit.make_pbr_mat("crystal", Color("#f43f5e"), 0.2, 0.2, Color("#f43f5e"), 1.3))
				else:
					_build_neon_billboard(root, metal_mat, energy_mat, accent_mat)
			"verdant_canopy":
				if i % 3 == 0:
					_build_temple_ruin(root, rock_mat, accent_mat)
				else:
					_build_canopy_tree(root, rng, wood_mat, ArchitecturalKit.make_pbr_mat("snow", Color("#22543d"), 0.8, 0.02, Color("#15803d"), 0.15))
			"sunken_coral_atoll":
				_build_coral_arch(root, rng, ArchitecturalKit.make_pbr_mat("rock", Color("#f472b6").lerp(accent_col, float(i % 3) * 0.4), 0.72, 0.08, accent_col, 0.35), accent_mat)
			"cinder_spire_caldera":
				_build_volcanic_spire(root, rng, ArchitecturalKit.make_pbr_mat("obsidian", Color("#271919"), 0.4, 0.35), ArchitecturalKit.make_pbr_mat("crystal", Color("#f97316"), 0.2, 0.1, Color("#fb923c"), 1.5))
			"glacier_drift_station":
				if i % 3 == 0:
					_build_arctic_dome(root, ArchitecturalKit.make_pbr_mat("metal", Color("#e2e8f0"), 0.32, 0.65), accent_mat)
				else:
					_build_iceberg(root, rng, ArchitecturalKit.make_pbr_mat("snow", Color("#bae6fd"), 0.22, 0.18, Color("#7dd3fc"), 0.25))
			"rustbelt_badlands":
				if i % 2 == 0:
					_build_oil_derrick(root, ArchitecturalKit.make_pbr_mat("metal", Color("#7c3f21"), 0.65, 0.68), accent_mat)
				else:
					_build_highway_pier(root, stone_mat, accent_mat)
			"gilded_sand_sea":
				var sand_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("sand", Color("#c99d55"), 0.86, 0.06)
				var gold_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#fbbf24"), 0.22, 0.88, Color("#f59e0b"), 0.35)
				if i % 2 == 0:
					_build_pyramid(root, rng, sand_mat, gold_mat)
				else:
					_build_obelisk(root, sand_mat, gold_mat)
			"astral_monolith":
				_build_floating_monolith(root, rng, ArchitecturalKit.make_pbr_mat("obsidian", Color("#24153d"), 0.22, 0.55), energy_mat, accent_mat)
			"whispering_mire":
				if i % 3 == 0:
					_build_stilt_ruin(root, wood_mat, accent_mat)
				else:
					_build_giant_mushroom(root, rng, wood_mat, ArchitecturalKit.make_pbr_mat("crystal", Color("#84cc16"), 0.35, 0.1, Color("#a3e635"), 0.85))
			"clockwork_citadel":
				var brass_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#b4782a"), 0.32, 0.85)
				if i % 2 == 0:
					_build_brass_gear(root, rng, brass_mat, accent_mat)
				else:
					_build_airship_tower(root, brass_mat, accent_mat)
			"zero_rift", "the_zero_rift", _:
				# The Zero-Rift endgame sector: fractured floating monoliths, inverted shattered towers,
				# glowing void/crimson rift fissures, and floating debris rings
				var obs_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("obsidian", Color("#1b0929"), 0.22, 0.62, Color("#4c1d95"), 0.14)
				var crimson_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#f43f5e"), 0.14, 0.25, Color("#f43f5e"), 2.1)
				var crimson_energy: ShaderMaterial = ArchitecturalKit.make_energy_mat(Color("#be123c"), Color("#f43f5e"), 10.0, 1.4, 0.78, 2.2, 0.6)
				match i % 4:
					0:
						_build_zero_rift_monolith(root, rng, obs_mat, energy_mat, accent_mat, crimson_mat)
					1:
						_build_zero_rift_inverted_tower(root, rng, obs_mat, metal_mat, accent_mat, crimson_mat)
					2:
						_build_zero_rift_fissure(root, rng, obs_mat, crimson_energy, crimson_mat, accent_mat)
					_:
						_build_zero_rift_debris_ring(root, rng, obs_mat, energy_mat, accent_mat, crimson_mat)


static func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, add_col: bool = false) -> MeshInstance3D:
	var mi: MeshInstance3D = HqAssetKit.add_beveled_box(p, sz, pos, mat, rot_deg)
	if add_col:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: BoxShape3D = BoxShape3D.new()
		sh.size = sz
		cs.shape = sh
		cs.position = pos
		cs.rotation_degrees = rot_deg
		p.add_child(cs)
	return mi


static func _add_cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 12, rot_deg: Vector3 = Vector3.ZERO, add_col: bool = false) -> MeshInstance3D:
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
	if add_col:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: CylinderShape3D = CylinderShape3D.new()
		sh.radius = maxf(rt, rb)
		sh.height = h
		cs.shape = sh
		cs.position = pos
		p.add_child(cs)
	return mi


static func _build_broken_skyscraper(root: StaticBody3D, rng: RandomNumberGenerator, stone: Material, metal: Material, accent: Material) -> void:
	var w: float = rng.randf_range(7.0, 12.0)
	var h: float = rng.randf_range(16.0, 36.0)
	# Stepped base podium + main tower shaft + upper setback
	_add_box(root, Vector3(w * 1.18, 3.2, w * 1.18), Vector3(0.0, 1.0, 0.0), metal)
	_add_box(root, Vector3(w, h, w), Vector3(0.0, h * 0.5 - 1.0, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(w * 0.72, h * 0.32, w * 0.72), Vector3(0.0, h + h * 0.1, 0.0), stone)
	# 4 Vertical corner structural pilasters for crisp architectural silhouette
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(root, Vector3(0.95, h + 1.2, 0.95), Vector3(sx * (w * 0.5), h * 0.5 - 0.8, sz * (w * 0.5)), metal)
	# Glowing window bands + dark recessed spandrel trim
	for f: int in range(3):
		var wy: float = 4.5 + float(f) * (h * 0.27)
		_add_box(root, Vector3(w + 0.22, 0.45, w + 0.22), Vector3(0.0, wy, 0.0), accent)
		_add_box(root, Vector3(w + 0.32, 0.25, w + 0.32), Vector3(0.0, wy + 0.55, 0.0), metal)
	# Rooftop HVAC housing & twin angled antennas
	_add_box(root, Vector3(w * 0.35, 2.0, w * 0.35), Vector3(-w * 0.15, h + h * 0.26, 0.0), metal)
	_add_cyl(root, 0.12, 0.24, 7.5, Vector3(w * 0.18, h + h * 0.26 + 3.2, 0.0), metal, 6, Vector3(6.0, 0.0, 10.0))
	_add_box(root, Vector3(0.45, 0.45, 0.45), Vector3(w * 0.18, h + h * 0.26 + 7.0, 0.0), accent)


static func _build_subway_arch(root: StaticBody3D, stone: Material, accent: Material) -> void:
	_add_box(root, Vector3(2.4, 7.5, 5.5), Vector3(-4.2, 3.5, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(2.4, 7.5, 5.5), Vector3(4.2, 3.5, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(11.4, 2.0, 5.8), Vector3(0.0, 7.6, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(11.8, 0.45, 6.1), Vector3(0.0, 8.75, 0.0), stone)
	_add_box(root, Vector3(9.6, 0.42, 6.0), Vector3(0.0, 6.5, 0.0), accent)


static func _build_server_rack(root: StaticBody3D, rng: RandomNumberGenerator, metal: Material, cyan: Material, mag: Material) -> void:
	var h: float = rng.randf_range(12.0, 26.0)
	_add_box(root, Vector3(5.5, h, 3.4), Vector3(0.0, h * 0.5 - 0.5, 0.0), metal, Vector3.ZERO, true)
	for b: int in range(4):
		var by: float = 2.5 + float(b) * (h * 0.21)
		_add_box(root, Vector3(5.7, 0.35, 3.6), Vector3(0.0, by, 0.0), cyan if b % 2 == 0 else mag)


static func _build_neon_billboard(root: StaticBody3D, metal: Material, energy: Material, accent: Material) -> void:
	_add_cyl(root, 0.45, 0.65, 11.0, Vector3(-4.0, 5.2, 0.0), metal, 8, Vector3.ZERO, true)
	_add_cyl(root, 0.45, 0.65, 11.0, Vector3(4.0, 5.2, 0.0), metal, 8, Vector3.ZERO, true)
	_add_box(root, Vector3(10.5, 5.2, 0.6), Vector3(0.0, 10.5, 0.0), metal)
	_add_box(root, Vector3(9.6, 4.4, 0.72), Vector3(0.0, 10.5, 0.0), energy)
	_add_box(root, Vector3(10.8, 0.35, 0.8), Vector3(0.0, 13.2, 0.0), accent)


static func _build_canopy_tree(root: StaticBody3D, rng: RandomNumberGenerator, wood: Material, leaf: Material) -> void:
	var h: float = rng.randf_range(14.0, 26.0)
	_add_cyl(root, 1.1, 2.2, h, Vector3(0.0, h * 0.5 - 1.0, 0.0), wood, 8, Vector3.ZERO, true)
	for t: int in range(3):
		var rad: float = (9.5 - float(t) * 2.2) * rng.randf_range(0.85, 1.15)
		_add_cyl(root, rad * 0.45, rad, 3.4, Vector3(0.0, h - 2.0 + float(t) * 2.6, 0.0), leaf, 9)


static func _build_temple_ruin(root: StaticBody3D, rock: Material, accent: Material) -> void:
	_add_box(root, Vector3(11.0, 2.2, 11.0), Vector3(0.0, 0.9, 0.0), rock, Vector3.ZERO, true)
	_add_box(root, Vector3(8.2, 2.2, 8.2), Vector3(0.0, 3.0, 0.0), rock)
	var col_m: ArrayMesh = HqAssetKit.make_pillar_mesh(0.62, 5.0, 10)
	for p: Vector3 in [Vector3(-3.2, 6.2, -3.2), Vector3(3.2, 6.2, -3.2), Vector3(-3.2, 6.2, 3.2), Vector3(3.2, 6.2, 3.2)]:
		HqAssetKit.add_mesh(root, col_m, p, rock)
	_add_box(root, Vector3(8.6, 0.5, 8.6), Vector3(0.0, 4.2, 0.0), accent)


static func _build_coral_arch(root: StaticBody3D, rng: RandomNumberGenerator, coral: Material, accent: Material) -> void:
	var h: float = rng.randf_range(9.0, 17.0)
	_add_cyl(root, 1.0, 2.1, h, Vector3(-3.4, h * 0.45, 0.0), coral, 8, Vector3(0.0, 0.0, -16.0), true)
	_add_cyl(root, 1.0, 2.1, h, Vector3(3.4, h * 0.45, 0.0), coral, 8, Vector3(0.0, 0.0, 16.0), true)
	_add_cyl(root, 1.2, 1.2, 6.5, Vector3(0.0, h * 0.85, 0.0), coral, 8, Vector3(0.0, 0.0, 90.0))
	_add_cyl(root, 0.35, 0.8, 3.5, Vector3(0.0, h + 0.8, 0.0), accent, 6)


static func _build_volcanic_spire(root: StaticBody3D, rng: RandomNumberGenerator, basalt: Material, magma: Material) -> void:
	var h: float = rng.randf_range(14.0, 32.0)
	var r: float = rng.randf_range(3.5, 6.8)
	_add_cyl(root, 0.4, r, h, Vector3(0.0, h * 0.5 - 1.0, 0.0), basalt, 6, Vector3(rng.randf_range(-8.0, 8.0), 0.0, rng.randf_range(-8.0, 8.0)), true)
	_add_cyl(root, 0.55, r * 0.52, h * 0.55, Vector3(0.0, h * 0.25, 0.0), magma, 6)


static func _build_iceberg(root: StaticBody3D, rng: RandomNumberGenerator, ice: Material) -> void:
	var h: float = rng.randf_range(12.0, 28.0)
	var r: float = rng.randf_range(4.5, 9.0)
	_add_cyl(root, r * 0.35, r, h, Vector3(0.0, h * 0.45 - 1.0, 0.0), ice, 6, Vector3(rng.randf_range(-10.0, 10.0), 0.0, rng.randf_range(-10.0, 10.0)), true)
	_add_cyl(root, 0.5, r * 0.55, h * 0.7, Vector3(r * 0.55, h * 0.3, 0.0), ice, 5, Vector3(0.0, 0.0, 14.0))


static func _build_arctic_dome(root: StaticBody3D, white_metal: Material, accent: Material) -> void:
	var dome: MeshInstance3D = MeshInstance3D.new()
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 6.5
	sph.height = 6.5
	sph.is_hemisphere = true
	dome.mesh = sph
	dome.material_override = white_metal
	root.add_child(dome)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var sh: CylinderShape3D = CylinderShape3D.new()
	sh.radius = 6.2
	sh.height = 5.5
	cs.shape = sh
	cs.position = Vector3(0.0, 2.75, 0.0)
	root.add_child(cs)
	_add_box(root, Vector3(3.2, 2.8, 3.6), Vector3(0.0, 1.4, 5.8), white_metal)
	HqAssetKit.add_mesh(root, HqAssetKit.make_pillar_mesh(0.22, 6.0, 8), Vector3(0.0, 8.2, 0.0), accent)


static func _build_oil_derrick(root: StaticBody3D, rust: Material, accent: Material) -> void:
	for p: Vector3 in [Vector3(-2.6, 8.5, -2.6), Vector3(2.6, 8.5, -2.6), Vector3(-2.6, 8.5, 2.6), Vector3(2.6, 8.5, 2.6)]:
		_add_cyl(root, 0.22, 0.35, 18.0, p, rust, 6, Vector3(-p.z * 2.2, 0.0, p.x * 2.2))
	_add_box(root, Vector3(4.2, 1.2, 4.2), Vector3(0.0, 16.5, 0.0), rust, Vector3.ZERO, true)
	_add_box(root, Vector3(6.8, 0.6, 1.0), Vector3(0.0, 18.2, 0.0), accent)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var sh: BoxShape3D = BoxShape3D.new()
	sh.size = Vector3(5.6, 16.0, 5.6)
	cs.shape = sh
	cs.position = Vector3(0.0, 8.0, 0.0)
	root.add_child(cs)


static func _build_highway_pier(root: StaticBody3D, stone: Material, accent: Material) -> void:
	_add_box(root, Vector3(2.4, 11.0, 2.4), Vector3(-4.5, 5.0, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(2.4, 11.0, 2.4), Vector3(4.5, 5.0, 0.0), stone, Vector3.ZERO, true)
	_add_box(root, Vector3(14.0, 1.8, 4.8), Vector3(0.0, 10.8, 0.0), stone, Vector3(0.0, 0.0, -5.0), true)
	_add_box(root, Vector3(13.6, 0.35, 0.35), Vector3(0.0, 11.8, 2.2), accent)


static func _build_pyramid(root: StaticBody3D, rng: RandomNumberGenerator, sand: Material, gold: Material) -> void:
	var base: float = rng.randf_range(12.0, 20.0)
	for s: int in range(4):
		var w: float = base * (1.0 - float(s) * 0.22)
		_add_box(root, Vector3(w, 2.8, w), Vector3(0.0, 1.2 + float(s) * 2.7, 0.0), sand, Vector3.ZERO, s == 0)
	_add_cyl(root, 0.05, base * 0.18, 3.2, Vector3(0.0, 12.6, 0.0), gold, 4)


static func _build_obelisk(root: StaticBody3D, sand: Material, gold: Material) -> void:
	_add_box(root, Vector3(3.4, 1.6, 3.4), Vector3(0.0, 0.8, 0.0), sand, Vector3.ZERO, true)
	_add_cyl(root, 0.75, 1.35, 16.0, Vector3(0.0, 9.2, 0.0), sand, 4, Vector3.ZERO, true)
	_add_cyl(root, 0.05, 0.75, 2.2, Vector3(0.0, 18.2, 0.0), gold, 4)


static func _build_floating_monolith(root: StaticBody3D, rng: RandomNumberGenerator, obs: Material, energy: Material, accent: Material) -> void:
	var h: float = rng.randf_range(11.0, 22.0)
	_add_box(root, Vector3(3.6, h, 3.6), Vector3(0.0, h * 0.5 + 4.5, 0.0), obs, Vector3(rng.randf_range(-6.0, 6.0), 0.0, rng.randf_range(-6.0, 6.0)), true)
	HqAssetKit.add_mesh(root, HqAssetKit.make_portal_ring_mesh(3.2, 4.0, 0.55, 24), Vector3(0.0, 4.2, 0.0), energy)
	_add_cyl(root, 0.4, 1.6, 3.2, Vector3(0.0, 1.4, 0.0), accent, 6)


static func _build_giant_mushroom(root: StaticBody3D, rng: RandomNumberGenerator, stalk: Material, cap: Material) -> void:
	var h: float = rng.randf_range(9.0, 18.0)
	_add_cyl(root, 0.85, 1.4, h, Vector3(0.0, h * 0.5 - 0.5, 0.0), stalk, 8, Vector3.ZERO, true)
	var cap_mi: MeshInstance3D = MeshInstance3D.new()
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = rng.randf_range(4.2, 7.2)
	sph.height = 3.2
	sph.is_hemisphere = true
	cap_mi.mesh = sph
	cap_mi.position = Vector3(0.0, h - 0.8, 0.0)
	cap_mi.material_override = cap
	root.add_child(cap_mi)


static func _build_stilt_ruin(root: StaticBody3D, wood: Material, accent: Material) -> void:
	for p: Vector3 in [Vector3(-3.2, 3.0, -3.2), Vector3(3.2, 3.0, -3.2), Vector3(-3.2, 3.0, 3.2), Vector3(3.2, 3.0, 3.2)]:
		_add_cyl(root, 0.25, 0.3, 6.5, p, wood, 6)
	_add_box(root, Vector3(7.6, 0.55, 7.6), Vector3(0.0, 6.0, 0.0), wood, Vector3.ZERO, true)
	_add_box(root, Vector3(2.2, 2.2, 2.2), Vector3(0.0, 7.4, 0.0), accent)


static func _build_brass_gear(root: StaticBody3D, rng: RandomNumberGenerator, brass: Material, accent: Material) -> void:
	var rad: float = rng.randf_range(5.5, 10.5)
	HqAssetKit.add_mesh(root, HqAssetKit.make_portal_ring_mesh(rad * 0.72, rad, 1.1, 20), Vector3(0.0, rad * 0.75, 0.0), brass, Vector3(90.0, 0.0, 0.0))
	_add_cyl(root, rad * 0.26, rad * 0.26, 1.8, Vector3(0.0, rad * 0.75, 0.0), accent, 10, Vector3(90.0, 0.0, 0.0), true)
	for sp: int in range(4):
		var a: float = float(sp) * 45.0
		_add_box(root, Vector3(rad * 1.9, 0.75, 0.75), Vector3(0.0, rad * 0.75, 0.0), brass, Vector3(0.0, 0.0, a))


static func _build_airship_tower(root: StaticBody3D, brass: Material, accent: Material) -> void:
	HqAssetKit.add_mesh(root, HqAssetKit.make_pillar_mesh(2.8, 20.0, 10), Vector3(0.0, 9.5, 0.0), brass)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var sh: CylinderShape3D = CylinderShape3D.new()
	sh.radius = 3.2
	sh.height = 20.0
	cs.shape = sh
	cs.position = Vector3(0.0, 9.5, 0.0)
	root.add_child(cs)
	_add_cyl(root, 4.4, 2.4, 2.2, Vector3(0.0, 19.6, 0.0), brass, 10)
	_add_cyl(root, 0.35, 0.85, 5.5, Vector3(0.0, 23.0, 0.0), accent, 8)


static func _build_zero_rift_monolith(root: StaticBody3D, rng: RandomNumberGenerator, obs: Material, energy: Material, accent: Material, crimson: Material) -> void:
	# Fractured floating monolith: ground anchor + 3 staggered suspended obsidian segments with glowing void/crimson core veins
	_add_cyl(root, 1.4, 3.2, 2.6, Vector3(0.0, 1.0, 0.0), obs, 6, Vector3.ZERO, true)
	_add_box(root, Vector3(1.6, 1.6, 1.6), Vector3(0.0, 3.0, 0.0), crimson, Vector3(45.0, 45.0, 0.0))
	var seg_y: float = 6.2
	for s: int in range(3):
		var sh: float = rng.randf_range(4.2, 6.8)
		var sw: float = 3.8 - float(s) * 0.65
		var off: Vector3 = Vector3(rng.randf_range(-0.9, 0.9), seg_y + sh * 0.5, rng.randf_range(-0.9, 0.9))
		var tilt: Vector3 = Vector3(rng.randf_range(-10.0, 10.0), float(s) * 18.0, rng.randf_range(-10.0, 10.0))
		_add_box(root, Vector3(sw, sh, sw), off, obs, tilt, s == 0)
		_add_box(root, Vector3(sw * 0.35, sh + 0.5, sw + 0.25), off, crimson if s % 2 == 0 else accent, tilt)
		seg_y += sh + rng.randf_range(1.6, 2.8)
	HqAssetKit.add_mesh(root, HqAssetKit.make_portal_ring_mesh(3.6, 4.3, 0.45, 20), Vector3(0.0, 5.2, 0.0), energy, Vector3(18.0, 0.0, -14.0))


static func _build_zero_rift_inverted_tower(root: StaticBody3D, rng: RandomNumberGenerator, obs: Material, metal: Material, accent: Material, crimson: Material) -> void:
	# Inverted shattered tower hovering point-down above a fractured rubble plinth
	var h: float = rng.randf_range(16.0, 26.0)
	var w: float = rng.randf_range(6.2, 9.5)
	_add_cyl(root, 4.6, 6.4, 1.6, Vector3(0.0, 0.5, 0.0), obs, 7, Vector3.ZERO, true)
	_add_cyl(root, 0.35, 2.2, 3.2, Vector3(0.0, 2.2, 0.0), crimson, 6)
	var tilt: Vector3 = Vector3(rng.randf_range(-8.0, 8.0), 0.0, rng.randf_range(-8.0, 8.0))
	var tower_y: float = h * 0.5 + 6.5
	# Tapered upside-down spire shaft (wide at top, shattered point at bottom)
	_add_cyl(root, w * 0.58, 0.7, h, Vector3(0.0, tower_y, 0.0), obs, 6, tilt, true)
	# Suspended broken skyscraper cap at the top
	_add_box(root, Vector3(w, 4.8, w), Vector3(0.0, tower_y + h * 0.42, 0.0), metal, tilt)
	for b: int in range(3):
		var by: float = tower_y - h * 0.12 + float(b) * (h * 0.22)
		var bw: float = lerpf(w * 0.45, w * 1.04, float(b) / 2.0)
		_add_box(root, Vector3(bw, 0.48, bw), Vector3(0.0, by, 0.0), accent if b % 2 == 0 else crimson, tilt)
	# Floating shattered rubble chunks orbiting the inverted tip
	for k: int in range(4):
		var a: float = float(k) * (TAU * 0.25) + 0.4
		_add_box(root, Vector3(1.8, 1.4, 2.2), Vector3(cos(a) * 5.2, 5.0 + float(k) * 1.4, sin(a) * 5.2), obs, Vector3(25.0 * k, 35.0, 18.0))


static func _build_zero_rift_fissure(root: StaticBody3D, rng: RandomNumberGenerator, obs: Material, crimson_energy: Material, crimson: Material, accent: Material) -> void:
	# Glowing void/crimson rift fissure with jagged obsidian chasm walls and erupting energy blades
	var flen: float = rng.randf_range(12.0, 18.0)
	_add_box(root, Vector3(1.8, 0.45, flen), Vector3(0.0, 0.2, 0.0), crimson_energy)
	_add_box(root, Vector3(0.55, 6.5, flen * 0.82), Vector3(0.0, 3.2, 0.0), crimson_energy)
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(2.4, 4.6, flen * 0.92), Vector3(side * 2.5, 1.8, 0.0), obs, Vector3(0.0, 0.0, side * -18.0), true)
		_add_box(root, Vector3(1.1, 7.2, 2.6), Vector3(side * 3.1, 3.4, -flen * 0.22), obs, Vector3(12.0, 0.0, side * -24.0))
		_add_box(root, Vector3(1.1, 6.4, 2.4), Vector3(side * 2.9, 3.0, flen * 0.25), obs, Vector3(-10.0, 0.0, side * -20.0))
	for s: int in range(3):
		var sz: float = -flen * 0.30 + float(s) * (flen * 0.30)
		var sh: float = rng.randf_range(6.5, 11.5)
		_add_cyl(root, 0.12, 0.85, sh, Vector3(0.0, sh * 0.5, sz), crimson if s % 2 == 0 else accent, 5, Vector3(rng.randf_range(-10.0, 10.0), 0.0, rng.randf_range(-10.0, 10.0)))


static func _build_zero_rift_debris_ring(root: StaticBody3D, rng: RandomNumberGenerator, obs: Material, energy: Material, accent: Material, crimson: Material) -> void:
	# Floating debris ring: central rift pylon + twin tilted singularity rings + 8 orbiting fractured debris chunks
	var ring_y: float = rng.randf_range(11.0, 17.0)
	var rad: float = rng.randf_range(6.5, 9.5)
	_add_cyl(root, 0.5, 2.4, 8.5, Vector3(0.0, 4.0, 0.0), obs, 6, Vector3.ZERO, true)
	_add_box(root, Vector3(2.2, 2.2, 2.2), Vector3(0.0, ring_y, 0.0), crimson, Vector3(45.0, 45.0, 0.0))
	HqAssetKit.add_mesh(root, HqAssetKit.make_portal_ring_mesh(rad * 0.72, rad * 0.84, 0.55, 24), Vector3(0.0, ring_y, 0.0), energy, Vector3(26.0, 0.0, 18.0))
	HqAssetKit.add_mesh(root, HqAssetKit.make_portal_ring_mesh(rad * 0.42, rad * 0.50, 0.38, 20), Vector3(0.0, ring_y, 0.0), accent, Vector3(-34.0, 22.0, 0.0))
	for k: int in range(8):
		var a: float = float(k) * (TAU / 8.0)
		var dx: float = cos(a) * rad
		var dz: float = sin(a) * rad
		var dy: float = ring_y + sin(a) * 2.6 + rng.randf_range(-0.8, 0.8)
		var sz: Vector3 = Vector3(rng.randf_range(1.4, 2.6), rng.randf_range(1.2, 2.8), rng.randf_range(1.4, 2.4))
		_add_box(root, sz, Vector3(dx, dy, dz), obs if k % 3 != 0 else accent, Vector3(a * 40.0, a * 55.0, 22.0))
