extends CharacterBody3D
const PresentationCatalog=preload("res://systems/presentation_catalog.gd")
## Multi-Phase Apex Boss controller for all 12 biome bosses with unique towering multi-part silhouettes,
## glowing weakpoint cores, rotating weapon pods, and 3D ground telegraph rings/lanes for every attack.

var biome_id: String = "shattered_metropolis"
var boss_spec: Dictionary = {}
var entity_id: int = 9000
var hp: float = 1800.0
var max_hp: float = 1800.0
var shield: float = 450.0
var max_shield: float = 450.0
var armor: float = 0.35
var phase: int = 1
var primed_element: String = ""
var attack_timer: float = 2.0
var attack_idx: int = 0
var alive: bool = true
var arena_origin := Vector3.ZERO
var damage_mult := 1.0
var impact_channel := "explosive"
var impact_region := "torso"
signal stalker_requested(at: Vector3)
var active_hazards: Array[Dictionary] = []

var _rig_root: Node3D
var _weakpoint_core: MeshInstance3D
var _rotating_pods: Array[Node3D] = []
var _pulsing_parts: Array[Node3D] = []
var _telegraph_container: Node3D
var _anim_t: float = 0.0
var _hit_flash_t: float = 0.0
var _primary_mat: StandardMaterial3D
var slow_timer: float = 0.0
var slow_amount: float = 0.0


func setup_for_biome(biome: Dictionary, diff_hp_mult: float, diff_damage := 1.0) -> void:
	arena_origin = global_position
	damage_mult = diff_damage
	biome_id = str(biome["id"])
	boss_spec = biome["boss"]
	max_hp = float(boss_spec.get("hp", 1800.0)) * diff_hp_mult
	hp = max_hp
	max_shield = max_hp * 0.22
	shield = max_shield
	armor = clampf(float(boss_spec.get("armor", 0.35)), 0.0, 1.0)
	phase = 1
	_build_visual()


func _exit_tree() -> void:
	if is_instance_valid(_telegraph_container):
		_telegraph_container.queue_free()


func _ensure_telegraph_container() -> void:
	if is_instance_valid(_telegraph_container):
		return
	var host: Node = get_parent()
	if host != null:
		_telegraph_container = Node3D.new()
		_telegraph_container.name = "BossTelegraphs_%d" % entity_id
		host.add_child(_telegraph_container)


