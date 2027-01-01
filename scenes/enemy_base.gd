extends CharacterBody3D
const PresentationCatalog=preload("res://systems/presentation_catalog.gd")
## Enemy AI supporting all 8 archetypes, 6 factions, shields, elemental priming, slow, LOD throttling,
## articulated multi-part 3D rigs, procedural walk-bob/aim/rotor animation, hit-flash, and death dissolve.

@export var archetype: String = "grunt"
@export var faction: String = "Raiders"

var entity_id: int = 0
var hp: float = 95.0
var max_hp: float = 95.0
var shield: float = 0.0
var max_shield: float = 0.0
var armor: float = 0.0
var dmg: float = 12.0
var move_speed: float = 5.4
var detect_range: float = 34.0
var attack_range: float = 24.0
var xp_reward: int = 28

var primed_element: String = ""
var prime_timer: float = 0.0
var slow_timer: float = 0.0
var slow_amount: float = 0.45
var stun_timer: float = 0.0
var attack_cd: float = 0.0
var alive: bool = true
var friendly_timer: float = 0.0

enum AIState { PATROL, INVESTIGATE, ALERT, COMBAT, FLANK }

signal contact_confirmed(source: CharacterBody3D, position_seen: Vector3)
var senses := Vector3(0.5,0.35,1.0)
var suppression := 0.0
var cover_goal := Vector3.ZERO
var has_cover := false
var cover_cd := 0.0
var skipped_time := 0.0
var elite := false
var target_id := 0
var search_time := 0.0
var ai_state: int = AIState.PATROL
var spawn_anchor: Vector3 = Vector3.ZERO
var patrol_target: Vector3 = Vector3.ZERO
var patrol_wait: float = 0.0
var investigate_pos: Vector3 = Vector3.ZERO
var investigate_timer: float = 0.0
var alert_timer: float = 0.0
var strafe_dir: float = 1.0
var strafe_timer: float = 1.8
var orbit_angle: float = 0.0
var sniper_telegraph_t: float = 0.0
var sniper_aim_pos: Vector3 = Vector3.ZERO
var _archetype_color: Color = Color("#ef4444")

var _rig_root: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _leg_bl: Node3D
var _leg_br: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _rotors: Array[Node3D] = []
var _armor_mats: Array[StandardMaterial3D] = []
var _base_emissions: Array[Color] = []
var _base_em_energies: Array[float] = []
var _alert_label: Label3D = null
var _laser_mesh: MeshInstance3D = null
var _alert_visual_state: int = -1

var _anim_t: float = 0.0
var _hit_flash_t: float = 0.0
var _dying: bool = false
var _death_t: float = 0.0
var _death_dir: Vector3 = Vector3.RIGHT


func setup(eid: int, arch: String, fac: String, diff_hp_mult: float, diff_dmg_mult: float) -> void:
	entity_id = eid
	archetype = arch
	faction = fac
	senses = EncounterRules.SENSES.get(fac,EncounterRules.SENSES.Raiders)
	var spec: Dictionary = Registry.ENEMY_ARCHETYPES.get(arch, Registry.ENEMY_ARCHETYPES["grunt"])
	max_hp = float(spec["hp"]) * diff_hp_mult
	hp = max_hp
	max_shield = float(spec["shield"]) * diff_hp_mult
	shield = max_shield
	armor = clampf(float(spec.get("armor", 0.0)), 0.0, 1.0)
	dmg = float(spec["dmg"]) * diff_dmg_mult
	move_speed = float(spec["speed"])
	detect_range = float(spec["detect"])
	attack_range = float(spec["range"])
	xp_reward = int(spec["xp"])
	_archetype_color = Color.html(str(spec["color"]))
	spawn_anchor = position
	patrol_target = spawn_anchor
	patrol_wait = randf_range(0.5, 2.0)
	strafe_dir = 1.0 if (eid % 2 == 0) else -1.0
	strafe_timer = randf_range(1.4, 2.6)
	orbit_angle = randf() * TAU
	ai_state = AIState.PATROL
	_build_visual(_archetype_color)
	_build_tactical_indicators()


