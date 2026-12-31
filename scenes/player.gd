extends CharacterBody3D
## Player controller: 1st/3rd person camera, parkour (sprint, slide, double-jump, glide),
## detailed multi-part 3D WeaponViewmodel for all 11 classes, articulated 3rd-person armor PlayerModel,
## 4 abilities (including animated shader Aegis Dome), quick-heal, build mode, and vehicle mounting.

signal fire_requested(origin: Vector3, dir: Vector3, weapon_stats: Dictionary)
signal interact_requested()
signal build_action_requested(action: String, world_pos: Vector3, rot_deg: int)
signal ability_world_requested(ability_id: String, origin: Vector3, dir: Vector3, aim_pos: Vector3)
signal parry_reflected(source_dir: Vector3, reflected_dmg: float)
signal footstep_noise_emitted(world_pos: Vector3, radius: float)

@export var mouse_sensitivity: float = 0.0024

@onready var head: Node3D = $Head
@onready var fp_camera: Camera3D = $Head/FPCamera
@onready var tp_spring: SpringArm3D = $Head/TPSpringArm
@onready var tp_camera: Camera3D = $Head/TPSpringArm/TPCamera
@onready var weapon_pivot: Node3D = $Head/FPCamera/WeaponViewmodel
@onready var player_model: Node3D = $PlayerModel
@onready var muzzle_light: OmniLight3D = $Head/FPCamera/WeaponViewmodel/MuzzleLight

var health: float = 160.0
var max_health: float = 160.0
var shield: float = 110.0
var max_shield: float = 110.0
var stamina: float = 100.0
var max_stamina: float = 100.0

var is_third_person: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var slide_timer: float = 0.0
var jumps_used: int = 0
var is_ads: bool = false
var ads_blend: float = 0.0
var _was_scoped_overlay: bool = false
var _ads_pos: Vector3 = Vector3(0.0, -0.107, -0.24)
var _muzzle_local_pos: Vector3 = Vector3(0.0, 0.03, -0.92)
var build_mode: bool = false
var _placement_input_held: bool = false
var build_rot_deg: int = 0
var selected_build_piece: String = "foundation"
var build_tool: String = "place"
var build_theme := "Timber"

var pitch: float = 0.0
var bob_t: float = 0.0
var recoil_offset: float = 0.0
var recoil_pitch: float = 0.0
var _cam_recoil_pitch: float = 0.0
var spread_bloom: float = 0.0
var _look_sway: Vector2 = Vector2.ZERO
var melee_swing_t: float = 0.0
var inspect_timer: float = 0.0
var muzzle_timer: float = 0.0
var fire_cooldown: float = 0.0
var reload_timer: float = 0.0
var reload_duration: float = 1.0
var mag_ammo: Dictionary = {} # Citadel practice only; field magazines belong to equipment.
var ability_cooldowns: Dictionary = {"Movement": 0.0, "Tactical": 0.0, "Utility": 0.0, "Ultimate": 0.0}
var shield_regen_delay: float = 0.0
var mounted_contraption: Node3D = null
var _drag_looking: bool = false
var _touch_move: Vector2 = Vector2.ZERO
var _touch_firing: bool = false
var _rewind_pos: Vector3 = Vector3.ZERO
var _rewind_hp: float = 160.0
var _rewind_sample_t: float = 0.0

# Zipline state
var _zipline_active: bool = false
var _zipline_from: Vector3 = Vector3.ZERO
var _zipline_to: Vector3 = Vector3.ZERO
var _zipline_t: float = 0.0
var _zipline_dist: float = 1.0

# Ladder climbing state
var is_climbing_ladder: bool = false
var _ladder_center: Vector3 = Vector3.ZERO
var _ladder_min_y: float = 0.0
var _ladder_max_y: float = 0.0
var _ladder_exit_cd: float = 0.0

# Acid / Spore DoT state (cleansed by Antidote Vial)
var acid_dot_timer: float = 0.0
var acid_dot_dps: float = 0.0
var weather_speed_mult: float = 1.0

# Tarkov Trauma (Bleeding & Fracture), Timed Medical Channeling & Encumbrance Footstep Noise
var is_bleeding: bool = false
var is_fractured: bool = false
var med_channel_active: bool = false
var med_channel_timer: float = 0.0
var med_channel_duration: float = 0.0
var med_channel_spec: Dictionary = {}
var _footstep_noise_cd: float = 0.0

# Expansion weapon & ability states
var _solar_ramp: float = 0.0
var _akimbo_side: float = 1.0
var _chainsaw_active: bool = false
var _hover_timer: float = 0.0
var _hover_fx_cd: float = 0.0
var _parry_timer: float = 0.0
var _parry_fx_node: MeshInstance3D = null
var _invuln_timer: float = 0.0
var _phantom_timer: float = 0.0
var _phantom_slash_cd: float = 0.0
var mech_timer: float = 0.0
var _mech_node: Node3D = null
var _mech_rocket_cd: float = 0.0

var _muzzle_flash_mesh: MeshInstance3D
var _tp_leg_l: Node3D
var _tp_leg_r: Node3D
var _tp_arm_l: Node3D
var _tp_arm_r: Node3D
var _tp_torso: Node3D
var _aegis_dome_node: MeshInstance3D
var _aegis_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	refresh_stats_from_state()
	health = max_health
	shield = max_shield
	_rebuild_player_model()
	_rebuild_viewmodel()
	_apply_camera_mode()
	EventBus.settings_changed.connect(refresh_stats_from_state)
	EventBus.active_weapon_changed.connect(_on_weapon_changed)
	EventBus.inventory_changed.connect(_refresh_equipment)


var _last_armor: Dictionary = {}

func _refresh_equipment() -> void:
	if _last_armor != GameState.equipped_armor:
		_last_armor = GameState.equipped_armor.duplicate()
		_rebuild_player_model()


func refresh_stats_from_state() -> void:
	max_health = GameState.get_effective_max_health()
	max_shield = GameState.get_effective_max_shield()
	health = minf(health, max_health)
	shield = minf(shield, max_shield)
	var fov: float = float(GameState.settings.get("fov", 72.0))
	if ads_blend < 0.02:
		if is_instance_valid(fp_camera):
			fp_camera.fov = fov
		if is_instance_valid(tp_camera):
			tp_camera.fov = fov


func _on_weapon_changed(_slot: int, _wid: String) -> void:
	reload_timer = 0.0
	inspect_timer = 0.0
	melee_swing_t = 0.0
	_solar_ramp = 0.0
	is_ads = false
	ads_blend = 0.0
	_was_scoped_overlay = false
	spread_bloom = 0.0
	_rebuild_viewmodel()
	AudioManager.play_sfx("weapon_swap")


func _rebuild_player_model() -> void:
	if not is_instance_valid(player_model):
		return
	for c: Node in player_model.get_children():
		c.queue_free()
	var helm_id: String = str(GameState.equipped_armor.get("Helm", "scavenger"))
	var chest_id: String = str(GameState.equipped_armor.get("Chest", "scavenger"))
	var boots_id: String = str(GameState.equipped_armor.get("Boots", "scavenger"))
	var h_col: Color = Color.html(str(Registry.ARMOR_SETS.get(helm_id, Registry.ARMOR_SETS["scavenger"])["color"]))
	var c_col: Color = Color.html(str(Registry.ARMOR_SETS.get(chest_id, Registry.ARMOR_SETS["scavenger"])["color"]))
	var b_col: Color = Color.html(str(Registry.ARMOR_SETS.get(boots_id, Registry.ARMOR_SETS["scavenger"])["color"]))

	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("carbon_weave", Color("#223044"), 0.38, 0.48)
	var trim_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#93a8c0"), 0.24, 0.76)
	var helm_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", h_col, 0.30, 0.66, h_col, 0.16 if helm_id == "chrono_aegis" else 0.0)
	var chest_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", c_col, 0.32, 0.64, c_col, 0.18 if chest_id == "chrono_aegis" else 0.0)
	var boots_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", b_col, 0.36, 0.62)
	var visor_mat: ShaderMaterial = HqAssetKit.make_visor_material(h_col.lightened(0.38), 1.85)
	var conduit_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", h_col.lightened(0.35), 0.18, 0.35, h_col.lightened(0.35), 1.65)

	# Articulated Sculpted Cuirass Torso + Backpack + Pauldrons
	_tp_torso = Node3D.new()
	_tp_torso.position = Vector3(0.0, 1.04, 0.0)
	player_model.add_child(_tp_torso)
	HqAssetKit.add_mesh(_tp_torso, HqAssetKit.make_torso_cuirass(Vector3(0.62, 0.70, 0.38)), Vector3.ZERO, chest_mat)
	_add_box(_tp_torso, Vector3(0.46, 0.30, 0.40), Vector3(0.0, 0.12, -0.02), trim_mat)
	HqAssetKit.add_beveled_box(_tp_torso, Vector3(0.40, 0.48, 0.22), Vector3(0.0, 0.06, 0.24), dark_mat, Vector3.ZERO, -1.0, true)
	# Chest silhouette variation by armor set
	if chest_id == "chrono_aegis":
		_add_box(_tp_torso, Vector3(0.32, 0.18, 0.43), Vector3(0.0, 0.14, -0.02), conduit_mat)
		var pauldron_m: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(0.34, 0.34, 0.40))
		HqAssetKit.add_mesh(_tp_torso, pauldron_m, Vector3(-0.44, 0.26, 0.0), chest_mat, Vector3(0.0, 0.0, 18.0))
		HqAssetKit.add_mesh(_tp_torso, pauldron_m, Vector3(0.44, 0.26, 0.0), chest_mat, Vector3(0.0, 0.0, -18.0))
	elif chest_id == "hazmat":
		var tank_m: ArrayMesh = HqAssetKit.make_nozzle_mesh(0.13, 0.52, 12)
		HqAssetKit.add_mesh(_tp_torso, tank_m, Vector3(-0.14, 0.08, 0.3), chest_mat)
		HqAssetKit.add_mesh(_tp_torso, tank_m, Vector3(0.14, 0.08, 0.3), chest_mat)
		var std_pad: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(0.26, 0.24, 0.32))
		HqAssetKit.add_mesh(_tp_torso, std_pad, Vector3(-0.40, 0.23, 0.0), chest_mat, Vector3(0.0, 0.0, 14.0))
		HqAssetKit.add_mesh(_tp_torso, std_pad, Vector3(0.40, 0.23, 0.0), chest_mat, Vector3(0.0, 0.0, -14.0))
	elif chest_id == "shadow":
		_add_box(_tp_torso, Vector3(0.56, 0.72, 0.06), Vector3(0.0, -0.18, 0.26), dark_mat, Vector3(-12.0, 0.0, 0.0))
		var sh_pad: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(0.26, 0.22, 0.30))
		HqAssetKit.add_mesh(_tp_torso, sh_pad, Vector3(-0.40, 0.22, 0.0), dark_mat, Vector3(0.0, 0.0, 16.0))
		HqAssetKit.add_mesh(_tp_torso, sh_pad, Vector3(0.40, 0.22, 0.0), dark_mat, Vector3(0.0, 0.0, -16.0))
	else:
		var def_pad: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(0.28, 0.24, 0.32))
		HqAssetKit.add_mesh(_tp_torso, def_pad, Vector3(-0.41, 0.23, 0.0), chest_mat, Vector3(0.0, 0.0, 15.0))
		HqAssetKit.add_mesh(_tp_torso, def_pad, Vector3(0.41, 0.23, 0.0), chest_mat, Vector3(0.0, 0.0, -15.0))

	# Articulated Sculpted Helmet + Visor Shader
	var tp_head: Node3D = Node3D.new()
	tp_head.position = Vector3(0.0, 0.56, 0.0)
	_tp_torso.add_child(tp_head)
	HqAssetKit.add_mesh(tp_head, HqAssetKit.make_helmet_mesh(0.22), Vector3.ZERO, helm_mat, Vector3(0.0, 180.0, 0.0))
	_add_box(tp_head, Vector3(0.34, 0.11, 0.13), Vector3(0.0, 0.04, -0.18), visor_mat)
	if helm_id in ["vanguard", "chrono_aegis"]:
		_add_box(tp_head, Vector3(0.075, 0.14, 0.40), Vector3(0.0, 0.22, 0.0), conduit_mat)
	elif helm_id == "hazmat":
		_add_cyl(tp_head, 0.18, 0.18, 0.14, Vector3(0.0, 0.02, -0.18), visor_mat, 12, Vector3(90.0, 0.0, 0.0))

	# Tapered Armored Arms
	var arm_mesh: ArrayMesh = HqAssetKit.make_armor_limb(0.56, 0.095, 0.088, 0.078, 10)
	_tp_arm_l = Node3D.new()
	_tp_arm_l.position = Vector3(-0.4, 0.22, 0.0)
	_tp_torso.add_child(_tp_arm_l)
	HqAssetKit.add_mesh(_tp_arm_l, arm_mesh, Vector3(0.0, -0.26, 0.0), dark_mat)
	_add_box(_tp_arm_l, Vector3(0.18, 0.20, 0.19), Vector3(0.0, -0.40, 0.0), chest_mat)

	_tp_arm_r = Node3D.new()
	_tp_arm_r.position = Vector3(0.4, 0.22, 0.0)
	_tp_torso.add_child(_tp_arm_r)
	HqAssetKit.add_mesh(_tp_arm_r, arm_mesh, Vector3(0.0, -0.26, 0.0), dark_mat)
	_add_box(_tp_arm_r, Vector3(0.18, 0.20, 0.19), Vector3(0.0, -0.40, 0.0), chest_mat)

	# Tapered Armored Legs + Sculpted Boots
	var thigh_mesh: ArrayMesh = HqAssetKit.make_armor_limb(0.44, 0.115, 0.105, 0.095, 10)
	_tp_leg_l = Node3D.new()
	_tp_leg_l.position = Vector3(-0.17, 0.72, 0.0)
	player_model.add_child(_tp_leg_l)
	HqAssetKit.add_mesh(_tp_leg_l, thigh_mesh, Vector3(0.0, -0.21, 0.0), dark_mat)
	_add_box(_tp_leg_l, Vector3(0.24, 0.34, 0.28), Vector3(0.0, -0.55, -0.02), boots_mat)

	_tp_leg_r = Node3D.new()
	_tp_leg_r.position = Vector3(0.17, 0.72, 0.0)
	player_model.add_child(_tp_leg_r)
	HqAssetKit.add_mesh(_tp_leg_r, thigh_mesh, Vector3(0.0, -0.21, 0.0), dark_mat)
	_add_box(_tp_leg_r, Vector3(0.24, 0.34, 0.28), Vector3(0.0, -0.55, -0.02), boots_mat)
	if boots_id == "chrono_aegis":
		_add_box(_tp_leg_l, Vector3(0.08, 0.24, 0.12), Vector3(-0.14, -0.55, 0.06), conduit_mat)
		_add_box(_tp_leg_r, Vector3(0.08, 0.24, 0.12), Vector3(0.14, -0.55, 0.06), conduit_mat)

	player_model.visible = is_third_person