func _build_visual() -> void:
	if is_instance_valid(_rig_root):
		_rig_root.queue_free()
	_rotating_pods.clear()
	_pulsing_parts.clear()

	_rig_root = Node3D.new()
	_rig_root.name = "BossRig"
	add_child(_rig_root)

	var pri: Color = Color.html(str(boss_spec.get("primary", "#38bdf8")))
	var sec: Color = Color.html(str(boss_spec.get("secondary", "#f59e0b")))
	var boss_id: String = str(boss_spec.get("id", "mecha_colossus"))

	_primary_mat = ArchitecturalKit.make_pbr_mat("hull_panel", pri.lightened(0.06), 0.28, 0.64, pri, 0.24)
	var trim_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#93a8c0"), 0.24, 0.74)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("carbon_weave", Color("#2a394e"), 0.36, 0.52)
	var core_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", sec, 0.16, 0.35, sec, 2.05)
	var visor_mat: ShaderMaterial = HqAssetKit.make_visor_material(sec, 2.1)
	var energy_mat: ShaderMaterial = ArchitecturalKit.make_energy_mat(pri, sec, 8.0, 1.1, 0.68, 1.85, 0.85)

	# Distinct multi-part 3D silhouettes for all 12 Apex Bosses
	match boss_id:
		"mecha_colossus":
			# Heavy bipedal siege chassis + twin shoulder mortar pods + arm autocannons + visor turret
			var leg_m: ArrayMesh = HqAssetKit.make_armor_limb(2.4, 0.78, 0.68, 0.84, 10)
			var cannon_m: ArrayMesh = HqAssetKit.make_barrel_mesh(2.4, 0.34, 12)
			for side: float in [-1.0, 1.0]:
				HqAssetKit.add_mesh(_rig_root, leg_m, Vector3(side * 1.35, 1.2, 0.0), dark_mat)
				HqAssetKit.add_beveled_box(_rig_root, Vector3(1.45, 0.85, 1.85), Vector3(side * 1.35, 0.45, 0.2), trim_mat, Vector3.ZERO, -1.0, true)
				# Heavy armored arm + twin-barrel siege cannon
				HqAssetKit.add_beveled_box(_rig_root, Vector3(1.15, 1.5, 1.35), Vector3(side * 2.55, 3.65, 0.1), _primary_mat, Vector3.ZERO, -1.0, true)
				HqAssetKit.add_mesh(_rig_root, cannon_m, Vector3(side * 2.75, 2.65, 1.0), dark_mat, Vector3(76.0, 0.0, 0.0))
				_add_cyl(_rig_root, 0.26, 0.26, 0.35, Vector3(side * 2.75, 2.38, 2.15), core_mat, 10, Vector3(76.0, 0.0, 0.0))
				# Twin Shoulder Mortar Pods angled skyward with 3 launch tubes each
				var pod: Node3D = Node3D.new()
				pod.position = Vector3(side * 2.25, 5.25, -0.35)
				pod.rotation_degrees = Vector3(-28.0, 0.0, -side * 10.0)
				_rig_root.add_child(pod)
				HqAssetKit.add_beveled_box(pod, Vector3(1.55, 1.35, 1.95), Vector3.ZERO, _primary_mat, Vector3.ZERO, -1.0, true)
				_add_box(pod, Vector3(1.65, 0.28, 1.85), Vector3(0.0, 0.72, 0.0), trim_mat)
				for ti: int in range(3):
					var tx: float = (float(ti) - 1.0) * 0.42
					_add_cyl(pod, 0.17, 0.19, 1.2, Vector3(tx, 0.55, 0.55), dark_mat, 10, Vector3(45.0, 0.0, 0.0))
					_add_cyl(pod, 0.13, 0.13, 0.18, Vector3(tx, 0.96, 0.96), core_mat, 8, Vector3(45.0, 0.0, 0.0))
			# Heavy bipedal siege torso & reactor hunch
			HqAssetKit.add_beveled_box(_rig_root, Vector3(3.8, 2.9, 2.7), Vector3(0.0, 3.45, 0.0), _primary_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(4.0, 0.55, 2.85), Vector3(0.0, 4.75, -0.1), trim_mat)
			_add_box(_rig_root, Vector3(2.2, 1.6, 1.4), Vector3(0.0, 4.1, -1.55), dark_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_helmet_mesh(0.82), Vector3(0.0, 5.45, 0.25), dark_mat)
			_add_box(_rig_root, Vector3(1.32, 0.36, 0.36), Vector3(0.0, 5.48, 0.92), visor_mat)

		"neon_leviathan":
			# Segmented glowing cyber-serpent coils + neon circuit dorsal fins + cyber-fangs
			var coil_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", pri, 0.18, 0.65, pri, 0.72)
			for seg: int in range(6):
				var t: float = float(seg) / 5.0
				var sy: float = 0.75 + float(seg) * 0.92
				var sx: float = sin(t * PI * 1.6) * 1.15
				var sz: float = -cos(t * PI * 1.2) * 0.75 - float(seg) * 0.18
				var sr: float = 1.65 - t * 0.62
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_nozzle_mesh(sr, 1.05, 14), Vector3(sx, sy, sz), coil_mat, Vector3(12.0 * (1.0 - t), 0.0, -sx * 12.0))
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(sr * 0.95, sr * 1.16, 0.22, 16), Vector3(sx, sy, sz), core_mat)
				# Neon dorsal spine fin
				_add_box(_rig_root, Vector3(0.22, 0.85, 1.05), Vector3(sx, sy + 0.35, sz - sr * 0.85), energy_mat, Vector3(-24.0, 0.0, 0.0))
			# Coiled lower base ring
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(1.85, 2.65, 0.65, 22), Vector3(0.0, 0.55, -0.35), dark_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(2.15, 2.38, 0.20, 22), Vector3(0.0, 0.92, -0.35), core_mat)
			# Cyber-serpent armored hood, visor eyes & twin energy mandibles
			HqAssetKit.add_beveled_box(_rig_root, Vector3(2.2, 1.25, 2.4), Vector3(0.0, 5.85, 0.35), dark_mat, Vector3(14.0, 0.0, 0.0), -1.0, true)
			_add_box(_rig_root, Vector3(1.85, 0.34, 0.45), Vector3(0.0, 6.02, 1.48), visor_mat)
			var fang_m: ArrayMesh = HqAssetKit.make_blade_mesh(1.75, 0.38, 0.22)
			HqAssetKit.add_mesh(_rig_root, fang_m, Vector3(-0.95, 5.35, 1.45), core_mat, Vector3(115.0, 0.0, 18.0))
			HqAssetKit.add_mesh(_rig_root, fang_m, Vector3(0.95, 5.35, 1.45), core_mat, Vector3(115.0, 0.0, -18.0))

		"ancient_stone_golem":
			# Mossy monolith shoulders + craggy stone body + glowing emerald chest core
			var stone_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("biome_rock", Color("#4c574b"), 0.86, 0.10, Color.BLACK, 0.0)
			var moss_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("biome_bark", Color("#2f6f3e"), 0.78, 0.08, pri, 0.38)
			var emerald_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#10b981"), 0.12, 0.25, Color("#34d399"), 2.35)
			for side: float in [-1.0, 1.0]:
				# Heavy stone pillar legs & boulder forearms
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pillar_mesh(0.88, 2.3, 7), Vector3(side * 1.4, 1.15, 0.0), stone_mat)
				HqAssetKit.add_beveled_box(_rig_root, Vector3(1.35, 2.45, 1.35), Vector3(side * 2.85, 2.45, 0.35), stone_mat, Vector3(12.0, 0.0, -side * 8.0), -1.0, true)
				_add_box(_rig_root, Vector3(1.42, 0.45, 1.42), Vector3(side * 2.85, 3.25, 0.35), moss_mat)
				# Towering mossy monolith shoulders
				HqAssetKit.add_beveled_box(_rig_root, Vector3(1.85, 2.65, 2.15), Vector3(side * 2.55, 4.85, -0.1), stone_mat, Vector3(0.0, side * 10.0, -side * 16.0), -1.0, true)
				_add_box(_rig_root, Vector3(1.92, 0.55, 2.2), Vector3(side * 2.68, 6.0, -0.1), moss_mat, Vector3(0.0, side * 10.0, -side * 16.0))
				_add_box(_rig_root, Vector3(0.45, 1.45, 0.45), Vector3(side * 2.55, 5.1, 0.92), emerald_mat)
			# Massive carved temple monolith torso & emerald chest recess
			HqAssetKit.add_beveled_box(_rig_root, Vector3(3.7, 3.1, 2.55), Vector3(0.0, 3.55, 0.0), stone_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(3.85, 0.5, 2.65), Vector3(0.0, 4.95, 0.0), moss_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(1.15, 1.55, 0.38, 8), Vector3(0.0, 3.5, 1.25), emerald_mat, Vector3(90.0, 0.0, 0.0))
			# Monolith head block with emerald rune eyes
			HqAssetKit.add_beveled_box(_rig_root, Vector3(1.55, 1.25, 1.45), Vector3(0.0, 5.55, 0.15), stone_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(1.1, 0.28, 0.25), Vector3(0.0, 5.62, 0.86), emerald_mat)

		"frost_titan":
			# Glacial armored colossus + jagged crystalline ice crown + glowing cryo core
			var ice_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("biome_ice", Color("#bae6fd"), 0.14, 0.22, Color("#38bdf8"), 0.52)
			var cryo_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#e0f2fe"), 0.08, 0.15, Color("#7dd3fc"), 2.45)
			var spire_m: ArrayMesh = HqAssetKit.make_blade_mesh(2.2, 0.65, 0.45)
			for side: float in [-1.0, 1.0]:
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pillar_mesh(0.75, 2.3, 6), Vector3(side * 1.25, 1.15, 0.0), dark_mat)
				HqAssetKit.add_mesh(_rig_root, spire_m, Vector3(side * 2.55, 4.95, 0.0), ice_mat, Vector3(0.0, 0.0, -side * 30.0))
				HqAssetKit.add_mesh(_rig_root, spire_m, Vector3(side * 2.85, 4.35, -0.35), cryo_mat, Vector3(-16.0, 0.0, -side * 46.0))
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_armor_limb(2.3, 0.62, 0.52, 0.44, 6), Vector3(side * 2.45, 2.75, 0.45), ice_mat, Vector3(24.0, 0.0, 0.0))
			# Frosted crystalline torso + exposed cryo ribcage
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_torso_cuirass(Vector3(3.6, 3.0, 2.4)), Vector3(0.0, 3.45, 0.0), ice_mat)
			for rib: int in range(3):
				_add_box(_rig_root, Vector3(2.8, 0.22, 0.35), Vector3(0.0, 2.9 + float(rib) * 0.58, 1.22), cryo_mat)
			# Head + Jagged Crystalline Ice Crown (7 radiating crystal spikes)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_helmet_mesh(0.80), Vector3(0.0, 5.42, 0.1), ice_mat)
			_add_box(_rig_root, Vector3(1.15, 0.32, 0.32), Vector3(0.0, 5.45, 0.78), visor_mat)
			var crown_spire: ArrayMesh = HqAssetKit.make_blade_mesh(1.55, 0.34, 0.24)
			for ci: int in range(7):
				var ca: float = float(ci) * (TAU / 7.0)
				HqAssetKit.add_mesh(_rig_root, crown_spire, Vector3(cos(ca) * 0.72, 6.35, 0.1 + sin(ca) * 0.72), cryo_mat, Vector3(sin(ca) * 24.0, -rad_to_deg(ca), -cos(ca) * 24.0))

		"pharaoh_automaton":
			# Gilded solar automaton + golden solar headdress + floating rotating sun halo
			var gold_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#f59e0b"), 0.20, 0.88, Color("#fbbf24"), 0.42)
			var lapis_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#1d4ed8"), 0.28, 0.62, Color("#38bdf8"), 0.28)
			var sun_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#fef08a"), 0.10, 0.25, Color("#facc15"), 2.5)
			for side: float in [-1.0, 1.0]:
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_armor_limb(2.3, 0.64, 0.56, 0.62, 8), Vector3(side * 1.15, 1.15, 0.0), lapis_mat)
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pauldron_mesh(Vector3(1.5, 1.1, 1.65)), Vector3(side * 2.25, 4.45, 0.0), gold_mat, Vector3(0.0, 0.0, -side * 14.0))
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pillar_mesh(0.20, 3.8, 8), Vector3(side * 2.55, 3.1, 0.85), gold_mat, Vector3(18.0, 0.0, 0.0))
				_add_box(_rig_root, Vector3(0.55, 0.55, 0.55), Vector3(side * 2.55, 4.95, 1.42), sun_mat, Vector3(45.0, 45.0, 0.0))
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_torso_cuirass(Vector3(3.3, 2.9, 2.2)), Vector3(0.0, 3.45, 0.0), gold_mat)
			_add_box(_rig_root, Vector3(2.8, 0.42, 2.35), Vector3(0.0, 4.55, 0.0), lapis_mat)
			# Golden Solar Headdress (flared nemes wing plates + central solar uraeus crest)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_helmet_mesh(0.76), Vector3(0.0, 5.42, 0.1), gold_mat)
			_add_box(_rig_root, Vector3(1.08, 0.28, 0.30), Vector3(0.0, 5.45, 0.78), visor_mat)
			for side_h: float in [-1.0, 1.0]:
				_add_box(_rig_root, Vector3(1.15, 1.65, 0.26), Vector3(side_h * 1.15, 5.35, -0.08), gold_mat, Vector3(0.0, side_h * 18.0, -side_h * 24.0))
				_add_box(_rig_root, Vector3(0.95, 0.22, 0.30), Vector3(side_h * 1.15, 5.65, -0.06), lapis_mat, Vector3(0.0, side_h * 18.0, -side_h * 24.0))
				_add_box(_rig_root, Vector3(0.95, 0.22, 0.30), Vector3(side_h * 1.15, 5.05, -0.06), lapis_mat, Vector3(0.0, side_h * 18.0, -side_h * 24.0))
			_add_box(_rig_root, Vector3(0.32, 0.85, 0.32), Vector3(0.0, 6.28, 0.48), sun_mat)
			# Floating Rotating Sun Halo behind head/shoulders
			var sun_halo: Node3D = Node3D.new()
			sun_halo.position = Vector3(0.0, 5.45, -1.05)
			HqAssetKit.add_mesh(sun_halo, HqAssetKit.make_portal_ring_mesh(2.25, 2.75, 0.24, 24), Vector3.ZERO, sun_mat, Vector3(90.0, 0.0, 0.0))
			for ray_i: int in range(8):
				var ra: float = float(ray_i) * (TAU / 8.0)
				_add_box(sun_halo, Vector3(0.28, 1.1, 0.16), Vector3(cos(ra) * 3.1, sin(ra) * 3.1, 0.0), gold_mat, Vector3(0.0, 0.0, rad_to_deg(ra) - 90.0))
			_rig_root.add_child(sun_halo)
			_rotating_pods.append(sun_halo)

		"astral_seraph":
			# Floating Void-Light Arbiter + Six Glowing Void-Energy Wings + Floating Halo
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pillar_mesh(1.15, 4.4, 8), Vector3(0.0, 3.35, 0.0), dark_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_torso_cuirass(Vector3(2.4, 2.2, 1.65)), Vector3(0.0, 4.15, 0.0), _primary_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_helmet_mesh(0.72), Vector3(0.0, 5.75, 0.0), trim_mat)
			_add_box(_rig_root, Vector3(0.95, 0.30, 0.28), Vector3(0.0, 5.78, 0.68), visor_mat)
			# Six Glowing Void-Energy Wings (3 tiered pairs fanned left & right)
			var wing_blade: ArrayMesh = HqAssetKit.make_blade_mesh(4.8, 1.15, 0.18)
			var wing_specs: Array[Array] = [
				[5.15, 2.35, -0.55, 18.0, 58.0],
				[4.15, 2.75, -0.75, 6.0, 86.0],
				[3.15, 2.25, -0.65, -14.0, 118.0],
			]
			for ws: Array in wing_specs:
				for side_w: float in [-1.0, 1.0]:
					var w_node: MeshInstance3D = HqAssetKit.add_mesh(
						_rig_root,
						wing_blade,
						Vector3(side_w * float(ws[1]), float(ws[0]), float(ws[2])),
						energy_mat,
						Vector3(float(ws[3]), side_w * -16.0, -side_w * float(ws[4]))
					)
					_pulsing_parts.append(w_node)
			# Floating Rotating Halo above head
			var seraph_halo: Node3D = Node3D.new()
			seraph_halo.position = Vector3(0.0, 6.95, 0.0)
			HqAssetKit.add_mesh(seraph_halo, HqAssetKit.make_portal_ring_mesh(1.45, 1.82, 0.20, 24), Vector3.ZERO, core_mat, Vector3(12.0, 0.0, 0.0))
			HqAssetKit.add_mesh(seraph_halo, HqAssetKit.make_portal_ring_mesh(2.15, 2.35, 0.14, 24), Vector3.ZERO, energy_mat, Vector3(-18.0, 0.0, 15.0))
			_rig_root.add_child(seraph_halo)
			_rotating_pods.append(seraph_halo)

		"spore_matriarch":
			# Bioluminescent fungal dome cap + gnarled stalk/root legs + pulsing spore sacs
			var stalk_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("biome_bark", Color("#3f4e35"), 0.82, 0.08, Color.BLACK, 0.0)
			var cap_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#65a30d"), 0.35, 0.12, pri, 0.65)
			var sac_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", sec, 0.14, 0.18, sec, 2.3)
			# 4 Gnarled fungal root legs
			var root_m: ArrayMesh = HqAssetKit.make_armor_limb(2.5, 0.58, 0.44, 0.34, 8)
			for ri: int in range(4):
				var ra: float = float(ri) * (TAU / 4.0) + PI * 0.25
				HqAssetKit.add_mesh(_rig_root, root_m, Vector3(cos(ra) * 1.65, 1.15, sin(ra) * 1.65), stalk_mat, Vector3(sin(ra) * 20.0, 0.0, -cos(ra) * 20.0))
			# Central fungal stalk torso
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_nozzle_mesh(1.55, 3.6, 12), Vector3(0.0, 3.1, 0.0), stalk_mat)
			# Wide Bioluminescent Fungal Dome Cap + glowing underside gills
			var dome: MeshInstance3D = MeshInstance3D.new()
			var dsm: SphereMesh = SphereMesh.new()
			dsm.radius = 3.55
			dsm.height = 3.2
			dsm.is_hemisphere = true
			dome.mesh = dsm
			dome.position = Vector3(0.0, 4.85, 0.0)
			dome.material_override = cap_mat
			_rig_root.add_child(dome)
			_add_cyl(_rig_root, 3.25, 2.85, 0.32, Vector3(0.0, 4.78, 0.0), energy_mat, 20)
			# 8 Pulsing Bioluminescent Spore Sacs around cap rim & torso
			var sac_sph: SphereMesh = SphereMesh.new()
			sac_sph.radius = 0.58
			sac_sph.height = 1.16
			for si: int in range(8):
				var sa: float = float(si) * (TAU / 8.0)
				var srad: float = 2.65 if si % 2 == 0 else 1.75
				var sy: float = 4.65 if si % 2 == 0 else 3.25
				var sac: MeshInstance3D = MeshInstance3D.new()
				sac.mesh = sac_sph
				sac.position = Vector3(cos(sa) * srad, sy, sin(sa) * srad)
				sac.material_override = sac_mat
				_rig_root.add_child(sac)
				_pulsing_parts.append(sac)

		"magma_drake":
			# Draconic segmented towering chassis with sculpted magma wings
			for seg: int in range(4):
				var sy: float = 0.8 + float(seg) * 1.15
				var sr: float = 1.65 - float(seg) * 0.22
				HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_nozzle_mesh(sr, 1.15, 14), Vector3(0.0, sy, -float(seg) * 0.32), _primary_mat)
				_add_box(_rig_root, Vector3(sr * 1.75, 0.24, sr * 1.2), Vector3(0.0, sy, -float(seg) * 0.32), trim_mat)
			var wing_m: ArrayMesh = HqAssetKit.make_blade_mesh(5.2, 1.9, 0.28)
			HqAssetKit.add_mesh(_rig_root, wing_m, Vector3(-2.7, 3.6, -0.4), core_mat, Vector3(12.0, 0.0, 116.0))
			HqAssetKit.add_mesh(_rig_root, wing_m, Vector3(2.7, 3.6, -0.4), core_mat, Vector3(12.0, 0.0, -116.0))

		"kraken_sub_mech":
			# Abyssal submarine dreadnought hull + 6 articulated tapered tentacles
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_nozzle_mesh(2.15, 3.7, 16), Vector3(0.0, 3.0, 0.0), _primary_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(2.05, 2.45, 0.45, 18), Vector3(0.0, 3.6, 0.0), trim_mat)
			var tent_m: ArrayMesh = HqAssetKit.make_armor_limb(2.65, 0.45, 0.36, 0.24, 10)
			for t: int in range(6):
				var ang: float = float(t) * (TAU / 6.0)
				HqAssetKit.add_mesh(_rig_root, tent_m, Vector3(cos(ang) * 2.1, 1.2, sin(ang) * 2.1), dark_mat, Vector3(sin(ang) * 24.0, 0.0, -cos(ang) * 24.0))

		"war_rig_convoy":
			# Heavy armored juggernaut hull + twin oversized tread pods + ramming plow
			HqAssetKit.add_beveled_box(_rig_root, Vector3(3.8, 2.6, 4.6), Vector3(0.0, 2.2, 0.0), _primary_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(4.0, 0.45, 4.4), Vector3(0.0, 3.55, 0.0), trim_mat)
			HqAssetKit.add_beveled_box(_rig_root, Vector3(1.1, 1.6, 4.8), Vector3(-2.3, 0.9, 0.0), dark_mat, Vector3.ZERO, -1.0, true)
			HqAssetKit.add_beveled_box(_rig_root, Vector3(1.1, 1.6, 4.8), Vector3(2.3, 0.9, 0.0), dark_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(4.4, 1.4, 0.9), Vector3(0.0, 1.2, 2.6), core_mat, Vector3(22.0, 0.0, 0.0))

		"zero_rift_sovereign":
			# Floating singularity monolith with concentric beveled rotating energy halos
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_pillar_mesh(1.45, 4.8, 8), Vector3(0.0, 3.3, 0.0), dark_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(1.65, 2.05, 0.35, 16), Vector3(0.0, 2.2, 0.0), trim_mat)
			for r_i: int in range(2):
				var halo_pivot: Node3D = Node3D.new()
				halo_pivot.position = Vector3(0.0, 3.6, 0.0)
				HqAssetKit.add_mesh(halo_pivot, HqAssetKit.make_portal_ring_mesh(2.6 + float(r_i) * 0.95, 2.98 + float(r_i) * 0.95, 0.32, 28), Vector3.ZERO, energy_mat, Vector3(35.0 if r_i == 0 else -40.0, 0.0, 20.0 * float(r_i + 1)))
				_rig_root.add_child(halo_pivot)
				_rotating_pods.append(halo_pivot)

		"clockwork_dreadnought":
			# Brass automaton torso + giant spinning beveled back gear + piston legs
			HqAssetKit.add_beveled_box(_rig_root, Vector3(3.4, 3.2, 2.6), Vector3(0.0, 3.2, 0.0), _primary_mat, Vector3.ZERO, -1.0, true)
			_add_box(_rig_root, Vector3(3.6, 0.55, 2.8), Vector3(0.0, 4.6, 0.0), trim_mat)
			var pleg: ArrayMesh = HqAssetKit.make_armor_limb(2.2, 0.85, 0.74, 0.65, 10)
			HqAssetKit.add_mesh(_rig_root, pleg, Vector3(-1.3, 1.1, 0.0), dark_mat)
			HqAssetKit.add_mesh(_rig_root, pleg, Vector3(1.3, 1.1, 0.0), dark_mat)
			var gear_pivot: Node3D = Node3D.new()
			gear_pivot.position = Vector3(0.0, 3.6, -1.6)
			HqAssetKit.add_mesh(gear_pivot, HqAssetKit.make_portal_ring_mesh(1.8, 2.5, 0.45, 20), Vector3.ZERO, core_mat, Vector3(90.0, 0.0, 0.0))
			_rig_root.add_child(gear_pivot)
			_rotating_pods.append(gear_pivot)

		_:
			# Fallback towering sculpted titan
			var titan_leg: ArrayMesh = HqAssetKit.make_armor_limb(2.2, 0.68, 0.62, 0.72, 10)
			var titan_pauldron: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(1.55, 1.55, 1.95))
			var titan_cannon: ArrayMesh = HqAssetKit.make_barrel_mesh(2.15, 0.36, 12)
			for side: float in [-1.0, 1.0]:
				HqAssetKit.add_mesh(_rig_root, titan_leg, Vector3(side * 1.2, 1.1, 0.0), dark_mat)
				_add_box(_rig_root, Vector3(1.25, 0.85, 1.35), Vector3(side * 1.2, 0.5, 0.12), trim_mat)
				HqAssetKit.add_mesh(_rig_root, titan_pauldron, Vector3(side * 2.45, 4.35, 0.0), _primary_mat, Vector3(0.0, 0.0, -side * 12.0))
				_add_box(_rig_root, Vector3(1.52, 0.30, 1.92), Vector3(side * 2.55, 5.05, 0.0), trim_mat, Vector3(0.0, 0.0, -side * 12.0))
				HqAssetKit.add_mesh(_rig_root, titan_cannon, Vector3(side * 2.65, 2.75, 0.85), dark_mat, Vector3(72.0, 0.0, 0.0))
				_add_cyl(_rig_root, 0.24, 0.24, 0.35, Vector3(side * 2.65, 2.45, 1.88), core_mat, 10, Vector3(72.0, 0.0, 0.0))
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_torso_cuirass(Vector3(3.5, 2.85, 2.35)), Vector3(0.0, 3.4, 0.0), _primary_mat)
			_add_box(_rig_root, Vector3(3.6, 0.55, 2.5), Vector3(0.0, 4.45, 0.0), trim_mat)
			HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_helmet_mesh(0.76), Vector3(0.0, 5.32, 0.1), dark_mat)
			_add_box(_rig_root, Vector3(1.18, 0.34, 0.32), Vector3(0.0, 5.35, 0.74), visor_mat)

	# Glowing Weakpoint Core (prominent front-center target with containment ring)
	_weakpoint_core = MeshInstance3D.new()
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 0.95
	sph.height = 1.9
	_weakpoint_core.mesh = sph
	_weakpoint_core.position = Vector3(0.0, 3.5, 1.32)
	_weakpoint_core.material_override = core_mat
	_rig_root.add_child(_weakpoint_core)
	HqAssetKit.add_mesh(_rig_root, HqAssetKit.make_portal_ring_mesh(0.92, 1.16, 0.22, 18), Vector3(0.0, 3.5, 1.32), trim_mat, Vector3(90.0, 0.0, 0.0))

	# Orbiting / Rotating Weapon Pods with fluted barrels
	var pod_ring: Node3D = Node3D.new()
	pod_ring.position = Vector3(0.0, 4.2, 0.0)
	_rig_root.add_child(pod_ring)
	var pod_barrel: ArrayMesh = HqAssetKit.make_barrel_mesh(0.95, 0.20, 10)
	for p_i: int in range(3):
		var ang: float = float(p_i) * (TAU / 3.0)
		var px: float = cos(ang) * 3.1
		var pz: float = sin(ang) * 3.1
		HqAssetKit.add_beveled_box(pod_ring, Vector3(0.75, 0.75, 1.35), Vector3(px, 0.0, pz), dark_mat, Vector3.ZERO, -1.0, true)
		HqAssetKit.add_mesh(pod_ring, pod_barrel, Vector3(px, 0.0, pz + 0.65), core_mat, Vector3(90.0, 0.0, 0.0))
	_rotating_pods.append(pod_ring)


