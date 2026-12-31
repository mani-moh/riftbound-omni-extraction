class_name WorldKit
extends RefCounted
## Rich ProceduralSkyMaterial, biome-tuned directional + fill/rim lighting, AgX tonemapping,
## subtle bloom glow, SSAO (balanced/ultra), atmospheric height/distance fog, and animated Rift Storm wall.

const BIOME_SKY_PROFILES: Dictionary = {
	"citadel": {
		"top": "#071433", "horizon": "#84ccf8", "ground_b": "#0c1e3b", "ground_h": "#497eb0",
		"sun_rot": Vector3(-24.0, -28.0, 0.0), "sun_col": "#ffdfa8", "sun_energy": 1.38, "fill_col": "#7dd3fc", "bounce_col": "#c084fc",
	},
	"shattered_metropolis": {
		"top": "#142645", "horizon": "#8fb0cf", "ground_b": "#1a2230", "ground_h": "#536880",
		"sun_rot": Vector3(-32.0, -35.0, 0.0), "sun_col": "#ffe4bc", "sun_energy": 1.18, "fill_col": "#7dd3fc", "bounce_col": "#94a3b8",
	},
	"neon_undercity": {
		"top": "#06081c", "horizon": "#2f2266", "ground_b": "#090b18", "ground_h": "#23355c",
		"sun_rot": Vector3(-24.0, 48.0, 0.0), "sun_col": "#a5f3fc", "sun_energy": 0.92, "fill_col": "#f43f5e", "bounce_col": "#38bdf8",
	},
	"verdant_canopy": {
		"top": "#0f3d33", "horizon": "#87cfa2", "ground_b": "#112618", "ground_h": "#437a52",
		"sun_rot": Vector3(-42.0, -28.0, 0.0), "sun_col": "#fef3c7", "sun_energy": 1.22, "fill_col": "#4ade80", "bounce_col": "#86efac",
	},
	"sunken_coral_atoll": {
		"top": "#08446b", "horizon": "#7ce5f0", "ground_b": "#0b2e38", "ground_h": "#2f8c96",
		"sun_rot": Vector3(-48.0, -22.0, 0.0), "sun_col": "#fff7e0", "sun_energy": 1.24, "fill_col": "#2dd4bf", "bounce_col": "#67e8f9",
	},
	"cinder_spire_caldera": {
		"top": "#210a08", "horizon": "#c24b21", "ground_b": "#1c0a09", "ground_h": "#752818",
		"sun_rot": Vector3(-26.0, 62.0, 0.0), "sun_col": "#fdba74", "sun_energy": 1.16, "fill_col": "#fb923c", "bounce_col": "#ef4444",
	},
	"glacier_drift_station": {
		"top": "#16406e", "horizon": "#bce3fc", "ground_b": "#2d4c63", "ground_h": "#8cbcd9",
		"sun_rot": Vector3(-26.0, -55.0, 0.0), "sun_col": "#e0f2fe", "sun_energy": 1.14, "fill_col": "#38bdf8", "bounce_col": "#bae6fd",
	},
	"rustbelt_badlands": {
		"top": "#3d2214", "horizon": "#e09555", "ground_b": "#2e1a10", "ground_h": "#965c32",
		"sun_rot": Vector3(-28.0, -40.0, 0.0), "sun_col": "#fed7aa", "sun_energy": 1.22, "fill_col": "#f59e0b", "bounce_col": "#fb923c",
	},
	"gilded_sand_sea": {
		"top": "#32588c", "horizon": "#f2cd83", "ground_b": "#634821", "ground_h": "#cc9f56",
		"sun_rot": Vector3(-44.0, -18.0, 0.0), "sun_col": "#fef08a", "sun_energy": 1.25, "fill_col": "#fbbf24", "bounce_col": "#fde68a",
	},
	"astral_monolith": {
		"top": "#0b061f", "horizon": "#583496", "ground_b": "#120a26", "ground_h": "#3e276e",
		"sun_rot": Vector3(-34.0, 120.0, 0.0), "sun_col": "#e9d5ff", "sun_energy": 1.05, "fill_col": "#ec4899", "bounce_col": "#a855f7",
	},
	"whispering_mire": {
		"top": "#0f2414", "horizon": "#6b8f54", "ground_b": "#111c0f", "ground_h": "#40592f",
		"sun_rot": Vector3(-32.0, -64.0, 0.0), "sun_col": "#d9f99d", "sun_energy": 1.0, "fill_col": "#84cc16", "bounce_col": "#4ade80",
	},
	"clockwork_citadel": {
		"top": "#261b12", "horizon": "#c99451", "ground_b": "#241910", "ground_h": "#805b32",
		"sun_rot": Vector3(-36.0, -48.0, 0.0), "sun_col": "#fde68a", "sun_energy": 1.18, "fill_col": "#fb923c", "bounce_col": "#fbbf24",
	},
	"zero_rift": {
		"top": "#0b0317", "horizon": "#872372", "ground_b": "#12051f", "ground_h": "#4f175c",
		"sun_rot": Vector3(-22.0, 135.0, 0.0), "sun_col": "#f5d0fe", "sun_energy": 1.05, "fill_col": "#f43f5e", "bounce_col": "#c084fc",
	},
}


