class_name ArchitecturalKit
extends RefCounted
## Procedural PBR material & shader library (NoiseTexture2D albedo/roughness/normal maps)
## plus sculpted 3D structural/station/defense build piece builder.

const TERRAIN_SHADER: Shader = preload("res://shaders/terrain_blend.gdshader")
const ENERGY_SHADER: Shader = preload("res://shaders/energy_field.gdshader")
const BuildGeometry = preload("res://scenes/build_geometry.gd")

static var _preset_cache: Dictionary = {}
static var _part_materials: Dictionary = {}
static var _piece_kits: Dictionary = {}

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
	_assemble(body, piece_data, null)
	body.set_meta("piece_id", int(piece_data.get("id", 0)))
	body.set_meta("piece_type", str(piece_data.get("type", "foundation")))
	return body


static func build_preview(rec: Dictionary, mat: Material) -> Node3D:
	var ghost := Node3D.new()
	_assemble(ghost, rec, mat)
	return ghost


static func _assemble(root: Node3D, rec: Dictionary, ghost: Material) -> void:
	var kind := str(rec.get("type", "foundation"))
	if not Registry.BUILD_PIECES.has(kind):
		kind = "foundation"
	var size: Vector3 = Registry.BUILD_PIECES[kind].size
	if not _piece_kits.has(kind):
		_piece_kits[kind] = BuildGeometry.new(kind, size)
	var kit: BuildGeometry = _piece_kits[kind]
	root.position = rec.get("pos", Vector3.ZERO) + Vector3.UP * size.y * 0.5
	root.rotation_degrees.y = float(rec.get("rot", 0))
	if root is StaticBody3D:
		kit.add_collision(root)
	var theme: Dictionary = Registry.get_build_theme(str(rec.get("theme", "Timber")))
	for role: String in kit.meshes:
		var part := MeshInstance3D.new()
		part.name = role
		part.mesh = kit.meshes[role]
		part.material_override = ghost if ghost else _part_material(role, theme, rec)
		if ghost or role == "field":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(part)


# Shared, immutable finishes. Only theme-bearing parts vary across structural tiers.
static func _part_material(role: String, theme: Dictionary, rec: Dictionary) -> Material:
	var tier := str(theme.id)
	if role == "indicator":
		role = "cyan" if rec.get("powered", false) else "amber"
	if role == "lamp" and not rec.get("powered", false):
		role = "ceramic"
	var key := role + tier if role in ["panel", "trim"] else role
	if _part_materials.has(key):
		return _part_materials[key]
	var mat: Material
	match role:
		"panel", "trim":
			var tint := Color.html(str(theme.color))
			var lum := 0.4 if tier in ["Neon", "Crystal"] else 0.0
			if role == "trim":
				mat = make_pbr_mat("brushed_metal", tint.lightened(0.36), 0.3, 0.68, tint, lum * 2.0)
			else:
				mat = make_pbr_mat(_theme_to_preset(tier), tint, -1.0, -1.0, tint, lum, 0.55)
		"field":
			mat = make_energy_mat(Color("38bdf8"), Color("bae6fd"), 8.0, 0.35, 0.36, 1.1)
		"steel":
			mat = make_pbr_mat("brushed_metal", Color("8197b0"), 0.3, 0.67)
		"ceramic":
			mat = make_pbr_mat("hull_panel", Color("d6e1e6"), 0.34, 0.35)
		"brass":
			mat = make_pbr_mat("brushed_metal", Color("e79a4f"), 0.32, 0.62)
		"leather":
			mat = make_pbr_mat("carbon_weave", Color("126675"), 0.8, 0.12)
		"solar":
			mat = make_pbr_mat("circuit_vein", Color("1d3977"), 0.2, 0.6, Color("4496ff"), 0.5)
		"walnut":
			mat = make_pbr_mat("timber", Color("c47747"), 0.65, 0.08)
		"cyan", "amber", "violet", "lamp", "mint":
			var colors := {"cyan":"4adaff", "amber":"ff8933", "violet":"ae79ff", "lamp":"fff3d4", "mint":"45f2bd"}
			var glow := StandardMaterial3D.new()
			glow.albedo_color = Color(colors[role])
			glow.emission_enabled = true
			glow.emission = glow.albedo_color
			glow.emission_energy_multiplier = 2.5 if role == "lamp" else 0.95
			mat = glow
		_:
			mat = make_pbr_mat("hull_panel", Color("293749"), 0.38, 0.62)
	_part_materials[key] = mat
	return mat