func _rebuild_viewmodel() -> void:
	if not is_instance_valid(weapon_pivot):
		return
	for c: Node in weapon_pivot.get_children():
		if c.name == "MuzzleLight":
			continue
		c.queue_free()
	_muzzle_flash_mesh = null

	var wid: String = GameState.get_active_weapon_id().get_slice("~", 0)
	var w: Dictionary = Registry.get_weapon(wid)
	var cls: String = str(w.get("class", "Rifle"))
	var elem_col: Color = Registry.get_element_color(str(w.get("element", "Kinetic")))
	var rar_col: Color = Registry.get_rarity_color(str(w.get("rarity", "Common")))

	# High-contrast layered PBR sci-fi weapon materials (hull plating, brushed metal, carbon-weave grip, glowing circuit conduit)
	var body_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#4c617a"), 0.28, 0.62, Color.BLACK, 0.0, 1.8)
	var shroud_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#9ab0c7"), 0.22, 0.68, Color.BLACK, 0.0, 2.0)
	var barrel_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#2e3e52"), 0.20, 0.82, Color.BLACK, 0.0, 2.2)
	var grip_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("carbon_weave", Color("#1e2a3a"), 0.42, 0.36, Color.BLACK, 0.0, 3.2)
	var coil_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", elem_col, 0.16, 0.35, elem_col, 2.05, 2.4)
	var trim_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", rar_col.lerp(Color("#d9a441"), 0.25), 0.22, 0.78, rar_col, 0.38, 1.8)
	var holo_reticle: ShaderMaterial = HqAssetKit.make_holo_reticle_material(elem_col.lightened(0.25), 2.6, 0.24)

	var muzzle_z: float = -0.68
	match cls:
		"Melee":
			# Sculpted sci-fi melee weapons: Plasma Hammer, Rip-Saw, or Diamond-Section Energy Katana
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_grip_mesh(Vector3(0.048, 0.36, 0.056)), Vector3(0.0, -0.06, -0.26), grip_mat, Vector3(18.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.034, 0.034, 0.04, Vector3(0.0, -0.21, -0.21), trim_mat, 10, Vector3(18.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.11, 0.036, 0.085), Vector3(0.0, 0.1, -0.32), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.12, 0.014, 0.095), Vector3(0.0, 0.1, -0.32), coil_mat)
			if wid.contains("hammer"):
				HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.54, 0.026, 10), Vector3(0.0, 0.18, -0.37), barrel_mat, Vector3(14.0, 0.0, 0.0))
				HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.22, 0.17, 0.32), Vector3(0.0, 0.44, -0.44), body_mat, Vector3.ZERO, -1.0, true)
				_add_box(weapon_pivot, Vector3(0.25, 0.13, 0.24), Vector3(0.0, 0.44, -0.44), shroud_mat)
				_add_box(weapon_pivot, Vector3(0.26, 0.065, 0.34), Vector3(0.0, 0.44, -0.44), coil_mat)
			elif wid.contains("saw"):
				HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.11, 0.14, 0.24), Vector3(0.0, 0.08, -0.36), body_mat, Vector3.ZERO, -1.0, true)
				_add_box(weapon_pivot, Vector3(0.12, 0.08, 0.18), Vector3(0.0, 0.12, -0.36), shroud_mat)
				_add_box(weapon_pivot, Vector3(0.042, 0.11, 0.58), Vector3(0.0, 0.1, -0.7), barrel_mat)
				_add_box(weapon_pivot, Vector3(0.052, 0.14, 0.54), Vector3(0.0, 0.1, -0.7), coil_mat)
			else:
				# Tapered diamond-section Katana / Rift Edge Blade with plasma cutting edge
				HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_blade_mesh(0.76, 0.068, 0.022), Vector3(0.0, 0.45, -0.43), shroud_mat, Vector3(-16.0, 0.0, 0.0))
				_add_box(weapon_pivot, Vector3(0.024, 0.62, 0.022), Vector3(0.0, 0.44, -0.41), body_mat, Vector3(-16.0, 0.0, 0.0))
				HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_blade_mesh(0.72, 0.024, 0.025), Vector3(0.0, 0.44, -0.466), coil_mat, Vector3(-16.0, 0.0, 0.0))
			muzzle_z = -0.55

		"Pistol":
			# Sleek two-tone sci-fi sidearm with vented chamfered slide, fluted barrel, ergonomic grip, holo sight
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.058, 0.056, 0.30), Vector3(0.0, 0.03, -0.22), shroud_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.062, 0.038, 0.28), Vector3(0.0, -0.008, -0.21), body_mat)
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.24, 0.017, 12), Vector3(0.0, 0.03, -0.43), barrel_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.022, 0.022, 0.045, Vector3(0.0, 0.03, -0.53), trim_mat, 10, Vector3(90.0, 0.0, 0.0))
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_grip_mesh(Vector3(0.050, 0.15, 0.075)), Vector3(0.0, -0.09, -0.10), grip_mat, Vector3(16.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.066, 0.014, 0.18), Vector3(0.0, 0.036, -0.25), coil_mat)
			_add_holo_optic(weapon_pivot, Vector3(0.0, 0.075, -0.16), 0.72, body_mat, holo_reticle)
			muzzle_z = -0.56

		"SMG":
			# Compact bullpup/PDW sci-fi SMG (or dual akimbo pair for Twin Pulse SMGs)
			var smg_offsets: Array[float] = [0.0]
			if wid == "smg_twin_pulse":
				smg_offsets = [-0.24, 0.0]
			for ox: float in smg_offsets:
				var smg_p: Node3D = weapon_pivot
				if wid == "smg_twin_pulse":
					var sub: Node3D = Node3D.new()
					sub.position = Vector3(ox, 0.0, 0.0)
					weapon_pivot.add_child(sub)
					smg_p = sub
				HqAssetKit.add_beveled_box(smg_p, Vector3(0.072, 0.092, 0.36), Vector3(0.0, 0.005, -0.24), body_mat, Vector3.ZERO, -1.0, true)
				_add_box(smg_p, Vector3(0.078, 0.046, 0.32), Vector3(0.0, 0.042, -0.26), shroud_mat)
				HqAssetKit.add_mesh(smg_p, HqAssetKit.make_barrel_mesh(0.24, 0.023, 12), Vector3(0.0, 0.02, -0.49), barrel_mat, Vector3(90.0, 0.0, 0.0))
				_add_cyl(smg_p, 0.028, 0.026, 0.05, Vector3(0.0, 0.02, -0.60), trim_mat, 10, Vector3(90.0, 0.0, 0.0))
				_add_box(smg_p, Vector3(0.042, 0.22, 0.058), Vector3(0.0, -0.14, -0.28), barrel_mat, Vector3(-12.0, 0.0, 0.0))
				_add_box(smg_p, Vector3(0.046, 0.16, 0.016), Vector3(0.0, -0.14, -0.28), coil_mat, Vector3(-12.0, 0.0, 0.0))
				HqAssetKit.add_mesh(smg_p, HqAssetKit.make_grip_mesh(Vector3(0.048, 0.135, 0.072)), Vector3(0.0, -0.10, -0.10), grip_mat, Vector3(14.0, 0.0, 0.0))
				_add_box(smg_p, Vector3(0.082, 0.018, 0.22), Vector3(0.0, 0.03, -0.32), coil_mat)
				_add_holo_optic(smg_p, Vector3(0.0, 0.086, -0.22), 0.88, body_mat, holo_reticle)
			muzzle_z = -0.64

		"Shotgun":
			# Heavy tactical combat shotgun with vented receiver, fluted twin barrels, ribbed pump forend, holo sight
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.088, 0.105, 0.44), Vector3(0.0, 0.005, -0.26), body_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.094, 0.045, 0.36), Vector3(0.0, 0.048, -0.28), shroud_mat)
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.48, 0.028, 12), Vector3(0.0, 0.036, -0.59), barrel_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.024, 0.024, 0.40, Vector3(0.0, -0.022, -0.54), trim_mat, 10, Vector3(90.0, 0.0, 0.0))
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.098, 0.068, 0.22), Vector3(0.0, -0.026, -0.52), grip_mat, Vector3.ZERO, -1.0, true)
			for v_i: int in range(3):
				_add_box(weapon_pivot, Vector3(0.098, 0.016, 0.032), Vector3(0.0, 0.036, -0.44 - float(v_i) * 0.09), coil_mat)
			_add_holo_optic(weapon_pivot, Vector3(0.0, 0.094, -0.24), 0.95, body_mat, holo_reticle)
			muzzle_z = -0.84

		"Sniper", "DMR":
			var is_sniper: bool = cls == "Sniper"
			var blen: float = 0.68 if is_sniper else 0.48
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.078, 0.105, 0.48), Vector3(0.0, 0.005, -0.28), body_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.084, 0.048, 0.44), Vector3(0.0, 0.048, -0.32), shroud_mat)
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(blen, 0.022, 12), Vector3(0.0, 0.028, -0.50 - blen * 0.42), barrel_mat, Vector3(90.0, 0.0, 0.0))
			# Flared muzzle brake
			_add_box(weapon_pivot, Vector3(0.062, 0.044, 0.085), Vector3(0.0, 0.028, -0.52 - blen * 0.85), trim_mat)
			# Sculpted telescopic scope with glowing objective ring & twin mounts
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.34 if is_sniper else 0.22, 0.028, 14), Vector3(0.0, 0.118, -0.26), barrel_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.032, 0.032, 0.025, Vector3(0.0, 0.118, -0.43 if is_sniper else -0.37), coil_mat, 12, Vector3(90.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.022, 0.048, 0.024), Vector3(0.0, 0.082, -0.20), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.022, 0.048, 0.024), Vector3(0.0, 0.082, -0.34), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.048, 0.15, 0.095), Vector3(0.0, -0.12, -0.26), trim_mat)
			_add_box(weapon_pivot, Vector3(0.088, 0.016, blen * 0.65), Vector3(0.0, 0.032, -0.62), coil_mat)
			muzzle_z = -0.56 - blen * 0.85

		"LMG":
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.11, 0.13, 0.54), Vector3(0.0, 0.0, -0.30), body_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.118, 0.052, 0.48), Vector3(0.0, 0.055, -0.34), shroud_mat)
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.48, 0.030, 12), Vector3(0.0, 0.03, -0.73), barrel_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.095, 0.095, 0.15, Vector3(0.0, -0.13, -0.32), trim_mat, 14, Vector3(0.0, 0.0, 90.0))
			_add_box(weapon_pivot, Vector3(0.122, 0.022, 0.36), Vector3(0.0, 0.062, -0.44), coil_mat)
			_add_holo_optic(weapon_pivot, Vector3(0.0, 0.108, -0.24), 1.05, body_mat, holo_reticle)
			muzzle_z = -0.98

		"Energy":
			# Twin magnetic plasma accelerator rails + 4 beveled containment rings + holo optic
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.095, 0.12, 0.48), Vector3(0.0, 0.0, -0.28), body_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.105, 0.048, 0.42), Vector3(0.0, 0.052, -0.28), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.026, 0.036, 0.48), Vector3(-0.048, 0.03, -0.64), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.026, 0.036, 0.48), Vector3(0.048, 0.03, -0.64), shroud_mat)
			var coil_ring: ArrayMesh = HqAssetKit.make_portal_ring_mesh(0.032, 0.046, 0.034, 14)
			for ci: int in range(4):
				HqAssetKit.add_mesh(weapon_pivot, coil_ring, Vector3(0.0, 0.03, -0.48 - float(ci) * 0.105), coil_mat, Vector3(90.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.065, 0.08, 0.14), Vector3(0.0, -0.09, -0.26), trim_mat)
			_add_holo_optic(weapon_pivot, Vector3(0.0, 0.102, -0.24), 0.96, body_mat, holo_reticle)
			muzzle_z = -0.92

		"Launcher":
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.84, 0.090, 14), Vector3(0.0, 0.04, -0.40), body_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.102, 0.102, 0.24, Vector3(0.0, 0.04, -0.34), shroud_mat, 14, Vector3(90.0, 0.0, 0.0))
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_nozzle_mesh(0.115, 0.15, 14), Vector3(0.0, 0.04, -0.86), trim_mat, Vector3(-90.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.072, 0.072, 0.06, Vector3(0.0, 0.04, -0.90), coil_mat, 12, Vector3(90.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.07, 0.08, 0.16), Vector3(-0.10, 0.11, -0.34), shroud_mat)
			muzzle_z = -0.96

		"Bow":
			var is_xbow: bool = wid.contains("xbow")
			if is_xbow:
				HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.068, 0.078, 0.54), Vector3(0.0, 0.0, -0.32), body_mat, Vector3.ZERO, -1.0, true)
				_add_box(weapon_pivot, Vector3(0.54, 0.036, 0.055), Vector3(0.0, 0.02, -0.54), shroud_mat)
				_add_box(weapon_pivot, Vector3(0.50, 0.012, 0.012), Vector3(0.0, 0.02, -0.32), coil_mat)
				_add_cyl(weapon_pivot, 0.012, 0.012, 0.52, Vector3(0.0, 0.052, -0.46), coil_mat, 8, Vector3(90.0, 0.0, 0.0))
			else:
				HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_grip_mesh(Vector3(0.044, 0.24, 0.065)), Vector3(0.0, 0.0, -0.42), body_mat)
				_add_box(weapon_pivot, Vector3(0.032, 0.36, 0.042), Vector3(0.0, 0.26, -0.38), shroud_mat, Vector3(-22.0, 0.0, 0.0))
				_add_box(weapon_pivot, Vector3(0.032, 0.36, 0.042), Vector3(0.0, -0.26, -0.38), shroud_mat, Vector3(22.0, 0.0, 0.0))
				_add_cyl(weapon_pivot, 0.007, 0.007, 0.72, Vector3(0.0, 0.0, -0.28), coil_mat, 6)
				_add_cyl(weapon_pivot, 0.011, 0.011, 0.56, Vector3(0.0, 0.02, -0.46), coil_mat, 6, Vector3(90.0, 0.0, 0.0))
			muzzle_z = -0.78

		_:
			# Sleek Multi-Part Sci-Fi Assault Rifle (default Vanguard Pulse AR!)
			# 1. Sculpted Vented Lower & Upper Receiver + Chamfered Side Cheek Plates
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.068, 0.088, 0.44), Vector3(0.0, -0.005, -0.24), body_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.076, 0.052, 0.46), Vector3(0.0, 0.044, -0.26), shroud_mat)
			_add_box(weapon_pivot, Vector3(0.084, 0.028, 0.34), Vector3(0.0, 0.025, -0.30), body_mat)
			# Buttstock & Cheek Rest extending toward shoulder
			_add_box(weapon_pivot, Vector3(0.054, 0.075, 0.18), Vector3(0.0, -0.015, 0.04), grip_mat)
			# 2. Ventilated Forward Handguard / Barrel Shroud + 4 Glowing Cooling Conduits
			HqAssetKit.add_beveled_box(weapon_pivot, Vector3(0.064, 0.068, 0.28), Vector3(0.0, 0.024, -0.58), shroud_mat, Vector3.ZERO, -1.0, true)
			_add_box(weapon_pivot, Vector3(0.072, 0.024, 0.26), Vector3(0.0, -0.006, -0.56), body_mat)
			for v_i: int in range(4):
				var vz: float = -0.47 - float(v_i) * 0.062
				_add_box(weapon_pivot, Vector3(0.074, 0.016, 0.026), Vector3(0.0, 0.036, vz), coil_mat)
			# 3. Fluted Machined Barrel + Stepped Muzzle Brake
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_barrel_mesh(0.24, 0.019, 12), Vector3(0.0, 0.028, -0.79), barrel_mat, Vector3(90.0, 0.0, 0.0))
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_nozzle_mesh(0.025, 0.072, 10), Vector3(0.0, 0.028, -0.90), trim_mat, Vector3(-90.0, 0.0, 0.0))
			# 4. Sculpted Angled Magazine with Glowing Ammo Strip + Ergonomic Pistol Grip + Angled Foregrip
			_add_box(weapon_pivot, Vector3(0.044, 0.175, 0.074), Vector3(0.0, -0.125, -0.34), barrel_mat, Vector3(-15.0, 0.0, 0.0))
			_add_box(weapon_pivot, Vector3(0.048, 0.12, 0.016), Vector3(0.0, -0.125, -0.34), coil_mat, Vector3(-15.0, 0.0, 0.0))
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_grip_mesh(Vector3(0.048, 0.14, 0.070)), Vector3(0.0, -0.105, -0.10), grip_mat, Vector3(17.0, 0.0, 0.0))
			HqAssetKit.add_mesh(weapon_pivot, HqAssetKit.make_grip_mesh(Vector3(0.042, 0.075, 0.052)), Vector3(0.0, -0.055, -0.58), grip_mat, Vector3(-28.0, 0.0, 0.0))
			# 5. Top Tactical Rail + Open-Frame Holographic Reflex Optic with Crisp Reticle Shader
			_add_box(weapon_pivot, Vector3(0.036, 0.014, 0.38), Vector3(0.0, 0.074, -0.30), barrel_mat)
			_add_holo_optic(weapon_pivot, Vector3(0.0, 0.102, -0.22), 1.0, body_mat, holo_reticle)
			# 6. Rear Diegetic Glowing Ammo Bar & Side Charging Handle
			_add_box(weapon_pivot, Vector3(0.046, 0.022, 0.012), Vector3(0.0, 0.052, -0.025), coil_mat, Vector3(-18.0, 0.0, 0.0))
			_add_cyl(weapon_pivot, 0.008, 0.008, 0.045, Vector3(-0.048, 0.045, -0.34), trim_mat, 8, Vector3(0.0, 0.0, 90.0))
			muzzle_z = -0.92

	# Compute per-weapon ADS optic alignment so sights center cleanly on camera (0, 0)
	_muzzle_local_pos = Vector3(0.0, 0.03, muzzle_z)
	match cls:
		"Pistol":
			_ads_pos = Vector3(0.0, -0.080, -0.22)
		"SMG":
			_ads_pos = Vector3(0.0, -0.091, -0.22)
		"Shotgun":
			_ads_pos = Vector3(0.0, -0.099, -0.24)
		"Sniper", "DMR":
			_ads_pos = Vector3(0.0, -0.118, -0.20)
		"LMG":
			_ads_pos = Vector3(0.0, -0.113, -0.24)
		"Energy":
			_ads_pos = Vector3(0.0, -0.107, -0.24)
		"Launcher":
			_ads_pos = Vector3(0.06, -0.110, -0.24)
		"Bow":
			_ads_pos = Vector3(0.0, -0.055, -0.24)
		"Melee":
			_ads_pos = Vector3(0.24, -0.20, -0.36)
		_:
			_ads_pos = Vector3(0.0, -0.107, -0.24)

	# Muzzle light & 3D muzzle flash star
	if is_instance_valid(muzzle_light):
		muzzle_light.position = _muzzle_local_pos
		muzzle_light.light_color = elem_col.lightened(0.35)

	if cls != "Melee":
		_muzzle_flash_mesh = MeshInstance3D.new()
		var fm: SphereMesh = SphereMesh.new()
		fm.radius = 0.07
		fm.height = 0.15
		_muzzle_flash_mesh.mesh = fm
		_muzzle_flash_mesh.position = Vector3(0.0, 0.03, muzzle_z - 0.03)
		_muzzle_flash_mesh.material_override = ArchitecturalKit.make_pbr_mat("crystal", elem_col.lightened(0.45), 0.1, 0.0, elem_col.lightened(0.45), 2.5)
		_muzzle_flash_mesh.visible = false
		weapon_pivot.add_child(_muzzle_flash_mesh)


