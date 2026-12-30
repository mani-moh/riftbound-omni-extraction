class_name ArchitecturalKit
extends RefCounted
## Procedural PBR material & shader library (NoiseTexture2D albedo/roughness/normal maps)
## plus sculpted 3D structural/station/defense build piece builder.

const TERRAIN_SHADER: Shader = preload("res://shaders/terrain_blend.gdshader")
const ENERGY_SHADER: Shader = preload("res://shaders/energy_field.gdshader")

static var _preset_cache: Dictionary = {}

const PRESET_SPECS: Dictionary = {
	"concrete": {
		"type": FastNoiseLite.TYPE_SIMPLEX_SMOOTH, "freq": 0.075, "octaves": 4,
		"rough": 0.82, "metal": 0.06, "bump": 1.15, "stretch": Vector3(1.0, 1.0, 1.0),
	},
	"metal": {
		"type": FastNoiseLite.TYPE_PERLIN, "freq": 0.16, "octaves": 3,
		"rough": 0.34, "metal": 0.58, "bump": 0.55, "stretch": Vector3(4.5, 0.4, 1.0),
	},
	"timber": {
		"type": FastNoiseLite.TYPE_SIMPLEX, "freq": 0.07, "octaves": 4,
		"rough": 0.76, "metal": 0.04, "bump": 1.35, "stretch": Vector3(5.0, 0.35, 1.0),
	},
	"rock": {
		"type": FastNoiseLite.TYPE_CELLULAR, "freq": 0.065, "octaves": 3,
		"rough": 0.88, "metal": 0.08, "bump": 2.0, "stretch": Vector3(1.0, 1.0, 1.0),
	},
	"sand": {
		"type": FastNoiseLite.TYPE_SIMPLEX_SMOOTH, "freq": 0.055, "octaves": 3,
		"rough": 0.86, "metal": 0.02, "bump": 0.95, "stretch": Vector3(2.8, 0.6, 1.0),
	},
	"snow": {
		"type": FastNoiseLite.TYPE_SIMPLEX_SMOOTH, "freq": 0.09, "octaves": 3,
		"rough": 0.38, "metal": 0.12, "bump": 0.75, "stretch": Vector3(1.0, 1.0, 1.0),
	},
	"obsidian": {
		"type": FastNoiseLite.TYPE_CELLULAR, "freq": 0.09, "octaves": 2,
		"rough": 0.24, "metal": 0.48, "bump": 1.5, "stretch": Vector3(1.0, 1.0, 1.0),
	},
	"crystal": {
		"type": FastNoiseLite.TYPE_CELLULAR, "freq": 0.11, "octaves": 2,
		"rough": 0.15, "metal": 0.28, "bump": 1.8, "stretch": Vector3(1.0, 1.0, 1.0),
	},
	"deck_plate": {
		"hq": "deck_plate", "rough": 0.36, "metal": 0.54,
	},
	"hull_panel": {
		"hq": "hull_panel", "rough": 0.28, "metal": 0.62,
	},
	"brushed_metal": {
		"hq": "brushed_metal", "rough": 0.24, "metal": 0.78,
	},
	"carbon_weave": {
		"hq": "carbon_weave", "rough": 0.30, "metal": 0.42,
	},
	"circuit_vein": {
		"hq": "circuit_vein", "rough": 0.26, "metal": 0.68,
	},
	"biome_rock": {
		"hq": "biome_rock", "rough": 0.88, "metal": 0.08,
	},
	"biome_bark": {
		"hq": "biome_bark", "rough": 0.80, "metal": 0.04,
	},
	"biome_sand": {
		"hq": "biome_sand", "rough": 0.84, "metal": 0.04,
	},
	"biome_ice": {
		"hq": "biome_ice", "rough": 0.22, "metal": 0.16,
	},
}

const HQ_ALIAS_MAP: Dictionary = {
	"metal": "brushed_metal",
	"rock": "biome_rock",
	"timber": "biome_bark",
	"sand": "biome_sand",
	"snow": "biome_ice",
}