func _build_visual(col: Color) -> void:
	if is_instance_valid(_rig_root):
		_rig_root.queue_free()
	_rotors.clear()
	_armor_mats.clear()
	_base_emissions.clear()
	_base_em_energies.clear()
	_leg_l = null
	_leg_r = null
	_leg_bl = null
	_leg_br = null
	_arm_l = null
	_arm_r = null

	_rig_root = Node3D.new()
	_rig_root.name = "ArticulatedRig"
	add_child(_rig_root)

	var armor_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", col.lightened(0.08), 0.34, 0.56, col, 0.16)
	var trim_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#8ca2bd"), 0.26, 0.72)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("carbon_weave", Color("#2a394e"), 0.38, 0.48)
	var visor_col: Color = col.lightened(0.42)
	var visor_mat: ShaderMaterial = HqAssetKit.make_visor_material(visor_col, 1.85)
	var glow_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", visor_col, 0.18, 0.35, visor_col, 1.75)
	var weapon_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#4a5d75"), 0.26, 0.74, visor_col, 0.35)
	for m: StandardMaterial3D in [armor_mat, dark_mat, glow_mat]:
		_armor_mats.append(m)
		_base_emissions.append(m.emission if m.emission_enabled else Color.BLACK)
		_base_em_energies.append(m.emission_energy_multiplier if m.emission_enabled else 0.0)

	match archetype:
		"drone":
			_build_drone_rig(armor_mat, dark_mat, visor_mat, glow_mat)
		"hound":
			_build_hound_rig(armor_mat, dark_mat, visor_mat, glow_mat)
		"cultist":
			_build_cultist_rig(armor_mat, dark_mat, visor_mat, glow_mat, weapon_mat)
		"assassin":
			_build_humanoid_rig(armor_mat, dark_mat, trim_mat, visor_mat, glow_mat, weapon_mat, true, true, false)
		"sniper":
			_build_humanoid_rig(armor_mat, dark_mat, trim_mat, visor_mat, glow_mat, weapon_mat, false, true, true)
		"rusher":
			_build_humanoid_rig(armor_mat, dark_mat, trim_mat, visor_mat, glow_mat, weapon_mat, true, false, false)
		_:
			# grunt
			_build_humanoid_rig(armor_mat, dark_mat, trim_mat, visor_mat, glow_mat, weapon_mat, false, false, false)


func _build_humanoid_rig(armor: Material, dark: Material, trim: Material, visor: Material, glow: Material, wep: Material, melee: bool, cloaked: bool, long_rifle: bool) -> void:
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 0.96, 0.0)
	_rig_root.add_child(_torso)

	# Sculpted V-Tapered Cuirass + Harness + Glowing Core + Collar + Beveled Backpack
	var chest_w: float = 0.68 if not cloaked else 0.58
	HqAssetKit.add_mesh(_torso, HqAssetKit.make_torso_cuirass(Vector3(chest_w, 0.68, 0.38)), Vector3(0.0, 0.14, 0.0), armor)
	_add_box(_torso, Vector3(chest_w * 0.74, 0.32, 0.42), Vector3(0.0, 0.22, 0.02), trim)
	_add_box(_torso, Vector3(chest_w * 0.32, 0.15, 0.45), Vector3(0.0, 0.24, 0.03), glow)
	_add_box(_torso, Vector3(chest_w * 0.82, 0.14, 0.36), Vector3(0.0, -0.18, 0.0), dark)
	HqAssetKit.add_beveled_box(_torso, Vector3(0.42, 0.48, 0.24), Vector3(0.0, 0.18, -0.26), dark, Vector3.ZERO, -1.0, true)
	# Sculpted angled shoulder pauldrons
	var pad_s: Vector3 = Vector3(0.32, 0.26, 0.36) if melee else Vector3(0.28, 0.22, 0.32)
	HqAssetKit.add_mesh(_torso, HqAssetKit.make_pauldron_mesh(pad_s), Vector3(-chest_w * 0.60, 0.39, 0.0), armor, Vector3(0.0, 0.0, 18.0))
	HqAssetKit.add_mesh(_torso, HqAssetKit.make_pauldron_mesh(pad_s), Vector3(chest_w * 0.60, 0.39, 0.0), armor, Vector3(0.0, 0.0, -18.0))
	_add_box(_torso, Vector3(pad_s.x * 0.92, 0.07, pad_s.z * 0.92), Vector3(-chest_w * 0.62, 0.48, 0.0), trim, Vector3(0.0, 0.0, 18.0))
	_add_box(_torso, Vector3(pad_s.x * 0.92, 0.07, pad_s.z * 0.92), Vector3(chest_w * 0.62, 0.48, 0.0), trim, Vector3(0.0, 0.0, -18.0))
	if cloaked:
		_add_box(_torso, Vector3(0.62, 0.88, 0.07), Vector3(0.0, -0.08, -0.25), dark, Vector3(12.0, 0.0, 0.0))

	# Sculpted Rounded Helmet + Chin Guard + Brow Crest + Shader Visor
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.68, 0.0)
	_torso.add_child(_head)
	HqAssetKit.add_mesh(_head, HqAssetKit.make_helmet_mesh(0.22), Vector3(0.0, 0.04, 0.0), trim)
	_add_box(_head, Vector3(0.30, 0.12, 0.24), Vector3(0.0, -0.09, 0.08), dark)
	_add_box(_head, Vector3(0.07, 0.11, 0.34), Vector3(0.0, 0.22, 0.0), armor)
	_add_box(_head, Vector3(0.34, 0.11, 0.15), Vector3(0.0, 0.05, 0.17), visor)
	if long_rifle:
		HqAssetKit.add_mesh(_head, HqAssetKit.make_barrel_mesh(0.22, 0.045, 10), Vector3(0.12, 0.08, 0.24), glow, Vector3(90.0, 0.0, 0.0))

	# Tapered Armored Legs + Knee Pads + Boots
	var leg_mesh: ArrayMesh = HqAssetKit.make_armor_limb(0.68, 0.115, 0.105, 0.095, 10)
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.18, 0.72, 0.0)
	_rig_root.add_child(_leg_l)
	HqAssetKit.add_mesh(_leg_l, leg_mesh, Vector3(0.0, -0.35, 0.0), dark)
	_add_box(_leg_l, Vector3(0.22, 0.28, 0.26), Vector3(0.0, -0.54, 0.04), armor)
	_add_box(_leg_l, Vector3(0.20, 0.15, 0.22), Vector3(0.0, -0.28, 0.06), trim)

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.18, 0.72, 0.0)
	_rig_root.add_child(_leg_r)
	HqAssetKit.add_mesh(_leg_r, leg_mesh, Vector3(0.0, -0.35, 0.0), dark)
	_add_box(_leg_r, Vector3(0.22, 0.28, 0.26), Vector3(0.0, -0.54, 0.04), armor)
	_add_box(_leg_r, Vector3(0.20, 0.15, 0.22), Vector3(0.0, -0.28, 0.06), trim)

	# Tapered Armored Arms + Gauntlets + Held Weapon
	var arm_mesh: ArrayMesh = HqAssetKit.make_armor_limb(0.56, 0.092, 0.082, 0.075, 8)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-chest_w * 0.62, 0.3, 0.0)
	_torso.add_child(_arm_l)
	HqAssetKit.add_mesh(_arm_l, arm_mesh, Vector3(0.0, -0.26, 0.08), dark, Vector3(-24.0, 0.0, 0.0))
	_add_box(_arm_l, Vector3(0.19, 0.22, 0.20), Vector3(0.0, -0.40, 0.16), armor, Vector3(-24.0, 0.0, 0.0))

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(chest_w * 0.62, 0.3, 0.0)
	_torso.add_child(_arm_r)
	HqAssetKit.add_mesh(_arm_r, arm_mesh, Vector3(0.0, -0.24, 0.14), dark, Vector3(-48.0, 0.0, 0.0))
	_add_box(_arm_r, Vector3(0.19, 0.22, 0.20), Vector3(0.0, -0.36, 0.26), armor, Vector3(-48.0, 0.0, 0.0))

	if melee:
		# Dual sculpted diamond-section glowing energy blades
		var blade_m: ArrayMesh = HqAssetKit.make_blade_mesh(0.84, 0.09, 0.045)
		HqAssetKit.add_mesh(_arm_r, blade_m, Vector3(0.0, -0.34, 0.56), glow, Vector3(90.0, 0.0, 0.0))
		HqAssetKit.add_mesh(_arm_l, blade_m, Vector3(0.0, -0.34, 0.54), glow, Vector3(90.0, 0.0, 0.0))
	else:
		var gun_len: float = 1.28 if long_rifle else 0.78
		HqAssetKit.add_beveled_box(_arm_r, Vector3(0.095, 0.13, gun_len * 0.55), Vector3(-0.04, -0.32, 0.22 + gun_len * 0.26), wep, Vector3.ZERO, -1.0, true)
		HqAssetKit.add_mesh(_arm_r, HqAssetKit.make_barrel_mesh(gun_len * 0.55, 0.032, 10), Vector3(-0.04, -0.30, 0.22 + gun_len * 0.68), wep, Vector3(90.0, 0.0, 0.0))
		_add_box(_arm_r, Vector3(0.055, 0.045, gun_len * 0.52), Vector3(-0.04, -0.24, 0.28 + gun_len * 0.36), glow)