func _add_holo_optic(parent: Node3D, pos: Vector3, sc: float, frame_mat: Material, reticle_shader_mat: Material) -> void:
	var h: Node3D = Node3D.new()
	h.position = pos
	h.scale = Vector3(sc, sc, sc)
	# Beveled base mount + chamfered hood struts
	_add_box(h, Vector3(0.058, 0.016, 0.098), Vector3(0.0, -0.022, 0.0), frame_mat)
	_add_box(h, Vector3(0.009, 0.046, 0.080), Vector3(-0.026, 0.004, 0.0), frame_mat)
	_add_box(h, Vector3(0.009, 0.046, 0.080), Vector3(0.026, 0.004, 0.0), frame_mat)
	_add_box(h, Vector3(0.060, 0.009, 0.080), Vector3(0.0, 0.028, 0.0), frame_mat)
	# Crisp shader-driven holographic optic lens quad
	var lens: MeshInstance3D = MeshInstance3D.new()
	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(0.044, 0.040)
	lens.mesh = qm
	lens.position = Vector3(0.0, 0.005, 0.0)
	lens.material_override = reticle_shader_mat
	h.add_child(lens)
	parent.add_child(h)


func dark_metal_or(fallback: Material) -> Material:
	return fallback


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return HqAssetKit.add_beveled_box(parent, sz, pos, mat, rot_deg)


func _add_cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 8, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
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
	parent.add_child(mi)
	return mi


func _apply_camera_mode() -> void:
	if is_instance_valid(fp_camera):
		fp_camera.current = not is_third_person
	if is_instance_valid(tp_camera):
		tp_camera.current = is_third_person
	if is_instance_valid(player_model):
		player_model.visible = is_third_person
	if is_instance_valid(weapon_pivot):
		weapon_pivot.visible = (not is_third_person) and (mech_timer <= 0.0) and (not is_scoped_overlay_active())


func toggle_camera_view() -> void:
	is_third_person = not is_third_person
	_apply_camera_mode()


func get_active_camera() -> Camera3D:
	return tp_camera if is_third_person else fp_camera


func _can_control_combat() -> bool:
	if _inventory_open(): return false
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		return true
	return DisplayServer.is_touchscreen_available() or bool(GameState.settings.get("show_touch_controls", false))


func get_scope_profile() -> Dictionary:
	var wid: String = GameState.get_active_weapon_id()
	var w: Dictionary = Registry.get_weapon(wid)
	var cls: String = str(w.get("class", "Rifle"))
	var atts: Dictionary = GameState.weapon_attachments.get(wid, {})
	var optic_id: String = str(atts.get("Optic", ""))
	if bool(w.get("is_melee", false)):
		return {"scoped": false, "style": "none", "zoom_fov_mult": 1.0, "spread_mult": 1.0, "sens_mult": 1.0}
	if cls == "Sniper":
		return {"scoped": true, "style": "thermal" if optic_id == "thermal_3x" else "sniper", "zoom_fov_mult": 0.30, "spread_mult": 0.12, "sens_mult": 0.36}
	if optic_id == "thermal_3x":
		return {"scoped": true, "style": "thermal", "zoom_fov_mult": 0.42, "spread_mult": 0.22, "sens_mult": 0.48}
	if cls == "DMR":
		return {"scoped": true, "style": "dmr", "zoom_fov_mult": 0.48, "spread_mult": 0.20, "sens_mult": 0.54}
	if optic_id == "holo_sight":
		return {"scoped": false, "style": "holo", "zoom_fov_mult": 0.65, "spread_mult": 0.36, "sens_mult": 0.68}
	return {"scoped": false, "style": "iron", "zoom_fov_mult": 0.72, "spread_mult": 0.42, "sens_mult": 0.72}