static func get_preset_textures(preset: String) -> Dictionary:
	var resolved: String = str(HQ_ALIAS_MAP.get(preset, preset))
	var key: String = resolved if PRESET_SPECS.has(resolved) else "concrete"
	if _preset_cache.has(key):
		return _preset_cache[key]

	var spec: Dictionary = PRESET_SPECS[key]
	if spec.has("hq"):
		var hq_bundle: Dictionary = HqAssetKit.get_pbr_bundle(str(spec["hq"]))
		_preset_cache[key] = hq_bundle
		return hq_bundle

	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = key.hash() & 0x7fffffff
	noise.noise_type = int(spec["type"])
	noise.frequency = float(spec["freq"])
	noise.fractal_octaves = int(spec["octaves"])
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	var st: Vector3 = spec["stretch"]
	if st != Vector3.ONE:
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 5.5 if key == "timber" else 2.2
		noise.domain_warp_frequency = 0.045

	var albedo_tex: NoiseTexture2D = NoiseTexture2D.new()
	albedo_tex.width = 256
	albedo_tex.height = 256
	albedo_tex.seamless = true
	albedo_tex.noise = noise
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0.84, 0.84, 0.84, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
	albedo_tex.color_ramp = grad

	var rough_tex: NoiseTexture2D = NoiseTexture2D.new()
	rough_tex.width = 256
	rough_tex.height = 256
	rough_tex.seamless = true
	rough_tex.noise = noise
	var rgrad: Gradient = Gradient.new()
	rgrad.set_color(0, Color(0.72, 0.72, 0.72, 1.0))
	rgrad.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
	rough_tex.color_ramp = rgrad

	var normal_tex: NoiseTexture2D = NoiseTexture2D.new()
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = float(spec["bump"])
	normal_tex.noise = noise

	var bundle: Dictionary = {
		"albedo": albedo_tex,
		"roughness": rough_tex,
		"normal": normal_tex,
		"rough": float(spec["rough"]),
		"metal": float(spec["metal"]),
	}
	_preset_cache[key] = bundle
	return bundle


static func make_pbr_mat(
	preset: String,
	color: Color,
	roughness_override: float = -1.0,
	metallic_override: float = -1.0,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	uv_scale: float = 1.0
) -> StandardMaterial3D:
	var tex: Dictionary = get_preset_textures(preset)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex["albedo"]
	m.roughness = float(tex["rough"]) if roughness_override < 0.0 else roughness_override
	m.roughness_texture = tex["roughness"]
	m.metallic = float(tex["metal"]) if metallic_override < 0.0 else metallic_override
	if tex.has("metallic"):
		m.metallic_texture = tex["metallic"]
	m.normal_enabled = true
	m.normal_texture = tex["normal"]
	m.normal_scale = 0.92 if preset in ["deck_plate", "hull_panel", "carbon_weave", "circuit_vein"] else 0.78
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if color.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0 or tex.has("emission"):
		m.emission_enabled = true
		m.emission = emission if emission != Color.BLACK else color.lightened(0.35)
		m.emission_energy_multiplier = emission_energy if emission_energy > 0.0 else 1.2
		if tex.has("emission"):
			m.emission_texture = tex["emission"]
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return m