func _process(delta: float) -> void:
	if not alive:
		return
	_anim_t += delta
	var motion_scale: float=PresentationCatalog.motion_multiplier(GameState.accessibility,"boss")
	var spin_mult: float = 1.0 + float(phase - 1) * 0.65
	for i: int in range(_rotating_pods.size()):
		var pod: Node3D = _rotating_pods[i]
		if is_instance_valid(pod):
			pod.rotation.y += delta * (1.1 if i % 2 == 0 else -1.5) * spin_mult * motion_scale
	for j: int in range(_pulsing_parts.size()):
		var pp: Node3D = _pulsing_parts[j]
		if is_instance_valid(pp):
			var ps: float = 1.0 + sin(_anim_t * 3.8 + float(j) * 0.85) * 0.14 * motion_scale
			pp.scale = Vector3(ps, ps, ps)
	if is_instance_valid(_weakpoint_core):
		var pulse: float = 1.0 + sin(_anim_t * (4.5 + float(phase) * 1.5)) * 0.1 * motion_scale
		_weakpoint_core.scale = Vector3(pulse, pulse, pulse)
	if _hit_flash_t > 0.0 and _primary_mat != null:
		_hit_flash_t = maxf(0.0, _hit_flash_t - delta)
		_primary_mat.emission_energy_multiplier = 0.22 + ((_hit_flash_t / 0.12) * 1.8 if PresentationCatalog.flash_enabled(GameState.accessibility,"boss") else 0.0)