func is_scoped_overlay_active() -> bool:
	var prof: Dictionary = get_scope_profile()
	return bool(prof["scoped"]) and ads_blend >= 0.68 and is_ads and mech_timer <= 0.0 and not build_mode and reload_timer <= 0.0


func get_muzzle_world_position() -> Vector3:
	var cam: Camera3D = get_active_camera()
	if not is_instance_valid(cam):
		return global_position + Vector3(0.0, 1.4, 0.0)
	var cam_fwd: Vector3 = -cam.global_transform.basis.z
	if is_scoped_overlay_active():
		return cam.global_position + (-cam.global_transform.basis.y) * 0.12 + cam_fwd * 0.65
	if not is_third_person and is_instance_valid(weapon_pivot) and weapon_pivot.visible:
		if is_instance_valid(muzzle_light):
			return muzzle_light.global_position
		return weapon_pivot.to_global(_muzzle_local_pos)
	var right_v: Vector3 = global_transform.basis.x
	var fwd_v: Vector3 = -global_transform.basis.z
	return global_position + Vector3(0.0, 1.38, 0.0) + right_v * 0.36 + fwd_v * 0.55


func get_effective_spread(stats: Dictionary) -> float:
	if bool(stats.get("is_melee", false)):
		return 0.0
	var base_spread: float = float(stats.get("spread", 0.015))
	var prof: Dictionary = get_scope_profile()
	var ads_mult: float = lerpf(1.0, float(prof["spread_mult"]), ads_blend)
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var move_pen: float = clampf(horiz_spd / 12.0, 0.0, 1.0) * 0.010 * (1.0 - ads_blend * 0.65)
	var air_pen: float = (0.014 if not is_on_floor() else 0.0) * (1.0 - ads_blend * 0.45)
	var crouch_mult: float = 0.78 if is_crouching and is_on_floor() else 1.0
	return maxf(0.0005, (base_spread + move_pen + air_pen + spread_bloom) * ads_mult * crouch_mult)


func get_aim_ray(max_range: float) -> Dictionary:
	var cam: Camera3D = get_active_camera()
	if not is_instance_valid(cam):
		var fb_org: Vector3 = global_position + Vector3(0.0, 1.5, 0.0)
		var fb_dir: Vector3 = -global_transform.basis.z
		return {
			"origin": fb_org, "dir": fb_dir, "aim_point": fb_org + fb_dir * max_range,
			"muzzle_pos": fb_org + fb_dir * 0.6, "cam_right": global_transform.basis.x,
			"cam_up": Vector3.UP, "hit_dist": max_range,
		}
	var cam_org: Vector3 = cam.global_position
	var cam_dir: Vector3 = (-cam.global_transform.basis.z).normalized()
	var cam_right: Vector3 = cam.global_transform.basis.x.normalized()
	var cam_up: Vector3 = cam.global_transform.basis.y.normalized()
	# In 3rd-person, start the aim ray slightly past the player plane so it never hits walls behind the player
	var ray_start: Vector3 = cam_org
	if is_third_person:
		var cam_to_player: float = maxf(0.0, (global_position + Vector3(0.0, 1.35, 0.0) - cam_org).dot(cam_dir))
		ray_start = cam_org + cam_dir * (cam_to_player + 0.35)
	var aim_point: Vector3 = ray_start + cam_dir * max_range
	var hit_dist: float = max_range
	if is_inside_tree() and get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_start, ray_start + cam_dir * max_range)
		q.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			aim_point = hit["position"]
			hit_dist = ray_start.distance_to(aim_point)
	return {
		"origin": ray_start,
		"dir": cam_dir,
		"aim_point": aim_point,
		"muzzle_pos": get_muzzle_world_position(),
		"cam_right": cam_right,
		"cam_up": cam_up,
		"hit_dist": hit_dist,
	}


func get_crosshair_state() -> Dictionary:
	var stats: Dictionary = get_current_weapon_stats()
	var prof: Dictionary = get_scope_profile()
	var cam: Camera3D = get_active_camera()
	var fov: float = cam.fov if is_instance_valid(cam) else float(GameState.settings.get("fov", 72.0))
	var scoped_now: bool = is_scoped_overlay_active()
	var aim_dist: float = 0.0
	if scoped_now:
		aim_dist = float(get_aim_ray(float(stats.get("range", 160.0)))["hit_dist"])
	return {
		"spread_rad": get_effective_spread(stats),
		"fov": fov,
		"ads_blend": ads_blend,
		"is_ads": is_ads,
		"scoped": scoped_now,
		"scope_style": str(prof["style"]),
		"weapon_class": str(stats.get("class", "Rifle")),
		"element_color": Registry.get_element_color(str(stats.get("element", "Kinetic"))),
		"reloading": reload_timer > 0.0,
		"reload_progress": 1.0 - (reload_timer / maxf(0.1, reload_duration)) if reload_timer > 0.0 else 0.0,
		"is_melee": bool(stats.get("is_melee", false)),
		"build_mode": build_mode,
		"can_aim": _can_control_combat(),
		"aim_distance": aim_dist,
		"camera_yaw": global_rotation.y,
	}


func set_touch_move(vec: Vector2) -> void:
	_touch_move = vec


func add_look_delta(delta_xy: Vector2) -> void:
	var prof: Dictionary = get_scope_profile()
	var sens_mult: float = lerpf(1.0, float(prof["sens_mult"]), ads_blend)
	var eff_sens: float = mouse_sensitivity * sens_mult
	rotate_y(-delta_xy.x * eff_sens)
	pitch = clampf(pitch - delta_xy.y * eff_sens, deg_to_rad(-82.0), deg_to_rad(82.0))
	if is_instance_valid(head):
		head.rotation.x = pitch
	_look_sway.x = clampf(_look_sway.x + delta_xy.x * 0.012, -1.0, 1.0)
	_look_sway.y = clampf(_look_sway.y + delta_xy.y * 0.012, -1.0, 1.0)


func _inventory_open() -> bool:
	var main := get_tree().current_scene
	return main != null and main.has_method("gameplay_blocked") and main.gameplay_blocked()


func _unhandled_input(event: InputEvent) -> void:
	if _inventory_open() or GameState.session.is_committing(): return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK and GameState.session.is_active(): return
	if GameState.session.is_settling() or GameState.session.is_debrief():
		return
	if not is_instance_valid(mounted_contraption) and get_parent().construction.input(event):
		get_viewport().set_input_as_handled()
		return
	if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			_drag_looking = event.pressed
		elif event is InputEventMouseMotion and _drag_looking:
			add_look_delta(event.relative)
		if event is InputEventMouse and not (DisplayServer.is_touchscreen_available() or bool(GameState.settings.get("show_touch_controls", false))):
			return
	else:
		_drag_looking = false

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		add_look_delta(event.relative)
		return

	if event.is_action_pressed("camera_toggle"):
		toggle_camera_view()
	elif event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		interact_requested.emit()
	elif event.is_action_pressed("quick_heal"):
		use_quick_heal()
	elif event.is_action_pressed("inspect"):
		inspect_timer = 1.25
	elif event.is_action_pressed("reload"):
		start_reload()
	elif event.is_action_pressed("ability_move"):
		trigger_ability("Movement")
	elif event.is_action_pressed("ability_tactical"):
		trigger_ability("Tactical")
	elif event.is_action_pressed("ability_utility"):
		trigger_ability("Utility")
	elif event.is_action_pressed("ability_ultimate"):
		trigger_ability("Ultimate")
	elif event.is_action_pressed("vehicle_lights") and is_instance_valid(mounted_contraption):
		if mounted_contraption.has_method("toggle_headlights"):
			mounted_contraption.call("toggle_headlights")
	elif event.is_action_pressed("weapon_next"):
		cycle_weapon(1)
	elif event.is_action_pressed("weapon_prev"):
		cycle_weapon(-1)
	else:
		for i: int in range(9):
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				if i < 3: select_hotbar_slot(i)
				else: use_bound_item(str(i + 1))
				break


func use_bound_item(binding: String) -> void:
	var key: String = GameState.kit.shortcuts.get(binding, "")
	if not GameState.session.can_use_field_items() or key.is_empty(): return
	var source := "tactical_rig" if GameState.tactical_rig.has(key) else "raid_bag"
	if not GameState.get_compartment_dict(source).has(key):
		EventBus.notification_pushed.emit("No carried " + key, "#fbbf24")
		return
	use_carried_item(source, key)


func use_carried_item(source: String, key: String) -> void:
	if not GameState.session.can_use_field_items() or source not in ["tactical_rig", "raid_bag"]: return
	if not GameState.get_compartment_dict(source).has(key): return
	var drone_id := GameState.get_drone_id_for_display_name(key)
	if not drone_id.is_empty():
		get_parent().deploy_collector_drone(drone_id)
	elif RaidSession.AMMO_CRATE_GRANTS.has(key):
		if GameState.unpack_ammo_crate(source,key).ok: AudioManager.play_sfx("reload_lock")
	elif GameState.is_potion_item(key): drink_potion(key)
	elif key == "Portable EMP Mine": get_parent().deploy_emp_mine()
	elif key == "Tactical Signal Flare": get_parent().use_signal_flare()
	elif key in ["Combat Stim","Cryo Grenade Pack"]:
		var stock := GameState.get_compartment_dict(source)
		if int(stock.get(key,0)) < 1: return
		stock[key] -= 1
		if stock[key] == 0: stock.erase(key)
		GameState._clamp_raid_fir_to_carried(key)
		if key == "Combat Stim":
			GameState.active_buffs["dmg_boost"] = maxf(15.0,float(GameState.active_buffs.get("dmg_boost",0)))
			AudioManager.play_sfx("potion_drink")
		else:
			var target: Vector3 = get_aim_ray(26.0).aim_point
			get_parent()._apply_aoe_damage(target,5.5,65.0,"Ice",{})
			get_parent().vfx_pool.spawn_burst(target,Color("#67e8f9"),18,7.0)
			get_parent().emit_noise(target,55.0)
		EventBus.inventory_changed.emit()
	elif key in ["Field Medkit","Nano-Shield Cell","Bandage Roll"] or GameState.is_meal_item(key):
		use_quick_heal(source, key)
	else: EventBus.notification_pushed.emit("Use %s at its destination." % key, "#94a3b8")


func select_hotbar_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= GameState.hotbar_weapons.size():
		return
	if GameState.hotbar_weapons[slot_idx].is_empty():
		return
	GameState.active_hotbar_slot = slot_idx
	EventBus.active_weapon_changed.emit(slot_idx, GameState.hotbar_weapons[slot_idx])


func cycle_weapon(dir: int) -> void:
	var cur: int = GameState.active_hotbar_slot
	for step: int in range(1, 4):
		var idx: int = (cur + dir * step + 3) % 3
		if not GameState.hotbar_weapons[idx].is_empty():
			select_hotbar_slot(idx)
			return


func get_current_weapon_stats() -> Dictionary:
	var wid: String = GameState.get_active_weapon_id()
	var atts: Dictionary = GameState.weapon_attachments.get(wid, {})
	var temper: int = int(GameState.weapon_temper.get(wid, 0))
	var max_d: float = DurabilityEngine.get_max_durability(wid, temper)
	var cur_d: float = float(GameState.weapon_durability.get(wid, max_d))
	var melee_muts: Array = ["Blade Mastery"] if GameState.has_mutator("Blade Mastery") else []
	var stats: Dictionary = CombatPipeline.compute_weapon_stats(wid, atts, temper, cur_d / maxf(1.0, max_d), {}, melee_muts)
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "weapon", "weapon_id": wid})
	stats["dmg"] = float(stats["dmg"]) * float(eff["damage_mult"])
	stats["crit_chance"] = float(stats.get("crit_chance", 0.12)) + float(eff["crit_bonus"])
	return stats


func get_ammo_in_mag(weapon_id: String, max_mag: int) -> int:
	if GameState.in_raid: return GameState.kit.remaining(weapon_id)
	if not mag_ammo.has(weapon_id):
		mag_ammo[weapon_id] = max_mag
	return int(mag_ammo[weapon_id])