func _build_drone_rig(armor: Material, dark: Material, visor: Material, glow: Material) -> void:
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 1.85, 0.0)
	_rig_root.add_child(_torso)

	HqAssetKit.add_mesh(_torso, HqAssetKit.make_helmet_mesh(0.44), Vector3.ZERO, armor)
	HqAssetKit.add_mesh(_torso, HqAssetKit.make_portal_ring_mesh(0.42, 0.52, 0.12, 16), Vector3.ZERO, dark)

	# Glowing cyclops optic eye
	_add_cyl(_torso, 0.18, 0.18, 0.16, Vector3(0.0, 0.0, 0.4), visor, 12, Vector3(90.0, 0.0, 0.0))
	# Under-slung twin fluted pulse blasters
	var blaster: ArrayMesh = HqAssetKit.make_barrel_mesh(0.55, 0.048, 8)
	HqAssetKit.add_mesh(_torso, blaster, Vector3(-0.22, -0.34, 0.22), dark, Vector3(90.0, 0.0, 0.0))
	HqAssetKit.add_mesh(_torso, blaster, Vector3(0.22, -0.34, 0.22), dark, Vector3(90.0, 0.0, 0.0))

	# 4 angled rotor arms + shrouded lathe duct + spinning blades
	var shroud: ArrayMesh = HqAssetKit.make_portal_ring_mesh(0.26, 0.32, 0.1, 12)
	for off: Vector3 in [Vector3(-0.62, 0.18, -0.52), Vector3(0.62, 0.18, -0.52), Vector3(-0.62, 0.18, 0.52), Vector3(0.62, 0.18, 0.52)]:
		_add_box(_torso, Vector3(0.65, 0.08, 0.1), off * 0.5, dark, Vector3(0.0, rad_to_deg(atan2(off.x, off.z)), 0.0))
		HqAssetKit.add_mesh(_torso, shroud, off + Vector3(0.0, 0.06, 0.0), dark)
		var r_hub: Node3D = Node3D.new()
		r_hub.position = off + Vector3(0.0, 0.08, 0.0)
		_torso.add_child(r_hub)
		_add_box(r_hub, Vector3(0.50, 0.03, 0.08), Vector3.ZERO, glow)
		_add_box(r_hub, Vector3(0.08, 0.03, 0.50), Vector3.ZERO, glow)
		_rotors.append(r_hub)