func apply_hit(amount: float, element: String, is_weakpoint: bool = false, infusion: Dictionary = {}) -> Dictionary:
	if not alive:
		return {}
	return apply_weapon_hit({"dmg":amount,"range":0.1,"falloff_floor":1.0,"penetration":0.2,"element":element},0.0,is_weakpoint,infusion)


func apply_weapon_hit(stats: Dictionary, distance: float, is_weakpoint := false, infusion := {}) -> Dictionary:
	if not alive:
		return {}
	_hit_flash_t = 0.12
	var trophy_perks: Dictionary = GameState.compute_trophy_perks()
	var res: Dictionary = WeaponImpactResolver.resolve(stats, distance, armor, shield, hp, is_weakpoint, str(stats.get("element", "Kinetic")), primed_element, infusion, float(trophy_perks["crit_bonus"]))
	primed_element = str(res["next_prime"])
	var fb_slow: float = float(res.get("frostbite_slow", 0.0))
	if fb_slow > 0.0:
		slow_timer = maxf(slow_timer, 3.5)
		slow_amount = maxf(slow_amount, fb_slow)
	elif str(stats.get("element", "")) == "Ice":
		slow_timer = maxf(slow_timer, 2.5)
		slow_amount = maxf(slow_amount, 0.25)
	shield = maxf(0.0, shield - float(res.get("shield_damage", 0.0)))
	hp = maxf(0.0, hp - float(res.get("health_damage", 0.0)))

	EventBus.damage_dealt.emit(entity_id, float(res.get("actual_damage", 0.0)), str(stats.get("element", "Kinetic")), bool(res["is_crit"]), global_position + Vector3(0, 4.2, 0), false)

	var next_phase: int = BossBehaviors.get_phase(hp, max_hp)
	if hp > 0.0 and next_phase != phase:
		_clear_hazards()
		attack_timer = 2.0
		phase = next_phase
		AudioManager.play_sfx("boss_roar")
		EventBus.boss_phase_changed.emit(str(boss_spec["id"]), phase, hp / maxf(1.0, max_hp))
		EventBus.notification_pushed.emit("%s enters PHASE %d!" % [str(boss_spec["name"]), phase], "#fb7185")

	if hp <= 0.0 and alive:
		alive = false
		_clear_hazards()
		var trophy_id: String = str(boss_spec["trophy"]["id"])
		AudioManager.play_sfx("boss_roar")
		EventBus.enemy_killed.emit(entity_id, "boss", "Boss", global_position, true)
		EventBus.boss_defeated.emit(str(boss_spec["id"]), biome_id, trophy_id)
		queue_free()
	return res