static func make_mat(color: Color, roughness: float = 0.65, metallic: float = 0.15, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var preset: String = "hull_panel" if metallic >= 0.35 else ("crystal" if emission_energy >= 0.85 else "concrete")
	return make_pbr_mat(preset, color, roughness, metallic, emission, emission_energy, 0.55)


static func make_energy_mat(
	base_col: Color,
	accent_col: Color,
	hex_scale: float = 10.0,
	scroll_speed: float = 0.65,
	alpha: float = 0.58,
	emission_strength: float = 1.55,
	vortex_strength: float = 0.0
) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = ENERGY_SHADER
	sm.set_shader_parameter("base_color", Color(base_col.r, base_col.g, base_col.b, alpha))
	sm.set_shader_parameter("accent_color", Color(accent_col.r, accent_col.g, accent_col.b, 0.95))
	sm.set_shader_parameter("hex_scale", hex_scale)
	sm.set_shader_parameter("scroll_speed", scroll_speed)
	sm.set_shader_parameter("emission_strength", emission_strength)
	sm.set_shader_parameter("vortex_strength", vortex_strength)
	return sm


static func make_terrain_mat(
	ground_col: Color,
	rock_col: Color,
	accent_col: Color,
	preset: String = "rock",
	uv_scale: float = 0.07,
	grid_strength: float = 0.055
) -> ShaderMaterial:
	var tex: Dictionary = get_preset_textures(preset)
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = TERRAIN_SHADER
	sm.set_shader_parameter("ground_color", ground_col)
	sm.set_shader_parameter("rock_color", rock_col)
	sm.set_shader_parameter("accent_color", accent_col)
	sm.set_shader_parameter("detail_albedo", tex["albedo"])
	sm.set_shader_parameter("detail_normal", tex["normal"])
	sm.set_shader_parameter("uv_scale", uv_scale)
	sm.set_shader_parameter("grid_strength", grid_strength)
	sm.set_shader_parameter("roughness_base", float(tex["rough"]))
	sm.set_shader_parameter("metallic_base", float(tex["metal"]) * 0.5)
	return sm


static func _theme_to_preset(theme_name: String) -> String:
	match theme_name:
		"Timber":
			return "timber"
		"Sandstone":
			return "sand"
		"Concrete":
			return "concrete"
		"Clockwork", "Neon":
			return "metal"
		"Obsidian":
			return "obsidian"
		"Crystal":
			return "crystal"
		_:
			return "concrete"


static func build_piece_node(piece_data: Dictionary) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var ptype: String = str(piece_data.get("type", "foundation"))
	var theme_name: String = str(piece_data.get("theme", "Timber"))
	var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, Registry.BUILD_PIECES["foundation"])
	var theme: Dictionary = Registry.get_build_theme(theme_name)
	var size: Vector3 = spec.get("size", Vector3(4, 0.5, 4))
	var base_col: Color = Color.html(str(theme["color"]))
	var preset: String = _theme_to_preset(theme_name)

	var mi: MeshInstance3D = MeshInstance3D.new()
	var cat: String = str(spec.get("cat", "Structure"))
	var mat: Material
	if ptype == "glass_dome":
		var sph: SphereMesh = SphereMesh.new()
		sph.radius = size.x * 0.5
		sph.height = size.y
		sph.is_hemisphere = true
		mi.mesh = sph
		mi.position = Vector3(0.0, -size.y * 0.5, 0.0)
		mat = make_energy_mat(Color("#38bdf8"), Color("#bae6fd"), 8.0, 0.35, 0.36, 1.1)
	elif ptype == "pillar" or ptype == "power_relay":
		mi.mesh = HqAssetKit.make_pillar_mesh(size.x * 0.48, size.y, 12)
		var p_preset: String = "circuit_vein" if ptype == "power_relay" else preset
		mat = make_pbr_mat(p_preset, base_col, -1.0, -1.0, base_col, 0.55 if ptype == "power_relay" else 0.0)
	else:
		var use_vents: bool = cat in ["Defense", "Station"]
		mi.mesh = HqAssetKit.make_beveled_box(size, -1.0, use_vents)
		if cat == "Defense":
			var glow: Color = Color(0.2, 0.9, 1.0) if bool(piece_data.get("powered", false)) else Color(0.95, 0.55, 0.15)
			mat = make_pbr_mat("hull_panel", base_col.darkened(0.22), 0.34, 0.72, glow, 0.45)
		elif cat == "Station":
			mat = make_pbr_mat("hull_panel", Color(0.22, 0.28, 0.36), 0.36, 0.65, Color(0.22, 0.74, 0.97), 0.28)
		else:
			var emissive: float = 0.45 if theme_name in ["Neon", "Crystal"] else 0.0
			mat = make_pbr_mat(preset, base_col, -1.0, -1.0, base_col, emissive, 0.4)
	mi.material_override = mat
	body.add_child(mi)

	# Add beveled sci-fi trim / sculpted turret barrel / station top beacon for visual depth
	if cat == "Defense" and ptype in ["turret", "cryo_turret"]:
		var accent: Color = Color("#38bdf8") if ptype == "cryo_turret" else Color("#f97316")
		HqAssetKit.add_mesh(
			body,
			HqAssetKit.make_nozzle_mesh(0.42, 0.56, 14),
			Vector3(0.0, size.y * 0.45, 0.0),
			make_pbr_mat("hull_panel", Color("#1e293b"), 0.28, 0.78, accent, 0.75)
		)
		HqAssetKit.add_mesh(
			body,
			HqAssetKit.make_barrel_mesh(0.98, 0.095, 10),
			Vector3(0.0, size.y * 0.45, -0.55),
			make_pbr_mat("brushed_metal", Color("#334155"), 0.22, 0.85, accent, 0.55),
			Vector3(90.0, 0.0, 0.0)
		)
	elif cat == "Structure" and ptype in ["foundation", "wall", "roof"]:
		var tcol: Color = base_col.lightened(0.2) if theme_name in ["Neon", "Crystal"] else base_col.darkened(0.25)
		HqAssetKit.add_beveled_box(
			body,
			Vector3(size.x + 0.06, 0.12, size.z + 0.06),
			Vector3(0.0, size.y * 0.5 - 0.05, 0.0),
			make_pbr_mat("brushed_metal", tcol, 0.30, 0.72, tcol, 0.55 if theme_name in ["Neon", "Crystal"] else 0.0)
		)

	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)

	body.position = piece_data.get("pos", Vector3.ZERO) + Vector3(0.0, size.y * 0.5, 0.0)
	body.rotation_degrees.y = float(piece_data.get("rot", 0))
	body.set_meta("piece_id", int(piece_data.get("id", 0)))
	body.set_meta("piece_type", ptype)
	return body