func start_reload() -> void:
	var stats: Dictionary = get_current_weapon_stats()
	if bool(stats["is_melee"]) or reload_timer > 0.0:
		return
	var wid: String = str(stats["id"])
	var max_m: int = int(stats["mag"])
	if get_ammo_in_mag(wid, max_m) >= max_m:
		return
	var ammo_cls: String = GameState.get_ammo_class_for_weapon(wid)
	if GameState.in_raid and not ammo_cls.is_empty():
		var reload_plan: Dictionary = GameState.kit.reload_preview(wid)
		if int(reload_plan.get("transfer", 0)) <= 0:
			EventBus.notification_pushed.emit("Out of %s reserve ammo! Loot Ammo Crates or enemy satchels." % ammo_cls, "#fb7185")
			AudioManager.play_sfx("ui_click")
			return
	is_ads = false
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "reload", "weapon_id": wid})
	reload_duration = float(stats["reload"]) / maxf(0.4, float(eff["reload_speed_mult"]))
	reload_timer = reload_duration
	AudioManager.play_sfx("reload_click")


func get_build_aim_point() -> Vector3:
	var cam: Camera3D = get_active_camera()
	var p: Vector3 = (cam.global_position + (-cam.global_transform.basis.z) * 7.5) if is_instance_valid(cam) else (global_position + (-global_transform.basis.z) * 7.5)
	var ground_y: float = BiomeKits.get_terrain_height(p.x, p.z)
	p.y = maxf(ground_y, p.y)
	return BuildingEngine.snap_position(p)


func use_quick_heal(source: String = "", selected: String = "") -> void:
	if med_channel_active or GameState.session.is_settling() or GameState.session.is_debrief():
		return
	var in_active_raid: bool = GameState.session.is_active() or GameState.in_raid
	var need_hp: bool = health < max_health - 0.5
	var need_shield: bool = shield < max_shield - 0.5
	var pick: Dictionary = InventoryEngine.pick_best_quick_heal_for_state(
		GameState.tactical_rig if selected.is_empty() else ({selected:1} if source == "tactical_rig" else {}),
		GameState.raid_bag if selected.is_empty() else ({selected:1} if source == "raid_bag" else {}),
		GameState.stash,
		GameState.meals_owned,
		is_bleeding,
		is_fractured,
		need_hp,
		need_shield,
		not in_active_raid
	)
	if not selected.is_empty() and GameState.is_meal_item(selected):
		pick = InventoryEngine._pick_carried_or_home_meal({selected:1} if source == "tactical_rig" else {}, {selected:1} if source == "raid_bag" else {}, {}, false, false, false)
	if pick.is_empty():
		if not is_bleeding and not is_fractured and not need_hp and not need_shield:
			EventBus.notification_pushed.emit("Health & shield full — no treatment needed.", "#94a3b8")
		elif in_active_raid:
			EventBus.notification_pushed.emit("No carried treatment", "#fb7185")
		else:
			EventBus.notification_pushed.emit("No healing items available!", "#fb7185")
		return
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "heal"})
	var ch_time: float = float(pick.get("channel_time", 2.0)) / maxf(0.4, float(eff["heal_speed_mult"]))
	pick["run_id"] = GameState.session.active_run_id if in_active_raid else 0
	pick["was_raid"] = in_active_raid
	med_channel_spec = pick
	med_channel_duration = maxf(0.35, ch_time)
	med_channel_timer = med_channel_duration
	med_channel_active = true
	is_ads = false
	AudioManager.play_sfx("ui_click")


func cancel_med_channel(silent: bool = false) -> void:
	if not med_channel_active:
		return
	med_channel_active = false
	med_channel_timer = 0.0
	med_channel_duration = 0.0
	med_channel_spec = {}
	if not silent:
		EventBus.notification_pushed.emit("Medical channel cancelled (item preserved).", "#fbbf24")


func _complete_med_channel() -> void:
	var pick: Dictionary = med_channel_spec
	med_channel_active = false
	med_channel_timer = 0.0
	med_channel_duration = 0.0
	med_channel_spec = {}
	if pick.is_empty():
		return
	# Verify active run & phase still match; if already settled/changed, grant nothing and debit nothing
	var was_raid: bool = bool(pick.get("was_raid", false))
	var expected_run: int = int(pick.get("run_id", 0))
	if was_raid:
		if not GameState.session.is_run_current(expected_run) and not GameState.in_raid:
			return
		if GameState.session.is_settling() or GameState.session.is_debrief():
			return
	var src: String = str(pick["source"])
	var item_id: String = str(pick["id"])
	if was_raid and not (src in ["tactical_rig", "raid_bag"]):
		return
	if src == "meal":
		if int(GameState.meals_owned.get(item_id, 0)) <= 0:
			return
		var rem_m: int = int(GameState.meals_owned.get(item_id, 0)) - 1
		if rem_m <= 0:
			GameState.meals_owned.erase(item_id)
		else:
			GameState.meals_owned[item_id] = rem_m
	elif src == "tactical_rig":
		var rem_r: int = int(GameState.tactical_rig.get(item_id, 0)) - 1
		if rem_r < 0:
			return
		if rem_r <= 0:
			GameState.tactical_rig.erase(item_id)
		else:
			GameState.tactical_rig[item_id] = rem_r
		GameState._clamp_raid_fir_to_carried(item_id)
	elif src == "raid_bag":
		var rem: int = int(GameState.raid_bag.get(item_id, 0)) - 1
		if rem < 0:
			return
		if rem <= 0:
			GameState.raid_bag.erase(item_id)
		else:
			GameState.raid_bag[item_id] = rem
		GameState._clamp_raid_fir_to_carried(item_id)
	else:
		var rem2: int = int(GameState.stash.get(item_id, 0)) - 1
		if rem2 < 0:
			return
		if rem2 <= 0:
			GameState.stash.erase(item_id)
		else:
			GameState.stash[item_id] = rem2

	var hp_add: float = float(pick.get("hp", 0.0))
	var sh_add: float = float(pick.get("shield", 0.0))
	health = minf(max_health, health + hp_add)
	shield = minf(max_shield, shield + sh_add)
	var cleared_tags: Array[String] = []
	if bool(pick.get("clears_bleed", false)) and is_bleeding:
		is_bleeding = false
		cleared_tags.append("BLEED CLEARED")
	if bool(pick.get("clears_fracture", false)) and is_fractured:
		is_fractured = false
		cleared_tags.append("FRACTURE SPLINTED")
	var buff: String = str(pick.get("buff", ""))
	if not buff.is_empty():
		GameState.active_buffs[buff] = maxf(float(GameState.active_buffs.get(buff, 0)), float(pick.get("duration", 25.0)))
	AudioManager.play_sfx("potion_drink")
	GameState.add_xp(18, "Survival")
	EventBus.player_healed.emit(hp_add, sh_add)
	EventBus.inventory_changed.emit()
	var suffix: String = (" — " + ", ".join(cleared_tags)) if not cleared_tags.is_empty() else ""
	EventBus.notification_pushed.emit("Applied %s%s" % [item_id, suffix], "#4ade80")


func drink_potion(potion_key: String) -> bool:
	if GameState.session.is_settling() or GameState.session.is_debrief():
		return false
	var res: Dictionary = GameState.consume_potion(potion_key)
	if not bool(res.get("ok", false)):
		EventBus.notification_pushed.emit("No carried %s available!" % potion_key, "#fb7185")
		return false
	var owned_key: String = str(res["key"])
	var pspec: Dictionary = res["spec"] as Dictionary

	var eff: String = str(pspec["effect"])
	var dur := BrewingEngine.duration(owned_key)
	GameState.active_buffs[eff] = maxf(dur, float(GameState.active_buffs.get(eff, 0)))

	# Apply immediate one-shot potion effects
	match eff:
		"acid_immune":
			clear_acid_dots()
		"shield_regen":
			shield = minf(max_shield, shield + 80.0)
			shield_regen_delay = 0.0
			EventBus.player_healed.emit(0.0, 80.0)

	AudioManager.play_sfx("potion_drink")
	GameState.add_xp(18, "Survival")
	EventBus.notification_pushed.emit("Drank %s (%.0fs)" % [owned_key, dur], str(pspec.get("color", "#4ade80")))
	return true


func apply_acid_dot(dps: float, duration: float) -> void:
	if GameState.active_buffs.has("acid_immune"):
		return
	acid_dot_dps = maxf(acid_dot_dps, dps)
	acid_dot_timer = maxf(acid_dot_timer, duration)


func clear_acid_dots() -> void:
	acid_dot_timer = 0.0
	acid_dot_dps = 0.0


func is_stealth_silent() -> bool:
	return GameState.active_buffs.has("stealth")


func set_ladder_zone(active: bool, center: Vector3 = Vector3.ZERO, min_y: float = 0.0, max_y: float = 0.0) -> void:
	if not active:
		is_climbing_ladder = false
		return
	if _ladder_exit_cd > 0.0:
		return
	_ladder_center = center
	_ladder_min_y = min_y
	_ladder_max_y = max_y
	if not is_climbing_ladder:
		is_climbing_ladder = true
		is_sliding = false
		jumps_used = 0
		velocity = Vector3.ZERO


func start_zipline(from_pos: Vector3, to_pos: Vector3) -> void:
	_zipline_from = from_pos
	_zipline_to = to_pos
	_zipline_dist = maxf(1.0, from_pos.distance_to(to_pos))
	_zipline_t = 0.0
	_zipline_active = true
	velocity = Vector3.ZERO
	AudioManager.play_sfx("zipline_whoosh")
	EventBus.notification_pushed.emit("Riding Zipline (%.0fm) — [Space] to jump off" % _zipline_dist, "#38bdf8")


func _spawn_aegis_dome() -> void:
	if is_instance_valid(_aegis_dome_node):
		_aegis_dome_node.queue_free()
	_aegis_dome_node = MeshInstance3D.new()
	_aegis_dome_node.name = "AegisDomeFX"
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 4.2
	sph.height = 4.2
	sph.is_hemisphere = true
	_aegis_dome_node.mesh = sph
	_aegis_dome_node.material_override = ArchitecturalKit.make_energy_mat(Color("#0ea5e9"), Color("#bae6fd"), 12.0, 0.75, 0.42, 1.5)
	add_child(_aegis_dome_node)
	_aegis_timer = 4.5


func _spawn_parry_aura() -> void:
	if is_instance_valid(_parry_fx_node):
		_parry_fx_node.queue_free()
	_parry_fx_node = MeshInstance3D.new()
	_parry_fx_node.name = "ParryAuraFX"
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 1.65
	sph.height = 2.6
	_parry_fx_node.mesh = sph
	_parry_fx_node.position = Vector3(0.0, 1.0, 0.0)
	_parry_fx_node.material_override = ArchitecturalKit.make_energy_mat(Color("#facc15"), Color("#fef08a"), 10.0, 2.2, 0.48, 2.0)
	add_child(_parry_fx_node)
	_parry_timer = 0.55


func _spawn_heavy_mech() -> void:
	if is_instance_valid(_mech_node):
		_mech_node.queue_free()
	_mech_node = Node3D.new()
	_mech_node.name = "HeavyMechWalker"
	var hull_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#475569"), 0.30, 0.68)
	var armor_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#f97316"), 0.32, 0.58, Color("#f97316"), 0.22)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#1e293b"), 0.42, 0.72)
	var core_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.12, 0.2, Color("#22d3ee"), 1.9)
	# Heavy armored walker chassis, twin legs, shoulder rocket pods, and rotary arm miniguns
	_add_box(_mech_node, Vector3(1.9, 1.4, 1.4), Vector3(0.0, 1.75, 0.0), hull_mat)
	_add_box(_mech_node, Vector3(1.4, 0.55, 0.4), Vector3(0.0, 1.95, -0.72), core_mat)
	for side: float in [-1.0, 1.0]:
		# Armored walker legs
		_add_box(_mech_node, Vector3(0.55, 1.25, 0.62), Vector3(side * 0.72, 0.65, 0.0), dark_mat)
		_add_box(_mech_node, Vector3(0.68, 0.36, 0.95), Vector3(side * 0.72, 0.18, -0.15), armor_mat)
		# Shoulder rocket pod
		_add_box(_mech_node, Vector3(0.62, 0.58, 0.95), Vector3(side * 1.15, 2.55, -0.05), armor_mat)
		_add_cyl(_mech_node, 0.14, 0.14, 0.2, Vector3(side * 1.15, 2.55, -0.58), core_mat, 8, Vector3(90.0, 0.0, 0.0))
		# Arm minigun cannon
		_add_box(_mech_node, Vector3(0.45, 0.52, 0.85), Vector3(side * 1.32, 1.52, -0.35), dark_mat)
		_add_cyl(_mech_node, 0.12, 0.14, 1.25, Vector3(side * 1.32, 1.52, -1.25), hull_mat, 10, Vector3(90.0, 0.0, 0.0))
		_add_cyl(_mech_node, 0.15, 0.15, 0.14, Vector3(side * 1.32, 1.52, -1.9), armor_mat, 10, Vector3(90.0, 0.0, 0.0))
	add_child(_mech_node)
	mech_timer = 22.0
	shield = minf(max_shield + 250.0, shield + 250.0)
	if is_instance_valid(weapon_pivot):
		weapon_pivot.visible = false
	if is_instance_valid(head):
		head.position.y = 2.15