func _clear_hazards() -> void:
	for h in active_hazards:
		if is_instance_valid(h.get("visual")): h.visual.queue_free()
	active_hazards.clear()


func core_hit(at: Vector3) -> bool:
	return is_instance_valid(_weakpoint_core) and _weakpoint_core.global_position.distance_squared_to(at) <= 0.95*0.95


func tick_boss(delta: float, player: Node3D, lure: Node3D = null) -> float:
	if not alive or not is_instance_valid(player):
		return 0.0
	if slow_timer > 0.0:
		slow_timer = maxf(0.0, slow_timer - delta)
		if slow_timer <= 0.0:
			slow_amount = 0.0
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	var home := arena_origin-global_position
	home.y = 0
	var away := player.global_position-arena_origin
	away.y = 0
	if away.length() > 85.0 or dist > 85.0:
		# An already imminent local hit precedes both disengagement and extraction.
		var final_hit := _step_hazards(delta,player) if dist <= 14.0 else 0.0
		_clear_hazards()
		attack_timer = 2.0
		velocity = Vector3.ZERO
		if home.length() > 2.0:
			velocity = home.normalized()*5.0
			velocity.y = -4.0
			move_and_slide()
		return final_hit

	if dist > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(to_p.x, to_p.z), minf(1.0, delta * 4.5))

	if dist > 14.0 and (home.length() < 55.0 or to_p.dot(home) > 0.0):
		var dir: Vector3 = to_p / maxf(0.01, dist)
		var move_mult: float = 1.0 - slow_amount * 0.5 if slow_timer > 0.0 else 1.0
		velocity.x = dir.x * (4.2 + float(phase) * 0.9) * move_mult
		velocity.z = dir.z * (4.2 + float(phase) * 0.9) * move_mult
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	var damage := _step_hazards(delta,player)
	attack_timer -= delta
	if attack_timer <= 0.0:
		attack_timer = maxf(1.8, 3.8 - float(phase) * 0.6)
		var attacks: Array = boss_spec.get("attacks", ["mortar_salvo"])
		var atk_id: String = str(attacks[attack_idx % attacks.size()])
		attack_idx += 1
		var aim: Vector3 = lure.global_position if is_instance_valid(lure) and global_position.distance_to(lure.global_position) <= 35.0 else player.global_position
		var spawned: Array[Dictionary] = BossBehaviors.generate_attack_hazards(atk_id, global_position, aim, phase, active_hazards.size())
		_ensure_telegraph_container()
		for h: Dictionary in spawned:
			h.dmg *= damage_mult
			h["max_telegraph"] = maxf(0.1, float(h.get("telegraph", 1.0)))
			h["visual"] = _spawn_telegraph_visual(h)
			active_hazards.append(h)
		AudioManager.play_sfx_3d("boss_attack", global_position)

	return damage