func _build_hound_rig(armor: Material, dark: Material, visor: Material, glow: Material) -> void:
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 0.68, 0.0)
	_rig_root.add_child(_torso)
	# Elongated armored quadruped chassis + spine fins
	HqAssetKit.add_beveled_box(_torso, Vector3(0.52, 0.42, 1.15), Vector3.ZERO, armor, Vector3.ZERO, -1.0, true)
	_add_box(_torso, Vector3(0.12, 0.2, 0.85), Vector3(0.0, 0.26, -0.05), glow)
	# Head / jaw
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.16, 0.68)
	_torso.add_child(_head)
	_add_box(_head, Vector3(0.36, 0.3, 0.46), Vector3(0.0, 0.0, 0.14), dark)
	_add_box(_head, Vector3(0.32, 0.09, 0.12), Vector3(0.0, 0.06, 0.34), visor)

	# 4 articulated tapered armored legs
	var hleg: ArrayMesh = HqAssetKit.make_armor_limb(0.58, 0.095, 0.085, 0.072, 8)
	_leg_l = Node3D.new(); _leg_l.position = Vector3(-0.26, 0.58, 0.4); _rig_root.add_child(_leg_l)
	HqAssetKit.add_mesh(_leg_l, hleg, Vector3(0.0, -0.29, 0.0), dark)
	_leg_r = Node3D.new(); _leg_r.position = Vector3(0.26, 0.58, 0.4); _rig_root.add_child(_leg_r)
	HqAssetKit.add_mesh(_leg_r, hleg, Vector3(0.0, -0.29, 0.0), dark)
	_leg_bl = Node3D.new(); _leg_bl.position = Vector3(-0.26, 0.58, -0.4); _rig_root.add_child(_leg_bl)
	HqAssetKit.add_mesh(_leg_bl, hleg, Vector3(0.0, -0.29, 0.0), dark)
	_leg_br = Node3D.new(); _leg_br.position = Vector3(0.26, 0.58, -0.4); _rig_root.add_child(_leg_br)
	HqAssetKit.add_mesh(_leg_br, hleg, Vector3(0.0, -0.29, 0.0), dark)


func _build_cultist_rig(armor: Material, dark: Material, visor: Material, glow: Material, wep: Material) -> void:
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 0.9, 0.0)
	_rig_root.add_child(_torso)
	# Flared dark robe + sculpted cuirass
	_add_cyl(_torso, 0.28, 0.56, 1.35, Vector3(0.0, -0.22, 0.0), dark, 10)
	HqAssetKit.add_mesh(_torso, HqAssetKit.make_torso_cuirass(Vector3(0.58, 0.54, 0.38)), Vector3(0.0, 0.28, 0.0), armor)
	# Hood + glowing sigil mask + beveled rotating arcane halo
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.72, 0.0)
	_torso.add_child(_head)
	_add_cyl(_head, 0.12, 0.3, 0.44, Vector3(0.0, 0.08, 0.0), armor, 8)
	_add_box(_head, Vector3(0.22, 0.26, 0.12), Vector3(0.0, 0.02, 0.2), visor)
	var halo: MeshInstance3D = HqAssetKit.add_mesh(_head, HqAssetKit.make_portal_ring_mesh(0.35, 0.43, 0.07, 18), Vector3(0.0, 0.38, -0.05), glow, Vector3(22.0, 0.0, 0.0))
	_rotors.append(halo)

	# Arcane staff in right arm
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.42, 0.26, 0.1)
	_torso.add_child(_arm_r)
	HqAssetKit.add_mesh(_arm_r, HqAssetKit.make_pillar_mesh(0.045, 1.75, 8), Vector3(0.0, 0.0, 0.22), wep)
	_add_box(_arm_r, Vector3(0.22, 0.22, 0.22), Vector3(0.0, 0.92, 0.22), glow, Vector3(45.0, 45.0, 0.0))