func _end_heavy_mech() -> void:
	mech_timer = 0.0
	if is_instance_valid(_mech_node):
		_mech_node.queue_free()
		_mech_node = null
	if is_instance_valid(head):
		head.position.y = 1.62
	_apply_camera_mode()
	shield = minf(shield, max_shield)
	EventBus.notification_pushed.emit("Heavy Mech Walker expired — back on foot!", "#fbbf24")


func trigger_ability(slot: String) -> void:
	if float(ability_cooldowns.get(slot, 0.0)) > 0.0:
		return
	var ab_id: String = str(GameState.equipped_abilities.get(slot, ""))
	if not Registry.ABILITIES.has(ab_id):
		return
	var ab: Dictionary = Registry.ABILITIES[ab_id]
	var armor_stats: Dictionary = ArmorEngine.compute_armor_stats(GameState.equipped_armor)
	var skill_bonuses: Dictionary = GameState.compute_skill_bonuses()
	var cd: float = float(ab["cd"]) * float(armor_stats["cd_mult"]) * float(skill_bonuses["ability_cd_mult"])
	ability_cooldowns[slot] = cd
	GameState.add_xp(12, "Tech")

	var cam: Camera3D = get_active_camera()
	var origin: Vector3 = cam.global_position if is_instance_valid(cam) else (global_position + Vector3(0.0, 1.5, 0.0))
	var aim_dir: Vector3 = (-cam.global_transform.basis.z) if is_instance_valid(cam) else (-global_transform.basis.z)
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD

	# Compute aim hit position for world-targeted abilities
	var aim_pos: Vector3 = origin + aim_dir * 26.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ray_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * 80.0)
	ray_q.exclude = [get_rid()]
	var ray_hit: Dictionary = space.intersect_ray(ray_q)
	if not ray_hit.is_empty():
		aim_pos = ray_hit["position"]
	else:
		aim_pos.y = BiomeKits.get_terrain_height(aim_pos.x, aim_pos.z)

	match ab_id:
		"phase_blink":
			var target_p: Vector3 = global_position + fwd * 14.0
			var bq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), target_p + Vector3(0, 1.0, 0))
			bq.exclude = [get_rid()]
			var bhit: Dictionary = space.intersect_ray(bq)
			if not bhit.is_empty():
				target_p = (bhit["position"] as Vector3) - fwd * 0.9
			target_p.y = maxf(target_p.y, BiomeKits.get_terrain_height(target_p.x, target_p.z) + 0.6)
			global_position = target_p
		"tether_surge":
			var sky_dir: Vector3 = (aim_pos - global_position)
			if sky_dir.length() > 3.0 and sky_dir.length() <= 45.0:
				var flat_sky: Vector3 = Vector3(sky_dir.x, 0.0, sky_dir.z).normalized()
				velocity = flat_sky * 26.0 + Vector3(0.0, 11.5, 0.0)
			else:
				velocity += fwd * 24.0 + Vector3(0.0, 10.5, 0.0)
			GameState.active_buffs["speed_boost"] = maxf(float(GameState.active_buffs.get("speed_boost", 0.0)), 3.2)
		"wall_dash":
			velocity += fwd * 26.0 + Vector3(0.0, 2.6, 0.0)
		"rocket_hover":
			velocity.y = 14.5
			_hover_timer = 3.5
			_hover_fx_cd = 0.0
		"chrono_rewind":
			if _rewind_pos != Vector3.ZERO:
				global_position = _rewind_pos
				health = maxf(health, _rewind_hp)
		"aegis_dome":
			shield = minf(max_shield, shield + 65.0)
			_spawn_aegis_dome()
		"elemental_parry":
			_spawn_parry_aura()
		"cloak_field":
			GameState.active_buffs["stealth"] = 7.0
			GameState.active_buffs["shadow_crit"] = 7.0
		"berserk_fury":
			GameState.active_buffs["dmg_boost"] = 10.0
			GameState.active_buffs["berserk"] = 10.0
		"heavy_mech_drop":
			_spawn_heavy_mech()
		"phantom_overdrive":
			_invuln_timer = 6.0
			_phantom_timer = 6.0
			_phantom_slash_cd = 0.0
		_:
			pass

	ability_world_requested.emit(ab_id, origin, aim_dir, aim_pos)
	AudioManager.play_sfx("arcane_chime")
	EventBus.ability_used.emit(slot, ab_id, cd)
	EventBus.notification_pushed.emit("%s activated!" % str(ab["name"]), Registry.ELEMENTS.get(str(ab["element"]), {"color": "#38bdf8"})["color"])


func take_damage(amount: float, source_dir: Vector3 = Vector3.ZERO, is_storm: bool = false) -> void:
	receive_impact(amount,source_dir,"weather" if is_storm else "kinetic")

func receive_impact(amount: float, source_dir: Vector3, channel: String, region := "torso") -> Dictionary:
	if amount <= 0 or not is_finite(amount) or health<=0 or not DamageResolver.CHANNELS.has(channel): return {}
	if GameState.session.is_settling() or GameState.session.is_debrief(): return {}
	var is_storm: bool = DamageResolver.CHANNELS[channel] != "physical"
	if _invuln_timer > 0.0 and not is_storm:
		return {}
	if _parry_timer > 0.0 and not is_storm:
		_parry_timer = 0.0
		if is_instance_valid(_parry_fx_node):
			_parry_fx_node.queue_free()
			_parry_fx_node = null
		AudioManager.play_sfx("weakpoint_ping")
		EventBus.notification_pushed.emit("ELEMENTAL PARRY! 3x Reflected Crit!", "#facc15")
		parry_reflected.emit(source_dir, amount * 3.0)
		return {}
	var slot: String = ArmorEngine.REGIONS.get(region,"Chest")
	var uid := GameState.kit.armor_uid(slot)
	var condition := GameState.kit.armor_condition(uid)
	var piece := GameState.kit.armor_piece(uid)
	var mult := 1.0
	if DamageResolver.CHANNELS[channel] == "environment":
		var stats := ArmorEngine.compute_armor_stats(GameState.equipped_armor)
		mult = stats.storm_mult*(1.0-stats.hazard_resist)
		if GameState.active_buffs.has("thermal_resist"): mult *= 0.35
	elif not is_storm:
		if _aegis_timer>0: mult *= 0.40
		if mech_timer>0: mult *= 0.45
	var result := DamageResolver.resolve(amount,shield,health,channel,region,piece,condition,mult)
	shield_regen_delay = 4.5
	shield -= result.shield
	health -= result.health
	if result.shield>0 and shield<=0: AudioManager.play_sfx("shield_shatter")
	if result.health>0 and health<max_health*0.28: AudioManager.play_sfx("low_hp_pulse")
	if not GameState.session.can_use_field_items(): result.wear = 0.0
	if result.wear>0:
		var after: float = condition-result.wear
		GameState.kit.set_armor_condition(uid,after)
		EventBus.armor_hit.emit(slot,after,result.armor)
		for boundary in [0,25,50]:
			if condition>boundary and after<=boundary:
				EventBus.notification_pushed.emit("%s • %.1f%% • %s" % [PackGrid.label("armor:"+uid),after,"BROKEN" if after==0 else "REPAIR ADVISED"],"#fbbf24")
				break
	if GameState.session.can_use_field_items() and result.injury:
		if not is_bleeding and randf() < 0.24:
			is_bleeding = true
			EventBus.notification_pushed.emit("BLEEDING (-2.5 HP/s)! Press [H] to apply Bandage or Medkit!", "#fb7185")
		if not is_fractured and randf() < 0.14:
			is_fractured = true
			EventBus.notification_pushed.emit("FRACTURE (-22% Move Speed)! Press [H] for Field Medkit!", "#fbbf24")
	EventBus.player_damaged.emit(amount, source_dir, is_storm)
	EventBus.player_damage_resolved.emit(result.shield,result.health,source_dir,is_storm)
	return result