func _step_hazards(delta: float, player: Node3D) -> float:
	if active_hazards.is_empty(): return 0.0
	var damage := 0.0
	var keep: Array[Dictionary] = []
	for h in active_hazards:
		var dt := maxf(0.0,delta-maxf(0.0,h.telegraph))
		h.telegraph -= delta
		if h.telegraph > 0:
			keep.append(h)
			continue
		var hit := false
		var persist := false
		var shape: String = h.get("shape","ring")
		match shape:
			"summon":
				stalker_requested.emit(h.pos)
			"projectile":
				var from: Vector3 = h.pos
				var chest := player.global_position+Vector3.UP*1.15
				if h.get("attack") == "homing_torpedoes" and h.telegraph > -0.75:
					var speed: float = h.vel.length()
					h.vel = h.vel.lerp(from.direction_to(chest)*speed,minf(dt*1.3,1.0)).normalized()*speed
				var end: Vector3 = from+h.vel*dt
				var ray := PhysicsRayQueryParameters3D.create(from,end)
				ray.exclude = [get_rid()]
				var obstacle := get_world_3d().direct_space_state.intersect_ray(ray) if dt > 0 else {}
				if not obstacle.is_empty():
					hit = obstacle.collider == player or obstacle.collider == player.get("mounted_contraption")
				else:
					hit = Geometry3D.get_closest_point_to_segment(chest,from,end).distance_to(chest) <= h.radius if dt > 0 else false
					persist = not hit and h.telegraph > -3.2
				h.pos = end
				if is_instance_valid(h.get("visual")): h.visual.global_position = end
			"pool":
				persist = -h.telegraph < h.duration
				var age: float = -h.telegraph
				if persist and age >= h.get("next_tick",0.0) and BossBehaviors.inside(h,player.global_position):
					hit = true
					h.next_tick = age+1.0
			"vortex":
				if BossBehaviors.inside(h,player.global_position):
					hit = true
					var pull: Vector3 = h.pos-player.global_position
					pull.y = 0
					if player is CharacterBody3D and not is_instance_valid(player.get("mounted_contraption")):
						player.velocity += pull.normalized()*float(h.pull)
			_:
				hit = BossBehaviors.inside(h,player.global_position)
		if hit and h.dmg > damage:
			damage = h.dmg
			impact_channel = "energy" if shape in ["lane","projectile","vortex"] else "explosive"
			impact_region = "lower" if shape == "pool" else "torso"
		if persist: keep.append(h)
		elif is_instance_valid(h.get("visual")): h.visual.queue_free()
	active_hazards = keep
	return damage