func _process(delta: float) -> void:
	if _dying:
		_death_t += delta
		var p: float = clampf(_death_t / 0.45, 0.0, 1.0)
		if is_instance_valid(_rig_root):
			_rig_root.rotation.x = lerpf(0.0, 1.45, p)
			_rig_root.position.y = lerpf(0.0, -0.45, p)
			var sc: float = maxf(0.05, 1.0 - p * 0.9)
			_rig_root.scale = Vector3(sc, sc, sc)
		if _death_t >= 0.45:
			queue_free()
		return

	if _hit_flash_t > 0.0:
		_hit_flash_t = maxf(0.0, _hit_flash_t - delta)
		var f: float = _hit_flash_t / 0.12 if PresentationCatalog.flash_enabled(GameState.accessibility,"enemy") else 0.0
		for i: int in range(_armor_mats.size()):
			var m: StandardMaterial3D = _armor_mats[i]
			if f > 0.01:
				m.emission_enabled = true
				m.emission = _base_emissions[i].lerp(Color.WHITE, f)
				m.emission_energy_multiplier = lerpf(_base_em_energies[i], 2.2, f)
			else:
				m.emission = _base_emissions[i]
				m.emission_energy_multiplier = _base_em_energies[i]
				m.emission_enabled = _base_em_energies[i] > 0.0

	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	_anim_t += delta * (7.5 if horiz_spd > 0.4 else 2.0)
	var motion_scale: float=PresentationCatalog.motion_multiplier(GameState.accessibility,"enemy")

	for r: Node3D in _rotors:
		if is_instance_valid(r):
			r.rotation.y += delta * (22.0 if archetype == "drone" else 2.6) * motion_scale

	if is_instance_valid(_torso):
		if archetype == "drone":
			_torso.position.y = 1.85 + sin(_anim_t * 1.8) * 0.18 * motion_scale
			_torso.rotation.x = clampf(horiz_spd * 0.035, 0.0, 0.28)
		else:
			var stride: float = sin(_anim_t) * clampf(horiz_spd * 0.12, 0.0, 0.65) * motion_scale
			if is_instance_valid(_leg_l):
				_leg_l.rotation.x = stride
			if is_instance_valid(_leg_r):
				_leg_r.rotation.x = -stride
			if is_instance_valid(_leg_bl):
				_leg_bl.rotation.x = -stride
			if is_instance_valid(_leg_br):
				_leg_br.rotation.x = stride
			if is_instance_valid(_arm_l):
				_arm_l.rotation.x = -stride * 0.55
			if is_instance_valid(_arm_r):
				_arm_r.rotation.x = stride * 0.35
			if is_instance_valid(_rig_root):
				_rig_root.position.y = absf(sin(_anim_t)) * (0.07 if horiz_spd > 0.4 else 0.015) * motion_scale


func _build_tactical_indicators() -> void:
	if is_instance_valid(_alert_label):
		_alert_label.queue_free()
	_alert_label = Label3D.new()
	_alert_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_alert_label.font_size = 56
	_alert_label.outline_size = 10
	_alert_label.position = Vector3(0.0, 2.55 if archetype != "drone" else 2.85, 0.0)
	_alert_label.visible = false
	add_child(_alert_label)

	if is_instance_valid(_laser_mesh):
		_laser_mesh.queue_free()
		_laser_mesh = null
	if archetype == "sniper":
		_laser_mesh = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.035, 0.035, 1.0)
		_laser_mesh.mesh = bm
		var lmat: StandardMaterial3D = StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color("#ff2244")
		lmat.emission_enabled = true
		lmat.emission = Color("#ff2244")
		lmat.emission_energy_multiplier = 3.5
		lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lmat.albedo_color.a = 0.85
		_laser_mesh.material_override = lmat
		_laser_mesh.visible = false
		add_child(_laser_mesh)


func _update_alert_indicator() -> void:
	if not is_instance_valid(_alert_label):
		return
	var visual_state: int = 1 if ai_state == AIState.INVESTIGATE else (2 if ai_state == AIState.ALERT or alert_timer > 0.0 else 0)
	if ai_state == AIState.FLANK: visual_state = 3
	if suppression > 0: visual_state = 4
	if visual_state == _alert_visual_state:
		return
	_alert_visual_state = visual_state
	if visual_state >= 3:
		_alert_label.visible = true
		_alert_label.text = "FLANK" if visual_state == 3 else "PINNED"
		_alert_label.modulate = Color("#facc15")
	elif visual_state == 1:
		_alert_label.visible = true
		_alert_label.text = "?"
		_alert_label.modulate = Color("#facc15")
	elif visual_state == 2:
		_alert_label.visible = true
		_alert_label.text = "!"
		_alert_label.modulate = Color("#fb7185")
	else:
		_alert_label.visible = false
	if elite:
		_alert_label.text = "ELITE" + (" • "+_alert_label.text if visual_state != 0 else "")
		_alert_label.visible = true


func _update_sniper_laser(active: bool, from_world: Vector3, to_world: Vector3) -> void:
	if not is_instance_valid(_laser_mesh):
		return
	if not active or not is_inside_tree():
		if _laser_mesh.visible:
			_laser_mesh.visible = false
		return
	var diff: Vector3 = to_world - from_world
	var dist: float = diff.length()
	if dist < 0.2:
		_laser_mesh.visible = false
		return
	_laser_mesh.visible = true
	var mid: Vector3 = (from_world + to_world) * 0.5
	_laser_mesh.global_position = mid
	_laser_mesh.scale = Vector3(1.0, 1.0, dist)
	var up_v: Vector3 = Vector3.UP if absf(diff.normalized().y) < 0.96 else Vector3.RIGHT
	_laser_mesh.look_at(to_world, up_v)