func _physics_process(delta: float) -> void:
	if GameState.session.is_settling() or GameState.session.is_debrief():
		velocity = Vector3.ZERO
		return
	# Tick Aegis Dome, Parry Aura, Invulnerability, Phantom Overdrive, Hover & Heavy Mech
	if _aegis_timer > 0.0:
		_aegis_timer -= delta
		if _aegis_timer <= 0.0 and is_instance_valid(_aegis_dome_node):
			_aegis_dome_node.queue_free()
			_aegis_dome_node = null
	if _parry_timer > 0.0:
		_parry_timer -= delta
		if _parry_timer <= 0.0 and is_instance_valid(_parry_fx_node):
			_parry_fx_node.queue_free()
			_parry_fx_node = null
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _hover_timer > 0.0:
		_hover_timer = maxf(0.0, _hover_timer - delta)
		_hover_fx_cd = maxf(0.0, _hover_fx_cd - delta)
		if _hover_fx_cd <= 0.0:
			_hover_fx_cd = 0.07
			ability_world_requested.emit("exo_hover_tick", global_position, Vector3.DOWN, global_position)
	if _phantom_timer > 0.0:
		_phantom_timer = maxf(0.0, _phantom_timer - delta)
		_phantom_slash_cd = maxf(0.0, _phantom_slash_cd - delta)
	if mech_timer > 0.0:
		mech_timer -= delta
		_mech_rocket_cd = maxf(0.0, _mech_rocket_cd - delta)
		if mech_timer <= 0.0:
			_end_heavy_mech()

	# Tick ability cooldowns & buffs
	for s: String in ability_cooldowns.keys():
		if float(ability_cooldowns[s]) > 0.0:
			ability_cooldowns[s] = maxf(0.0, float(ability_cooldowns[s]) - delta)
	BrewingEngine.tick_buffs(GameState.active_buffs, delta)

	# Chrono-Rewind breadcrumb sample
	_rewind_sample_t += delta
	if _rewind_sample_t >= 2.0:
		_rewind_sample_t = 0.0
		_rewind_pos = global_position
		_rewind_hp = health

	# Tick Acid / Spore DoT (cleansed by Antidote / acid_immune)
	if GameState.active_buffs.has("acid_immune"):
		acid_dot_timer = 0.0
		acid_dot_dps = 0.0
	elif acid_dot_timer > 0.0:
		acid_dot_timer = maxf(0.0, acid_dot_timer - delta)
		receive_impact(acid_dot_dps * delta, Vector3.ZERO, "corrosive")

	# Tick Bleeding Trauma DoT (-2.5 HP/s directly to health)
	if is_bleeding and GameState.in_raid:
		health = maxf(0.0, health - 2.5 * delta)

	# Tick Timed Medical Channel (Fire or Sprint safely cancels without consuming item)
	if med_channel_active:
		if not _inventory_open() and (Input.is_action_just_pressed("fire") or Input.is_action_just_pressed("sprint")):
			cancel_med_channel(false)
		else:
			med_channel_timer -= delta
			if med_channel_timer <= 0.0:
				_complete_med_channel()

	# Shield regen (Chrono Shield Elixir grants +14/s active regen immediately)
	shield_regen_delay = maxf(0.0, shield_regen_delay - delta)
	var has_shield_buff: bool = GameState.active_buffs.has("shield_regen")
	if (shield_regen_delay <= 0.0 or has_shield_buff) and shield < max_shield:
		var regen_rate: float = (14.0 if has_shield_buff else 7.0)*ArmorEngine.compute_armor_stats(GameState.equipped_armor).regen_mult
		shield = minf(max_shield, shield + regen_rate * delta)

	# Mounted vehicle delegation
	if is_instance_valid(mounted_contraption):
		is_ads = false
		is_climbing_ladder = false
		global_position = mounted_contraption.global_position + Vector3(0.0, 1.5, 0.0)
		_update_viewmodel(delta, 0.0)
		return

	# Active Zipline ride
	if _zipline_active:
		is_ads = false
		is_climbing_ladder = false
		if not _inventory_open() and Input.is_action_just_pressed("jump"):
			_zipline_active = false
			velocity.y = 8.5
			_update_viewmodel(delta, 0.0)
			return
		_zipline_t += (28.0 / _zipline_dist) * delta
		if _zipline_t >= 1.0:
			global_position = _zipline_to
			_zipline_active = false
			velocity = Vector3.ZERO
		else:
			global_position = _zipline_from.lerp(_zipline_to, _zipline_t)
		_update_viewmodel(delta, 0.0)
		return

	# Ladder climb exit cooldown
	if _ladder_exit_cd > 0.0:
		_ladder_exit_cd = maxf(0.0, _ladder_exit_cd - delta)

	# Smooth vertical ladder climbing (W/Space climbs up, S/C descends)
	if is_climbing_ladder:
		if _inventory_open():
			velocity = Vector3.ZERO
			return
		is_ads = false
		jumps_used = 0
		var climb_dir: float = 0.0
		if Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump"):
			climb_dir += 1.0
		if Input.is_action_pressed("move_back") or Input.is_action_pressed("crouch"):
			climb_dir -= 1.0
		var strafe_x: float = Input.get_axis("move_left", "move_right")
		var strafe_vec: Vector3 = transform.basis.x * strafe_x * 3.8
		velocity.x = strafe_vec.x
		velocity.z = strafe_vec.z
		velocity.y = climb_dir * 5.2
		move_and_slide()
		var horiz_d: float = Vector2(global_position.x - _ladder_center.x, global_position.z - _ladder_center.z).length()
		if climb_dir > 0.0 and global_position.y >= _ladder_max_y - 0.15:
			is_climbing_ladder = false
			_ladder_exit_cd = 0.35
			var fwd_step: Vector3 = -global_transform.basis.z
			fwd_step.y = 0.0
			if fwd_step.length_squared() > 0.001:
				velocity = fwd_step.normalized() * 4.5 + Vector3(0.0, 3.8, 0.0)
		elif (climb_dir < 0.0 and (is_on_floor() or global_position.y <= _ladder_min_y + 0.1)) or horiz_d > 1.35:
			is_climbing_ladder = false
			_ladder_exit_cd = 0.25
		_update_viewmodel(delta, absf(climb_dir) * 0.5)
		return

	# Movement input
	var move_2d: Vector2 = _touch_move
	if move_2d.length_squared() < 0.01:
		move_2d = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _inventory_open(): move_2d = Vector2.ZERO
	var wish: Vector3 = (transform.basis * Vector3(move_2d.x, 0.0, move_2d.y))
	wish.y = 0.0
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	if not _inventory_open():
		var stick_look: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if stick_look.length_squared() > 0.0025:
			add_look_delta(stick_look * 190.0 * delta)

	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "move"})
	var skill_bonuses: Dictionary = GameState.compute_skill_bonuses()
	var swift_bonus: float = 0.0
	var active_wid: String = GameState.get_active_weapon_id()
	var active_inf: Dictionary = GameState.weapon_infusions.get(active_wid, {})
	if str(active_inf.get("name", "")) == "Swiftness":
		var slv: int = clampi(int(active_inf.get("level", 1)) - 1, 0, 2)
		swift_bonus = float(Registry.INFUSIONS["Swiftness"]["values"][slv])
	var base_spd: float = float(GameState.get_active_rule_setting("move_speed", 8.5)) * float(eff["move_speed_mult"]) * (1.0 + swift_bonus) * weather_speed_mult
	if mech_timer > 0.0:
		base_spd *= 0.85
	if is_fractured:
		base_spd *= 0.78
	if med_channel_active:
		base_spd *= 0.55

	# Live Carry Weight & Encumbrance (LIGHT / HEAVY / OVERWEIGHT)
	var enc_state: String = "LIGHT"
	if GameState.in_raid:
		enc_state = str(GameState.get_carry_weight_info().get("state", "LIGHT"))
	var stam_drain_mult: float = (1.60 if enc_state == "OVERWEIGHT" else (1.25 if enc_state == "HEAVY" else 1.0)) * float(eff["sprint_stamina_mult"])
	var sprint_mult: float = (1.42 * 0.78) if enc_state == "OVERWEIGHT" else 1.42
	var noise_mult: float = (1.55 if enc_state == "OVERWEIGHT" else (1.30 if enc_state == "HEAVY" else 1.0)) * float(eff["noise_mult"])

	var sprinting: bool = Input.is_action_pressed("sprint") and wish.length() > 0.1 and stamina > 4.0 and not med_channel_active
	is_crouching = Input.is_action_pressed("crouch") and not _inventory_open()

	if is_crouching and sprinting and not is_sliding and is_on_floor() and mech_timer <= 0.0:
		is_sliding = true
		slide_timer = 0.55
		velocity.x = wish.x * base_spd * 1.85
		velocity.z = wish.z * base_spd * 1.85
		if not is_stealth_silent():
			AudioManager.play_sfx("slide_whoosh")

	if is_sliding:
		slide_timer -= delta
		if slide_timer <= 0.0 or not is_crouching:
			is_sliding = false
	else:
		var target_spd: float = base_spd * (sprint_mult if sprinting else (0.58 if is_crouching else 1.0))
		velocity.x = lerpf(velocity.x, wish.x * target_spd, minf(1.0, delta * 12.0))
		velocity.z = lerpf(velocity.z, wish.z * target_spd, minf(1.0, delta * 12.0))

	if sprinting:
		stamina = maxf(0.0, stamina - 18.0 * stam_drain_mult * delta)
	else:
		var stam_regen: float = 24.0 * (1.6 if GameState.active_buffs.has("speed_boost") else 1.0) * float(skill_bonuses["stamina_regen_mult"])
		stamina = minf(max_stamina, stamina + stam_regen * delta)

	# Emit footstep noise scaled by encumbrance & GameplayHooks noise_mult when moving on foot
	if GameState.in_raid and is_on_floor() and wish.length() > 0.15 and not is_crouching and not is_stealth_silent():
		_footstep_noise_cd -= delta
		if _footstep_noise_cd <= 0.0:
			_footstep_noise_cd = 0.42 if sprinting else 0.65
			var base_noise: float = 16.0 if sprinting else 9.0
			footstep_noise_emitted.emit(global_position, base_noise * noise_mult)

	# Gravity, Jump, Double-Jump, Rocket Hover, Mid-Air Glide
	var grav: float = 21.0
	if GameState.has_mutator("Low Gravity"):
		grav *= 0.5
	if GameState.active_buffs.has("low_grav"):
		grav *= 0.55
	if _hover_timer > 0.0:
		grav *= 0.22
		if Input.is_action_pressed("jump"):
			velocity.y = lerpf(velocity.y, 6.5, minf(1.0, delta * 6.0))

	if is_on_floor():
		jumps_used = 0
	else:
		var glide_mult: float = 1.0
		if velocity.y < 0.0 and Input.is_action_pressed("jump"):
			glide_mult = 0.35
			var wid: String = GameState.get_active_weapon_id()
			var inf: Dictionary = GameState.weapon_infusions.get(wid, {})
			if str(inf.get("name", "")) == "Featherfall":
				glide_mult *= 1.0-float(Registry.INFUSIONS.Featherfall.values[clampi(int(inf.level)-1,0,2)])
		velocity.y -= grav * glide_mult * delta

	if not _inventory_open() and Input.is_action_just_pressed("jump"):
		var max_jumps: int = 2 if bool(GameState.get_active_rule_setting("double_jump", true)) else 1
		if is_on_floor() or jumps_used < max_jumps:
			var jf: float = float(GameState.get_active_rule_setting("jump_force", 9.2))
			if GameState.active_buffs.has("low_grav"):
				jf *= 1.32
			velocity.y = jf
			jumps_used += 1

	move_and_slide()

	# Keep inside MAP_HALF bounds
	global_position.x = clampf(global_position.x, -Registry.MAP_HALF + 2.0, Registry.MAP_HALF - 2.0)
	global_position.z = clampf(global_position.z, -Registry.MAP_HALF + 2.0, Registry.MAP_HALF - 2.0)

	# Combat / Build input
	if reload_timer > 0.0:
		reload_timer -= delta
		if reload_timer <= 0.0:
			var st: Dictionary = get_current_weapon_stats()
			var r_wid: String = str(st["id"])
			var max_mag: int = int(st["mag"])
			var ammo_cls: String = GameState.get_ammo_class_for_weapon(r_wid)
			if GameState.in_raid and not ammo_cls.is_empty():
				GameState.kit.load_mag(r_wid)
			else:
				mag_ammo[r_wid] = max_mag
			AudioManager.play_sfx("reload_lock")

	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	var active_w: Dictionary = Registry.get_weapon(GameState.get_active_weapon_id())
	var is_melee_w: bool = bool(active_w.get("is_melee", false))
	if _placement_input_held and not Input.is_action_pressed("fire") and not Input.is_action_pressed("ads"):
		_placement_input_held = false
	var combat_ready: bool = _can_control_combat() and not med_channel_active and not _placement_input_held and not get_parent().get("_ghost_active")
	is_ads = Input.is_action_pressed("ads") and not build_mode and mech_timer <= 0.0 and reload_timer <= 0.0 and not is_melee_w and combat_ready

	var firing_held: bool = (Input.is_action_pressed("fire") or _touch_firing) and combat_ready
	if firing_held and active_w.id == "energy_solar_beam":
		_solar_ramp = minf(1.0, _solar_ramp + delta * 0.42)
	else:
		_solar_ramp = maxf(0.0, _solar_ramp - delta * 1.4)
	_chainsaw_active = firing_held and str(active_w.get("special", "")) == "cryo_shred" and not build_mode and mech_timer <= 0.0 and _phantom_timer <= 0.0

	if combat_ready and not build_mode:
		if mech_timer > 0.0:
			# Heavy Mech Walker dual miniguns (LMB) + shoulder rockets (RMB)
			if (Input.is_action_pressed("fire") or _touch_firing) and fire_cooldown <= 0.0:
				fire_cooldown = 0.09
				AudioManager.play_sfx("contraption_cannon")
				var aim_m: Dictionary = get_aim_ray(135.0)
				var m_stats: Dictionary = {
					"id": "mech_minigun", "name": "Mech Minigun", "class": "LMG",
					"element": "Fire", "dmg": 44.0, "range": 135.0, "spread": 0.016,
					"effective_spread": 0.016, "pellets": 2, "is_melee": false, "special": "", "innate": "",
					"muzzle_pos": global_position + Vector3(0.0, 1.55, 0.0) + (-global_transform.basis.z) * 1.8,
					"cam_right": aim_m["cam_right"], "cam_up": aim_m["cam_up"],
				}
				fire_requested.emit(aim_m["origin"], aim_m["dir"], m_stats)
			if Input.is_action_pressed("ads") and _mech_rocket_cd <= 0.0:
				_mech_rocket_cd = 1.1
				AudioManager.play_sfx("fire_launcher")
				var aim_mr: Dictionary = get_aim_ray(140.0)
				var r_stats: Dictionary = {
					"id": "mech_rockets", "name": "Mech Shoulder Rockets", "class": "Launcher",
					"element": "Fire", "dmg": 115.0, "range": 140.0, "spread": 0.02,
					"effective_spread": 0.02, "pellets": 3, "is_melee": false, "special": "homing_swarm", "innate": "Explosive Rounds",
					"muzzle_pos": global_position + Vector3(0.0, 2.55, 0.0) + (-global_transform.basis.z) * 0.9,
					"cam_right": aim_mr["cam_right"], "cam_up": aim_mr["cam_up"],
				}
				fire_requested.emit(aim_mr["origin"], aim_mr["dir"], r_stats)
		elif _phantom_timer > 0.0 and (Input.is_action_pressed("fire") or _touch_firing) and _phantom_slash_cd <= 0.0:
			# Phantom Overdrive: lunging void slashes on LMB
			_phantom_slash_cd = 0.28
			melee_swing_t = 0.22
			var lunge_dir: Vector3 = -global_transform.basis.z
			lunge_dir.y = 0.0
			if lunge_dir.length_squared() > 0.001:
				velocity += lunge_dir.normalized() * 20.0
			if is_on_floor():
				velocity.y = 3.8
			AudioManager.play_sfx("fire_melee")
			var aim_p: Dictionary = get_aim_ray(12.0)
			ability_world_requested.emit("phantom_lmb_slash", aim_p["origin"], aim_p["dir"], aim_p["aim_point"])
		elif (Input.is_action_pressed("fire") or _touch_firing) and fire_cooldown <= 0.0 and reload_timer <= 0.0:
			_try_fire_weapon()

	_update_viewmodel(delta, wish.length())