static func setup_environment(parent: Node3D, sky_hex: String, weather_id: String = "Clear", biome_id: String = "") -> WorldEnvironment:
	var profile_key: String = biome_id if BIOME_SKY_PROFILES.has(biome_id) else "citadel"
	var prof: Dictionary = BIOME_SKY_PROFILES[profile_key]
	var base_sky: Color = Color.html(sky_hex)

	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color.html(str(prof["top"])) if not biome_id.is_empty() or profile_key == "citadel" else base_sky.darkened(0.35)
	sky_mat.sky_horizon_color = Color.html(str(prof["horizon"])) if not biome_id.is_empty() or profile_key == "citadel" else base_sky.lightened(0.25)
	sky_mat.sky_curve = 0.16
	sky_mat.sky_energy_multiplier = 1.22
	sky_mat.ground_bottom_color = Color.html(str(prof["ground_b"]))
	sky_mat.ground_horizon_color = Color.html(str(prof["ground_h"]))
	sky_mat.ground_curve = 0.07
	sky_mat.sun_angle_max = 36.0
	sky_mat.sun_curve = 0.09

	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat

	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_color = Color.html(str(prof["horizon"])).lightened(0.25)
	env.ambient_light_energy = 0.48

	# AgX tonemapping + crisp multi-band additive HDR bloom on emissives
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.10
	env.tonemap_white = 4.6
	env.glow_enabled = true
	env.glow_intensity = 0.72
	env.glow_strength = 0.96
	env.glow_bloom = 0.24
	env.glow_hdr_threshold = 0.94
	env.glow_hdr_scale = 2.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(1, 0.35)
	env.set_glow_level(2, 0.75)
	env.set_glow_level(3, 0.55)
	env.set_glow_level(4, 0.25)

	# SSAO enabled for balanced/ultra tiers when supported by active renderer
	var render_method: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))
	env.ssao_enabled = render_method != "gl_compatibility"
	env.ssao_radius = 1.85
	env.ssao_intensity = 1.35
	env.ssao_power = 1.5

	# Atmospheric distance + height fog for lush depth separation
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color.html(str(prof["horizon"]))
	env.fog_light_energy = 1.02
	env.fog_density = 0.00145
	env.fog_aerial_perspective = 0.48
	env.fog_sky_affect = 0.28
	env.fog_height = -12.0
	env.fog_height_density = 0.032

	we.environment = env
	parent.add_child(we)

	# 1. Primary Key Sun DirectionalLight3D with crisp soft shadows
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = prof["sun_rot"]
	sun.light_color = Color.html(str(prof["sun_col"]))
	sun.light_energy = float(prof["sun_energy"])
	sun.shadow_enabled = true
	sun.shadow_blur = 1.45
	sun.shadow_bias = 0.032
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 185.0
	parent.add_child(sun)

	# 2. Opposing Cool/Colored Rim DirectionalLight3D for crisp sci-fi silhouette separation
	var fill_dir: DirectionalLight3D = DirectionalLight3D.new()
	fill_dir.name = "RimFillLight"
	var srot: Vector3 = prof["sun_rot"]
	fill_dir.rotation_degrees = Vector3(-16.0, srot.y + 150.0, 0.0)
	fill_dir.light_color = Color.html(str(prof["fill_col"]))
	fill_dir.light_energy = 0.54
	fill_dir.shadow_enabled = false
	parent.add_child(fill_dir)

	# 3. Subtle Upward Sky/Deck Bounce Light (prevents underside & weapon shadow crush in GL Compatibility)
	var bounce_dir: DirectionalLight3D = DirectionalLight3D.new()
	bounce_dir.name = "BounceLight"
	bounce_dir.rotation_degrees = Vector3(46.0, srot.y - 60.0, 0.0)
	bounce_dir.light_color = Color.html(str(prof.get("bounce_col", "#7dd3fc")))
	bounce_dir.light_energy = 0.28
	bounce_dir.shadow_enabled = false
	parent.add_child(bounce_dir)

	# Local fill OmniLight3D near hub/spawn
	var local_fill: OmniLight3D = OmniLight3D.new()
	local_fill.name = "CenterFillLight"
	local_fill.position = Vector3(0.0, 14.0, 0.0)
	local_fill.light_color = Color.html(str(prof["fill_col"])).lightened(0.32)
	local_fill.light_energy = 0.82
	local_fill.omni_range = 48.0
	local_fill.shadow_enabled = false
	parent.add_child(local_fill)
	apply_performance_tier(parent, we)

	apply_weather(we, weather_id)
	# Preserve richer horizon fog on Clear Citadel sky
	if profile_key == "citadel" and weather_id == "Clear":
		env.fog_light_color = Color.html(str(prof["horizon"]))
		env.fog_density = 0.00115
		env.ambient_light_color = Color("#93c5fd")
	return we