func hear_noise(noise_pos: Vector3, radius: float) -> void:
	if not alive or friendly_timer > 0.0:
		return
	if global_position.distance_to(noise_pos) > radius*senses.z:
		return
	if ai_state == AIState.PATROL or ai_state == AIState.INVESTIGATE:
		ai_state = AIState.INVESTIGATE
		investigate_pos = noise_pos
		investigate_timer = 7.5
		search_time = 0.0
		_update_alert_indicator()


func _has_line_of_sight(target: Node3D) -> bool:
	if not is_inside_tree() or not is_instance_valid(target) or get_world_3d() == null:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return false
	var eye_y: float = 1.95 if archetype == "drone" else (0.95 if archetype == "hound" else 1.55)
	var from_p: Vector3 = global_position + Vector3(0.0, eye_y, 0.0)
	var to_p: Vector3 = target.global_position + Vector3(0.0, 1.15, 0.0)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit.get("collider")
	if col == target:
		return true
	if target.get("mounted_contraption") != null and col == target.get("mounted_contraption"):
		return true
	return false


func apply_hit(amount: float, element: String, is_weakpoint: bool = false, infusion: Dictionary = {}) -> Dictionary:
	if not alive:
		return {}
	var stats := {"dmg": amount, "range": 0.1, "falloff_floor": 1.0, "penetration": 0.2, "element": element}
	return apply_weapon_hit(stats, 0.0, is_weakpoint, infusion)


func apply_weapon_hit(stats: Dictionary, distance: float, is_weakpoint := false, infusion := {}) -> Dictionary:
	if not alive:
		return {}
	_hit_flash_t = 0.12
	if ai_state == AIState.PATROL or ai_state == AIState.INVESTIGATE:
		ai_state = AIState.ALERT
		alert_timer = 0.9
		investigate_pos = global_position
		_update_alert_indicator()
	var trophy_perks: Dictionary = GameState.compute_trophy_perks()
	var res: Dictionary = WeaponImpactResolver.resolve(stats, distance, armor, shield, hp, is_weakpoint, str(stats.get("element", "Kinetic")), primed_element, infusion, float(trophy_perks["crit_bonus"]))
	primed_element = str(res["next_prime"])
	prime_timer = 5.5 if not primed_element.is_empty() else 0.0

	var fb_slow: float = float(res.get("frostbite_slow", 0.0))
	if fb_slow > 0.0:
		slow_timer = maxf(slow_timer, 3.5)
		slow_amount = maxf(slow_amount, fb_slow)
	elif str(stats.get("element", "")) == "Ice":
		slow_timer = maxf(slow_timer, 3.5)
		slow_amount = maxf(slow_amount, 0.35)

	var shield_loss: float = minf(shield, float(res.get("shield_damage", 0.0)))
	var health_loss: float = minf(hp, float(res.get("health_damage", 0.0)))
	shield -= shield_loss
	hp -= health_loss
	if shield <= 0.0 and shield_loss > 0.0:
			stun_timer = 1.1
			AudioManager.play_sfx_3d("shield_shatter", global_position)

	if not str(res["reaction_name"]).is_empty():
		AudioManager.play_sfx_3d("elemental_reaction", global_position)
		EventBus.elemental_reaction.emit(str(res["reaction_name"]), str(res["reaction_color"]), float(res["reaction_mult"]), global_position + Vector3(0, 1.5, 0))

	EventBus.damage_dealt.emit(entity_id, float(res.get("actual_damage", 0.0)), str(stats.get("element", "Kinetic")), bool(res["is_crit"]), global_position + Vector3(0, 1.6, 0), false)

	if hp > 0.0 and health_loss+shield_loss > 0.0: _under_fire()
	if hp <= 0.0 and alive:
		alive = false
		_dying = true
		_death_t = 0.0
		_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
		if is_instance_valid(_alert_label):
			_alert_label.visible = false
		var col: CollisionShape3D = get_node_or_null("CollisionShape3D")
		if is_instance_valid(col):
			col.disabled = true
		AudioManager.play_sfx_3d("kill_confirm", global_position)
		EventBus.enemy_killed.emit(entity_id, archetype, faction, global_position, false)
	return res


func _under_fire() -> void:
	if ai_state != AIState.COMBAT or archetype == "drone" or cover_cd > 0.0: return
	cover_cd = 2.5
	suppression = 0.55
	cancel_aim()
	has_cover = false
	var lateral := (investigate_pos-global_position).cross(Vector3.UP).normalized()
	var space := get_world_3d().direct_space_state
	var chest := Vector3.UP*1.15
	for sign_dir in [strafe_dir,-strafe_dir]:
		var goal: Vector3 = global_position+lateral*sign_dir*2.4
		var path := PhysicsRayQueryParameters3D.create(global_position+chest,goal+chest)
		path.exclude = [get_rid()]
		if not space.intersect_ray(path).is_empty(): continue
		path.from = goal+chest
		path.to = investigate_pos+chest
		var obstruction := space.intersect_ray(path)
		if obstruction.get("collider") is StaticBody3D:
			has_cover = true
			cover_goal = goal
			break
	_update_alert_indicator()


func cancel_aim() -> void:
	sniper_telegraph_t = 0.0
	_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)