func _try_fire_weapon() -> void:
	var stats: Dictionary = get_current_weapon_stats()
	var wid: String = str(stats["id"])
	var is_melee: bool = bool(stats["is_melee"])
	var special: String = str(stats.get("special", ""))
	var berserk: bool = GameState.active_buffs.has("berserk")
	if not is_melee and not berserk:
		var max_m: int = int(stats["mag"])
		var cur_m: int = get_ammo_in_mag(wid, max_m)
		if cur_m <= 0:
			start_reload()
			return
		if GameState.in_raid:
			GameState.kit.magazines[wid] = cur_m - 1
			if wid == "ar_vanguard": GameState.kit.emergency = maxi(0, GameState.kit.emergency - 1)
		else: mag_ammo[wid] = cur_m - 1

	var eff_rof: float = float(stats["rof"]) * (1.45 if berserk else 1.0)
	if wid=="tool_chrono": eff_rof *= 1.0+ArmorEngine.compute_armor_stats(GameState.equipped_armor).harvest_speed_bonus
	fire_cooldown = 1.0 / maxf(0.3, eff_rof)
	var cls_raw: String = str(stats["class"])
	if is_melee:
		if special == "cryo_shred":
			melee_swing_t = 0.09
		elif special == "whip_slash":
			melee_swing_t = 0.26
		else:
			melee_swing_t = 0.24
	else:
		var recoil_scale: float = lerpf(1.0, 0.45, ads_blend)
		recoil_offset = 0.095 * recoil_scale
		recoil_pitch = 0.12 * recoil_scale
		var cam_kick: float = 0.012
		if cls_raw in ["Sniper", "Launcher", "Shotgun"]:
			cam_kick = 0.028
		elif cls_raw in ["DMR", "Pistol"]:
			cam_kick = 0.016
		elif cls_raw == "SMG":
			cam_kick = 0.007
		_cam_recoil_pitch = minf(0.11, _cam_recoil_pitch + cam_kick * recoil_scale)
		spread_bloom = minf(0.055, spread_bloom + (0.0075 if cls_raw != "Sniper" else 0.018) * recoil_scale)
		muzzle_timer = 0.055

	# Special player-side weapon physics/state hooks for all 10 expansion behaviors + Solar Beam & Hammer
	match special:
		"lunge_arc":
			# Rift Katana: wide forward cleave arc + micro-lunge forward impulse
			var fwd_l: Vector3 = -global_transform.basis.z
			fwd_l.y = 0.0
			if fwd_l.length_squared() > 0.001:
				velocity += fwd_l.normalized() * 16.5
			if is_on_floor():
				velocity.y = 4.2
		"ground_slam":
			if not is_on_floor():
				velocity.y = minf(velocity.y, -16.0)
			recoil_pitch = 0.24
		"cryo_shred":
			# Cryo Chain Saw: continuous hold-to-shred close cryo cone priming Ice
			_chainsaw_active = true
		"akimbo":
			# Twin Pulse SMGs: alternating dual-muzzle high-RPM akimbo fire
			_akimbo_side = -_akimbo_side
			stats["akimbo_side"] = _akimbo_side
			recoil_offset = 0.055
			recoil_pitch = 0.06
		"ricochet":
			# Ricochet Revolver: crisp revolver kick
			recoil_pitch = 0.16
			recoil_offset = 0.11
		"flak_bounce":
			# Flak Burst Shotgun: heavy flak kick
			recoil_pitch = 0.18
			recoil_offset = 0.13
		"gravity_pull":
			# Gravity Carbine: Void pulse recoil
			recoil_pitch = 0.09
		"pierce_beam":
			# Void Lance Sniper: heavy piercing rail kick
			recoil_pitch = 0.20
			recoil_offset = 0.14
		"homing_swarm":
			# Swarm Rocket Pod: salvo launch kick (3 homing rockets)
			recoil_pitch = 0.16
			recoil_offset = 0.12
		"whip_slash":
			# Plasma Whip Blade: 11.5m mid-range shock whip arc
			recoil_pitch = 0.10
		"sticky_detonate":
			# Chrono Crossbow: silent low-recoil sticky bolt
			recoil_pitch = 0.05
			recoil_offset = 0.04
			muzzle_timer = 0.02
		"ramping_beam":
			stats["dmg"] = float(stats["dmg"]) * (1.0 + _solar_ramp * 1.5)
			stats["ramp_ratio"] = _solar_ramp

	if GameState.active_buffs.has("shadow_crit"):
		stats["stealth_crit"] = true
		GameState.active_buffs.erase("shadow_crit")
	if berserk:
		stats["berserk_lifesteal"] = 0.12

	# Apply per-shot weapon wear
	var temper: int = int(GameState.weapon_temper.get(wid, 0))
	var max_d: float = DurabilityEngine.get_max_durability(wid, temper)
	var cur_d: float = float(GameState.weapon_durability.get(wid, max_d))
	var inf: Dictionary = GameState.weapon_infusions.get(wid, {})
	var unb: int = int(inf.get("level", 0)) if str(inf.get("name", "")) == "Unbreaking" else 0
	GameState.weapon_durability[wid] = DurabilityEngine.apply_shot_wear(cur_d, unb)

	var cls: String = cls_raw.to_lower()
	var cue: String = "fire_melee" if is_melee else ("fire_%s" % cls if AudioManager.CUE_DEFS.has("fire_%s" % cls) else "fire_rifle")
	if special == "sticky_detonate":
		AudioManager.play_sfx("fire_bow", 0.03)
	else:
		AudioManager.play_sfx(cue)

	var aim: Dictionary = get_aim_ray(float(stats.get("range", 100.0)))
	var final_muzzle: Vector3 = aim["muzzle_pos"]
	if special == "akimbo":
		final_muzzle += (aim["cam_right"] as Vector3) * (0.24 * _akimbo_side)
	stats["muzzle_pos"] = final_muzzle
	stats["cam_right"] = aim["cam_right"]
	stats["cam_up"] = aim["cam_up"]
	stats["effective_spread"] = get_effective_spread(stats)
	fire_requested.emit(aim["origin"], aim["dir"], stats)


func _update_viewmodel(delta: float, move_mag: float) -> void:
	# Smooth ADS blend & scope SFX transitions
	var ads_speed: float = 12.0 if is_ads else 14.0
	ads_blend = lerpf(ads_blend, 1.0 if is_ads else 0.0, minf(1.0, delta * ads_speed))
	if absf(ads_blend) < 0.001:
		ads_blend = 0.0

	var prof: Dictionary = get_scope_profile()
	var scoped_now: bool = is_scoped_overlay_active()
	if scoped_now != _was_scoped_overlay:
		_was_scoped_overlay = scoped_now
		AudioManager.play_sfx("scope_in" if scoped_now else "scope_out", 0.02)

	var base_fov: float = float(GameState.settings.get("fov", 72.0))
	var zoom_mult: float = lerpf(1.0, float(prof["zoom_fov_mult"]), ads_blend)
	var target_fov: float = base_fov * zoom_mult
	if is_instance_valid(fp_camera):
		fp_camera.fov = lerpf(fp_camera.fov, target_fov, minf(1.0, delta * 14.0))
	if is_instance_valid(tp_camera):
		tp_camera.fov = lerpf(tp_camera.fov, target_fov, minf(1.0, delta * 14.0))

	# Smooth head height for crouch / slide / heavy mech
	if is_instance_valid(head):
		var target_head_y: float = 2.15 if mech_timer > 0.0 else (1.12 if (is_crouching or is_sliding) else 1.56)
		head.position.y = lerpf(head.position.y, target_head_y, minf(1.0, delta * 12.0))

	# Smooth camera recoil kick recovery (applied to camera so crosshair center matches bullet ray)
	_cam_recoil_pitch = lerpf(_cam_recoil_pitch, 0.0, minf(1.0, delta * 11.0))
	if is_instance_valid(fp_camera):
		fp_camera.rotation.x = _cam_recoil_pitch
	if is_instance_valid(tp_spring):
		tp_spring.rotation.x = _cam_recoil_pitch

	# Spread bloom recovery
	spread_bloom = maxf(0.0, spread_bloom - delta * 0.065)

	bob_t += delta * (8.5 if move_mag > 0.1 and is_on_floor() else 1.6)
	recoil_offset = lerpf(recoil_offset, 0.0, minf(1.0, delta * 16.0))
	recoil_pitch = lerpf(recoil_pitch, 0.0, minf(1.0, delta * 14.0))

	# 3rd-person articulated limb stride animation
	if is_third_person and is_instance_valid(_tp_leg_l) and is_instance_valid(_tp_leg_r):
		var stride: float = sin(bob_t) * (0.62 if move_mag > 0.1 and is_on_floor() else 0.04)
		_tp_leg_l.rotation.x = stride
		_tp_leg_r.rotation.x = -stride
		if is_instance_valid(_tp_arm_l) and is_instance_valid(_tp_arm_r):
			_tp_arm_l.rotation.x = -stride * 0.65
			_tp_arm_r.rotation.x = stride * 0.65

	if not is_instance_valid(weapon_pivot):
		return

	# Keep viewmodel visibility synced (hidden in 3rd-person, Heavy Mech, or active full-screen scope)
	weapon_pivot.visible = (not is_third_person) and (mech_timer <= 0.0) and (not scoped_now)

	_look_sway = _look_sway.lerp(Vector2.ZERO, minf(1.0, delta * 10.0))
	var hip_pos: Vector3 = Vector3(0.24, -0.20, -0.36)
	var base_pos: Vector3 = hip_pos.lerp(_ads_pos, ads_blend)
	var bob_scale: float = lerpf(1.0, 0.16, ads_blend)
	var bob_x: float = cos(bob_t) * (0.014 if move_mag > 0.1 else 0.002) * bob_scale
	var bob_y: float = sin(bob_t * 2.0) * (0.016 if move_mag > 0.1 else 0.0035) * bob_scale
	var sway_scale: float = lerpf(1.0, 0.22, ads_blend)
	var reload_drop: float = 0.0
	var target_rot: Vector3 = Vector3(recoil_pitch + _look_sway.y * 0.06 * sway_scale, -_look_sway.x * 0.08 * sway_scale, -_look_sway.x * 0.05 * sway_scale)

	if reload_timer > 0.0:
		var rp: float = 1.0 - (reload_timer / maxf(0.1, reload_duration))
		var curve: float = sin(rp * PI)
		reload_drop = -0.24 * curve
		target_rot = Vector3(-0.45 * curve, 0.35 * curve, 0.52 * curve)
	elif _chainsaw_active:
		# Cryo Chain Saw continuous hold-to-shred buzz vibration
		var buzz: float = sin(Time.get_ticks_msec() * 0.055) * 0.014
		base_pos += Vector3(-0.08 + buzz, -0.02 + absf(buzz) * 0.5, -0.14)
		target_rot = Vector3(-0.18 + buzz * 1.4, 0.12, -0.08)
		melee_swing_t = maxf(0.0, melee_swing_t - delta)
	elif melee_swing_t > 0.0:
		melee_swing_t = maxf(0.0, melee_swing_t - delta)
		var sp: float = 1.0 - (melee_swing_t / 0.24)
		var swing: float = sin(sp * PI)
		target_rot = Vector3(-0.95 * swing, 0.65 * swing, -0.55 * swing)
		base_pos += Vector3(-0.18 * swing, -0.05 * swing, -0.16 * swing)
	elif inspect_timer > 0.0:
		inspect_timer = maxf(0.0, inspect_timer - delta)
		var ip: float = sin((1.0 - inspect_timer / 1.25) * PI)
		target_rot = Vector3(0.18 * ip, 0.85 * ip, -0.32 * ip)

	var sway_off: Vector3 = Vector3(-_look_sway.x * 0.018 * sway_scale, _look_sway.y * 0.014 * sway_scale, 0.0)
	weapon_pivot.position = weapon_pivot.position.lerp(base_pos + sway_off + Vector3(bob_x, bob_y + reload_drop, recoil_offset), minf(1.0, delta * 18.0))
	weapon_pivot.rotation = weapon_pivot.rotation.lerp(target_rot, minf(1.0, delta * 14.0))

	if is_instance_valid(muzzle_light):
		if muzzle_timer > 0.0:
			muzzle_timer -= delta
			muzzle_light.light_energy = 1.75
			if is_instance_valid(_muzzle_flash_mesh):
				_muzzle_flash_mesh.visible = weapon_pivot.visible
				_muzzle_flash_mesh.rotation.z += delta * 45.0
		else:
			muzzle_light.light_energy = 0.0
			if is_instance_valid(_muzzle_flash_mesh):
				_muzzle_flash_mesh.visible = false