func _spawn_telegraph_visual(h: Dictionary) -> Node3D:
	if not is_instance_valid(_telegraph_container):
		return null
	var shape_type: String = str(h.get("shape", "ring"))
	var hpos: Vector3 = h.get("pos", global_position)
	var gy: float = BiomeKits.get_terrain_height(hpos.x, hpos.z) + 0.14
	var rad: float = float(h.get("radius", 3.2))
	var sec: Color = Color.html(str(boss_spec.get("secondary", "#f43f5e")))
	var mat: ShaderMaterial = ArchitecturalKit.make_energy_mat(Color("#ef4444"), sec, 6.0, 1.8, 0.68, 1.8)

	var root: Node3D = Node3D.new()
	root.position = Vector3(hpos.x, gy, hpos.z)
	_telegraph_container.add_child(root)

	if shape_type == "projectile":
		root.position = hpos
		var bolt := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = rad*0.45
		sphere.height = sphere.radius*2.0
		bolt.mesh = sphere
		bolt.material_override = mat
		root.add_child(bolt)
	elif shape_type == "lane":
		var length: float = float(h.get("length", 24.0))
		var lane_dir: Vector3 = h.get("dir", Vector3.FORWARD)
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(rad * 2.0, 0.08, length)
		mi.mesh = bm
		mi.material_override = mat
		root.rotation.y = atan2(lane_dir.x, lane_dir.z)
		root.add_child(mi)
	else:
		# Glowing outer ring + inner fill disc
		var ring: MeshInstance3D = MeshInstance3D.new()
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = maxf(0.4, rad - 0.32)
		tm.outer_radius = rad
		ring.mesh = tm
		ring.material_override = mat
		root.add_child(ring)

		var disc: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = rad * 0.92
		cm.bottom_radius = rad * 0.92
		cm.height = 0.06
		cm.radial_segments = 20
		disc.mesh = cm
		disc.material_override = ArchitecturalKit.make_energy_mat(Color("#dc2626"), sec, 8.0, 1.2, 0.28, 1.35)
		root.add_child(disc)
	return root


func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return HqAssetKit.add_beveled_box(p, sz, pos, mat, rot_deg)


func _add_cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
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