static func apply_performance_tier(parent: Node3D, world_env: WorldEnvironment) -> void:
	var tier: String = str(GameState.settings.get("perf_tier", "balanced"))
	var mobile_quality: bool = tier in ["mobile", "max_fps"]
	if is_instance_valid(world_env) and is_instance_valid(world_env.environment):
		world_env.environment.glow_enabled = not mobile_quality
		world_env.environment.ssao_enabled = not mobile_quality and str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility")) != "gl_compatibility"
	var sun: DirectionalLight3D = parent.get_node_or_null("SunLight") as DirectionalLight3D
	if is_instance_valid(sun):
		sun.shadow_enabled = not mobile_quality


static func apply_weather(we: WorldEnvironment, weather_id: String) -> void:
	if we == null or we.environment == null:
		return
	var w: Dictionary = Registry.WEATHER_STATES.get(weather_id, Registry.WEATHER_STATES["Clear"])
	we.environment.fog_light_color = Color.html(str(w["fog_color"]))
	we.environment.fog_density = float(w["fog_density"])
	we.environment.ambient_light_color = Color.html(str(w["ambient"]))
	if weather_id == "Blood Moon" and we.environment.sky != null and we.environment.sky.sky_material is ProceduralSkyMaterial:
		var sm: ProceduralSkyMaterial = we.environment.sky.sky_material as ProceduralSkyMaterial
		sm.sky_top_color = Color("#1c050a")
		sm.sky_horizon_color = Color("#881337")


static func create_storm_wall(parent: Node3D) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "RiftStormWall"
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 140.0
	cm.radial_segments = 48
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.material_override = ArchitecturalKit.make_energy_mat(
		Color("#7e22ce"),
		Color("#e879f9"),
		24.0,
		0.85,
		0.36,
		1.65
	)
	mi.position = Vector3(0.0, 62.0, 0.0)
	mi.scale = Vector3(Registry.MAP_HALF, 1.0, Registry.MAP_HALF)
	parent.add_child(mi)
	return mi