func tick_ai(delta: float, player: Node3D) -> Dictionary:
	var out: Dictionary = {
		"attacked_player": false,
		"fired_projectile": false,
		"melee_hit": false,
		"dmg": 0.0,
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"speed": 34.0,
		"color": _archetype_color,
		"is_sniper": false,
	}
	if not alive or not is_instance_valid(player):
		return out
	cover_cd = maxf(0.0,cover_cd-delta)
	suppression = maxf(0.0,suppression-delta)
	if prime_timer > 0.0:
		prime_timer -= delta
		if prime_timer <= 0.0:
			primed_element = ""
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_amount = 0.45
	if alert_timer > 0.0:
		alert_timer = maxf(0.0, alert_timer - delta)
	if stun_timer > 0.0:
		stun_timer -= delta
		cancel_aim()
		velocity.x = 0.0
		velocity.z = 0.0
		return out

	attack_cd = maxf(0.0, attack_cd - delta)
	strafe_timer -= delta
	if strafe_timer <= 0.0:
		strafe_dir = -strafe_dir
		strafe_timer = randf_range(1.5, 2.8)

	var to_p: Vector3 = player.global_position - global_position
	var to_p_flat: Vector3 = Vector3(to_p.x, 0.0, to_p.z)
	if target_id != player.get_instance_id():
		if target_id != 0:
			cancel_aim()
			ai_state = AIState.PATROL
			alert_timer = 0.0
		target_id = player.get_instance_id()
	var dist := to_p.length()
	var is_operator := player.has_method("receive_impact")
	var stealth: bool = is_operator and GameState.active_buffs.has("stealth")
	var eff_detect := detect_range * (0.45 if stealth else 1.0)
	var tracking := ai_state in [AIState.COMBAT,AIState.FLANK]
	var facing := global_basis.z.dot(to_p_flat.normalized())
	var aware := tracking or dist <= 3.0 or facing >= senses.x
	var has_los := aware and dist <= eff_detect * (1.15 if tracking else 1.0) and _has_line_of_sight(player)
	var spd: float = move_speed * (clampf(1.0 - slow_amount, 0.25, 1.0) if slow_timer > 0.0 else 1.0)
	var is_melee_arch: bool = archetype in ["rusher", "hound", "assassin"]

	# State transitions
	if has_los:
		investigate_pos = player.global_position
		if ai_state in [AIState.PATROL, AIState.INVESTIGATE]:
			ai_state = AIState.ALERT
			alert_timer = senses.y + (0.2 if is_operator and player.get("is_crouching") else 0.0)
		elif ai_state == AIState.ALERT and alert_timer <= 0.0:
			ai_state = AIState.FLANK if is_melee_arch else AIState.COMBAT
			if friendly_timer <= 0.0: contact_confirmed.emit(self,investigate_pos)
	elif tracking or ai_state == AIState.ALERT:
		ai_state = AIState.INVESTIGATE
		investigate_timer = 6.0
		search_time = 0.0
		alert_timer = 0.0
		cancel_aim()

	_update_alert_indicator()

	# Execute state movement & combat
	var move_vec: Vector3 = Vector3.ZERO
	var face_dir: Vector3 = Vector3.ZERO

	match ai_state:
		AIState.PATROL:
			_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
			if patrol_wait > 0.0:
				patrol_wait -= delta
				if patrol_wait <= 0.0:
					var pang: float = randf() * TAU
					var pdist: float = randf_range(5.0, 13.0)
					patrol_target = spawn_anchor + Vector3(cos(pang) * pdist, 0.0, sin(pang) * pdist)
			else:
				var to_pat: Vector3 = patrol_target - global_position
				to_pat.y = 0.0
				if to_pat.length() <= 1.4:
					patrol_wait = randf_range(1.6, 3.2)
				else:
					var pdir: Vector3 = to_pat.normalized()
					move_vec = pdir * (spd * 0.48)
					face_dir = pdir

		AIState.INVESTIGATE:
			_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
			investigate_timer -= delta
			var to_inv: Vector3 = investigate_pos - global_position
			to_inv.y = 0.0
			if to_inv.length() <= 2.2:
				search_time += delta
				face_dir = global_basis.z.rotated(Vector3.UP,0.26 if search_time < 0.55 else -0.26)
			if search_time >= 1.65 or investigate_timer <= 0.0:
				ai_state = AIState.PATROL
				patrol_wait = 1.5
				_update_alert_indicator()
			elif search_time == 0.0:
				var idir: Vector3 = to_inv.normalized()
				move_vec = idir * (spd * 0.72)
				face_dir = idir

		AIState.ALERT:
			_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
			if dist > 0.2:
				face_dir = to_p_flat / dist
			if alert_timer <= 0.0:
				ai_state = AIState.FLANK if is_melee_arch else AIState.COMBAT

		AIState.FLANK, AIState.COMBAT:
			var dir_to_p := to_p_flat.normalized()
			var side_v: Vector3 = Vector3(-dir_to_p.z, 0.0, dir_to_p.x) * strafe_dir
			face_dir = dir_to_p

			if archetype == "drone":
				# Drones orbit overhead around target
				orbit_angle += delta * 1.35 * strafe_dir
				var desired_r: float = clampf(attack_range * 0.58, 10.0, 18.0)
				var orbit_pt: Vector3 = player.global_position + Vector3(cos(orbit_angle) * desired_r, 0.0, sin(orbit_angle) * desired_r)
				var to_orb: Vector3 = orbit_pt - global_position
				to_orb.y = 0.0
				if to_orb.length() > 0.5:
					move_vec = to_orb.normalized() * spd
			elif is_melee_arch:
				# Rushers / Hounds / Assassins flank laterally while sprinting in
				if dist > maxf(2.1, attack_range * 0.8):
					var flank_blend: float = 0.42 if dist > 7.0 else 0.14
					move_vec = (dir_to_p + side_v * flank_blend).normalized() * spd
				else:
					move_vec = side_v * (spd * 0.35)
			elif archetype == "sniper":
				# Snipers hold high-ground / long range and backpedal if rushed
				if sniper_telegraph_t > 0.0:
					move_vec = Vector3.ZERO
				elif dist < 19.0:
					move_vec = (-dir_to_p + side_v * 0.35).normalized() * (spd * 0.85)
				elif dist > attack_range * 0.92:
					move_vec = dir_to_p * (spd * 0.85)
				else:
					move_vec = side_v * (spd * 0.35)
			else:
				# Ranged grunts / cultists strafe laterally & hold optimal range
				var opt_min: float = attack_range * 0.45
				var opt_max: float = attack_range * 0.82
				if dist > opt_max:
					move_vec = (dir_to_p + side_v * 0.35).normalized() * spd
				elif dist < opt_min:
					move_vec = (-dir_to_p * 0.65 + side_v * 0.75).normalized() * (spd * 0.8)
				else:
					move_vec = side_v * (spd * 0.68)

			# Combat attack resolution (strictly requires LOS!)
			var muzzle: Vector3 = global_position + Vector3(0.0, 1.85 if archetype == "drone" else 1.42, 0.0)
			var target_chest: Vector3 = player.global_position + Vector3(0.0, 1.15, 0.0)
			if suppression > 0.0:
				cancel_aim()
			elif archetype == "sniper":
				if sniper_telegraph_t > 0.0:
					if not has_los or dist > attack_range:
						sniper_telegraph_t = 0.0
						_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
					else:
						if sniper_telegraph_t > 0.15: sniper_aim_pos = target_chest
						sniper_telegraph_t -= delta
						_update_sniper_laser(true, muzzle, sniper_aim_pos)
						if sniper_telegraph_t <= 0.0:
							_update_sniper_laser(false, Vector3.ZERO, Vector3.ZERO)
							attack_cd = 2.6
							out["fired_projectile"] = true
							out["is_sniper"] = true
							out["origin"] = muzzle
							out["dir"] = (sniper_aim_pos - muzzle).normalized()
							out["speed"] = 64.0
							out["dmg"] = dmg
							out["color"] = Color("#ff2244")
				elif has_los and dist <= attack_range and attack_cd <= 0.0:
					sniper_telegraph_t = 0.55
					sniper_aim_pos = target_chest
					AudioManager.play_sfx_3d("enemy_telegraph", global_position)
					_update_sniper_laser(true, muzzle, sniper_aim_pos)
			elif is_melee_arch:
				if has_los and dist <= attack_range + 0.85 and attack_cd <= 0.0:
					attack_cd = 1.25
					out["melee_hit"] = true
					out["attacked_player"] = true
					out["dmg"] = dmg
			else:
				if has_los and dist <= attack_range and attack_cd <= 0.0:
					attack_cd = 1.55 if archetype == "drone" else 1.75
					var aim_dir: Vector3 = (target_chest - muzzle).normalized()
					# Slight realistic spread so strafing/peeking dodges bolts cleanly
					aim_dir = (aim_dir + Vector3(randf_range(-0.035, 0.035), randf_range(-0.02, 0.02), randf_range(-0.035, 0.035))).normalized()
					out["fired_projectile"] = true
					out["origin"] = muzzle
					out["dir"] = aim_dir
					out["speed"] = 30.0 if archetype == "cultist" else (34.0 if archetype == "drone" else 38.0)
					out["dmg"] = dmg
					out["color"] = _archetype_color.lightened(0.25)

	if suppression > 0.0 and has_cover:
		var offset := cover_goal-global_position
		offset.y = 0.0
		move_vec = offset.normalized()*spd if offset.length() > 0.3 else Vector3.ZERO
	if face_dir.length_squared() > 0.01:
		var target_yaw: float = atan2(face_dir.x, face_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 9.0))

	velocity.x = move_vec.x
	velocity.z = move_vec.z

	if archetype == "drone":
		var ground_y: float = BiomeKits.get_terrain_height(global_position.x, global_position.z)
		var hover_h: float = 2.6 if (ai_state == AIState.COMBAT or ai_state == AIState.FLANK) else 1.2
		velocity.y = (ground_y + hover_h - global_position.y) * 3.0
	elif not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	return out


func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return HqAssetKit.add_beveled_box(p, sz, pos, mat, rot_deg)


func _add_cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 8, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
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
