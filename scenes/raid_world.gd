extends Node3D
## Live 1520m x 1520m Raid Sector: Biome terrain, Apex Boss, enemy patrols, resource nodes,
## salvage props, explosive barrels, shrinking Rift Storm, 3 extraction beacons, drones,
## live power grid & ziplines, all 12 expansion weapons, all 31 abilities, and contraption combat.

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/EnemyBase.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/BossBase.tscn")
const COMPANION_SCENE: PackedScene = preload("res://scenes/CompanionBase.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/CollectorDrone.tscn")
const CONTRAPTION_SCENE: PackedScene = preload("res://scenes/ContraptionRoot.tscn")

var biome: Dictionary = {}
var player: CharacterBody3D
var companion: Node3D
var drone: Node3D
var boss: CharacterBody3D
var world_env: WorldEnvironment
var storm_wall: MeshInstance3D

var raid_loop: RaidLoop = RaidLoop.new()
var raid_director: RaidDirector = RaidDirector.new()
var build_engine: BuildingEngine = BuildingEngine.new()
var vfx_pool: VfxPool = VfxPool.new()
var spatial_grid: SpatialGrid = SpatialGrid.new()
var lod_director: LodDirector = LodDirector.new()
var _director_hunter_squads: Array[Dictionary] = []
var _director_convoys: Array[Dictionary] = []
var _director_event_crates: Array[Dictionary] = []

var enemies: Array[CharacterBody3D] = []
var resource_nodes: Array = []
var salvage_props: Array = []
var barrels: Array = []
var interactables: Array = []
var contraptions: Array[Node3D] = []
var build_nodes: Dictionary = {}
var door_open_state: Dictionary = {}
var turret_cds: Dictionary = {}
var tripwire_cds: Dictionary = {}
var zipline_links: Array[Dictionary] = []
var best_interactable: Dictionary = {}

var build_container: Node3D
var conduit_container: Node3D
var zipline_container: Node3D
var enemy_container: Node3D
var fx_container: Node3D

const StationEffects = preload("res://scenes/station_effects.gd")

const OUTPOST_PREFAB_ID_MAP: Dictionary = {
	"prefab_bunker": "tactical_bunker",
	"prefab_turret_nest": "defense_nest",
	"prefab_sky_pad": "extractor_pad",
}

var _next_eid: int = 1
var _raid_ended: bool = false
var _run_id: int = 0
var _is_direct_preview: bool = false
var _swarm_timer: float = 0.0
var _weather_vfx_timer: float = 0.0
var _weather_hazard_timer: float = 0.0
var _meteor_spawn_timer: float = 4.0
var _active_meteors: Array[Dictionary] = []

signal vault_hack_requested(vault_entry: Dictionary)

# Live ability & weapon runtime arrays
var bullet_time_timer: float = 0.0
var _homing_rockets: Array[Dictionary] = []
var _sticky_bombs: Array[Dictionary] = []
var _vortices: Array[Dictionary] = []
var _cryo_walls: Array[Dictionary] = []
var _holo_decoys: Array[Dictionary] = []
var _pocket_turrets: Array[Dictionary] = []
var _portable_pads: Array[Dictionary] = []
var _orbital_strikes: Array[Dictionary] = []
var _active_flares: Array[Dictionary] = []
var _emp_mines: Array[Dictionary] = []
var _kinetic_hold: Dictionary = {}
var _kinetic_thrown: Array[Dictionary] = []
var _ram_hit_cds: Dictionary = {}
var _enemy_projectiles: Array[Dictionary] = []
var _extract_flare_beam: MeshInstance3D = null
var current_threat_tier: int = 1

# Teleporter & Night-Vision runtime state
var teleporter_cd: float = 0.0
var _night_vision_on: bool = false
var _base_fog_density: float = 0.00145
var _base_fog_color: Color = Color("#7aa4c4")
var _base_ambient_color: Color = Color("#8cb2d1")
var _base_ambient_energy: float = 0.48
var _base_exposure: float = 1.10
var _station_keys: Dictionary = {} # piece id -> type@id, retained until actual destruction
var _machine_noise_timer: float = 0.0

var power_grid_state: Dictionary = {"total_gen": 0.0, "total_draw": 0.0, "powered_count": 0}
var inspect_target_info: Dictionary = {}

# Pass 25: 3D Rotatable Blueprint Ghost Stamp state
var _ghost_active: bool = false
var _ghost_bp: Dictionary = {}
var _ghost_rot_deg: int = 0
var _ghost_container: Node3D = null
var _ghost_mat: StandardMaterial3D = null
var _ghost_last_val: Dictionary = {}

# Pass 23/24: 3D Target Inspect Highlight box
var _inspect_highlight: MeshInstance3D = null
var _inspect_mat: StandardMaterial3D = null


func _ready() -> void:
	# Direct scene preview safety: do not silently start a paid run or wipe a loaded profile
	if GameState.session.is_active():
		_run_id = GameState.session.active_run_id
		_is_direct_preview = false
	else:
		_run_id = 0
		_is_direct_preview = true

	var active_biome_id: String = GameState.get_active_biome_id()
	var active_diff: String = GameState.get_active_difficulty()
	var active_mode_id: String = GameState.get_active_raid_mode()
	var active_mode_spec: Dictionary = GameState.get_active_raid_mode_spec()
	var active_muts: Array[String] = GameState.get_active_mutators()

	biome = Registry.get_biome(active_biome_id)
	GameState.current_weather = "Blood Moon" if GameState.has_mutator("Blood Moon") else str(biome.get("weather", "Clear"))
	AudioManager.set_music_track("transit")

	world_env = WorldKit.setup_environment(self, str(biome["sky_color"]), GameState.current_weather, str(biome["id"]))
	if GameState.current_weather == "Blood Moon":
		var sun: DirectionalLight3D = get_node_or_null("SunLight") as DirectionalLight3D
		if is_instance_valid(sun):
			sun.light_color = Color("#fb7185")
			sun.light_energy = 1.12
		var fill: DirectionalLight3D = get_node_or_null("RimFillLight") as DirectionalLight3D
		if is_instance_valid(fill):
			fill.light_color = Color("#e11d48")
	if is_instance_valid(world_env) and world_env.environment != null:
		_base_fog_density = world_env.environment.fog_density
		_base_fog_color = world_env.environment.fog_light_color
		_base_ambient_color = world_env.environment.ambient_light_color
		_base_ambient_energy = world_env.environment.ambient_light_energy
		_base_exposure = world_env.environment.tonemap_exposure
	storm_wall = WorldKit.create_storm_wall(self)
	BiomeKits.build_biome_terrain(self, biome)
	MetropolisKit.build_urban_props(self, Color.html(str(biome["accent_color"])), str(biome["id"]).hash())

	build_container = Node3D.new()
	build_container.name = "RaidBuilds"
	add_child(build_container)
	conduit_container = Node3D.new()
	conduit_container.name = "PowerConduits"
	add_child(conduit_container)
	zipline_container = Node3D.new()
	zipline_container.name = "Ziplines"
	add_child(zipline_container)
	enemy_container = Node3D.new()
	enemy_container.name = "Enemies"
	add_child(enemy_container)
	fx_container = Node3D.new()
	fx_container.name = "WorldFX"
	add_child(fx_container)

	vfx_pool.attach_to_scene(self)
	var details: Dictionary = WorldDetails.populate_sector_details(self, biome)
	resource_nodes = details["resource_nodes"]
	salvage_props = details["salvage_props"]
	interactables = details["interactables"]
	barrels = details["barrels"]

	player = PLAYER_SCENE.instantiate()
	player.position = Vector3(0.0, BiomeKits.get_terrain_height(0.0, 0.0) + 1.4, 0.0)
	add_child(player)
	player.fire_requested.connect(_on_player_fire)
	player.interact_requested.connect(_on_player_interact)
	player.build_action_requested.connect(_on_build_action)
	player.ability_world_requested.connect(_on_ability_world)
	player.parry_reflected.connect(_on_parry_reflected)
	player.footstep_noise_emitted.connect(emit_noise)

	companion = COMPANION_SCENE.instantiate()
	companion.position = Vector3(2.2, BiomeKits.get_terrain_height(2.2, 0.0) + 0.6, 0.0)
	add_child(companion)

	drone = DRONE_SCENE.instantiate()
	add_child(drone)

	var base_storm: float = float(GameState.get_active_rule_setting("storm_duration", 280.0)) / maxf(0.5, float(active_mode_spec.get("storm_speed_mult", 1.0)))
	raid_loop.reset(base_storm, active_muts)
	raid_director.reset(active_mode_id)
	_spawn_initial_enemies()
	_spawn_sector_boss()

	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.raid_started.emit(str(biome["id"]), active_diff, active_muts)


func _spawn_initial_enemies() -> void:
	var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
	var count: int = 18
	if GameState.has_mutator("Blood Moon"):
		count = int(round(float(count) * 1.4))
	var archetypes: Array[String] = ["grunt", "rusher", "sniper", "drone", "hound", "cultist", "assassin"]
	for i: int in range(count):
		var ang: float = float(i) * (TAU / float(count))
		var dist: float = randf_range(34.0, 130.0)
		var arch: String = archetypes[i % archetypes.size()]
		var fac: String = Registry.ENEMY_FACTIONS[i % (Registry.ENEMY_FACTIONS.size() - 1)]
		var ex: float = cos(ang) * dist
		var ez: float = sin(ang) * dist
		_spawn_enemy(Vector3(ex, BiomeKits.get_terrain_height(ex, ez) + 0.6, ez), arch, fac, float(diff["hp_mult"]), float(diff["dmg_mult"]))


func _spawn_enemy(pos: Vector3, arch: String, fac: String, hp_mult: float, dmg_mult: float) -> CharacterBody3D:
	var e: CharacterBody3D = ENEMY_SCENE.instantiate()
	var snapped_pos: Vector3 = Vector3(pos.x, maxf(pos.y, BiomeKits.get_terrain_height(pos.x, pos.z) + 0.35), pos.z)
	e.position = snapped_pos
	enemy_container.add_child(e)
	var eid: int = _next_eid
	_next_eid += 1
	e.setup(eid, arch, fac, hp_mult, dmg_mult)
	enemies.append(e)
	spatial_grid.insert_or_update(eid, snapped_pos, "enemy")
	return e


func _spawn_sector_boss() -> void:
	var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
	boss = BOSS_SCENE.instantiate()
	boss.position = Vector3(0.0, BiomeKits.get_terrain_height(0.0, 92.0) + 0.25, 92.0)
	add_child(boss)
	boss.setup_for_biome(biome, float(diff["hp_mult"]))


func _physics_process(delta: float) -> void:
	if _raid_ended or GameState.session.is_settling() or GameState.session.is_debrief() or not is_instance_valid(player):
		return

	lod_director.set_performance_tier(str(GameState.settings.get("perf_tier", "balanced")))
	lod_director.record_frame_time(delta)
	lod_director.reset_counts()
	vfx_pool.step(delta)

	if bullet_time_timer > 0.0:
		bullet_time_timer = maxf(0.0, bullet_time_timer - delta)
	var enemy_dt: float = delta * (0.30 if bullet_time_timer > 0.0 else 1.0)

	if teleporter_cd > 0.0:
		teleporter_cd = maxf(0.0, teleporter_cd - delta)
	build_engine.tick_self_repair(delta)
	_sync_night_vision()
	_check_ladder_proximity()

	# Decay ram hit cooldowns
	for rk: Variant in _ram_hit_cds.keys():
		var rem: float = float(_ram_hit_cds[rk]) - delta
		if rem <= 0.0:
			_ram_hit_cds.erase(rk)
		else:
			_ram_hit_cds[rk] = rem

	# Track current 3-tier Threat Zone
	current_threat_tier = WorldDetails.get_threat_tier(player.global_position)

	# Step Rift Storm & Extraction timer
	var step: Dictionary = raid_loop.step(delta, player.global_position)
	if is_instance_valid(storm_wall):
		var sr: float = float(step["storm_radius"])
		storm_wall.scale = Vector3(sr, 1.0, sr)
	if bool(step["in_storm"]):
		player.take_damage(float(step["storm_dps"]) * delta, Vector3.ZERO, true)

	# Live weather hazards & VFX across all 7 weather states (mitigated by Thermal Tonic & Cryo-Thermal Hazmat)
	_tick_weather_hazards(delta)

	# Process enemy projectiles & attacks before extraction completion so same-tick lethal damage wins!
	_tick_world_abilities(delta)
	_tick_enemy_projectiles(enemy_dt)

	if player.health <= 0.0:
		finish_raid_with_reason("KIA")
		return

	if bool(step["extracted_now"]):
		finish_raid_with_reason("EXTRACTED")
		return

	if bool(step["spawn_wave"]):
		var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
		var wave_archs: Array[String] = ["grunt", "rusher", "drone", "sniper"]
		var wave_cnt: int = 3 if raid_loop.extract_type == "Loud" else 2
		for wi: int in range(wave_cnt):
			var wang: float = randf() * TAU
			var wdist: float = randf_range(26.0, 38.0)
			var wx: float = clampf(raid_loop.extract_pos.x + cos(wang) * wdist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
			var wz: float = clampf(raid_loop.extract_pos.z + sin(wang) * wdist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
			var warch: String = wave_archs[(wi + randi()) % wave_archs.size()]
			_spawn_enemy(Vector3(wx, BiomeKits.get_terrain_height(wx, wz) + 0.6, wz), warch, "Syndicate", float(diff["hp_mult"]), float(diff["dmg_mult"]))
		emit_noise(raid_loop.extract_pos, 150.0)
		EventBus.notification_pushed.emit("Hunter Squad converging on Extraction Beacon!", "#fb7185")

	if GameState.has_mutator("Infinite Swarm"):
		_swarm_timer += delta
		if _swarm_timer >= 28.0 and enemies.size() < 32:
			_swarm_timer = 0.0
			var diff2: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
			var squad_archs: Array[String] = ["grunt", "rusher", "hound"]
			var base_ang: float = randf() * TAU
			for si: int in range(squad_archs.size()):
				var ang: float = base_ang + float(si - 1) * 0.35
				var dist: float = randf_range(26.0, 34.0)
				var sx: float = clampf(player.global_position.x + cos(ang) * dist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
				var sz: float = clampf(player.global_position.z + sin(ang) * dist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
				_spawn_enemy(Vector3(sx, BiomeKits.get_terrain_height(sx, sz) + 0.6, sz), squad_archs[si], "Syndicate", float(diff2["hp_mult"]), float(diff2["dmg_mult"]))
			EventBus.notification_pushed.emit("Infinite Swarm: Reinforcement squad inbound!", "#fb7185")

	# Step Pluggable RaidDirector Dynamic Mid-Raid Events
	var dir_step: Dictionary = raid_director.step(delta, raid_loop.elapsed, raid_loop.heat, player.global_position)
	var trig_list: Array = dir_step.get("triggered", [])
	for ev: Variant in trig_list:
		if ev is Dictionary:
			_handle_director_event(ev as Dictionary)
	_tick_director_events(delta)

	# Tick powered structures, turrets, beacons, blast doors, tripwires
	_tick_powered_structures(delta)

	# Find active Holo Decoy taunt target if any
	var decoy_target: Node3D = null
	for hd: Dictionary in _holo_decoys:
		var dn: Node3D = hd.get("node") as Node3D
		if is_instance_valid(dn):
			decoy_target = dn
			break

	# Tick enemies with LOD throttling, Bullet-Time (0.3x), Holo Decoy taunt, and Hack Pulse friendly AI
	var alive_enemies: Array[CharacterBody3D] = []
	for e: CharacterBody3D in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		alive_enemies.append(e)
		if e.friendly_timer > 0.0:
			e.friendly_timer = maxf(0.0, e.friendly_timer - delta)
			var foe: CharacterBody3D = _find_nearest_enemy(e.global_position, 26.0, e)
			if is_instance_valid(foe):
				var fres: Dictionary = e.tick_ai(enemy_dt, foe)
				if bool(fres.get("fired_projectile", false)) or bool(fres.get("melee_hit", false)):
					foe.apply_hit(float(fres["dmg"]) * 1.4, "Shock", false, {})
					vfx_pool.spawn_tracer(e.global_position + Vector3(0, 1.3, 0), foe.global_position + Vector3(0, 1.2, 0), Color("#22d3ee"))
			continue

		var d2: float = player.global_position.distance_squared_to(e.global_position)
		var tier: int = lod_director.classify_dist_sq(d2)
		if lod_director.should_tick_entity(tier, e.entity_id):
			var ai_target: Node3D = player
			if is_instance_valid(decoy_target) and e.global_position.distance_to(decoy_target.global_position) <= 24.0:
				ai_target = decoy_target
			var res: Dictionary = e.tick_ai(enemy_dt, ai_target)
			spatial_grid.insert_or_update(e.entity_id, e.global_position, "enemy")
			if bool(res.get("fired_projectile", false)):
				_spawn_enemy_projectile(
					e,
					res["origin"],
					res["dir"],
					float(res["speed"]),
					float(res["dmg"]),
					res["color"],
					bool(res.get("is_sniper", false))
				)
			elif bool(res.get("melee_hit", false)) and ai_target == player:
				var edmg: float = float(res["dmg"])
				if is_instance_valid(player.mounted_contraption) and player.mounted_contraption.has_method("take_damage"):
					player.mounted_contraption.call("take_damage", edmg)
				else:
					player.take_damage(edmg, (e.global_position - player.global_position).normalized(), false)
			# Allow nearby melee enemies to damage unmounted deployed vehicles
			if not contraptions.is_empty() and e.alive and e.friendly_timer <= 0.0 and bool(res.get("melee_hit", false)):
				for cv: Node3D in contraptions:
					if is_instance_valid(cv) and cv != player.mounted_contraption and cv.has_method("take_damage"):
						if e.global_position.distance_to(cv.global_position) <= 4.8:
							cv.call("take_damage", float(res["dmg"]) * 0.6)
							break
	enemies = alive_enemies

	# Tick Boss (also slowed by Bullet-Time)
	if is_instance_valid(boss) and boss.alive:
		var bdmg: float = boss.tick_boss(enemy_dt, player)
		if bdmg > 0.0:
			if is_instance_valid(player.mounted_contraption) and player.mounted_contraption.has_method("take_damage"):
				player.mounted_contraption.call("take_damage", bdmg)
			else:
				player.take_damage(bdmg, (boss.global_position - player.global_position).normalized(), false)

	# Tick Companion & Collector Drone
	if is_instance_valid(companion):
		companion.tick_companion(delta, player, enemies)
	if is_instance_valid(drone):
		drone.tick_drone(delta, player, resource_nodes, salvage_props)

	# Check player death
	if player.health <= 0.0:
		finish_raid_with_reason("KIA")
		return

	_update_ghost_preview()
	_update_inspect_highlight()
	_update_best_interactable()
	_machine_noise_timer -= delta
	if _machine_noise_timer <= 0.0:
		_machine_noise_timer = 0.9
		_emit_machine_noise()


func _is_player_sheltered() -> bool:
	if not is_instance_valid(player):
		return false
	var ppos: Vector3 = player.global_position
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		var ptype: String = str(p.get("type", ""))
		var bpos: Vector3 = p["pos"]
		if ptype == "shield_gen" and ppos.distance_to(bpos) <= 12.0:
			return true
		if ptype in ["roof", "glass_dome"]:
			var hdist: float = Vector2(ppos.x - bpos.x, ppos.z - bpos.z).length()
			if hdist <= 3.6 and bpos.y >= ppos.y + 0.5 and bpos.y <= ppos.y + 8.5:
				return true
	if is_inside_tree() and get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ppos + Vector3(0.0, 1.8, 0.0), ppos + Vector3(0.0, 10.0, 0.0))
		q.exclude = [player.get_rid()]
		if not space.intersect_ray(q).is_empty():
			return true
	return false


func _get_weather_mitigation_mult() -> float:
	var armor_stats: Dictionary = ArmorEngine.compute_armor_stats(GameState.equipped_armor)
	var mult: float = float(armor_stats["storm_mult"]) * (1.0 - float(armor_stats["hazard_resist"]))
	if GameState.active_buffs.has("thermal_resist"):
		mult *= 0.35
	return clampf(mult, 0.15, 1.0)


func _tick_weather_hazards(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var weather: String = GameState.current_weather
	var wspec: Dictionary = Registry.WEATHER_STATES.get(weather, Registry.WEATHER_STATES["Clear"])
	var wdps: float = float(wspec["hazard_dps"])
	var sheltered: bool = _is_player_sheltered()
	var ppos: Vector3 = player.global_position

	# Default movement speed multiplier unless Blizzard chills the player
	player.weather_speed_mult = 1.0

	_weather_vfx_timer -= delta
	_weather_hazard_timer -= delta

	match weather:
		"Clear":
			pass
		"Acid Rain":
			if _weather_vfx_timer <= 0.0:
				_weather_vfx_timer = 0.08
				for _i: int in range(3):
					var rx: float = ppos.x + randf_range(-14.0, 14.0)
					var rz: float = ppos.z + randf_range(-14.0, 14.0)
					vfx_pool.spawn_particle(Vector3(rx, ppos.y + randf_range(6.0, 11.0), rz), Vector3(0.4, -14.0, 0.2), Color("#84cc16"), 0.65)
			if not sheltered and not GameState.active_buffs.has("acid_immune"):
				player.apply_acid_dot(wdps, 1.5)
		"Sandstorm":
			if _weather_vfx_timer <= 0.0:
				_weather_vfx_timer = 0.05
				for _i: int in range(5):
					var ox: float = ppos.x + randf_range(-16.0, 16.0)
					var oz: float = ppos.z + randf_range(-16.0, 16.0)
					var oy: float = ppos.y + randf_range(0.4, 5.5)
					vfx_pool.spawn_particle(Vector3(ox, oy, oz), Vector3(13.5, randf_range(-0.6, 0.8), 4.2), Color("#d4a65a"), 0.75)
			if not sheltered:
				var mit: float = _get_weather_mitigation_mult()
				var wind_push: Vector3 = Vector3(1.0, 0.0, 0.32).normalized()
				player.velocity.x += wind_push.x * 4.2 * mit * delta
				player.velocity.z += wind_push.z * 4.2 * mit * delta
				player.take_damage(wdps * delta, -wind_push, true)
		"Blizzard":
			if _weather_vfx_timer <= 0.0:
				_weather_vfx_timer = 0.05
				for _i: int in range(5):
					var sx: float = ppos.x + randf_range(-16.0, 16.0)
					var sz: float = ppos.z + randf_range(-16.0, 16.0)
					var sy: float = ppos.y + randf_range(4.0, 11.0)
					vfx_pool.spawn_particle(Vector3(sx, sy, sz), Vector3(-6.2, -5.8, 2.4), Color("#e0f2fe"), 0.95)
			if not sheltered:
				var mit_b: float = _get_weather_mitigation_mult()
				player.weather_speed_mult = lerpf(1.0, 0.84, mit_b)
				player.take_damage(wdps * delta, Vector3.ZERO, true)
		"Magnetic Surge":
			if _weather_vfx_timer <= 0.0:
				_weather_vfx_timer = 1.35
				var ax: float = ppos.x + randf_range(-12.0, 12.0)
				var az: float = ppos.z + randf_range(-12.0, 12.0)
				var a_top: Vector3 = Vector3(ax, ppos.y + randf_range(9.0, 14.0), az)
				var a_bot: Vector3 = Vector3(ax + randf_range(-2.5, 2.5), BiomeKits.get_terrain_height(ax, az) + 0.4, az + randf_range(-2.5, 2.5))
				vfx_pool.spawn_tracer(a_top, a_bot, Color("#7c72ff"), 0.22)
				vfx_pool.spawn_burst(a_bot, Color("#38bdf8"), 6, 5.5)
			if _weather_hazard_timer <= 0.0:
				_weather_hazard_timer = 2.5
				if not sheltered and player.shield > 0.0:
					var drain: float = 6.0 * _get_weather_mitigation_mult()
					player.shield = maxf(0.0, player.shield - drain)
					player.shield_regen_delay = maxf(player.shield_regen_delay, 2.0)
					vfx_pool.spawn_burst(ppos + Vector3(0.0, 1.2, 0.0), Color("#7c72ff"), 8, 5.0)
					if player.shield <= 0.0:
						AudioManager.play_sfx("shield_shatter")
		"Meteor Shower":
			_meteor_spawn_timer -= delta
			if _meteor_spawn_timer <= 0.0:
				_meteor_spawn_timer = randf_range(5.0, 8.0)
				var mang: float = randf() * TAU
				var mdist: float = randf_range(4.5, 16.5)
				var mx: float = clampf(ppos.x + cos(mang) * mdist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
				var mz: float = clampf(ppos.z + sin(mang) * mdist, -Registry.MAP_HALF + 8.0, Registry.MAP_HALF - 8.0)
				var mpos: Vector3 = Vector3(mx, BiomeKits.get_terrain_height(mx, mz) + 0.14, mz)
				_spawn_meteor_ring(mpos)
		"Blood Moon":
			if _weather_vfx_timer <= 0.0:
				_weather_vfx_timer = 0.20
				var bx: float = ppos.x + randf_range(-15.0, 15.0)
				var bz: float = ppos.z + randf_range(-15.0, 15.0)
				vfx_pool.spawn_particle(Vector3(bx, ppos.y + randf_range(0.5, 4.0), bz), Vector3(0.0, 2.2, 0.0), Color("#fb7185"), 0.85)
			if not sheltered and wdps > 0.0:
				player.take_damage(wdps * delta, Vector3.ZERO, true)

	# Step active telegraphed meteor impacts
	if not _active_meteors.is_empty():
		var keep_m: Array[Dictionary] = []
		for m: Dictionary in _active_meteors:
			m["timer"] = float(m["timer"]) - delta
			var mnode: Node3D = m.get("node") as Node3D
			var orb_n: Node3D = m.get("orb") as Node3D
			var t_frac: float = clampf(1.0 - float(m["timer"]) / 1.8, 0.0, 1.0)
			var mpos: Vector3 = m["pos"]
			if is_instance_valid(mnode):
				var sc: float = 0.85 + t_frac * 0.25
				mnode.scale = Vector3(sc, 1.0, sc)
			if is_instance_valid(orb_n):
				orb_n.position = Vector3(lerpf(8.0, 0.0, t_frac), lerpf(32.0, 0.4, t_frac), lerpf(-6.0, 0.0, t_frac))
				vfx_pool.spawn_particle(orb_n.global_position, Vector3(randf_range(-1.5, 1.5), 2.5, randf_range(-1.5, 1.5)), Color("#f97316"), 0.25)
			if float(m["timer"]) <= 0.0:
				vfx_pool.spawn_burst(mpos + Vector3(0.0, 0.8, 0.0), Color("#f97316"), 22, 13.0)
				vfx_pool.spawn_burst(mpos + Vector3(0.0, 1.2, 0.0), Color("#ef4444"), 14, 9.0)
				AudioManager.play_sfx_3d("barrel_explosion", mpos)
				var rad: float = float(m.get("radius", 4.8))
				if player.global_position.distance_to(mpos) <= rad:
					player.take_damage(28.0, (mpos - player.global_position).normalized(), true)
				_apply_aoe_damage(mpos, rad, 55.0, "Fire", {})
				if is_instance_valid(mnode):
					mnode.queue_free()
			else:
				keep_m.append(m)
		_active_meteors = keep_m


func _spawn_meteor_ring(mpos: Vector3) -> void:
	var root: Node3D = Node3D.new()
	root.position = mpos
	var rad: float = 4.8
	var ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = rad - 0.35
	tm.outer_radius = rad
	ring.mesh = tm
	ring.material_override = ArchitecturalKit.make_energy_mat(Color("#ef4444"), Color("#f97316"), 8.0, 2.2, 0.78, 2.0)
	root.add_child(ring)
	var disc: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = rad * 0.92
	cm.bottom_radius = rad * 0.92
	cm.height = 0.06
	cm.radial_segments = 20
	disc.mesh = cm
	disc.material_override = ArchitecturalKit.make_energy_mat(Color("#dc2626"), Color("#fb923c"), 6.0, 1.4, 0.30, 1.4)
	root.add_child(disc)
	var orb: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.65
	sm.height = 1.3
	orb.mesh = sm
	orb.position = Vector3(8.0, 32.0, -6.0)
	orb.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#f97316"), 0.1, 0.2, Color("#fbbf24"), 2.6)
	root.add_child(orb)
	fx_container.add_child(root)
	_active_meteors.append({"node": root, "orb": orb, "pos": mpos, "radius": rad, "timer": 1.8})


func _tick_powered_structures(delta: float) -> void:
	var eng_turret_mult: float = float(GameState.compute_skill_bonuses()["turret_dmg_mult"])
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		var ptype: String = str(p.get("type", ""))
		var ppos: Vector3 = p["pos"]
		var is_pow: bool = bool(p.get("powered", false))
		var pdist: float = player.global_position.distance_to(ppos)

		match ptype:
			"turret", "cryo_turret":
				var cd: float = maxf(0.0, float(turret_cds.get(pid, 0.0)) - delta)
				turret_cds[pid] = cd
				if cd <= 0.0:
					var tgt: Node3D = _find_nearest_hostile(ppos, 28.0)
					if is_instance_valid(tgt):
						var base_cd: float = 0.85
						turret_cds[pid] = base_cd / (Registry.OVERCLOCK_BONUS_MULT if is_pow else 1.0)
						var elem: String = "Ice" if ptype == "cryo_turret" else "Shock"
						var tdmg: float = (28.0 if ptype == "turret" else 24.0) * eng_turret_mult
						var torg: Vector3 = ppos + Vector3(0.0, 1.5, 0.0)
						var tpos: Vector3 = tgt.global_position + Vector3(0.0, 1.2, 0.0)
						vfx_pool.spawn_tracer(torg, tpos, Registry.get_element_color(elem), 0.10)
						vfx_pool.spawn_burst(tpos, Registry.get_element_color(elem), 5, 4.5)
						if tgt.has_method("apply_hit"):
							tgt.call("apply_hit", tdmg, elem, false, {})
			"shield_gen":
				if pdist <= 12.0 and player.shield < player.max_shield:
					var srate: float = 10.0 * (1.40 if is_pow else 1.0)
					player.shield = minf(player.max_shield, player.shield + srate * delta)
			"healing_beacon":
				if pdist <= 12.0 and player.health < player.max_health:
					var hrate: float = 10.0 * (1.40 if is_pow else 1.0)
					player.health = minf(player.max_health, player.health + hrate * delta)
			"blast_door":
				var was_open: bool = bool(door_open_state.get(pid, false))
				var want_open: bool = pdist <= 4.5 if not was_open else pdist <= 5.2
				if want_open != was_open:
					door_open_state[pid] = want_open
					AudioManager.play_sfx("blast_door_slide")
				var bnode: StaticBody3D = build_nodes.get(pid) as StaticBody3D
				if is_instance_valid(bnode):
					var spec: Dictionary = Registry.BUILD_PIECES["blast_door"]
					var sz: Vector3 = spec["size"]
					var base_y: float = ppos.y + sz.y * 0.5
					var tgt_y: float = base_y + (2.85 if want_open else 0.0)
					var slide_spd: float = 10.0 if is_pow else 6.5
					bnode.position.y = lerpf(bnode.position.y, tgt_y, minf(1.0, delta * slide_spd))
					var col: CollisionShape3D = bnode.get_node_or_null("CollisionShape3D") as CollisionShape3D
					if is_instance_valid(col):
						col.disabled = want_open
			"laser_tripwire":
				var tcd: float = maxf(0.0, float(tripwire_cds.get(pid, 0.0)) - delta)
				tripwire_cds[pid] = tcd
				if tcd <= 0.0:
					for e: CharacterBody3D in enemies:
						if is_instance_valid(e) and e.alive and e.global_position.distance_to(ppos) <= 3.4:
							tripwire_cds[pid] = 1.15
							e.apply_hit(35.0 * (1.40 if is_pow else 1.0), "Shock", false, {})
							vfx_pool.spawn_burst(ppos + Vector3(0, 0.5, 0), Color("#facc15"), 8, 6.0)
							break


func _tick_world_abilities(delta: float) -> void:
	# 1. Homing Rockets (Swarm Rocket Pod, Micro-Missiles, Mech Shoulder Rockets)
	var keep_rockets: Array[Dictionary] = []
	for r: Dictionary in _homing_rockets:
		r["life"] = float(r["life"]) - delta
		var rnode: Node3D = r.get("node") as Node3D
		if float(r["life"]) <= 0.0 or not is_instance_valid(rnode):
			if is_instance_valid(rnode):
				rnode.queue_free()
			continue
		var pos: Vector3 = rnode.global_position
		var vel: Vector3 = r["vel"]
		var tgt: Node3D = _find_nearest_hostile(pos, 48.0)
		if is_instance_valid(tgt):
			var desired: Vector3 = ((tgt.global_position + Vector3(0, 1.2, 0)) - pos).normalized() * 34.0
			vel = vel.lerp(desired, minf(1.0, delta * 7.5))
			r["vel"] = vel
		var next_pos: Vector3 = pos + vel * delta
		rnode.global_position = next_pos
		if vel.length_squared() > 0.01:
			var rdir: Vector3 = vel.normalized()
			var rup: Vector3 = Vector3.UP if absf(rdir.y) < 0.95 else Vector3.RIGHT
			rnode.look_at(next_pos + rdir, rup)
		vfx_pool.spawn_particle(pos, -vel * 0.08 + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)), Color("#fb923c"), 0.22)
		var hit_now: bool = next_pos.y <= BiomeKits.get_terrain_height(next_pos.x, next_pos.z) + 0.3
		if not hit_now and is_instance_valid(tgt) and next_pos.distance_to(tgt.global_position + Vector3(0, 1.2, 0)) <= 2.4:
			hit_now = true
		if hit_now:
			_apply_aoe_damage(next_pos, float(r.get("radius", 4.5)), float(r["dmg"]), str(r.get("element", "Fire")), {})
			AudioManager.play_sfx_3d("barrel_explosion", next_pos)
			vfx_pool.spawn_burst(next_pos, Color("#f97316"), 14, 9.0)
			rnode.queue_free()
		else:
			keep_rockets.append(r)
	_homing_rockets = keep_rockets

	# 2. Sticky Chrono Crossbow Detonations (0.8s delay)
	var keep_sticky: Array[Dictionary] = []
	for sb: Dictionary in _sticky_bombs:
		sb["timer"] = float(sb["timer"]) - delta
		var snode: Node3D = sb.get("node") as Node3D
		var target_ref: Variant = sb.get("target")
		var pos: Vector3 = sb["pos"]
		if target_ref is Node3D and is_instance_valid(target_ref):
			pos = (target_ref as Node3D).global_position + sb.get("offset", Vector3(0, 1.2, 0))
			sb["pos"] = pos
		if is_instance_valid(snode):
			snode.global_position = pos
			var sc: float = 1.0 + sin(float(sb["timer"]) * 28.0) * 0.22
			snode.scale = Vector3(sc, sc, sc)
		if float(sb["timer"]) <= 0.0:
			_apply_aoe_damage(pos, 5.5, float(sb["dmg"]), "Shock", {})
			AudioManager.play_sfx_3d("elemental_reaction", pos)
			vfx_pool.spawn_burst(pos, Color("#facc15"), 16, 10.0)
			if is_instance_valid(snode):
				snode.queue_free()
		else:
			keep_sticky.append(sb)
	_sticky_bombs = keep_sticky

	# 3. Void Vortex & Gravity Well singularities
	var keep_vortices: Array[Dictionary] = []
	for vx: Dictionary in _vortices:
		vx["life"] = float(vx["life"]) - delta
		var vpos: Vector3 = vx["pos"]
		var vrad: float = float(vx["radius"])
		var vnode: Node3D = vx.get("node") as Node3D
		if is_instance_valid(vnode):
			vnode.rotation.y += delta * 5.0
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive and e.global_position.distance_to(vpos) <= vrad:
				var pull_dir: Vector3 = (vpos - e.global_position)
				pull_dir.y = 0.0
				if pull_dir.length() > 1.2:
					e.global_position += pull_dir.normalized() * float(vx["pull"]) * delta
				e.apply_hit(float(vx["dps"]) * delta, "Void", false, {})
		if float(vx["life"]) <= 0.0:
			if float(vx.get("implode_dmg", 0.0)) > 0.0:
				_apply_aoe_damage(vpos, vrad * 0.85, float(vx["implode_dmg"]), "Void", {})
				AudioManager.play_sfx_3d("barrel_explosion", vpos)
				vfx_pool.spawn_burst(vpos, Color("#c084fc"), 24, 14.0)
			if is_instance_valid(vnode):
				vnode.queue_free()
		else:
			keep_vortices.append(vx)
	_vortices = keep_vortices

	# 4. Cryo Walls (slow nearby enemies)
	var keep_walls: Array[Dictionary] = []
	for cw: Dictionary in _cryo_walls:
		cw["life"] = float(cw["life"]) - delta
		var cnode: Node3D = cw.get("node") as Node3D
		if float(cw["life"]) <= 0.0:
			if is_instance_valid(cnode):
				cnode.queue_free()
			continue
		if is_instance_valid(cnode):
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(cnode.global_position) <= 5.5:
					e.slow_timer = maxf(e.slow_timer, 1.5)
		keep_walls.append(cw)
	_cryo_walls = keep_walls

	# 5. Holo Decoys (detonate in Shock AoE on expiry)
	var keep_decoys: Array[Dictionary] = []
	for hd: Dictionary in _holo_decoys:
		hd["life"] = float(hd["life"]) - delta
		var dnode: Node3D = hd.get("node") as Node3D
		if float(hd["life"]) <= 0.0:
			if is_instance_valid(dnode):
				var dpos: Vector3 = dnode.global_position
				_apply_aoe_damage(dpos, 8.5, 140.0, "Shock", {})
				AudioManager.play_sfx_3d("elemental_reaction", dpos)
				vfx_pool.spawn_burst(dpos, Color("#22d3ee"), 18, 11.0)
				dnode.queue_free()
		else:
			if is_instance_valid(dnode):
				dnode.rotation.y += delta * 2.5
			keep_decoys.append(hd)
	_holo_decoys = keep_decoys

	# 6. Pocket Turrets (with rotating head tracking)
	var keep_pt: Array[Dictionary] = []
	for pt: Dictionary in _pocket_turrets:
		pt["life"] = float(pt["life"]) - delta
		pt["cd"] = maxf(0.0, float(pt["cd"]) - delta)
		var ptnode: Node3D = pt.get("node") as Node3D
		if float(pt["life"]) <= 0.0:
			if is_instance_valid(ptnode):
				ptnode.queue_free()
			continue
		if is_instance_valid(ptnode):
			var tgt: Node3D = _find_nearest_hostile(ptnode.global_position, 28.0)
			if is_instance_valid(tgt):
				var tpos: Vector3 = tgt.global_position + Vector3(0, 1.2, 0)
				var head_n: Node3D = pt.get("head") as Node3D
				if is_instance_valid(head_n):
					var flat_t: Vector3 = Vector3(tpos.x, head_n.global_position.y, tpos.z)
					if flat_t.distance_squared_to(head_n.global_position) > 0.01:
						head_n.look_at(flat_t, Vector3.UP)
				if float(pt["cd"]) <= 0.0:
					pt["cd"] = 0.45
					vfx_pool.spawn_tracer(ptnode.global_position + Vector3(0, 1.15, 0), tpos, Color("#38bdf8"), 0.08)
					vfx_pool.spawn_burst(tpos, Color("#38bdf8"), 4, 4.5)
					if tgt.has_method("apply_hit"):
						var pt_dmg: float = 26.0 * float(GameState.compute_skill_bonuses()["turret_dmg_mult"])
						tgt.call("apply_hit", pt_dmg, "Kinetic", false, {})
		keep_pt.append(pt)
	_pocket_turrets = keep_pt

	# 7. Portable Jump Pads
	var keep_pads: Array[Dictionary] = []
	for pd: Dictionary in _portable_pads:
		pd["life"] = float(pd["life"]) - delta
		var pdnode: Node3D = pd.get("node") as Node3D
		if float(pd["life"]) <= 0.0:
			if is_instance_valid(pdnode):
				pdnode.queue_free()
			continue
		if is_instance_valid(pdnode):
			pdnode.rotation.y += delta * 2.2
			if player.global_position.distance_to(pdnode.global_position) <= 2.2 and player.velocity.y < 10.0:
				player.velocity.y = 22.0
				vfx_pool.spawn_burst(pdnode.global_position + Vector3(0, 0.3, 0), Color("#22d3ee"), 10, 7.0)
				AudioManager.play_sfx("zipline_whoosh")
		keep_pads.append(pd)
	_portable_pads = keep_pads

	# 8. Telegraphed Orbital Rail Sky-Beam Strikes (0.7s telegraph -> obliteration cylinder)
	var keep_strikes: Array[Dictionary] = []
	for os: Dictionary in _orbital_strikes:
		os["timer"] = float(os["timer"]) - delta
		var phase: String = str(os["phase"])
		var beam_n: MeshInstance3D = os.get("beam") as MeshInstance3D
		var ring_n: MeshInstance3D = os.get("ring") as MeshInstance3D
		var spos: Vector3 = os["pos"]
		if phase == "telegraph":
			var t_frac: float = clampf(1.0 - float(os["timer"]) / 0.7, 0.0, 1.0)
			if is_instance_valid(beam_n):
				var pulse: float = 0.25 + sin(t_frac * 24.0) * 0.10 + t_frac * 0.35
				beam_n.scale = Vector3(pulse, 1.0, pulse)
			if is_instance_valid(ring_n):
				var rsc: float = lerpf(1.4, 0.75, t_frac)
				ring_n.scale = Vector3(rsc, 1.0, rsc)
				ring_n.rotation.y += delta * 5.0
			if float(os["timer"]) <= 0.0:
				os["phase"] = "beam"
				os["timer"] = 0.55
				if is_instance_valid(beam_n):
					beam_n.scale = Vector3(4.5, 1.0, 4.5)
				vfx_pool.spawn_burst(spos + Vector3(0.0, 1.2, 0.0), Color("#38bdf8"), 28, 16.0)
				vfx_pool.spawn_burst(spos + Vector3(0.0, 2.0, 0.0), Color("#facc15"), 18, 13.0)
				AudioManager.play_sfx_3d("barrel_explosion", spos)
				_apply_aoe_damage(spos, 14.0, 340.0, "Shock", {})
				for b: Dictionary in barrels:
					if bool(b.get("alive", false)) and (b["pos"] as Vector3).distance_to(spos) <= 14.0:
						_detonate_barrel(b)
			keep_strikes.append(os)
		else:
			var fade: float = clampf(float(os["timer"]) / 0.55, 0.0, 1.0)
			if is_instance_valid(beam_n):
				var wsc: float = 4.5 * fade
				beam_n.scale = Vector3(maxf(0.05, wsc), 1.0, maxf(0.05, wsc))
			if float(os["timer"]) <= 0.0:
				if is_instance_valid(beam_n):
					beam_n.queue_free()
				if is_instance_valid(ring_n):
					ring_n.queue_free()
			else:
				keep_strikes.append(os)
	_orbital_strikes = keep_strikes

	# 9. Kinetic Lift held & thrown enemy/barrel
	if not _kinetic_hold.is_empty():
		_kinetic_hold["timer"] = float(_kinetic_hold["timer"]) - delta
		var cam: Camera3D = player.get_active_camera()
		if not is_instance_valid(cam):
			_kinetic_hold.clear()
		else:
			var hold_pos: Vector3 = cam.global_position + (-cam.global_transform.basis.z) * 5.2
			var kind: String = str(_kinetic_hold["kind"])
			var target_obj: Variant = _kinetic_hold["target"]
			if kind == "enemy" and target_obj is CharacterBody3D and is_instance_valid(target_obj) and (target_obj as CharacterBody3D).alive:
				var en: CharacterBody3D = target_obj
				en.global_position = en.global_position.lerp(hold_pos, minf(1.0, delta * 12.0))
				en.stun_timer = maxf(en.stun_timer, 0.5)
				if float(_kinetic_hold["timer"]) <= 0.0:
					_kinetic_thrown.append({"kind": "enemy", "target": en, "vel": (-cam.global_transform.basis.z) * 34.0, "life": 1.4})
					_kinetic_hold.clear()
			elif kind == "barrel" and target_obj is Dictionary and bool(target_obj.get("alive", false)) and is_instance_valid(target_obj.get("node")):
				var bn: Node3D = target_obj["node"]
				bn.global_position = bn.global_position.lerp(hold_pos, minf(1.0, delta * 12.0))
				target_obj["pos"] = bn.global_position
				if float(_kinetic_hold["timer"]) <= 0.0:
					_kinetic_thrown.append({"kind": "barrel", "target": target_obj, "vel": (-cam.global_transform.basis.z) * 36.0, "life": 1.5})
					_kinetic_hold.clear()
			else:
				_kinetic_hold.clear()

	var keep_thrown: Array[Dictionary] = []
	for kt: Dictionary in _kinetic_thrown:
		kt["life"] = float(kt["life"]) - delta
		var vel: Vector3 = kt["vel"]
		vel.y -= 14.0 * delta
		kt["vel"] = vel
		var kind_t: String = str(kt["kind"])
		if kind_t == "enemy":
			var en: CharacterBody3D = kt["target"] as CharacterBody3D
			if not is_instance_valid(en) or not en.alive or float(kt["life"]) <= 0.0:
				continue
			en.global_position += vel * delta
			var gy: float = BiomeKits.get_terrain_height(en.global_position.x, en.global_position.z)
			if en.global_position.y <= gy + 0.45:
				en.global_position.y = gy + 0.45
				_apply_aoe_damage(en.global_position, 6.0, 135.0, "Void", {})
				vfx_pool.spawn_burst(en.global_position, Color("#c084fc"), 14, 9.0)
				AudioManager.play_sfx_3d("barrel_explosion", en.global_position)
				continue
			keep_thrown.append(kt)
		elif kind_t == "barrel":
			var bd: Dictionary = kt["target"]
			if not bool(bd.get("alive", false)) or not is_instance_valid(bd.get("node")):
				continue
			var bn: Node3D = bd["node"]
			bn.global_position += vel * delta
			bd["pos"] = bn.global_position
			var gy2: float = BiomeKits.get_terrain_height(bn.global_position.x, bn.global_position.z)
			var near_e: Node3D = _find_nearest_hostile(bn.global_position, 2.8)
			if bn.global_position.y <= gy2 + 0.45 or is_instance_valid(near_e) or float(kt["life"]) <= 0.0:
				_detonate_barrel(bd)
				continue
			keep_thrown.append(kt)
	_kinetic_thrown = keep_thrown

	# 10. Signal Flares -> Emergency Golden Airdrop Supply Crate
	var keep_flares: Array[Dictionary] = []
	for fl: Dictionary in _active_flares:
		fl["life"] = float(fl["life"]) - delta
		var fnode: Node3D = fl.get("node") as Node3D
		if is_instance_valid(fnode):
			fnode.global_position.y += 22.0 * delta
			vfx_pool.spawn_particle(fnode.global_position, Vector3(randf_range(-1.2, 1.2), -2.5, randf_range(-1.2, 1.2)), Color("#ef4444"), 0.35)
			vfx_pool.spawn_particle(fnode.global_position, Vector3(randf_range(-0.8, 0.8), -1.8, randf_range(-0.8, 0.8)), Color("#fbbf24"), 0.28)
		if float(fl["life"]) <= 0.0:
			if is_instance_valid(fnode):
				fnode.queue_free()
			_spawn_golden_airdrop(fl["drop_pos"])
		else:
			keep_flares.append(fl)
	_active_flares = keep_flares

	# 11. Deployed EMP Mines (5m trigger radius -> strip shields + 4s stun)
	var keep_mines: Array[Dictionary] = []
	for em: Dictionary in _emp_mines:
		var mnode: Node3D = em.get("node") as Node3D
		var mpos: Vector3 = em["pos"]
		if not is_instance_valid(mnode):
			continue
		var ring_m: Node3D = em.get("ring") as Node3D
		if is_instance_valid(ring_m):
			ring_m.rotation.y += delta * 3.5
		var triggered: bool = false
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive and e.friendly_timer <= 0.0 and e.global_position.distance_to(mpos) <= 5.0:
				triggered = true
				break
		if not triggered and is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(mpos) <= 6.0:
			triggered = true
		if triggered:
			for e2: CharacterBody3D in enemies:
				if is_instance_valid(e2) and e2.alive and e2.friendly_timer <= 0.0 and e2.global_position.distance_to(mpos) <= 8.5:
					e2.shield = 0.0
					e2.stun_timer = maxf(e2.stun_timer, 4.0)
					e2.apply_hit(85.0, "Shock", false, {})
			if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(mpos) <= 9.5:
				boss.shield = maxf(0.0, boss.shield - 240.0)
				boss.apply_hit(95.0, "Shock", false, {})
			vfx_pool.spawn_burst(mpos + Vector3(0.0, 0.8, 0.0), Color("#22d3ee"), 24, 13.0)
			vfx_pool.spawn_burst(mpos + Vector3(0.0, 1.2, 0.0), Color("#facc15"), 16, 10.0)
			AudioManager.play_sfx_3d("elemental_reaction", mpos)
			EventBus.notification_pushed.emit("EMP Mine Detonated! Shields stripped & hostiles stunned 4s!", "#22d3ee")
			mnode.queue_free()
		else:
			keep_mines.append(em)
	_emp_mines = keep_mines


func _sync_night_vision() -> void:
	if not is_instance_valid(world_env) or world_env.environment == null:
		return
	var want_nv: bool = GameState.active_buffs.has("night_vision")
	if want_nv == _night_vision_on:
		return
	_night_vision_on = want_nv
	var env: Environment = world_env.environment
	if want_nv:
		env.fog_density = _base_fog_density * 0.30
		env.fog_light_color = Color("#22c55e").lerp(_base_fog_color, 0.35)
		env.ambient_light_color = Color("#4ade80")
		env.ambient_light_energy = maxf(_base_ambient_energy + 0.55, 1.05)
		env.tonemap_exposure = _base_exposure * 1.25
	else:
		env.fog_density = _base_fog_density
		env.fog_light_color = _base_fog_color
		env.ambient_light_color = _base_ambient_color
		env.ambient_light_energy = _base_ambient_energy
		env.tonemap_exposure = _base_exposure


func _check_ladder_proximity() -> void:
	if not is_instance_valid(player) or is_instance_valid(player.mounted_contraption):
		return
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		if str(p.get("type", "")) != "ladder":
			continue
		var lpos: Vector3 = p["pos"]
		var hdist: float = Vector2(player.global_position.x - lpos.x, player.global_position.z - lpos.z).length()
		if hdist <= 1.15 and player.global_position.y >= lpos.y - 0.5 and player.global_position.y <= lpos.y + 3.4:
			player.set_ladder_zone(true, lpos, lpos.y, lpos.y + 3.2)
			return
	if player.is_climbing_ladder:
		player.set_ladder_zone(false)


func use_signal_flare() -> bool:
	if not is_instance_valid(player) or not GameState.consume_gadget("tactical_signal_flare", 1):
		EventBus.notification_pushed.emit("No Tactical Signal Flare in inventory!", "#fb7185")
		return false
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var drop_xz: Vector3 = player.global_position + fwd * 12.0
	var drop_pos: Vector3 = Vector3(drop_xz.x, BiomeKits.get_terrain_height(drop_xz.x, drop_xz.z), drop_xz.z)

	var flare_root: Node3D = Node3D.new()
	flare_root.position = player.global_position + Vector3(0.0, 2.0, 0.0)
	var orb: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.48
	orb.mesh = sm
	orb.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#ef4444"), 0.08, 0.1, Color("#fbbf24"), 3.0)
	flare_root.add_child(orb)
	var fl_light: OmniLight3D = OmniLight3D.new()
	fl_light.light_color = Color("#fb923c")
	fl_light.light_energy = 2.4
	fl_light.omni_range = 16.0
	flare_root.add_child(fl_light)
	fx_container.add_child(flare_root)

	_active_flares.append({"node": flare_root, "drop_pos": drop_pos, "life": 1.5})
	AudioManager.play_sfx("fire_launcher")
	vfx_pool.spawn_burst(flare_root.position, Color("#fbbf24"), 12, 8.0)
	EventBus.notification_pushed.emit("Signal Flare launched! Golden Airdrop inbound...", "#fbbf24")
	return true


func emit_noise(pos: Vector3, radius: float) -> void:
	for e: CharacterBody3D in enemies:
		if is_instance_valid(e) and e.alive and e.has_method("hear_noise"):
			e.call("hear_noise", pos, radius)


func _spawn_enemy_projectile(shooter: CharacterBody3D, origin: Vector3, dir: Vector3, speed: float, dmg: float, col: Color, is_sniper: bool = false) -> void:
	if not is_inside_tree() or not is_instance_valid(fx_container):
		return
	var bolt: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.08, 0.08, 1.55) if is_sniper else Vector3(0.10, 0.10, 0.85)
	bolt.mesh = bm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.25)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2 if is_sniper else 2.4
	bolt.material_override = mat
	bolt.position = origin
	fx_container.add_child(bolt)
	var d_norm: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_v: Vector3 = Vector3.UP if absf(d_norm.y) < 0.96 else Vector3.RIGHT
	bolt.look_at(origin + d_norm, up_v)
	AudioManager.play_sfx_3d("fire_sniper" if is_sniper else "fire_rifle", origin)
	_enemy_projectiles.append({
		"node": bolt,
		"pos": origin,
		"vel": d_norm * speed,
		"dir": d_norm,
		"dmg": dmg,
		"col": col,
		"life": 2.4,
		"shooter": shooter,
		"shooter_rid": shooter.get_rid() if is_instance_valid(shooter) else RID(),
	})


func _tick_enemy_projectiles(delta: float) -> void:
	if _enemy_projectiles.is_empty() or not is_inside_tree() or get_world_3d() == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var keep: Array[Dictionary] = []
	for proj: Dictionary in _enemy_projectiles:
		proj["life"] = float(proj["life"]) - delta
		var bnode: Node3D = proj.get("node") as Node3D
		if float(proj["life"]) <= 0.0 or not is_instance_valid(bnode):
			if is_instance_valid(bnode):
				bnode.queue_free()
			continue
		var pos: Vector3 = proj["pos"]
		var vel: Vector3 = proj["vel"]
		var next_pos: Vector3 = pos + vel * delta
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pos, next_pos)
		var srid: RID = proj.get("shooter_rid", RID())
		if srid.is_valid():
			q.exclude = [srid]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var hpos: Vector3 = hit["position"]
			var col: Object = hit.get("collider")
			var dmg: float = float(proj["dmg"])
			var pdir: Vector3 = proj["dir"]
			var pcol: Color = proj["col"]
			vfx_pool.spawn_burst(hpos, pcol, 7, 5.5)

			if col == player:
				if is_instance_valid(player.mounted_contraption) and player.mounted_contraption.has_method("take_damage"):
					player.mounted_contraption.call("take_damage", dmg)
				else:
					player.take_damage(dmg, -pdir, false)
			elif col is Node and (col as Node).has_meta("piece_id"):
				var pid: int = int((col as Node).get_meta("piece_id", -1))
				if build_engine.pieces.has(pid):
					var rec: Dictionary = build_engine.pieces[pid]
					var tspec: Dictionary = Registry.get_build_theme(str(rec.get("theme", "Timber")))
					var refl: float = float(tspec.get("reflect", 0.0))
					if refl > 0.0:
						# T7 Crystal theme reflects enemy bolts back!
						var shooter_n: Variant = proj.get("shooter")
						if shooter_n is CharacterBody3D and is_instance_valid(shooter_n) and (shooter_n as CharacterBody3D).alive:
							var stgt: CharacterBody3D = shooter_n as CharacterBody3D
							var spos: Vector3 = stgt.global_position + Vector3(0.0, 1.2, 0.0)
							vfx_pool.spawn_tracer(hpos, spos, Color("#e879f9"), 0.16)
							stgt.apply_hit(dmg * 2.2, "Void", false, {})
					var collapsed: Array[int] = build_engine.damage_piece(pid, dmg)
					if not build_engine.pieces.has(pid):
						_remove_build_node(pid)
						for cid: int in collapsed:
							_remove_build_node(cid)
						AudioManager.play_sfx_3d("cascade_collapse" if not collapsed.is_empty() else "build_dismantle", hpos)
						_recompute_power_grid()
			elif col is Node and ((col as Node).is_in_group("contraption") or (col as Node).has_method("take_damage")):
				if col != player and (col as Node).has_method("take_damage"):
					(col as Node).call("take_damage", dmg)

			bnode.queue_free()
		else:
			proj["pos"] = next_pos
			bnode.global_position = next_pos
			keep.append(proj)
	_enemy_projectiles = keep


func _get_player_luck_mult() -> float:
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "loot"})
	return float(eff.get("loot_luck", 1.0))


func drop_inventory_stack(stack: Dictionary) -> void:
	var entry := _spawn_loot_satchel(player.global_position, "dropped", 1, [stack])
	entry.title = "Dropped items"
	entry.label = "[E] Recover %s" % PackGrid.label(stack.name)


func _spawn_loot_satchel(world_pos: Vector3, container_kind: String = "enemy_satchel", tier_override: int = 0, contents: Array[Dictionary] = []) -> Dictionary:
	var snapped: Vector3 = Vector3(world_pos.x, BiomeKits.get_terrain_height(world_pos.x, world_pos.z), world_pos.z)
	var tier: int = tier_override if tier_override > 0 else WorldDetails.get_threat_tier(snapped)
	var items: Array[Dictionary] = contents if not contents.is_empty() else LootEngine.roll_container_loot(container_kind, tier, _get_player_luck_mult())
	var top_rar: String = LootEngine.get_highest_rarity(items)
	var rcol: Color = Registry.get_rarity_color(top_rar)

	var satchel: Node3D = Node3D.new()
	satchel.position = snapped
	var is_boss_c: bool = container_kind == "boss_chest"
	var body_sz: Vector3 = Vector3(1.65, 0.95, 1.15) if is_boss_c else Vector3(0.76, 0.42, 0.56)
	var bag_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", rcol.darkened(0.25), 0.34, 0.58, rcol, 0.55)
	HqAssetKit.add_beveled_box(satchel, body_sz, Vector3(0.0, body_sz.y * 0.5 + 0.04, 0.0), bag_mat)

	# Rarity-colored vertical beacon beam
	var beam: MeshInstance3D = MeshInstance3D.new()
	var bcm: CylinderMesh = CylinderMesh.new()
	bcm.top_radius = 0.04 if not is_boss_c else 0.14
	bcm.bottom_radius = 0.14 if not is_boss_c else 0.38
	bcm.height = 16.0 if is_boss_c else 5.5
	beam.mesh = bcm
	beam.position = Vector3(0.0, bcm.height * 0.5, 0.0)
	beam.material_override = ArchitecturalKit.make_energy_mat(rcol, rcol.lightened(0.4), 10.0, 1.3, 0.52, 1.8)
	satchel.add_child(beam)
	fx_container.add_child(satchel)

	var ctitle: String = LootEngine.get_container_title(container_kind)
	var entry: Dictionary = {
		"kind": "loot_container",
		"container_kind": container_kind,
		"title": ctitle,
		"id": "%s_%d" % [container_kind, Time.get_ticks_msec() + randi() % 999],
		"label": "[E] Search %s (%s)" % [ctitle, top_rar],
		"pos": snapped + Vector3(0.0, 0.65, 0.0),
		"range": 4.2,
		"used": false,
		"threat_tier": tier,
		"loot_items": items,
		"node": satchel,
		"beacon_node": beam,
		"remove_node_on_empty": true,
	}
	interactables.append(entry)
	return entry


func _spawn_extraction_flare(bpos: Vector3, btype: String) -> void:
	if is_instance_valid(_extract_flare_beam):
		_extract_flare_beam.queue_free()
	var fcol: Color = Color("#fb923c") if btype == "Loud" else (Color("#22d3ee") if btype == "Stealth" else Color("#c084fc"))
	var beam: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.45
	cm.bottom_radius = 1.25
	cm.height = 88.0
	cm.radial_segments = 16
	beam.mesh = cm
	beam.position = Vector3(bpos.x, bpos.y + 44.0, bpos.z)
	beam.material_override = ArchitecturalKit.make_energy_mat(fcol, Color("#fef08a"), 12.0, 2.2, 0.68, 2.2)
	fx_container.add_child(beam)
	_extract_flare_beam = beam
	vfx_pool.spawn_burst(bpos + Vector3(0.0, 1.5, 0.0), fcol, 24, 14.0)


func _spawn_golden_airdrop(drop_pos: Vector3) -> void:
	var pod_root: Node3D = Node3D.new()
	pod_root.position = drop_pos
	var gold_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#f59e0b"), 0.22, 0.85, Color("#fbbf24"), 0.65)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#1e293b"), 0.35, 0.7)
	HqAssetKit.add_beveled_box(pod_root, Vector3(1.85, 1.25, 1.45), Vector3(0.0, 0.64, 0.0), gold_mat, Vector3.ZERO, -1.0, true)
	HqAssetKit.add_beveled_box(pod_root, Vector3(1.92, 0.22, 1.52), Vector3(0.0, 0.64, 0.0), dark_mat)
	var beam: MeshInstance3D = MeshInstance3D.new()
	var bcm: CylinderMesh = CylinderMesh.new()
	bcm.top_radius = 0.18
	bcm.bottom_radius = 0.45
	bcm.height = 22.0
	beam.mesh = bcm
	beam.position = Vector3(0.0, 11.0, 0.0)
	beam.material_override = ArchitecturalKit.make_energy_mat(Color("#f59e0b"), Color("#fef08a"), 10.0, 1.4, 0.55, 1.8)
	pod_root.add_child(beam)
	fx_container.add_child(pod_root)

	var tier: int = maxi(2, WorldDetails.get_threat_tier(drop_pos))
	var items: Array[Dictionary] = LootEngine.roll_container_loot("airdrop_pod", tier, _get_player_luck_mult() * 1.2)
	interactables.append({
		"kind": "drop_pod",
		"container_kind": "airdrop_pod",
		"title": "Golden Airdrop Pod",
		"id": "airdrop_%d" % Time.get_ticks_msec(),
		"label": "[E] Search Golden Airdrop Pod (T%d)" % tier,
		"pos": drop_pos + Vector3(0.0, 0.8, 0.0),
		"range": 4.4,
		"used": false,
		"threat_tier": tier,
		"loot_items": items,
		"node": pod_root,
		"beacon_node": beam,
		"remove_node_on_empty": true,
	})
	emit_noise(drop_pos, 95.0)
	vfx_pool.spawn_burst(drop_pos + Vector3(0.0, 1.0, 0.0), Color("#fbbf24"), 20, 11.0)
	AudioManager.play_sfx_3d("barrel_explosion", drop_pos)
	EventBus.notification_pushed.emit("Golden Airdrop landed nearby! Search high-tier supply pod!", "#fbbf24")


func _handle_director_event(ev: Dictionary) -> void:
	var eid: String = str(ev.get("event_id", ""))
	var uid: String = str(ev.get("uid", ""))
	var title: String = str(ev.get("title", eid.to_upper()))
	var radio: String = str(ev.get("radio", ""))
	var col_hex: String = str(ev.get("color", "#fbbf24"))
	var raw_pos: Vector3 = ev.get("pos", Vector3.ZERO)
	var snapped_pos: Vector3 = Vector3(raw_pos.x, BiomeKits.get_terrain_height(raw_pos.x, raw_pos.z), raw_pos.z)
	ev["pos"] = snapped_pos

	match eid:
		"contested_supply_drop":
			_spawn_contested_supply_drop(ev, snapped_pos)
		"syndicate_hunter_squad":
			_spawn_syndicate_hunter_squad(ev, snapped_pos)
		"scavenger_supply_convoy":
			_spawn_scavenger_supply_convoy(ev, snapped_pos)
		_:
			raid_director.register_active_event(ev)

	AudioManager.play_sfx("extract_siren" if eid == "syndicate_hunter_squad" else "arcane_chime")
	EventBus.raid_event_triggered.emit(eid, title, radio, col_hex, snapped_pos)
	EventBus.notification_pushed.emit("%s — %s" % [title, radio], col_hex)


func _spawn_contested_supply_drop(ev: Dictionary, drop_pos: Vector3) -> void:
	var pod_root: Node3D = Node3D.new()
	pod_root.position = drop_pos
	var gold_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#f59e0b"), 0.20, 0.88, Color("#fbbf24"), 0.80)
	var dark_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#1e293b"), 0.35, 0.72)
	HqAssetKit.add_beveled_box(pod_root, Vector3(2.1, 1.35, 1.6), Vector3(0.0, 0.68, 0.0), gold_mat, Vector3.ZERO, -1.0, true)
	HqAssetKit.add_beveled_box(pod_root, Vector3(2.18, 0.24, 1.68), Vector3(0.0, 0.68, 0.0), dark_mat)
	# Tall golden orbital beacon column
	var beam: MeshInstance3D = MeshInstance3D.new()
	var bcm: CylinderMesh = CylinderMesh.new()
	bcm.top_radius = 0.24
	bcm.bottom_radius = 0.58
	bcm.height = 38.0
	beam.mesh = bcm
	beam.position = Vector3(0.0, 19.0, 0.0)
	beam.material_override = ArchitecturalKit.make_energy_mat(Color("#f59e0b"), Color("#fef08a"), 12.0, 1.6, 0.62, 2.0)
	pod_root.add_child(beam)
	fx_container.add_child(pod_root)

	var items: Array[Dictionary] = LootEngine.roll_container_loot("airdrop_pod", 3, _get_player_luck_mult())
	var crate_entry: Dictionary = {
		"kind": "drop_pod",
		"container_kind": "airdrop_pod",
		"title": "Contested Orbital Supply Drop",
		"id": str(ev.get("uid", "supply_drop")),
		"label": "[E] Search Contested Supply Drop (T3)",
		"pos": drop_pos + Vector3(0.0, 0.8, 0.0),
		"range": 4.6,
		"used": false,
		"threat_tier": 3,
		"loot_items": items,
		"node": pod_root,
		"beacon_node": beam,
		"remove_node_on_empty": true,
	}
	interactables.append(crate_entry)
	ev["status"] = "CRATE LANDED"
	raid_director.register_active_event(ev)
	_director_event_crates.append({"uid": str(ev["uid"]), "entry": crate_entry})

	# Spawn 2-3 guarding raiders around the orbital drop
	var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
	var guard_count: int = 2 + (randi() % 2)
	var guard_archs: Array[String] = ["grunt", "rusher", "sniper"]
	for gi: int in range(guard_count):
		var ang: float = float(gi) * (TAU / float(guard_count)) + randf_range(-0.3, 0.3)
		var gdist: float = randf_range(5.5, 9.5)
		var gx: float = clampf(drop_pos.x + cos(ang) * gdist, -Registry.MAP_HALF + 10.0, Registry.MAP_HALF - 10.0)
		var gz: float = clampf(drop_pos.z + sin(ang) * gdist, -Registry.MAP_HALF + 10.0, Registry.MAP_HALF - 10.0)
		_spawn_enemy(Vector3(gx, BiomeKits.get_terrain_height(gx, gz) + 0.5, gz), guard_archs[gi % guard_archs.size()], "Raiders", float(diff["hp_mult"]), float(diff["dmg_mult"]))
	vfx_pool.spawn_burst(drop_pos + Vector3(0.0, 1.5, 0.0), Color("#fbbf24"), 26, 14.0)
	AudioManager.play_sfx_3d("barrel_explosion", drop_pos)


func _spawn_syndicate_hunter_squad(ev: Dictionary, spawn_pos: Vector3) -> void:
	var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
	var hunter_archs: Array[String] = ["assassin", "sniper", "rusher"]
	var members: Array[CharacterBody3D] = []
	var ppos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	for hi: int in range(hunter_archs.size()):
		var off_ang: float = float(hi) * (TAU / 3.0)
		var hx: float = clampf(spawn_pos.x + cos(off_ang) * 4.5, -Registry.MAP_HALF + 10.0, Registry.MAP_HALF - 10.0)
		var hz: float = clampf(spawn_pos.z + sin(off_ang) * 4.5, -Registry.MAP_HALF + 10.0, Registry.MAP_HALF - 10.0)
		var hpos: Vector3 = Vector3(hx, BiomeKits.get_terrain_height(hx, hz) + 0.5, hz)
		var e: CharacterBody3D = _spawn_enemy(hpos, hunter_archs[hi], "Syndicate", float(diff["hp_mult"]) * 1.2, float(diff["dmg_mult"]) * 1.1)
		if is_instance_valid(e):
			e.hear_noise(ppos, 320.0)
			e.investigate_pos = ppos
			e.investigate_timer = 22.0
			members.append(e)
	ev["status"] = "HUNTING (3/3)"
	raid_director.register_active_event(ev)
	_director_hunter_squads.append({
		"uid": str(ev["uid"]),
		"members": members,
		"retarget_cd": 6.0,
	})


func _spawn_scavenger_supply_convoy(ev: Dictionary, start_pos: Vector3) -> void:
	var limit: float = Registry.MAP_HALF - 26.0
	var dest_ang: float = atan2(start_pos.z, start_pos.x) + PI + randf_range(-0.65, 0.65)
	var dest_dist: float = randf_range(65.0, 115.0)
	var dest_pos: Vector3 = Vector3(
		clampf(cos(dest_ang) * dest_dist, -limit, limit),
		0.0,
		clampf(sin(dest_ang) * dest_dist, -limit, limit)
	)
	dest_pos.y = BiomeKits.get_terrain_height(dest_pos.x, dest_pos.z)

	# Armored Cargo Rover visual that travels with the escort
	var rover: Node3D = Node3D.new()
	rover.position = start_pos
	var hull_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#334155"), 0.36, 0.72)
	var cargo_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#0ea5e9"), 0.28, 0.78, Color("#38bdf8"), 0.55)
	HqAssetKit.add_beveled_box(rover, Vector3(2.4, 1.0, 3.6), Vector3(0.0, 0.75, 0.0), hull_mat, Vector3.ZERO, -1.0, true)
	HqAssetKit.add_beveled_box(rover, Vector3(1.9, 0.85, 2.2), Vector3(0.0, 1.55, -0.25), cargo_mat)
	var cbeam: MeshInstance3D = MeshInstance3D.new()
	var cbm: CylinderMesh = CylinderMesh.new()
	cbm.top_radius = 0.14
	cbm.bottom_radius = 0.32
	cbm.height = 18.0
	cbeam.mesh = cbm
	cbeam.position = Vector3(0.0, 9.5, 0.0)
	cbeam.material_override = ArchitecturalKit.make_energy_mat(Color("#0ea5e9"), Color("#7dd3fc"), 8.0, 1.2, 0.45, 1.5)
	rover.add_child(cbeam)
	fx_container.add_child(rover)

	var diff: Dictionary = Registry.DIFFICULTIES.get(GameState.get_active_difficulty(), Registry.DIFFICULTIES["Standard"])
	var escort_archs: Array[String] = ["grunt", "drone", "rusher"]
	var escorts: Array[CharacterBody3D] = []
	for ci: int in range(escort_archs.size()):
		var ang: float = float(ci) * (TAU / 3.0)
		var ex: float = clampf(start_pos.x + cos(ang) * 5.0, -limit, limit)
		var ez: float = clampf(start_pos.z + sin(ang) * 5.0, -limit, limit)
		var e: CharacterBody3D = _spawn_enemy(Vector3(ex, BiomeKits.get_terrain_height(ex, ez) + 0.5, ez), escort_archs[ci], "Raiders", float(diff["hp_mult"]) * 1.15, float(diff["dmg_mult"]))
		if is_instance_valid(e):
			escorts.append(e)

	ev["status"] = "TRANSITING (3 ESCORTS)"
	raid_director.register_active_event(ev)
	_director_convoys.append({
		"uid": str(ev["uid"]),
		"rover": rover,
		"pos": start_pos,
		"dest": dest_pos,
		"speed": 4.2,
		"escorts": escorts,
		"lockbox_dropped": false,
	})


func _spawn_convoy_lockbox(drop_pos: Vector3) -> void:
	var snapped: Vector3 = Vector3(drop_pos.x, BiomeKits.get_terrain_height(drop_pos.x, drop_pos.z), drop_pos.z)
	var box_root: Node3D = Node3D.new()
	box_root.position = snapped
	var cyan_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#0ea5e9"), 0.22, 0.85, Color("#38bdf8"), 0.75)
	var gold_trim: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("brushed_metal", Color("#f59e0b"), 0.20, 0.88, Color("#fbbf24"), 0.65)
	HqAssetKit.add_beveled_box(box_root, Vector3(1.7, 1.0, 1.25), Vector3(0.0, 0.52, 0.0), cyan_mat, Vector3.ZERO, -1.0, true)
	HqAssetKit.add_beveled_box(box_root, Vector3(1.78, 0.18, 1.32), Vector3(0.0, 0.52, 0.0), gold_trim)
	var beam: MeshInstance3D = MeshInstance3D.new()
	var bcm: CylinderMesh = CylinderMesh.new()
	bcm.top_radius = 0.18
	bcm.bottom_radius = 0.42
	bcm.height = 28.0
	beam.mesh = bcm
	beam.position = Vector3(0.0, 14.0, 0.0)
	beam.material_override = ArchitecturalKit.make_energy_mat(Color("#38bdf8"), Color("#fef08a"), 10.0, 1.5, 0.58, 1.8)
	box_root.add_child(beam)
	fx_container.add_child(box_root)

	# Guaranteed high-value Convoy Lockbox: Contraband + Ammo Crate + Rare Gear
	var items: Array[Dictionary] = LootEngine.roll_container_loot("airdrop_pod", 3, _get_player_luck_mult() * 1.15)
	items.insert(0, {"id": "contraband_bullion", "name": "Gold Bullion Bar", "category": "contraband", "rarity": "Rare", "qty": 1, "base_value": 380, "color": "#38bdf8"})
	items.append({"id": "cons_ammo_crate", "name": "Ammo Crate", "category": "consumable", "rarity": "Uncommon", "qty": 2, "base_value": 95, "color": "#4ade80"})
	interactables.append({
		"kind": "drop_pod",
		"container_kind": "airdrop_pod",
		"title": "Convoy Lockbox",
		"id": "convoy_lockbox_%d" % Time.get_ticks_msec(),
		"label": "[E] Open Convoy Lockbox (Guaranteed Contraband)",
		"pos": snapped + Vector3(0.0, 0.7, 0.0),
		"range": 4.5,
		"used": false,
		"threat_tier": 3,
		"loot_items": items,
		"node": box_root,
		"beacon_node": beam,
		"remove_node_on_empty": true,
	})
	vfx_pool.spawn_burst(snapped + Vector3(0.0, 1.0, 0.0), Color("#38bdf8"), 22, 12.0)
	AudioManager.play_sfx_3d("arcane_chime", snapped)
	EventBus.notification_pushed.emit("CONVOY ESCORT ELIMINATED! High-Value Convoy Lockbox dropped!", "#38bdf8")


func _tick_director_events(delta: float) -> void:
	# 1. Track Contested Supply Drop crates
	var keep_crates: Array[Dictionary] = []
	for ec: Dictionary in _director_event_crates:
		var entry: Dictionary = ec.get("entry", {})
		if bool(entry.get("used", false)):
			raid_director.complete_active_event(str(ec["uid"]))
		else:
			keep_crates.append(ec)
	_director_event_crates = keep_crates

	# 2. Track Syndicate Hunter Squads
	var keep_squads: Array[Dictionary] = []
	var ppos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	for sq: Dictionary in _director_hunter_squads:
		var alive_m: Array[CharacterBody3D] = []
		var avg_pos: Vector3 = Vector3.ZERO
		for m: Variant in sq.get("members", []):
			var me: CharacterBody3D = m as CharacterBody3D
			if is_instance_valid(me) and me.alive:
				alive_m.append(me)
				avg_pos += me.global_position
		if alive_m.is_empty():
			raid_director.complete_active_event(str(sq["uid"]))
			EventBus.notification_pushed.emit("Syndicate Hunter Squad Neutralized!", "#4ade80")
			continue
		sq["members"] = alive_m
		avg_pos /= float(alive_m.size())
		var rcd: float = float(sq.get("retarget_cd", 6.0)) - delta
		if rcd <= 0.0:
			rcd = 7.0
			for me: CharacterBody3D in alive_m:
				me.hear_noise(ppos, 320.0)
		sq["retarget_cd"] = rcd
		raid_director.update_active_event_pos(str(sq["uid"]), avg_pos, "HUNTING (%d/3)" % alive_m.size())
		keep_squads.append(sq)
	_director_hunter_squads = keep_squads

	# 3. Track Scavenger Supply Convoys
	var keep_convoys: Array[Dictionary] = []
	for cv: Dictionary in _director_convoys:
		var alive_esc: Array[CharacterBody3D] = []
		for m: Variant in cv.get("escorts", []):
			var me: CharacterBody3D = m as CharacterBody3D
			if is_instance_valid(me) and me.alive:
				alive_esc.append(me)
		var rover: Node3D = cv.get("rover") as Node3D
		var cpos: Vector3 = cv.get("pos", Vector3.ZERO)
		if alive_esc.is_empty():
			if not bool(cv.get("lockbox_dropped", false)):
				cv["lockbox_dropped"] = true
				_spawn_convoy_lockbox(cpos)
			if is_instance_valid(rover):
				rover.queue_free()
			raid_director.complete_active_event(str(cv["uid"]))
			continue
		cv["escorts"] = alive_esc
		var dest: Vector3 = cv.get("dest", Vector3.ZERO)
		var to_dest: Vector3 = dest - cpos
		to_dest.y = 0.0
		if to_dest.length() < 8.0:
			# Convoy reached destination and departed
			if is_instance_valid(rover):
				rover.queue_free()
			raid_director.complete_active_event(str(cv["uid"]))
			EventBus.notification_pushed.emit("Scavenger Supply Convoy departed the sector.", "#94a3b8")
			continue
		var dir: Vector3 = to_dest.normalized()
		cpos += dir * float(cv.get("speed", 4.2)) * delta
		cpos.y = BiomeKits.get_terrain_height(cpos.x, cpos.z)
		cv["pos"] = cpos
		if is_instance_valid(rover):
			rover.position = cpos
			rover.rotation.y = atan2(dir.x, dir.z)
		# Keep patrolling escorts tethered near convoy rover when not in combat
		for ei: int in range(alive_esc.size()):
			var me: CharacterBody3D = alive_esc[ei]
			if me.ai_state == 0: # PATROL
				var eang: float = float(ei) * (TAU / float(alive_esc.size()))
				me.spawn_anchor = cpos + Vector3(cos(eang) * 5.0, 0.0, sin(eang) * 5.0)
				me.patrol_target = me.spawn_anchor
		raid_director.update_active_event_pos(str(cv["uid"]), cpos, "TRANSITING (%d ESCORTS)" % alive_esc.size())
		keep_convoys.append(cv)
	_director_convoys = keep_convoys


func deploy_emp_mine() -> bool:
	if not is_instance_valid(player) or not GameState.consume_gadget("portable_emp_mine", 1):
		EventBus.notification_pushed.emit("No Portable EMP Mine in inventory!", "#fb7185")
		return false
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var mpos: Vector3 = player.global_position + fwd * 2.2
	mpos.y = BiomeKits.get_terrain_height(mpos.x, mpos.z) + 0.14

	var mine_root: Node3D = Node3D.new()
	mine_root.position = mpos
	var body: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.36
	cm.bottom_radius = 0.48
	cm.height = 0.22
	body.mesh = cm
	body.material_override = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#1e293b"), 0.3, 0.78)
	mine_root.add_child(body)
	var core: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	core.mesh = sm
	core.position = Vector3(0.0, 0.14, 0.0)
	core.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#22d3ee"), 0.1, 0.2, Color("#22d3ee"), 2.5)
	mine_root.add_child(core)
	var ring: MeshInstance3D = HqAssetKit.add_mesh(mine_root, HqAssetKit.make_portal_ring_mesh(0.55, 0.68, 0.08, 20), Vector3(0.0, 0.08, 0.0), ArchitecturalKit.make_energy_mat(Color("#22d3ee"), Color("#facc15"), 8.0, 1.8, 0.68, 2.0))
	fx_container.add_child(mine_root)

	_emp_mines.append({"node": mine_root, "ring": ring, "pos": mpos})
	AudioManager.play_sfx("build_snap")
	vfx_pool.spawn_burst(mpos + Vector3(0.0, 0.2, 0.0), Color("#22d3ee"), 8, 5.0)
	EventBus.notification_pushed.emit("EMP Mine deployed! Triggers on enemy within 5m.", "#22d3ee")
	return true


func on_vault_hack_miss() -> void:
	raid_loop.add_heat(15.0)
	if is_instance_valid(player):
		emit_noise(player.global_position, 55.0)
	AudioManager.play_sfx("enemy_telegraph")
	EventBus.notification_pushed.emit("Chrono-Hack Miss! Raid Heat +15% & Guards Alerted!", "#fb7185")


func complete_vault_hack(vault_entry: Dictionary, used_keycard: bool = false) -> void:
	if bool(vault_entry.get("hacked", false)):
		EventBus.loot_container_opened.emit(vault_entry)
		return
	vault_entry["hacked"] = true
	GameState.raid_has_vault_core = true
	GameState.raid_vaults_hacked += 1
	GameState.record_contract_event("vaults", 1)
	raid_loop.add_heat(10.0 if used_keycard else 22.0)
	var vpos: Vector3 = vault_entry.get("pos", player.global_position if is_instance_valid(player) else Vector3.ZERO)
	emit_noise(vpos, 45.0 if used_keycard else 80.0)
	vfx_pool.spawn_burst(vpos, Color("#fbbf24"), 24, 12.0)
	AudioManager.play_sfx("pickup_chime")

	# Populate Tier 3 Vault Cache with LootEngine and open Live Loot Drawer
	vault_entry["kind"] = "loot_container"
	vault_entry["container_kind"] = "vault_cache"
	vault_entry["title"] = "Unlocked Vault Cache"
	vault_entry["threat_tier"] = 3
	vault_entry["label"] = "[E] Search Unlocked Vault Cache (T3)"
	vault_entry["loot_items"] = LootEngine.roll_container_loot("vault_cache", 3, _get_player_luck_mult() * 1.25)
	var method_s: String = "Keycard Bypass" if used_keycard else "Chrono-Hack"
	EventBus.notification_pushed.emit("Vault %s Complete! Rift Data Core Acquired — Search Vault Cache!" % method_s, "#fbbf24")
	EventBus.loot_container_opened.emit(vault_entry)


func _use_teleporter(from_pid: int, is_powered: bool) -> void:
	var pads: Array[int] = []
	for pid: int in build_engine.pieces.keys():
		if str(build_engine.pieces[pid].get("type", "")) == "teleporter":
			pads.append(pid)
	pads.sort()
	if pads.size() < 2:
		EventBus.notification_pushed.emit("Place a second Warp Teleporter pad in the sector to link!", "#fbbf24")
		return
	if not is_powered and teleporter_cd > 0.0:
		EventBus.notification_pushed.emit("Teleporter recharging (%.1fs)" % teleporter_cd, "#fb7185")
		return
	var idx: int = pads.find(from_pid)
	var dest_pid: int = pads[(idx + 1) % pads.size()]
	var dest_pos: Vector3 = build_engine.pieces[dest_pid]["pos"]
	vfx_pool.spawn_burst(player.global_position + Vector3(0.0, 1.0, 0.0), Color("#22d3ee"), 16, 9.0)
	player.global_position = dest_pos + Vector3(0.0, 0.9, 0.0)
	player.velocity = Vector3.ZERO
	vfx_pool.spawn_burst(player.global_position + Vector3(0.0, 1.0, 0.0), Color("#c084fc"), 18, 10.0)
	AudioManager.play_sfx("arcane_chime")
	teleporter_cd = 0.0 if is_powered else 8.0
	EventBus.notification_pushed.emit("Warped to Teleporter #%d (%s)" % [dest_pid, "Powered: 0s CD" if is_powered else "8s CD"], "#22d3ee")


func _update_best_interactable() -> void:
	var cands: Array = []
	for it: Dictionary in interactables:
		if bool(it.get("used", false)):
			continue
		cands.append(it)
	for v: Node3D in contraptions:
		if is_instance_valid(v):
			cands.append({
				"kind": "vehicle",
				"node": v,
				"label": "[E] %s %s" % ["Dismount" if player.mounted_contraption == v else "Mount", v.blueprint_name],
				"pos": v.global_position + Vector3(0, 1.0, 0),
				"range": 4.8,
			})
			if player.mounted_contraption != v and v.has_method("get_cargo_pod_count") and int(v.call("get_cargo_pod_count")) > 0:
				var c_cap: int = int(v.call("get_cargo_slot_bonus"))
				var c_used: int = (v.get("cargo_storage") as Dictionary).size() if v.get("cargo_storage") is Dictionary else 0
				cands.append({
					"kind": "vehicle_cargo",
					"node": v,
					"label": "[E] Cargo Pod Transfer (%d/%d)" % [c_used, c_cap],
					"pos": v.call("get_cargo_pod_world_pos"),
					"range": 3.4,
				})
	for zl: Dictionary in zipline_links:
		var a: Vector3 = zl["from"]
		var b: Vector3 = zl["to"]
		var d: float = a.distance_to(b)
		cands.append({"kind": "zipline", "from": a, "to": b, "pos": a, "range": 4.8, "label": "[E] Ride Zipline (%.0fm)" % d})
		cands.append({"kind": "zipline", "from": b, "to": a, "pos": b, "range": 4.8, "label": "[E] Ride Zipline (%.0fm)" % d})
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		var ptype: String = str(p.get("type", ""))
		if ptype == "teleporter":
			var is_pow: bool = bool(p.get("powered", false))
			var cd_txt: String = "0s Powered" if is_pow else ("Ready" if teleporter_cd <= 0.0 else "%.1fs CD" % teleporter_cd)
			cands.append({
				"kind": "teleporter",
				"piece_id": pid,
				"powered": is_pow,
				"pos": (p["pos"] as Vector3) + Vector3(0.0, 0.5, 0.0),
				"range": 3.6,
				"label": "[E] Warp Teleporter (%s)" % cd_txt,
			})
		elif _station_keys.has(pid):
			cands.append(StationEffects.candidate(p, _station_keys[pid]))
		elif ptype == "loot_crate_storage":
			cands.append(StationEffects.candidate(p, "inventory"))
	var w := GameState.workshop
	if not w.pins.is_empty():
		for rn: Dictionary in resource_nodes:
			if bool(rn.get("alive", false)) and player.global_position.distance_squared_to(rn.pos) <= 16.0:
				var hint_text: String = w.hint(str(rn.mat))
				if not hint_text.is_empty():
					cands.append({"kind":"resource_hint","pos":rn.pos,"range":4.0,"hint":hint_text,"label":"[3] Multitool • " + hint_text})
	best_interactable = StationEffects.with_status(InteractionEngine.resolve_best_target(player.global_position, cands))


func is_powered_extract_ready(extract_entry: Dictionary) -> bool:
	if bool(extract_entry.get("breaker_flipped", false)):
		return true
	var epos: Vector3 = extract_entry.get("pos", Vector3.ZERO)
	for pid: int in build_engine.pieces.keys():
		var p: Dictionary = build_engine.pieces[pid]
		var ptype: String = str(p.get("type", ""))
		if ptype == "rift_generator" or ptype == "solar_panel":
			if (p["pos"] as Vector3).distance_to(epos) <= 24.0:
				return true
	return false


func get_extraction_status_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ppos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	var has_key: bool = GameState.raid_has_vault_core or GameState.raid_boss_defeated
	var has_token: bool = GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token") > 0
	for it: Dictionary in interactables:
		if str(it.get("kind", "")) != "extract":
			continue
		var btype: String = str(it.get("beacon_type", "Perimeter"))
		var epos: Vector3 = it.get("pos", Vector3.ZERO)
		var dist: float = ppos.distance_to(epos)
		var status: String = "OPEN"
		var req: String = str(it.get("req_text", "Always Open"))
		var mult_s: String = str(it.get("mult_text", "1.0x"))
		var col_hex: String = str(it.get("color_hex", "#4ade80"))
		if raid_loop.extracting and raid_loop.extract_pos.distance_to(epos) <= 4.0:
			status = "ACTIVE"
		elif btype == "Powered":
			var pwr_ok: bool = is_powered_extract_ready(it)
			status = "POWERED" if pwr_ok else "UNPOWERED"
			req = "Power Online (15s)" if pwr_ok else "Place Solar/Rift Gen <24m OR Flip Breaker"
		elif btype == "Skiff":
			var can_pay: bool = GameState.credits >= 150 or has_token
			status = "READY" if can_pay else "NEED 150cr/TKN"
			req = "1 Carried Token" if has_token else "150 Credits (10s Airlift)"
		elif btype == "Loud":
			status = "RIFT READY" if has_key else "LOUD OPEN"
			mult_s = "1.80x" if has_key else "1.50x"
			req = "Rift Portal (24s · 1.8x)" if has_key else "Loud Flare (32s · 1.5x) · Vault/Boss -> Rift"
		out.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("exfil_name", btype.to_upper() + " EXFIL")),
			"beacon_type": btype,
			"pos": epos,
			"dist": dist,
			"status": status,
			"req_text": req,
			"mult_text": mult_s,
			"color_hex": col_hex,
		})
	return out


func _on_player_interact() -> void:
	if _raid_ended or GameState.session.is_settling() or GameState.session.is_debrief():
		return
	if is_instance_valid(player.mounted_contraption):
		var v: Node3D = player.mounted_contraption
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.5, 0.0)
		AudioManager.play_sfx("contraption_mount")
		EventBus.contraption_dismounted.emit(v.contraption_id)
		return
	if best_interactable.is_empty():
		return
	var kind: String = str(best_interactable.get("kind", ""))
	match kind:
		"extract_breaker":
			best_interactable["used"] = true
			var target_id: String = str(best_interactable.get("target_extract_id", "exfil_powered"))
			for it: Dictionary in interactables:
				if str(it.get("id", "")) == target_id:
					it["breaker_flipped"] = true
					it["label"] = "[E] Extract: Powered Transit (POWERED · 15s · 1.25x)"
					break
			var br_pos: Vector3 = best_interactable.get("pos", player.global_position)
			emit_noise(br_pos, 130.0)
			raid_loop.add_heat(15.0)
			vfx_pool.spawn_burst(br_pos, Color("#38bdf8"), 18, 10.0)
			AudioManager.play_sfx("extract_siren")
			EventBus.notification_pushed.emit("TRANSIT BREAKER FLIPPED! Powered Transit Exfil ONLINE — Alarm alerted nearby hostiles!", "#38bdf8")
		"extract":
			if raid_loop.extracting:
				EventBus.notification_pushed.emit("Extraction already active! Hold the zone!", "#fbbf24")
				return
			var btype: String = str(best_interactable.get("beacon_type", "Perimeter"))
			var bpos: Vector3 = best_interactable.get("pos", player.global_position)
			var has_key: bool = GameState.raid_has_vault_core or GameState.raid_boss_defeated
			var hold_override: float = 0.0
			var eff_type: String = btype
			var skiff_payment_method: String = ""

			if btype == "Powered":
				if not is_powered_extract_ready(best_interactable):
					EventBus.notification_pushed.emit("Powered Transit Offline! Place a Solar Panel / Rift Generator within 24m OR flip its nearby Breaker Switch!", "#fb7185")
					return
			elif btype == "Skiff":
				if GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token") > 0:
					skiff_payment_method = "token"
				elif GameState.credits >= 150:
					skiff_payment_method = "credits"
				else:
					EventBus.notification_pushed.emit("Paid Sky-Skiff requires 150 Credits OR 1 carried Extraction Beacon Token!", "#fb7185")
					return
			elif btype == "Loud":
				eff_type = "Rift" if has_key else "Loud"
			elif btype == "Stealth":
				var has_token_s: bool = GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token") > 0
				hold_override = 18.0 if (has_token_s or GameState.raid_vaults_hacked > 0) else 26.0

			var eff_ex: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "extract"})
			var ex_spd: float = maxf(0.5, float(eff_ex.get("extract_speed_mult", 1.0)))
			var base_hold: float = hold_override if hold_override > 0.0 else float(Registry.EXTRACTION_TYPES.get(eff_type, Registry.EXTRACTION_TYPES["Loud"])["hold"])
			var scaled_hold: float = maxf(4.0, base_hold / ex_spd)

			var res: Dictionary = raid_loop.start_extraction(eff_type, has_key, scaled_hold, bpos)
			if bool(res["ok"]):
				# Charge Skiff payment ONLY on confirmed extraction start
				if skiff_payment_method == "token":
					GameState.consume_materials({"Extraction Beacon Token": 1}, "field_skiff_token")
					EventBus.notification_pushed.emit("Spent 1 carried Extraction Beacon Token for Rapid Sky-Skiff Airlift!", "#fbbf24")
				elif skiff_payment_method == "credits":
					GameState.credits -= 150
					EventBus.notification_pushed.emit("Paid 150 Credits for Rapid Sky-Skiff Airlift!", "#fbbf24")
				_spawn_extraction_flare(bpos, eff_type)
				var noise_r: float = 155.0 if eff_type in ["Loud", "Rift"] else (90.0 if eff_type == "Powered" else 45.0)
				emit_noise(bpos, noise_r)
				AudioManager.play_sfx("extract_siren")
				AudioManager.set_music_track("aftershock")
				EventBus.notification_pushed.emit("Extraction Started (%s) — Hold perimeter for %.0fs!" % [eff_type, float(res["hold"])], "#fbbf24")
			else:
				EventBus.notification_pushed.emit(str(res["reason"]), "#fb7185")
		"vault":
			vault_hack_requested.emit(best_interactable)
		"drop_pod", "crate", "loot_container":
			if not best_interactable.has("loot_items") or not (best_interactable["loot_items"] is Array):
				var ckind: String = str(best_interactable.get("container_kind", "airdrop_pod" if kind == "drop_pod" else "supply_crate"))
				var ctier: int = int(best_interactable.get("threat_tier", WorldDetails.get_threat_tier(best_interactable.get("pos", player.global_position))))
				best_interactable["loot_items"] = LootEngine.roll_container_loot(ckind, ctier, _get_player_luck_mult())
			AudioManager.play_sfx("reload_click")
			EventBus.loot_container_opened.emit(best_interactable)
		"station":
			var station_key := str(best_interactable.get("station_id", best_interactable.get("id", "")))
			if not station_key.is_empty():
				AudioManager.play_sfx("ui_click")
				EventBus.station_opened.emit(station_key)
		"resource_hint":
			var tracked_hint: String = str(best_interactable.get("hint", ""))
			if not tracked_hint.is_empty():
				EventBus.notification_pushed.emit(tracked_hint, "#4ade80")
		"teleporter":
			_use_teleporter(int(best_interactable.get("piece_id", -1)), bool(best_interactable.get("powered", false)))
		"lore":
			best_interactable["used"] = true
			var lid: String = str(best_interactable["id"])
			if not GameState.unlocked_lore.has(lid):
				GameState.unlocked_lore.append(lid)
			GameState.add_xp(85, "Exploration")
			AudioManager.play_sfx("arcane_chime")
			EventBus.notification_pushed.emit("Rift Lore Decoded (+85 XP)", "#c084fc")
		"fish_spot":
			EventBus.station_opened.emit("fishing_pond")
		"jump_pad":
			player.velocity.y = 22.0
			AudioManager.play_sfx("zipline_whoosh")
		"zipline":
			player.start_zipline(best_interactable["from"], best_interactable["to"])
		"vehicle":
			var v: Node3D = best_interactable["node"]
			if is_instance_valid(v):
				v.mounted = true
				player.mounted_contraption = v
				AudioManager.play_sfx("contraption_mount")
				EventBus.contraption_mounted.emit(v.contraption_id)
		"vehicle_cargo":
			var vc_var: Variant = best_interactable.get("node")
			if is_instance_valid(vc_var) and vc_var.has_method("toggle_cargo_transfer"):
				var res: Dictionary = vc_var.call("toggle_cargo_transfer")
				var act: String = str(res.get("action", "empty"))
				var cnt: int = int(res.get("count", 0))
				if act == "stashed":
					AudioManager.play_sfx("pickup_chime")
					EventBus.notification_pushed.emit("Stashed %d stack(s) into Vehicle Cargo Pod!" % cnt, "#38bdf8")
				elif act == "withdrawn":
					AudioManager.play_sfx("pickup_chime")
					EventBus.notification_pushed.emit("Withdrew %d stack(s) from Vehicle Cargo Pod!" % cnt, "#4ade80")
				else:
					EventBus.notification_pushed.emit("Vehicle Cargo Pod is empty.", "#fbbf24")


func _on_player_fire(origin: Vector3, dir: Vector3, stats: Dictionary) -> void:
	var rng: float = float(stats["range"])
	var pellets: int = int(stats.get("pellets", 1))
	var spread: float = float(stats.get("effective_spread", float(stats.get("spread", 0.015)) * (0.45 if player.is_ads else 1.0)))
	var elem: String = str(stats["element"])
	var col: Color = Registry.get_element_color(elem)
	var wid: String = str(stats["id"])
	var dmg: float = float(stats["dmg"])
	var wcls: String = str(stats.get("class", "Rifle"))
	var noise_rad: float = 12.0 if (bool(stats.get("is_melee", false)) or wcls == "Bow") else (56.0 if wcls in ["Sniper", "Launcher", "Shotgun"] else 40.0)
	emit_noise(player.global_position, noise_rad)
	if bool(stats.get("stealth_crit", false)):
		dmg *= 1.85
		AudioManager.play_sfx("stealth_backstab")
	var special: String = str(stats.get("special", ""))
	var innate: String = str(stats.get("innate", ""))
	var inf: Dictionary = GameState.weapon_infusions.get(wid, {})
	if inf.is_empty() and not innate.is_empty():
		inf = {"name": innate, "level": 2}
	var berserk_ls: float = float(stats.get("berserk_lifesteal", 0.0))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var muzzle_pos: Vector3 = stats.get("muzzle_pos", origin + dir * 0.6)
	var cam_right: Vector3 = stats.get("cam_right", dir.cross(Vector3.UP))
	if cam_right.length_squared() < 0.001:
		cam_right = Vector3.RIGHT
	else:
		cam_right = cam_right.normalized()
	var cam_up: Vector3 = stats.get("cam_up", cam_right.cross(dir))
	if cam_up.length_squared() < 0.001:
		cam_up = Vector3.UP
	else:
		cam_up = cam_up.normalized()
	var fwd_flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if fwd_flat.length_squared() < 0.001:
		fwd_flat = Vector3(-player.global_transform.basis.z.x, 0.0, -player.global_transform.basis.z.z)
	fwd_flat = fwd_flat.normalized() if fwd_flat.length_squared() > 0.001 else Vector3.FORWARD

	# Special Weapon 1: Rift Katana Lunge Arc / Plasma Whip Slash (wide melee cleave arc)
	if special == "lunge_arc" or special == "whip_slash":
		var arc_cos: float = 0.25 if special == "lunge_arc" else 0.30
		var sweep_angles: Array[float] = [-45.0, 0.0, 45.0]
		if special == "whip_slash":
			sweep_angles = [-40.0, -20.0, 0.0, 20.0, 40.0]
		for ang_deg: float in sweep_angles:
			var rdir: Vector3 = fwd_flat.rotated(Vector3.UP, deg_to_rad(ang_deg))
			vfx_pool.spawn_tracer(origin + Vector3(0, -0.2, 0), origin + rdir * rng, col, 0.16)
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive:
				var to_e: Vector3 = e.global_position - player.global_position
				var d: float = to_e.length()
				if d <= rng and (d < 2.2 or Vector3(to_e.x, 0.0, to_e.z).normalized().dot(fwd_flat) >= arc_cos):
					var res: Dictionary = e.apply_hit(dmg, elem, false, inf)
					_apply_lifesteal(res, berserk_ls)
					vfx_pool.spawn_burst(e.global_position + Vector3(0, 1.1, 0), col, 8, 6.0)
					if special == "whip_slash":
						_chain_lightning_from(e.global_position, dmg * 0.55, 3, e)
		if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(player.global_position) <= rng + 2.0:
			boss.apply_hit(dmg, elem, false, inf)
		_check_melee_world_hits(origin, dir, rng, dmg, inf)
		return

	# Special Weapon 2: Seismic War Hammer AoE Ground Slam
	if special == "ground_slam":
		var slam_center: Vector3 = player.global_position + fwd_flat * 3.2
		vfx_pool.spawn_burst(slam_center + Vector3(0, 0.5, 0), Color("#fbbf24"), 22, 11.0)
		AudioManager.play_sfx_3d("barrel_explosion", slam_center)
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive and e.global_position.distance_to(slam_center) <= 8.5:
				var res: Dictionary = e.apply_hit(dmg, elem, false, inf)
				_apply_lifesteal(res, berserk_ls)
				e.stun_timer = maxf(e.stun_timer, 1.1)
		if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(slam_center) <= 10.0:
			boss.apply_hit(dmg, elem, false, inf)
		for sp: Dictionary in salvage_props:
			if bool(sp.get("alive", false)) and (sp["pos"] as Vector3).distance_to(slam_center) <= 7.5:
				_hit_salvage_prop(sp, dmg)
		for rn: Dictionary in resource_nodes:
			if bool(rn.get("alive", false)) and (rn["pos"] as Vector3).distance_to(slam_center) <= 6.5:
				_hit_resource_node(rn, inf)
		for b: Dictionary in barrels:
			if bool(b.get("alive", false)) and (b["pos"] as Vector3).distance_to(slam_center) <= 7.5:
				_detonate_barrel(b)
		return

	# Special Weapon 3: Cryo Chain Saw Hold-to-Shred Cone
	if special == "cryo_shred":
		vfx_pool.spawn_burst(origin + dir * 2.2, col, 6, 5.5)
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive:
				var to_e: Vector3 = e.global_position - player.global_position
				if to_e.length() <= 6.5 and (to_e.length() < 2.0 or Vector3(to_e.x, 0.0, to_e.z).normalized().dot(fwd_flat) >= 0.45):
					var res: Dictionary = e.apply_hit(dmg, "Ice", false, inf)
					_apply_lifesteal(res, berserk_ls)
					e.slow_timer = maxf(e.slow_timer, 2.5)
		if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(player.global_position) <= 7.8:
			boss.apply_hit(dmg, "Ice", false, inf)
		_check_melee_world_hits(origin, dir, 6.2, dmg, inf)
		return

	# Special Weapon 4: Swarm Rocket Pod (3 homing rockets)
	if special == "homing_swarm":
		for i: int in range(maxi(3, pellets)):
			var sdir: Vector3 = (dir + cam_right * randf_range(-0.14, 0.14) + cam_up * randf_range(0.04, 0.16)).normalized()
			_spawn_homing_rocket(muzzle_pos + dir * 0.4, sdir * 26.0, dmg, elem, 4.8)
		return

	# Special Weapon 5: Void Lance Piercing Beam (pierces ALL hostiles along full center-screen line)
	if special == "pierce_beam":
		var end_line: Vector3 = origin + dir * rng
		vfx_pool.spawn_tracer(muzzle_pos, end_line, col, 0.28)
		vfx_pool.spawn_tracer(muzzle_pos + cam_up * 0.04, end_line, Color("#f5d0fe"), 0.16)
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive:
				var to_e: Vector3 = (e.global_position + Vector3(0, 1.1, 0)) - origin
				var proj: float = to_e.dot(dir)
				if proj > 0.0 and proj <= rng:
					var perp: float = (to_e - dir * proj).length()
					if perp <= 1.45:
						var res: Dictionary = e.apply_hit(dmg, elem, true, inf)
						_apply_lifesteal(res, berserk_ls)
						vfx_pool.spawn_burst(e.global_position + Vector3(0, 1.2, 0), col, 10, 7.0)
		if is_instance_valid(boss) and boss.alive:
			var to_b: Vector3 = (boss.global_position + Vector3(0, 3.0, 0)) - origin
			var proj_b: float = to_b.dot(dir)
			if proj_b > 0.0 and proj_b <= rng and (to_b - dir * proj_b).length() <= 3.6:
				boss.apply_hit(dmg, elem, true, inf)
				vfx_pool.spawn_burst(boss.global_position + Vector3(0, 3.0, 0), col, 12, 8.0)
		for b: Dictionary in barrels:
			if bool(b.get("alive", false)):
				var to_bar: Vector3 = (b["pos"] as Vector3) - origin
				var proj_bar: float = to_bar.dot(dir)
				if proj_bar > 0.0 and proj_bar <= rng and (to_bar - dir * proj_bar).length() <= 1.6:
					_detonate_barrel(b)
		AudioManager.play_sfx("weakpoint_ping")
		return

	# Standard, Akimbo, Ricochet, Flak Bounce, Gravity Carbine, Solar Beam, Chrono Crossbow, Solaris Launcher
	var is_melee: bool = bool(stats.get("is_melee", false))
	var shot_count: int = 1 if special == "akimbo" else pellets
	if not is_melee and str(stats.get("class", "")) in ["Rifle", "Pistol", "SMG", "Shotgun", "DMR", "LMG", "Sniper"]:
		vfx_pool.spawn_casing(muzzle_pos - dir * 0.35 + cam_right * 0.06, cam_right * randf_range(2.2, 3.6) + cam_up * randf_range(1.6, 2.8))

	for p_i: int in range(shot_count):
		var spread_ang: float = randf() * TAU
		var spread_rad: float = sqrt(randf()) * spread
		var sdir: Vector3 = (dir + cam_right * (cos(spread_ang) * spread_rad) + cam_up * (sin(spread_ang) * spread_rad)).normalized()
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + sdir * rng)
		q.exclude = [player.get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		var end_pos: Vector3 = hit["position"] if not hit.is_empty() else (origin + sdir * rng)
		if not is_melee:
			var tracer_from: Vector3 = muzzle_pos
			var tracer_life: float = 0.16 if special == "ramping_beam" else 0.08
			vfx_pool.spawn_tracer(tracer_from, end_pos, col, tracer_life)
		if hit.is_empty():
			continue

		vfx_pool.spawn_burst(end_pos, col, 6, 5.0)
		if not is_melee:
			vfx_pool.spawn_decal(end_pos, elem)
		var collider: Object = hit["collider"]
		var hit_node: Node = collider as Node if collider is Node else null

		# Special Weapon 6: Gravity Carbine inward pull
		if special == "gravity_pull":
			vfx_pool.spawn_burst(end_pos + Vector3(0, 0.3, 0), Color("#c084fc"), 10, 7.0)
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(end_pos) <= 7.5:
					var pull: Vector3 = end_pos - e.global_position
					pull.y = 0.0
					if pull.length() > 0.8:
						e.global_position += pull.normalized() * minf(3.2, pull.length() * 0.55)
						e.global_position.y = maxf(e.global_position.y, BiomeKits.get_terrain_height(e.global_position.x, e.global_position.z) + 0.35)

		# Special Weapon 7: Chrono Crossbow 0.8s delayed sticky detonation
		if special == "sticky_detonate":
			_spawn_sticky_bomb(end_pos, hit_node if (hit_node != null and hit_node.has_method("apply_hit")) else null, dmg * 1.35, sdir)

		# Special Weapon 8: Flak Burst bouncing explosives (bounces once and detonates in Fire AoE splash)
		if special == "flak_bounce":
			var refl: Vector3 = sdir.bounce(hit["normal"]).normalized()
			var bq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(end_pos + refl * 0.12, end_pos + refl * 5.2)
			bq.exclude = [player.get_rid()]
			var bhit: Dictionary = space.intersect_ray(bq)
			var bpos: Vector3 = bhit["position"] if not bhit.is_empty() else (end_pos + refl * 4.2)
			vfx_pool.spawn_tracer(end_pos, bpos, Color("#f97316"), 0.10)
			vfx_pool.spawn_burst(bpos, Color("#f97316"), 10, 8.0)
			_apply_aoe_damage(bpos, 3.8, dmg * 0.85, "Fire", inf)

		# Special Weapon 9: Ricochet Revolver bounce (bounces once off impact toward nearest enemy within 18m)
		if special == "ricochet":
			_do_ricochet_bounce(end_pos, sdir.bounce(hit["normal"]).normalized(), dmg * 0.85, elem, inf, hit_node, 1)

		# Launcher / Explosive Rounds splash
		if special == "rocket" or str(inf.get("name", "")) == "Explosive Rounds":
			var radius := 5.5
			var splash := 0.65
			if inf.get("name") == "Explosive Rounds":
				var grade := clampi(int(inf.get("level",1))-1,0,2)
				radius = Registry.INFUSIONS["Explosive Rounds"].radii[grade]
				splash = Registry.INFUSIONS["Explosive Rounds"].values[grade]
			_apply_aoe_damage(end_pos, radius, dmg * splash, elem, {})
			vfx_pool.spawn_burst(end_pos, col, 14, 9.0)

		if hit_node != null:
			if hit_node.has_method("apply_hit"):
				var wp_height: float = 2.8 if hit_node == boss else 1.35
				var is_wp: bool = end_pos.y > (hit_node as Node3D).global_position.y + wp_height
				var is_crit_hit: bool = is_wp or (randf() < float(stats.get("crit_chance", 0.12)))
				var res: Dictionary = hit_node.call("apply_hit", dmg, elem, is_crit_hit, inf)
				AudioManager.play_sfx("weakpoint_ping" if is_crit_hit else "hit_tick")
				_apply_lifesteal(res, berserk_ls)
				if str(inf.get("name", "")) == "Chain Lightning":
					var grade := clampi(int(inf.get("level",1))-1,0,2)
					var arc: Dictionary = Registry.INFUSIONS["Chain Lightning"]
					_chain_lightning_from(end_pos, dmg * arc.arc_mults[grade], arc.values[grade], hit_node)
			elif hit_node.is_in_group("resource_node"):
				var nidx: int = int(hit_node.get_meta("node_idx", -1))
				if nidx >= 0 and nidx < resource_nodes.size():
					_hit_resource_node(resource_nodes[nidx], inf)
			elif hit_node.is_in_group("salvage_prop"):
				var sidx: int = int(hit_node.get_meta("salvage_idx", -1))
				if sidx >= 0 and sidx < salvage_props.size():
					_hit_salvage_prop(salvage_props[sidx], dmg)
			elif hit_node.is_in_group("explosive_barrel"):
				var bidx: int = int(hit_node.get_meta("barrel_idx", -1))
				if bidx >= 0 and bidx < barrels.size():
					_detonate_barrel(barrels[bidx])


func _do_ricochet_bounce(start_pos: Vector3, bounce_dir: Vector3, dmg: float, elem: String, inf: Dictionary, ignore_node: Node, bounces_left: int) -> void:
	if bounces_left <= 0:
		return
	var target_h: Node3D = _find_nearest_enemy(start_pos, 18.0, ignore_node as CharacterBody3D)
	if not is_instance_valid(target_h) and is_instance_valid(boss) and boss.alive and boss != ignore_node and boss.global_position.distance_to(start_pos) <= 18.0:
		target_h = boss
	var bdir: Vector3 = bounce_dir
	if is_instance_valid(target_h):
		var aim_y: float = 2.4 if target_h == boss else 1.1
		bdir = ((target_h.global_position + Vector3(0, aim_y, 0)) - start_pos).normalized()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start_pos + bdir * 0.15, start_pos + bdir * 38.0)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	var end_p: Vector3 = hit["position"] if not hit.is_empty() else (start_pos + bdir * 38.0)
	vfx_pool.spawn_tracer(start_pos, end_p, Color("#fbbf24"), 0.14)
	if not hit.is_empty():
		vfx_pool.spawn_burst(end_p, Color("#fbbf24"), 6, 5.0)
		var col: Object = hit["collider"]
		if col is Node and col.has_method("apply_hit"):
			col.call("apply_hit", dmg, elem, false, inf)
			AudioManager.play_sfx("hit_tick")
		_do_ricochet_bounce(end_p, bdir.bounce(hit["normal"]).normalized(), dmg * 0.85, elem, inf, col as Node if col is Node else null, bounces_left - 1)


func _spawn_homing_rocket(pos: Vector3, vel: Vector3, dmg: float, elem: String, radius: float) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.12
	cm.height = 0.55
	mi.mesh = cm
	mi.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#f97316"), 0.1, 0.2, Color("#fb923c"), 2.0)
	mi.position = pos
	fx_container.add_child(mi)
	_homing_rockets.append({"node": mi, "vel": vel, "dmg": dmg, "element": elem, "radius": radius, "life": 3.5})


func _spawn_sticky_bomb(pos: Vector3, target: Node, dmg: float, bolt_dir: Vector3 = Vector3.FORWARD) -> void:
	var bolt_root: Node3D = Node3D.new()
	bolt_root.position = pos
	var shaft: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.03
	cm.height = 0.52
	shaft.mesh = cm
	shaft.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	shaft.material_override = ArchitecturalKit.make_pbr_mat("metal", Color("#64748b"), 0.25, 0.8)
	bolt_root.add_child(shaft)
	var tip: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	tip.mesh = sm
	tip.position = Vector3(0.0, 0.0, -0.22)
	tip.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#facc15"), 0.1, 0.2, Color("#facc15"), 2.4)
	bolt_root.add_child(tip)
	fx_container.add_child(bolt_root)
	if bolt_dir.length_squared() > 0.001:
		var bn: Vector3 = bolt_dir.normalized()
		var bup: Vector3 = Vector3.UP if absf(bn.y) < 0.95 else Vector3.RIGHT
		bolt_root.look_at(pos + bn, bup)
	var off: Vector3 = Vector3(0, 1.2, 0)
	if target is Node3D and is_instance_valid(target):
		off = pos - (target as Node3D).global_position
	_sticky_bombs.append({"node": bolt_root, "pos": pos, "target": target, "offset": off, "dmg": dmg, "timer": 0.8})


func _check_melee_world_hits(origin: Vector3, dir: Vector3, rng: float, dmg: float, inf: Dictionary) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * rng)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	if col is Node:
		if col.is_in_group("resource_node"):
			var nidx: int = int(col.get_meta("node_idx", -1))
			if nidx >= 0 and nidx < resource_nodes.size():
				_hit_resource_node(resource_nodes[nidx], inf)
		elif col.is_in_group("salvage_prop"):
			var sidx: int = int(col.get_meta("salvage_idx", -1))
			if sidx >= 0 and sidx < salvage_props.size():
				_hit_salvage_prop(salvage_props[sidx], dmg)
		elif col.is_in_group("explosive_barrel"):
			var bidx: int = int(col.get_meta("barrel_idx", -1))
			if bidx >= 0 and bidx < barrels.size():
				_detonate_barrel(barrels[bidx])


func _apply_lifesteal(res: Dictionary, extra_ratio: float) -> void:
	var ls: float = float(res.get("lifesteal", 0.0)) + float(res.get("final_dmg", 0.0)) * extra_ratio
	if ls > 0.0 and is_instance_valid(player):
		player.health = minf(player.max_health, player.health + ls)


func _chain_lightning_from(origin: Vector3, arc_dmg: float, jumps: int, ignore_node: Node) -> void:
	var hit_ids: Array[int] = []
	if is_instance_valid(ignore_node):
		hit_ids.append(ignore_node.get_instance_id())
	var cur_pos: Vector3 = origin
	for _j: int in range(jumps):
		var best: CharacterBody3D = null
		var best_d: float = 14.0
		for e: CharacterBody3D in enemies:
			if is_instance_valid(e) and e.alive and not hit_ids.has(e.get_instance_id()):
				var d: float = e.global_position.distance_to(cur_pos)
				if d < best_d:
					best_d = d
					best = e
		if best == null:
			break
		hit_ids.append(best.get_instance_id())
		vfx_pool.spawn_tracer(cur_pos + Vector3(0, 1.0, 0), best.global_position + Vector3(0, 1.1, 0), Color("#facc15"), 0.16)
		vfx_pool.spawn_burst(best.global_position + Vector3(0, 1.1, 0), Color("#facc15"), 6, 5.5)
		best.apply_hit(arc_dmg, "Shock", false, {})
		cur_pos = best.global_position


func _apply_aoe_damage(center: Vector3, radius: float, dmg: float, elem: String, inf: Dictionary) -> void:
	for e: CharacterBody3D in enemies:
		if is_instance_valid(e) and e.alive and e.global_position.distance_to(center) <= radius:
			e.apply_hit(dmg, elem, false, inf)
	if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(center) <= radius + 2.5:
		boss.apply_hit(dmg, elem, false, inf)


func _on_parry_reflected(source_dir: Vector3, reflected_dmg: float) -> void:
	vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.3, 0), Color("#facc15"), 14, 9.0)
	var target: Node3D = null
	if source_dir.length_squared() > 0.01:
		target = _find_aimed_enemy(player.global_position + Vector3(0, 1.2, 0), source_dir.normalized(), 32.0)
	if not is_instance_valid(target):
		target = _find_nearest_hostile(player.global_position, 28.0)
	if is_instance_valid(target):
		var aim_y: float = 2.6 if target == boss else 1.2
		var tpos: Vector3 = target.global_position + Vector3(0, aim_y, 0)
		vfx_pool.spawn_tracer(player.global_position + Vector3(0, 1.3, 0), tpos, Color("#facc15"), 0.22)
		vfx_pool.spawn_burst(tpos, Color("#fef08a"), 12, 8.0)
		if target.has_method("apply_hit"):
			target.call("apply_hit", maxf(45.0, reflected_dmg), "Shock", true, {})
		if target is CharacterBody3D and target != boss:
			(target as CharacterBody3D).stun_timer = maxf((target as CharacterBody3D).stun_timer, 2.5)


func _on_ability_world(ab_id: String, origin: Vector3, dir: Vector3, aim_pos: Vector3) -> void:
	var fwd: Vector3 = Vector3(dir.x, 0.0, dir.z).normalized() if Vector3(dir.x, 0.0, dir.z).length_squared() > 0.001 else Vector3.FORWARD
	match ab_id:
		"phase_blink", "wall_dash", "rocket_hover", "chrono_rewind":
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.0, 0), Color("#38bdf8"), 12, 8.0)
		"tether_surge":
			# Skyhook tether line VFX from player to aim/sky anchor
			var anchor: Vector3 = aim_pos if player.global_position.distance_to(aim_pos) <= 45.0 else (origin + dir * 28.0 + Vector3(0.0, 9.0, 0.0))
			vfx_pool.spawn_tracer(origin + Vector3(0.0, -0.25, 0.0), anchor, Color("#38bdf8"), 0.45)
			vfx_pool.spawn_burst(anchor, Color("#bae6fd"), 12, 8.0)
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.0, 0), Color("#38bdf8"), 10, 7.0)
		"exo_hover_tick":
			# Jet-boot fire thruster particles beneath both boots
			var right_v: Vector3 = player.global_transform.basis.x
			for side: float in [-0.22, 0.22]:
				var bpos: Vector3 = player.global_position + right_v * side + Vector3(0.0, 0.15, 0.0)
				vfx_pool.spawn_particle(bpos, Vector3(randf_range(-1.2, 1.2), -6.5, randf_range(-1.2, 1.2)), Color("#f97316"), 0.28)
				vfx_pool.spawn_particle(bpos, Vector3(randf_range(-0.8, 0.8), -4.5, randf_range(-0.8, 0.8)), Color("#facc15"), 0.22)
		"shadow_step":
			var target: CharacterBody3D = _find_aimed_enemy(origin, dir, 28.0)
			if is_instance_valid(target):
				var behind: Vector3 = target.global_position - (-target.global_transform.basis.z) * 2.4
				behind.y = maxf(target.global_position.y, BiomeKits.get_terrain_height(behind.x, behind.z) + 0.5)
				vfx_pool.spawn_tracer(player.global_position + Vector3(0, 1.2, 0), behind + Vector3(0, 1.2, 0), Color("#a855f7"), 0.18)
				player.global_position = behind
				player.look_at(Vector3(target.global_position.x, player.global_position.y, target.global_position.z), Vector3.UP)
				GameState.active_buffs["shadow_crit"] = 4.5
				vfx_pool.spawn_burst(behind + Vector3(0, 1.0, 0), Color("#a855f7"), 14, 8.0)
			else:
				player.global_position += fwd * 12.0
				GameState.active_buffs["shadow_crit"] = 4.5
		"void_vortex":
			var vpos: Vector3 = player.global_position + fwd * 10.0 + Vector3(0, 1.4, 0)
			var orb: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 1.4
			sm.height = 2.8
			orb.mesh = sm
			orb.position = vpos
			orb.material_override = ArchitecturalKit.make_energy_mat(Color("#7e22ce"), Color("#e879f9"), 10.0, 1.8, 0.72, 2.0, 1.2)
			fx_container.add_child(orb)
			_vortices.append({"node": orb, "pos": vpos, "radius": 14.0, "pull": 11.0, "dps": 28.0, "life": 3.5, "implode_dmg": 0.0})
		"flame_wave":
			for ang: float in [-32.0, -16.0, 0.0, 16.0, 32.0]:
				var rdir: Vector3 = fwd.rotated(Vector3.UP, deg_to_rad(ang))
				vfx_pool.spawn_tracer(origin, origin + rdir * 14.0, Color("#f97316"), 0.18)
				vfx_pool.spawn_burst(origin + rdir * 8.0, Color("#f97316"), 6, 7.0)
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive:
					var to_e: Vector3 = e.global_position - player.global_position
					if to_e.length() <= 14.5 and Vector3(to_e.x, 0, to_e.z).normalized().dot(fwd) >= 0.45:
						e.apply_hit(95.0, "Fire", false, {})
		"arc_overload":
			# Shock lightning chaining sequentially across up to 4 nearby enemies
			var chained_ids: Array[int] = []
			var cur_pos: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
			for _hop: int in range(4):
				var best_e: CharacterBody3D = null
				var best_d: float = 16.0
				for e: CharacterBody3D in enemies:
					if is_instance_valid(e) and e.alive and e.friendly_timer <= 0.0 and not chained_ids.has(e.get_instance_id()):
						var d: float = e.global_position.distance_to(cur_pos)
						if d < best_d:
							best_d = d
							best_e = e
				if best_e == null:
					break
				chained_ids.append(best_e.get_instance_id())
				var next_pos: Vector3 = best_e.global_position + Vector3(0.0, 1.15, 0.0)
				vfx_pool.spawn_tracer(cur_pos, next_pos, Color("#facc15"), 0.24)
				vfx_pool.spawn_burst(next_pos, Color("#fef08a"), 10, 7.0)
				best_e.apply_hit(85.0, "Shock", false, {})
				best_e.stun_timer = maxf(best_e.stun_timer, 0.85)
				cur_pos = next_pos
			if chained_ids.is_empty() and is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(player.global_position) <= 18.0:
				var bpos: Vector3 = boss.global_position + Vector3(0.0, 2.5, 0.0)
				vfx_pool.spawn_tracer(cur_pos, bpos, Color("#facc15"), 0.24)
				vfx_pool.spawn_burst(bpos, Color("#fef08a"), 12, 8.0)
				boss.apply_hit(85.0, "Shock", false, {})
		"acid_barrage":
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive:
					var to_e: Vector3 = e.global_position - player.global_position
					if to_e.length() <= 16.5 and Vector3(to_e.x, 0, to_e.z).normalized().dot(fwd) >= 0.5:
						e.shield = maxf(0.0, e.shield - 120.0)
						e.apply_hit(75.0, "Acid", false, {})
						vfx_pool.spawn_burst(e.global_position + Vector3(0, 1.1, 0), Color("#84cc16"), 8, 6.0)
		"kinetic_lift":
			if not _kinetic_hold.is_empty():
				_kinetic_hold["timer"] = 0.0
				return
			var grab_e: CharacterBody3D = _find_aimed_enemy(origin, dir, 18.0)
			if is_instance_valid(grab_e):
				_kinetic_hold = {"kind": "enemy", "target": grab_e, "timer": 1.5}
				vfx_pool.spawn_burst(grab_e.global_position + Vector3(0, 1.2, 0), Color("#c084fc"), 10, 6.0)
			else:
				for b: Dictionary in barrels:
					if bool(b.get("alive", false)) and (b["pos"] as Vector3).distance_to(player.global_position) <= 18.0:
						_kinetic_hold = {"kind": "barrel", "target": b, "timer": 1.5}
						vfx_pool.spawn_burst(b["pos"], Color("#c084fc"), 10, 6.0)
						break
		"bullet_time":
			bullet_time_timer = 4.0
			EventBus.notification_pushed.emit("BULLET-TIME ACTIVE (0.3x Enemy Speed — 4s)", "#38bdf8")
		"holo_decoy":
			var decoy: MeshInstance3D = MeshInstance3D.new()
			var cm: CapsuleMesh = CapsuleMesh.new()
			cm.radius = 0.44
			cm.height = 1.9
			decoy.mesh = cm
			decoy.material_override = ArchitecturalKit.make_energy_mat(Color("#22d3ee"), Color("#facc15"), 12.0, 1.6, 0.62, 1.9)
			var dpos: Vector3 = player.global_position + fwd * 5.0
			dpos.y = BiomeKits.get_terrain_height(dpos.x, dpos.z) + 1.0
			decoy.position = dpos
			fx_container.add_child(decoy)
			_holo_decoys.append({"node": decoy, "life": 6.0})
		"micro_missiles":
			for _i: int in range(6):
				var mdir: Vector3 = (dir + Vector3(randf_range(-0.22, 0.22), randf_range(0.08, 0.26), randf_range(-0.22, 0.22))).normalized()
				_spawn_homing_rocket(origin + dir * 1.0, mdir * 28.0, 52.0, "Fire", 4.0)
		"cryo_wall":
			var wall: StaticBody3D = StaticBody3D.new()
			var mi: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(6.0, 3.2, 0.8)
			mi.mesh = bm
			mi.material_override = ArchitecturalKit.make_energy_mat(Color("#38bdf8"), Color("#e0f2fe"), 8.0, 0.4, 0.76, 1.5)
			wall.add_child(mi)
			var cs: CollisionShape3D = CollisionShape3D.new()
			var bs: BoxShape3D = BoxShape3D.new()
			bs.size = Vector3(6.0, 3.2, 0.8)
			cs.shape = bs
			wall.add_child(cs)
			var wpos: Vector3 = player.global_position + fwd * 4.5
			wpos.y = BiomeKits.get_terrain_height(wpos.x, wpos.z) + 1.6
			wall.position = wpos
			wall.rotation.y = atan2(fwd.x, fwd.z)
			fx_container.add_child(wall)
			_cryo_walls.append({"node": wall, "life": 9.0})
		"recon_pulse":
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.5, 0), Color("#22d3ee"), 18, 12.0)
			var near_cnt: int = 0
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(player.global_position) <= 65.0:
					near_cnt += 1
			var bdist: String = ("%.0fm" % player.global_position.distance_to(boss.global_position)) if (is_instance_valid(boss) and boss.alive) else "DEFEATED"
			EventBus.notification_pushed.emit("Recon Pulse: %d Hostiles within 65m | Boss: %s" % [near_cnt, bdist], "#22d3ee")
		"pocket_turret":
			var pt: Node3D = Node3D.new()
			var metal_m: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#334155"), 0.3, 0.75)
			var glow_m: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.12, 0.25, Color("#22d3ee"), 2.0)
			var base: MeshInstance3D = MeshInstance3D.new()
			var bcm: CylinderMesh = CylinderMesh.new()
			bcm.top_radius = 0.28
			bcm.bottom_radius = 0.56
			bcm.height = 0.85
			base.mesh = bcm
			base.position = Vector3(0.0, 0.42, 0.0)
			base.material_override = metal_m
			pt.add_child(base)
			var head_n: Node3D = Node3D.new()
			head_n.position = Vector3(0.0, 1.02, 0.0)
			pt.add_child(head_n)
			HqAssetKit.add_beveled_box(head_n, Vector3(0.56, 0.36, 0.62), Vector3.ZERO, metal_m)
			HqAssetKit.add_beveled_box(head_n, Vector3(0.24, 0.14, 0.12), Vector3(0.0, 0.06, -0.34), glow_m)
			for side_b: float in [-0.14, 0.14]:
				var bar: MeshInstance3D = MeshInstance3D.new()
				var b_m: CylinderMesh = CylinderMesh.new()
				b_m.top_radius = 0.045
				b_m.bottom_radius = 0.055
				b_m.height = 0.78
				bar.mesh = b_m
				bar.position = Vector3(side_b, 0.0, -0.58)
				bar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				bar.material_override = metal_m
				head_n.add_child(bar)
			var ppos: Vector3 = player.global_position + fwd * 2.8
			ppos.y = BiomeKits.get_terrain_height(ppos.x, ppos.z)
			pt.position = ppos
			fx_container.add_child(pt)
			vfx_pool.spawn_burst(ppos + Vector3(0, 0.8, 0), Color("#38bdf8"), 10, 6.0)
			_pocket_turrets.append({"node": pt, "head": head_n, "life": 16.0, "cd": 0.2})
		"emp_blast":
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.0, 0), Color("#facc15"), 20, 13.0)
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(player.global_position) <= 16.5:
					e.shield = 0.0
					e.stun_timer = maxf(e.stun_timer, 2.5)
					e.apply_hit(60.0, "Shock", false, {})
		"loot_magnet":
			var pulled: int = 0
			var pull_radius := 36.0
			var magnet: Dictionary = GameState.weapon_infusions.get(GameState.get_active_weapon_id(),{})
			if magnet.get("name")=="Magnet":
				pull_radius += float(Registry.INFUSIONS.Magnet.values[clampi(int(magnet.level)-1,0,2)])
			var nearest_vault_d: float = 9999.0
			for it: Dictionary in interactables:
				if bool(it.get("used", false)):
					continue
				var ikind: String = str(it.get("kind", ""))
				var d: float = player.global_position.distance_to(it["pos"])
				if (ikind == "crate" or ikind == "loot_container") and d <= pull_radius:
					var litems: Variant = it.get("loot_items", [])
					if litems is Array and not (litems as Array).is_empty():
						var arr_l: Array = litems as Array
						var li: int = arr_l.size() - 1
						while li >= 0:
							var entry: Dictionary = arr_l[li] as Dictionary
							if entry.get("revealed",false) and not entry.get("returned",false) and GameState.add_item_to_active_storage(str(entry["name"]), int(entry["qty"]), true):
								arr_l.remove_at(li)
							li -= 1
						if arr_l.is_empty():
							it["used"] = true
							var beam_n: Variant = it.get("beacon_node")
							if beam_n is Node and is_instance_valid(beam_n):
								(beam_n as Node).queue_free()
							if bool(it.get("remove_node_on_empty", false)) and it.get("node") is Node and is_instance_valid(it.get("node")):
								(it["node"] as Node).queue_free()
						pulled += 1
				elif ikind == "vault":
					nearest_vault_d = minf(nearest_vault_d, d)
			var vtxt: String = (" | Nearest Vault: %.0fm" % nearest_vault_d) if nearest_vault_d < 9000.0 else ""
			EventBus.notification_pushed.emit("Loot Magnet: Vacuumed %d Containers%s" % [pulled, vtxt], "#38bdf8")
		"portable_pad":
			var pad_root: Node3D = Node3D.new()
			var pad: MeshInstance3D = MeshInstance3D.new()
			var pm: CylinderMesh = CylinderMesh.new()
			pm.top_radius = 1.4
			pm.bottom_radius = 1.65
			pm.height = 0.28
			pad.mesh = pm
			pad.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.15, 0.4, Color("#22d3ee"), 1.9)
			pad_root.add_child(pad)
			HqAssetKit.add_mesh(pad_root, HqAssetKit.make_portal_ring_mesh(1.15, 1.5, 0.18, 20), Vector3(0.0, 0.35, 0.0), ArchitecturalKit.make_energy_mat(Color("#0ea5e9"), Color("#bae6fd"), 10.0, 1.5, 0.72, 2.0))
			var pad_p: Vector3 = player.global_position
			pad_p.y = BiomeKits.get_terrain_height(pad_p.x, pad_p.z) + 0.14
			pad_root.position = pad_p
			fx_container.add_child(pad_root)
			player.velocity.y = 22.0
			vfx_pool.spawn_burst(pad_p + Vector3(0.0, 0.4, 0.0), Color("#22d3ee"), 14, 8.5)
			AudioManager.play_sfx("zipline_whoosh")
			_portable_pads.append({"node": pad_root, "life": 25.0})
		"hack_pulse":
			var converted: bool = false
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(player.global_position) <= 16.5:
					if not converted:
						converted = true
						e.friendly_timer = 12.0
						EventBus.notification_pushed.emit("Hack Pulse: Converted %s Ally for 12s!" % e.archetype.capitalize(), "#22d3ee")
					else:
						e.stun_timer = maxf(e.stun_timer, 3.5)
		"orbital_rail":
			emit_noise(aim_pos, 75.0)
			# Telegraphed sky-beam cylinder obliterating target aim point after 0.7s
			var beam: MeshInstance3D = MeshInstance3D.new()
			var bcm: CylinderMesh = CylinderMesh.new()
			bcm.top_radius = 0.75
			bcm.bottom_radius = 0.75
			bcm.height = 96.0
			bcm.radial_segments = 16
			beam.mesh = bcm
			beam.position = aim_pos + Vector3(0.0, 48.0, 0.0)
			beam.scale = Vector3(0.28, 1.0, 0.28)
			beam.material_override = ArchitecturalKit.make_energy_mat(Color("#0ea5e9"), Color("#e0f2fe"), 12.0, 2.8, 0.78, 2.4, 1.6)
			fx_container.add_child(beam)
			var ring: MeshInstance3D = HqAssetKit.add_mesh(fx_container, HqAssetKit.make_portal_ring_mesh(5.2, 6.2, 0.22, 28), aim_pos + Vector3(0.0, 0.25, 0.0), ArchitecturalKit.make_energy_mat(Color("#38bdf8"), Color("#facc15"), 10.0, 2.2, 0.75, 2.2))
			_orbital_strikes.append({"pos": aim_pos, "beam": beam, "ring": ring, "timer": 0.7, "phase": "telegraph"})
			EventBus.notification_pushed.emit("ORBITAL RAIL LOCKED — Impact in 0.7s!", "#38bdf8")
		"supernova":
			emit_noise(player.global_position, 70.0)
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.2, 0), Color("#f97316"), 28, 16.0)
			AudioManager.play_sfx("barrel_explosion")
			_apply_aoe_damage(player.global_position, 18.0, 280.0, "Fire", {})
		"time_stop":
			vfx_pool.spawn_burst(player.global_position + Vector3(0, 1.5, 0), Color("#38bdf8"), 24, 14.0)
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.global_position.distance_to(player.global_position) <= 32.0:
					e.stun_timer = maxf(e.stun_timer, 5.0)
					e.slow_timer = maxf(e.slow_timer, 5.0)
			bullet_time_timer = maxf(bullet_time_timer, 5.0)
		"gravity_well":
			emit_noise(aim_pos, 55.0)
			var gpos: Vector3 = aim_pos + Vector3(0, 2.2, 0)
			var gorb: MeshInstance3D = MeshInstance3D.new()
			var gsm: SphereMesh = SphereMesh.new()
			gsm.radius = 2.1
			gsm.height = 4.2
			gorb.mesh = gsm
			gorb.position = gpos
			gorb.material_override = ArchitecturalKit.make_energy_mat(Color("#3b0764"), Color("#e879f9"), 12.0, 2.4, 0.85, 2.4, 1.8)
			fx_container.add_child(gorb)
			_vortices.append({"node": gorb, "pos": gpos, "radius": 22.0, "pull": 16.0, "dps": 38.0, "life": 4.5, "implode_dmg": 320.0})
		"phantom_lmb_slash":
			# Phantom Overdrive LMB lunging void slash cleave arc
			for ang_deg: float in [-42.0, 0.0, 42.0]:
				var sdir_v: Vector3 = fwd.rotated(Vector3.UP, deg_to_rad(ang_deg))
				vfx_pool.spawn_tracer(origin + Vector3(0.0, -0.15, 0.0), origin + sdir_v * 11.5, Color("#e879f9"), 0.18)
			for e: CharacterBody3D in enemies:
				if is_instance_valid(e) and e.alive and e.friendly_timer <= 0.0:
					var to_e: Vector3 = e.global_position - player.global_position
					var d: float = to_e.length()
					if d <= 11.5 and (d < 2.5 or Vector3(to_e.x, 0.0, to_e.z).normalized().dot(fwd) >= 0.25):
						e.apply_hit(110.0, "Void", true, {})
						vfx_pool.spawn_burst(e.global_position + Vector3(0, 1.1, 0), Color("#c084fc"), 10, 7.5)
			if is_instance_valid(boss) and boss.alive and boss.global_position.distance_to(player.global_position) <= 13.5:
				boss.apply_hit(110.0, "Void", true, {})
				vfx_pool.spawn_burst(boss.global_position + Vector3(0, 2.5, 0), Color("#e879f9"), 12, 8.5)


func _find_nearest_enemy(pos: Vector3, max_d: float, exclude: CharacterBody3D = null) -> CharacterBody3D:
	var best: CharacterBody3D = null
	var best_d: float = max_d
	for e: CharacterBody3D in enemies:
		if is_instance_valid(e) and e.alive and e != exclude and e.friendly_timer <= 0.0:
			var d: float = e.global_position.distance_to(pos)
			if d < best_d:
				best_d = d
				best = e
	return best


func _find_nearest_hostile(pos: Vector3, max_d: float) -> Node3D:
	var best: Node3D = _find_nearest_enemy(pos, max_d)
	var best_d: float = best.global_position.distance_to(pos) if is_instance_valid(best) else max_d
	if is_instance_valid(boss) and boss.alive:
		var bd: float = boss.global_position.distance_to(pos)
		if bd < best_d:
			best = boss
	return best


func _find_aimed_enemy(origin: Vector3, dir: Vector3, max_d: float) -> CharacterBody3D:
	var best: CharacterBody3D = null
	var best_score: float = -1.0
	for e: CharacterBody3D in enemies:
		if not is_instance_valid(e) or not e.alive or e.friendly_timer > 0.0:
			continue
		var to_e: Vector3 = (e.global_position + Vector3(0, 1.1, 0)) - origin
		var d: float = to_e.length()
		if d > max_d or d < 0.5:
			continue
		var dot: float = to_e.normalized().dot(dir)
		if dot > 0.65:
			var score: float = dot * 2.0 - (d / max_d)
			if score > best_score:
				best_score = score
				best = e
	return best if best != null else _find_nearest_enemy(origin, max_d * 0.65)


func _hit_resource_node(rn: Dictionary, inf: Dictionary) -> void:
	if not bool(rn.get("alive", false)):
		return
	var auto_smelt: int = int(inf.get("level", 0)) if str(inf.get("name", "")) == "Auto-Smelt" else 0
	var res: Dictionary = HarvestingEngine.resolve_harvest_swing(str(rn["mat"]), GameState.multitool_tier, float(rn["hp"]), auto_smelt, GameState.get_active_mutators())
	if not bool(res["ok"]):
		EventBus.notification_pushed.emit(str(res["reason"]), "#fb7185")
		return
	rn["hp"] = float(res["remaining_hp"])
	AudioManager.play_sfx("mining_clink")
	emit_noise(rn["pos"], 24.0)
	if bool(res["depleted"]):
		var item: String = str(res["yield_item"])
		if GameState.predict_field_route(item).is_empty():
			rn["hp"] = 1.0
			EventBus.notification_pushed.emit("No room for %s. Free a slot and mine again." % item, "#fbbf24")
			return
		var qty: int = int(res["yield_qty"])
		var bonus_chance: float = float(GameState.compute_skill_bonuses()["bonus_yield_chance"])
		var got_bonus: bool = bonus_chance > 0.0 and randf() < bonus_chance
		if got_bonus:
			qty += 1
		if not GameState.add_item_to_active_storage(item, qty, false, true):
			rn["hp"] = 1.0
			return
		rn["alive"] = false
		if is_instance_valid(rn["node"]):
			rn["node"].queue_free()
		GameState.raid_harvests += 1
		GameState.add_xp(18, "Crafting")
		GameState.record_contract_event("harvests", 1)
		AudioManager.play_sfx("pickup_chime")
		EventBus.node_harvested.emit(int(rn["id"]), item, qty, rn["pos"])
		var btxt: String = " (+1 Crafting Bonus!)" if got_bonus else ""
		EventBus.notification_pushed.emit("Harvested +%d %s%s" % [qty, item, btxt], "#4ade80")


func _hit_salvage_prop(sp: Dictionary, dmg: float) -> void:
	if not bool(sp.get("alive", false)):
		return
	var res: Dictionary = SalvageEngine.apply_damage(str(sp["arch"]), float(sp["hp"]), dmg, GameState.has_mutator("Double Loot"))
	sp["hp"] = float(res["remaining_hp"])
	emit_noise(sp["pos"], 26.0)
	var stage: int = int(res["fracture_stage"])
	if is_instance_valid(sp["mesh"]):
		var sc: float = 1.0 - float(stage) * 0.14
		(sp["mesh"] as MeshInstance3D).scale = Vector3(sc, sc, sc)
	if bool(res["broken"]):
		if not sp.has("pending_drops"):
			var drops: Dictionary = res["drops"]
			var bonus_chance := float(GameState.compute_skill_bonuses()["bonus_yield_chance"])
			for k: String in drops:
				if bonus_chance > 0.0 and randf() < bonus_chance:
					drops[k] += 1
			sp["pending_drops"] = drops
		if not GameState.collect_salvage(sp.pending_drops):
			sp["hp"] = 1.0
			EventBus.notification_pushed.emit("Free pouch space for " + UiTheme.format_mats(sp.pending_drops), "#fbbf24")
			return
		sp["alive"] = false
		if is_instance_valid(sp["node"]):
			sp["node"].queue_free()
		GameState.add_xp(14, "Crafting")
		AudioManager.play_sfx("build_dismantle")
		EventBus.salvage_broken.emit(int(sp["id"]), str(sp["arch"]), sp["pos"])


func _detonate_barrel(b: Dictionary) -> void:
	if not bool(b.get("alive", false)):
		return
	b["alive"] = false
	var bpos: Vector3 = b["pos"]
	if is_instance_valid(b["node"]):
		b["node"].queue_free()
	emit_noise(bpos, 72.0)
	AudioManager.play_sfx_3d("barrel_explosion", bpos)
	vfx_pool.spawn_burst(bpos + Vector3(0, 0.8, 0), Color("#f97316"), 16, 10.0)
	_apply_aoe_damage(bpos, 9.5, 140.0, "Fire", {})


func _on_enemy_killed(_eid: int, _arch: String, _fac: String, world_pos: Vector3, is_boss: bool) -> void:
	GameState.raid_kills += 1
	raid_loop.add_heat(6.0)
	GameState.add_xp(350 if is_boss else 35, "Combat")
	GameState.record_contract_event("kills", 1)
	if not is_boss:
		_spawn_loot_satchel(world_pos, "enemy_satchel")
		vfx_pool.spawn_burst(world_pos + Vector3(0, 1.0, 0), Color("#fbbf24"), 10, 6.0)


func _on_boss_defeated(_boss_id: String, _biome_id: String, trophy_id: String) -> void:
	var bpos: Vector3 = boss.global_position if is_instance_valid(boss) else Vector3(0.0, 0.0, 92.0)
	boss = null
	GameState.raid_boss_defeated = true
	GameState.bosses_defeated_count += 1
	if not GameState.earned_trophies.has(trophy_id):
		GameState.earned_trophies.append(trophy_id)
	if is_instance_valid(player) and player.has_method("refresh_stats_from_state"):
		player.refresh_stats_from_state()
	GameState.record_contract_event("bosses", 1)
	_spawn_loot_satchel(bpos, "boss_chest", 3)
	EventBus.notification_pushed.emit("APEX BOSS DEFEATED! Sanctum Chest Dropped & Rift Extraction Unlocked!", "#fbbf24")


func _apply_engineering_hp_bonus(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var hp_mult: float = float(GameState.compute_skill_bonuses()["build_hp_mult"])
	if hp_mult > 1.0:
		rec["max_hp"] = float(rec["max_hp"]) * hp_mult
		rec["hp"] = float(rec["max_hp"])


func get_outpost_prefab(prefab_id: String) -> Dictionary:
	var target_id: String = str(OUTPOST_PREFAB_ID_MAP.get(prefab_id, prefab_id))
	for p: Dictionary in Registry.OUTPOST_PREFABS:
		if str(p.get("id", "")) == target_id:
			return p
	return {}


func compute_prefab_cost(prefab: Dictionary) -> Dictionary:
	var total: Dictionary = {}
	for entry: Variant in prefab.get("pieces", []):
		if not (entry is Dictionary):
			continue
		var ptype: String = str(entry.get("type", ""))
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		var mats: Dictionary = spec.get("mats", {})
		for k: String in mats.keys():
			total[k] = int(total.get(k, 0)) + int(mats[k])
	return total


func stamp_outpost_prefab(prefab_id: String) -> bool:
	if not is_instance_valid(player):
		return false
	var prefab: Dictionary = get_outpost_prefab(prefab_id)
	if prefab.is_empty():
		return false
	var cost: Dictionary = compute_prefab_cost(prefab)
	if not GameState.has_materials(cost):
		EventBus.notification_pushed.emit("Insufficient materials for %s (%s)" % [str(prefab["name"]), UiTheme.format_mats(cost)], "#fb7185")
		return false
	var origin: Vector3 = player.get_build_aim_point()
	origin.y = BiomeKits.get_terrain_height(origin.x, origin.z)
	var stamped: Array[Dictionary] = BlueprintEngine.compute_rotated_stamp(prefab, origin, player.build_rot_deg)
	var scratch := BuildingEngine.new()
	scratch.pieces = build_engine.pieces.duplicate(true)
	scratch._next_id = build_engine._next_id
	for entry: Dictionary in stamped:
		var at: Vector3 = entry.pos
		var terrain := BiomeKits.get_terrain_height(at.x,at.z)
		at.y = maxf(at.y,terrain)
		var trial := scratch.place_piece(entry.type,at,entry.rot,entry.get("theme","Timber"),absf(at.y-terrain)<=1.2)
		if trial.is_empty() or not scratch.pieces.has(trial.id) or maxf(absf(at.x),absf(at.z))>Registry.MAP_HALF:
			EventBus.notification_pushed.emit("Cannot support this outpost here. No materials spent.","#fbbf24")
			return false
	if not GameState.consume_materials(cost,"field_prefab"): return false
	var placed_count: int = 0
	for entry: Dictionary in stamped:
		var spos: Vector3 = entry["pos"]
		var gy: float = BiomeKits.get_terrain_height(spos.x, spos.z)
		spos.y = maxf(spos.y, gy)
		var ptype: String = str(entry["type"])
		var rec: Dictionary = build_engine.place_piece(ptype, spos, int(entry["rot"]), str(entry.get("theme", "Timber")), absf(spos.y - gy) <= 1.2)
		if not rec.is_empty():
			_apply_engineering_hp_bonus(rec)
			var n: StaticBody3D = ArchitecturalKit.build_piece_node(rec)
			build_container.add_child(n)
			build_nodes[int(rec["id"])] = n
			_register_workshop_piece(rec, n)
			placed_count += 1
			EventBus.build_placed.emit(int(rec["id"]), ptype, Vector3i(spos))
	if placed_count > 0:
		GameState.raid_builds_placed += placed_count
		GameState.add_xp(22 * placed_count, "Engineering")
		GameState.record_contract_event("builds", placed_count)
	AudioManager.play_sfx("blueprint_stamp")
	_recompute_power_grid()
	EventBus.notification_pushed.emit("Stamped %s (%d pieces)!" % [str(prefab["name"]), placed_count], "#4ade80")
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not _ghost_active:
		return
	if event.is_action_pressed("reload"):
		_ghost_rot_deg = (_ghost_rot_deg + 90) % 360
		AudioManager.play_sfx("build_snap")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("fire"):
		_confirm_ghost_stamp()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ads") or event.is_action_pressed("ui_cancel"):
		_cancel_ghost_stamp(true)
		get_viewport().set_input_as_handled()


func _on_build_action(action: String, world_pos: Vector3, rot_deg: int) -> void:
	if _ghost_active:
		return
	if action == "place":
		var ptype: String = player.selected_build_piece
		if OUTPOST_PREFAB_ID_MAP.has(ptype):
			stamp_outpost_prefab(ptype)
			return
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		if spec.is_empty():
			EventBus.notification_pushed.emit("Insufficient materials!", "#fb7185")
			return
		var mats: Dictionary = StationEffects.direct_cost(ptype, "field_build")
		var turret_kit: bool = ptype == "turret" and mats.has("Tactical Turret Kit")
		if not GameState.has_materials(mats, "field_build"):
			EventBus.notification_pushed.emit("Insufficient materials!", "#fb7185")
			return
		var ground_y: float = BiomeKits.get_terrain_height(world_pos.x, world_pos.z)
		var snapped_pos: Vector3 = Vector3(world_pos.x, maxf(world_pos.y, ground_y), world_pos.z)
		var is_grounded: bool = absf(snapped_pos.y - ground_y) <= 2.2
		if is_grounded:
			snapped_pos.y = ground_y
		var rec: Dictionary = build_engine.place_piece(ptype, snapped_pos, rot_deg, "Timber", is_grounded)
		if rec.is_empty() or not build_engine.pieces.has(rec.id):
			EventBus.notification_pushed.emit("Needs structural support. No materials spent.", "#fbbf24")
			return
		if GameState.consume_materials(mats, "field_build"):
			_apply_engineering_hp_bonus(rec)
			var n: StaticBody3D = ArchitecturalKit.build_piece_node(rec)
			build_container.add_child(n)
			build_nodes[int(rec["id"])] = n
			_register_workshop_piece(rec, n)
			if turret_kit:
				EventBus.notification_pushed.emit("Auto Turret deployed · Tactical Turret Kit ×1 used instead of raw materials.", "#38bdf8")
			GameState.raid_builds_placed += 1
			GameState.add_xp(22, "Engineering")
			GameState.record_contract_event("builds", 1)
			AudioManager.play_sfx("build_snap")
			EventBus.build_placed.emit(int(rec["id"]), ptype, Vector3i(snapped_pos))
			_recompute_power_grid()
		else:
			build_engine.dismantle_piece(rec.id)
	elif action == "upgrade":
		var best_id: int = _find_aimed_build_piece(world_pos)
		if best_id > 0 and build_engine.pieces.has(best_id):
			var cur_rec: Dictionary = build_engine.pieces[best_id]
			if float(cur_rec["hp"]) < float(cur_rec["max_hp"]) - 0.5:
				var rep_cost: Dictionary = {"Iron": 1}
				if not GameState.consume_materials(rep_cost):
					EventBus.notification_pushed.emit("Need 1 Iron to repair structure!", "#fb7185")
					return
				cur_rec["hp"] = float(cur_rec["max_hp"])
				vfx_pool.spawn_burst((cur_rec["pos"] as Vector3) + Vector3(0.0, 1.0, 0.0), Color("#4ade80"), 10, 6.0)
				AudioManager.play_sfx("build_upgrade")
				EventBus.notification_pushed.emit("Repaired %s to 100%%!" % str(Registry.BUILD_PIECES.get(str(cur_rec["type"]), {}).get("name", "Piece")), "#4ade80")
				return
			var next_t: Dictionary = Registry.get_next_build_theme(str(cur_rec["theme"]))
			if next_t.is_empty():
				EventBus.notification_pushed.emit("Already at Max Tier (T7 Crystal)!", "#fbbf24")
				return
			var umats: Dictionary = next_t.get("mats", {})
			if not umats.is_empty() and not GameState.consume_materials(umats):
				EventBus.notification_pushed.emit("Need %s to upgrade to %s!" % [UiTheme.format_mats(umats), str(next_t["id"])], "#fb7185")
				return
			var rec: Dictionary = build_engine.upgrade_piece(best_id)
			if not rec.is_empty():
				_apply_engineering_hp_bonus(rec)
				_remove_build_node(best_id)
				var n2: StaticBody3D = ArchitecturalKit.build_piece_node(rec)
				build_container.add_child(n2)
				build_nodes[best_id] = n2
				_attach_workshop_visual(rec, n2)
				vfx_pool.spawn_burst((rec["pos"] as Vector3) + Vector3(0.0, 1.0, 0.0), Color("#22d3ee"), 12, 7.0)
				GameState.add_xp(18, "Engineering")
				AudioManager.play_sfx("build_upgrade")
				EventBus.build_upgraded.emit(best_id, str(rec["theme"]))
				_recompute_power_grid()
	elif action == "dismantle":
		var best_id: int = _find_aimed_build_piece(world_pos)
		if best_id > 0 and StationEffects.can_dismantle(build_engine, best_id, _station_keys):
			var collapsed: Array[int] = build_engine.dismantle_piece(best_id)
			_remove_build_node(best_id)
			for cid: int in collapsed:
				_remove_build_node(cid)
			AudioManager.play_sfx("cascade_collapse" if not collapsed.is_empty() else "build_dismantle")
			_recompute_power_grid()
	elif action == "capture":
		var pid: int = _find_aimed_build_piece(world_pos)
		var anchor: Vector3 = build_engine.pieces[pid]["pos"] if (pid > 0 and build_engine.pieces.has(pid)) else world_pos
		var cap: Dictionary = BlueprintEngine.capture_cluster(build_engine.pieces, anchor, "Captured Cluster #%d" % (GameState.custom_blueprints.size() + 1))
		var cap_pieces: Array = cap.get("pieces", [])
		if not cap_pieces.is_empty():
			GameState.custom_blueprints.append(cap)
			SaveManager.save_game()
			AudioManager.play_sfx("blueprint_capture")
			vfx_pool.spawn_burst(anchor + Vector3(0.0, 1.2, 0.0), Color("#fbbf24"), 16, 8.0)
			EventBus.notification_pushed.emit("Captured BFS Cluster (%d pieces) into Blueprint Library!" % cap_pieces.size(), "#4ade80")
		else:
			EventBus.notification_pushed.emit("No placed build piece targeted to capture!", "#fbbf24")


func stamp_blueprint(bp: Dictionary) -> void:
	if not is_instance_valid(player):
		return
	var origin: Vector3 = player.get_build_aim_point()
	if bool(bp.get("is_vehicle", false)):
		spawn_contraption_from_blueprint(bp, origin + Vector3(0, 1.0, 0))
		AudioManager.play_sfx("blueprint_stamp")
		return
	_start_ghost_stamp(bp)


func _start_ghost_stamp(bp: Dictionary) -> void:
	_cancel_ghost_stamp(false)
	_ghost_bp = bp.duplicate(true)
	_ghost_rot_deg = player.build_rot_deg if is_instance_valid(player) else 0
	_ghost_active = true
	_ghost_container = Node3D.new()
	_ghost_container.name = "BlueprintGhostPreview"
	add_child(_ghost_container)

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.13, 0.83, 0.93, 0.42)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color("#22d3ee")
	_ghost_mat.emission_energy_multiplier = 1.2
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for entry: Variant in _ghost_bp.get("pieces", []):
		if not (entry is Dictionary):
			continue
		var ptype: String = str(entry.get("type", "foundation"))
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, Registry.BUILD_PIECES["foundation"])
		var sz: Vector3 = spec.get("size", Vector3(4, 0.5, 4))
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = _ghost_mat
		_ghost_container.add_child(mi)

	EventBus.notification_pushed.emit("Ghost Stamp: %s — [LMB] Place, [R] Rotate 90°, [RMB/ESC] Cancel" % str(bp.get("name", "Blueprint")), "#22d3ee")


func _update_ghost_preview() -> void:
	if not _ghost_active or not is_instance_valid(player) or not is_instance_valid(_ghost_container):
		return
	var origin: Vector3 = player.get_build_aim_point()
	origin.y = BiomeKits.get_terrain_height(origin.x, origin.z)
	var stamped: Array[Dictionary] = BlueprintEngine.compute_rotated_stamp(_ghost_bp, origin, _ghost_rot_deg)
	for entry: Dictionary in stamped:
		var spos: Vector3 = entry["pos"]
		spos.y = maxf(spos.y, BiomeKits.get_terrain_height(spos.x, spos.z))
		entry["pos"] = spos
	_ghost_last_val = BlueprintEngine.validate_stamp(stamped, build_engine.pieces, GameState.get_combined_inventory(), false)
	var can_p: bool = bool(_ghost_last_val.get("can_place", false))
	if _ghost_mat != null:
		_ghost_mat.albedo_color = Color(0.13, 0.83, 0.93, 0.42) if can_p else Color(0.98, 0.44, 0.52, 0.45)
		_ghost_mat.emission = Color("#22d3ee") if can_p else Color("#fb7185")

	var children: Array[Node] = _ghost_container.get_children()
	for i: int in range(mini(children.size(), stamped.size())):
		var mi: Node3D = children[i] as Node3D
		var entry: Dictionary = stamped[i]
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(entry["type"]), Registry.BUILD_PIECES["foundation"])
		var sz: Vector3 = spec.get("size", Vector3(4, 0.5, 4))
		mi.global_position = (entry["pos"] as Vector3) + Vector3(0.0, sz.y * 0.5, 0.0)
		mi.rotation_degrees.y = float(entry["rot"])


func _confirm_ghost_stamp() -> void:
	if not _ghost_active or not is_instance_valid(player):
		return
	var origin: Vector3 = player.get_build_aim_point()
	origin.y = BiomeKits.get_terrain_height(origin.x, origin.z)
	var stamped: Array[Dictionary] = BlueprintEngine.compute_rotated_stamp(_ghost_bp, origin, _ghost_rot_deg)
	for entry: Dictionary in stamped:
		var spos: Vector3 = entry["pos"]
		spos.y = maxf(spos.y, BiomeKits.get_terrain_height(spos.x, spos.z))
		entry["pos"] = spos
	var val: Dictionary = BlueprintEngine.validate_stamp(stamped, build_engine.pieces, GameState.get_combined_inventory(), false)
	if not bool(val.get("can_place", false)):
		EventBus.notification_pushed.emit("Cannot stamp: %s" % str(val.get("reason", "Blocked")), "#fb7185")
		return
	var total_cost: Dictionary = val.get("total_cost", {})
	if not total_cost.is_empty() and not GameState.consume_materials(total_cost):
		EventBus.notification_pushed.emit("Insufficient materials!", "#fb7185")
		return
	var placed: int = 0
	for entry: Dictionary in stamped:
		var spos: Vector3 = entry["pos"]
		var gy: float = BiomeKits.get_terrain_height(spos.x, spos.z)
		var rec: Dictionary = build_engine.place_piece(str(entry["type"]), spos, int(entry["rot"]), str(entry.get("theme", "Timber")), absf(spos.y - gy) <= 1.2)
		if not rec.is_empty():
			_apply_engineering_hp_bonus(rec)
			var n: StaticBody3D = ArchitecturalKit.build_piece_node(rec)
			build_container.add_child(n)
			build_nodes[int(rec["id"])] = n
			_register_workshop_piece(rec, n)
			vfx_pool.spawn_burst(spos + Vector3(0.0, 0.8, 0.0), Color("#22d3ee"), 6, 5.0)
			placed += 1
	if placed > 0:
		GameState.raid_builds_placed += placed
		GameState.add_xp(18 * placed, "Engineering")
		GameState.record_contract_event("builds", placed)
	for cid: int in build_engine.recompute_stability():
		_remove_build_node(cid)
	_recompute_power_grid()
	AudioManager.play_sfx("blueprint_stamp")
	EventBus.notification_pushed.emit("Stamped %s (%d pieces)!" % [str(_ghost_bp.get("name", "Blueprint")), placed], "#4ade80")
	_cancel_ghost_stamp(false)


func _cancel_ghost_stamp(notify: bool = false) -> void:
	_ghost_active = false
	_ghost_bp = {}
	_ghost_last_val = {}
	if is_instance_valid(_ghost_container):
		_ghost_container.queue_free()
	_ghost_container = null
	if notify:
		EventBus.notification_pushed.emit("Blueprint Ghost Stamp cancelled.", "#94a3b8")


func _update_inspect_highlight() -> void:
	inspect_target_info = {}
	if not is_instance_valid(player) or not player.build_mode or _ghost_active:
		if is_instance_valid(_inspect_highlight):
			_inspect_highlight.visible = false
		return
	var tool: String = str(player.get("build_tool"))
	if not (tool in ["upgrade", "dismantle", "capture"]):
		if is_instance_valid(_inspect_highlight):
			_inspect_highlight.visible = false
		return

	var pid: int = _find_aimed_build_piece(player.get_build_aim_point())
	if pid <= 0 or not build_engine.pieces.has(pid):
		if is_instance_valid(_inspect_highlight):
			_inspect_highlight.visible = false
		return

	var rec: Dictionary = build_engine.pieces[pid]
	var ptype: String = str(rec.get("type", "foundation"))
	var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, Registry.BUILD_PIECES["foundation"])
	var theme_name: String = str(rec.get("theme", "Timber"))
	var theme_spec: Dictionary = Registry.get_build_theme(theme_name)
	var sz: Vector3 = spec.get("size", Vector3(4, 0.5, 4))
	var hp_val: float = float(rec.get("hp", 100.0))
	var max_hp_val: float = maxf(1.0, float(rec.get("max_hp", 100.0)))
	var is_damaged: bool = hp_val < max_hp_val - 0.5

	var hcol: Color = Color("#22d3ee")
	var cost_txt: String = ""
	var affordable: bool = true
	if tool == "dismantle":
		hcol = Color("#fb7185")
		cost_txt = "[LMB] DISMANTLE"
	elif tool == "capture":
		hcol = Color("#22d3ee")
		cost_txt = "[LMB] CAPTURE BFS CLUSTER"
	else:
		if is_damaged:
			affordable = GameState.has_materials({"Iron": 1})
			hcol = Color("#4ade80") if affordable else Color("#fb7185")
			cost_txt = "REPAIR: 1 Iron"
		else:
			var next_t: Dictionary = Registry.get_next_build_theme(theme_name)
			if next_t.is_empty():
				hcol = Color("#22d3ee")
				cost_txt = "MAX TIER (T7)"
			else:
				var umats: Dictionary = next_t.get("mats", {})
				affordable = GameState.has_materials(umats)
				hcol = Color("#22d3ee") if affordable else Color("#fb7185")
				cost_txt = "UPGRADE -> %s: %s" % [str(next_t["id"]).to_upper(), UiTheme.format_mats(umats)]

	var p_status: String = "STRUCTURAL"
	if float(spec.get("power_gen", 0.0)) > 0.0:
		p_status = "+%.0fW GEN" % float(spec["power_gen"])
	elif bool(spec.get("is_relay", false)):
		p_status = "RELAY · %.0fm" % Registry.RELAY_LINK_RADIUS
	elif float(spec.get("power_draw", 0.0)) > 0.0:
		var draw_w: float = float(spec["power_draw"])
		p_status = ("%.0fW · OVERCLOCKED +35%%" % draw_w) if bool(rec.get("powered", false)) else ("%.0fW · UNPOWERED" % draw_w)

	inspect_target_info = {
		"piece_id": pid,
		"name": str(spec.get("name", ptype.capitalize())),
		"theme": theme_name,
		"tier": int(theme_spec.get("tier", 1)),
		"hp": hp_val,
		"max_hp": max_hp_val,
		"power_status": p_status,
		"cost_text": cost_txt,
		"affordable": affordable,
		"accent": hcol,
	}

	if not is_instance_valid(_inspect_highlight):
		_inspect_highlight = MeshInstance3D.new()
		_inspect_highlight.name = "BuildInspectHighlight"
		_inspect_mat = StandardMaterial3D.new()
		_inspect_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_inspect_mat.emission_enabled = true
		_inspect_mat.emission_energy_multiplier = 1.6
		_inspect_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_inspect_highlight.material_override = _inspect_mat
		add_child(_inspect_highlight)
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz + Vector3(0.16, 0.16, 0.16)
	_inspect_highlight.mesh = bm
	_inspect_mat.albedo_color = Color(hcol.r, hcol.g, hcol.b, 0.34)
	_inspect_mat.emission = hcol
	_inspect_highlight.global_position = (rec["pos"] as Vector3) + Vector3(0.0, sz.y * 0.5, 0.0)
	_inspect_highlight.rotation_degrees.y = float(rec.get("rot", 0))
	_inspect_highlight.visible = true


func _find_aimed_build_piece(fallback_pos: Vector3) -> int:
	if is_instance_valid(player) and is_inside_tree() and get_world_3d() != null:
		var aim: Dictionary = player.get_aim_ray(18.0)
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(aim["origin"], (aim["origin"] as Vector3) + (aim["dir"] as Vector3) * 18.0)
		q.exclude = [player.get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit["collider"]
			if col is Node and col.has_meta("piece_id"):
				var pid: int = int(col.get_meta("piece_id", -1))
				if build_engine.pieces.has(pid):
					return pid
	return _find_nearest_build(fallback_pos)


func _find_nearest_build(pos: Vector3) -> int:
	var best_id: int = -1
	var best_d: float = 5.5
	for pid: int in build_engine.pieces.keys():
		var d: float = pos.distance_to(build_engine.pieces[pid]["pos"])
		if d < best_d:
			best_d = d
			best_id = pid
	return best_id


func _remove_build_node(pid: int) -> void:
	if not build_engine.pieces.has(pid) and _station_keys.has(pid):
		var w = GameState.workshop
		w.remove_piece(_station_keys[pid])
		_station_keys.erase(pid)
	door_open_state.erase(pid)
	turret_cds.erase(pid)
	tripwire_cds.erase(pid)
	if build_nodes.has(pid):
		var n: Node = build_nodes[pid]
		if is_instance_valid(n):
			n.queue_free()
		build_nodes.erase(pid)


func _recompute_power_grid() -> void:
	var res: Dictionary = PowerGridEngine.solve_grid(build_engine.pieces)
	power_grid_state = {
		"total_gen": float(res["total_gen"]),
		"total_draw": float(res["total_draw"]),
		"powered_count": int(res["powered_count"]),
	}
	PowerKit.rebuild_conduits(conduit_container, res["links"])
	zipline_links = PowerKit.rebuild_ziplines(zipline_container, build_engine.pieces)
	var w = GameState.workshop
	for pid: int in _station_keys:
		w.sync_piece(build_engine.pieces[pid])
	EventBus.power_grid_updated.emit(float(res["total_gen"]), float(res["total_draw"]), int(res["powered_count"]))


func _register_workshop_piece(rec: Dictionary, node: Node3D) -> void:
	if not build_engine.pieces.has(rec.id) or not GameState.session.is_run_current(_run_id):
		return
	var w = GameState.workshop
	var key: String = w.register_piece(rec)
	if not key.is_empty():
		_station_keys[rec.id] = key
		_attach_workshop_visual(rec, node)


func _attach_workshop_visual(rec: Dictionary, node: Node3D) -> void:
	if _station_keys.has(rec.id):
		var size: Vector3 = Registry.BUILD_PIECES[rec.type].size
		StationEffects.new().setup(node, _station_keys[rec.id], Vector3.UP * size.y * 0.5)


func _emit_machine_noise() -> void:
	var w = GameState.workshop
	for pid: int in _station_keys:
		if build_engine.pieces.has(pid) and w.running(_station_keys[pid]):
			emit_noise(build_engine.pieces[pid].pos, 28.0)
			raid_loop.add_heat(0.18)


func deploy_collector_drone(drone_id: String) -> void:
	if _raid_ended or not GameState.session.can_use_field_items():
		return
	if not GameState.consume_drone(drone_id):
		EventBus.notification_pushed.emit("No carried %s in Backpack!" % GameState.get_drone_display_name(drone_id), "#fb7185")
		return
	if is_instance_valid(drone) and is_instance_valid(player):
		drone.deploy(drone_id, player.global_position)
		GameState.add_xp(30, "Tech")
		EventBus.notification_pushed.emit("Deployed %s!" % str(Registry.COLLECTOR_DRONES[drone_id]["name"]), "#22d3ee")


func _recompute_vehicle_cargo_bonus() -> void:
	var bonus: int = 0
	for v: Node3D in contraptions:
		if is_instance_valid(v) and not v.is_queued_for_deletion() and v.has_method("get_cargo_slot_bonus"):
			bonus += int(v.call("get_cargo_slot_bonus"))
	GameState.vehicle_cargo_bonus_slots = bonus
	EventBus.inventory_changed.emit()


func spawn_contraption_from_blueprint(bp: Dictionary, spawn_pos: Vector3) -> Node3D:
	if _raid_ended or not GameState.session.is_run_current(_run_id):
		return null
	var parts: Variant = bp.get("pieces")
	if not bp.get("is_vehicle", false) or not parts is Array or parts.is_empty():
		return null
	for part: Variant in parts:
		if not part is Dictionary or not Registry.BUILD_PIECES.has(part.get("type", "")):
			EventBus.notification_pushed.emit("Unknown vehicle part. Check your blueprint.", "#fb7185")
			return null
	var specs := ContraptionEngine.compute_rig_specs(parts)
	if not specs.has_seat or (specs.wheel_count == 0 and not specs.is_aerial):
		EventBus.notification_pushed.emit("A vehicle needs a driver seat and wheels or lift.", "#fb7185")
		return null
	var bill: Dictionary = BlueprintEngine.compute_blueprint_meta(bp).total_cost
	if not GameState.consume_materials(bill):
		var missing: Dictionary = GameState.plan_material_consumption(bill).missing
		EventBus.notification_pushed.emit("Missing parts: " + UiTheme.format_mats(missing), "#fb7185")
		return null
	var c: CharacterBody3D = CONTRAPTION_SCENE.instantiate()
	c.paid_materials = bill
	var gy: float = BiomeKits.get_terrain_height(spawn_pos.x, spawn_pos.z)
	c.position = Vector3(spawn_pos.x, maxf(spawn_pos.y, gy + 0.8), spawn_pos.z)
	add_child(c)
	c.build_from_blueprint(bp, contraptions.size() + 1)
	c.weapon_fired.connect(_on_contraption_fire)
	c.drill_requested.connect(_on_contraption_drill)
	c.ram_impact.connect(_on_contraption_ram)
	c.destroyed.connect(_on_contraption_destroyed)
	contraptions.append(c)
	_recompute_vehicle_cargo_bonus()
	if c.has_method("get_cargo_slot_bonus") and int(c.call("get_cargo_slot_bonus")) > 0:
		EventBus.notification_pushed.emit("Cargo pod: %d vehicle storage cells" % int(c.call("get_cargo_slot_bonus")), "#38bdf8")
	return c


func recall_contraption(v: Node3D) -> void:
	if _raid_ended or not GameState.session.is_run_current(_run_id):
		return
	if not is_instance_valid(v) or not contraptions.has(v) or v.is_queued_for_deletion():
		return
	if not v.cargo_storage.is_empty():
		var projected := GameState.raid_bag.duplicate()
		for key: String in v.cargo_storage:
			projected[key] = int(projected.get(key,0)) + int(v.cargo_storage[key])
		if not GameState.kit.can_fit("raid_bag",projected):
			EventBus.notification_pushed.emit("Free backpack space to recover cargo before recall.", "#fbbf24")
			return
	var refund := ContraptionEngine.recall_refund(v.paid_materials)
	var slots := GameState.material_pouch.size()
	for mk: String in refund:
		if not GameState.material_pouch.has(mk):
			slots += 1
	if slots > GameState.get_material_pouch_capacity():
		EventBus.notification_pushed.emit("Free %d material slots before recall." % (slots - GameState.get_material_pouch_capacity()), "#fbbf24")
		return
	# Remove ownership before dismount or inventory signals can re-enter recall.
	contraptions.erase(v)
	var vname: String = str(v.get("blueprint_name"))
	if is_instance_valid(player) and player.mounted_contraption == v:
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.5, 0.0)
		EventBus.contraption_dismounted.emit(int(v.get("contraption_id")))
	if v.has_method("return_cargo_to_player"):
		v.call("return_cargo_to_player", false)
	for mk: String in refund:
		GameState.material_pouch[mk] = int(GameState.material_pouch.get(mk, 0)) + int(refund[mk])
	v.queue_free()
	_recompute_vehicle_cargo_bonus()
	AudioManager.play_sfx("garage_action")
	EventBus.notification_pushed.emit("Recalled %s · Recovered: %s" % [vname, UiTheme.format_mats(refund)], "#38bdf8")


func _on_contraption_destroyed(v: Node3D) -> void:
	if not is_instance_valid(v):
		return
	var vname: String = str(v.get("blueprint_name"))
	if is_instance_valid(player) and player.mounted_contraption == v:
		v.mounted = false
		player.mounted_contraption = null
		player.global_position = v.global_position + Vector3(2.8, 0.8, 0.0)
		EventBus.contraption_dismounted.emit(int(v.get("contraption_id")))
	if v.has_method("return_cargo_to_player"):
		v.call("return_cargo_to_player", false)
	if not v.cargo_storage.is_empty():
		var contents: Array[Dictionary] = []
		for key: String in v.cargo_storage:
			contents.append({"name":key,"qty":v.cargo_storage[key],"revealed":true,"returned":true})
		var wreck := _spawn_loot_satchel(v.global_position,"dropped",1,contents)
		wreck.title = "Vehicle cargo"
		wreck.label = "[E] Recover vehicle cargo"
	vfx_pool.spawn_burst(v.global_position + Vector3(0.0, 1.0, 0.0), Color("#f97316"), 22, 12.0)
	AudioManager.play_sfx_3d("barrel_explosion", v.global_position)
	contraptions.erase(v)
	v.queue_free()
	_recompute_vehicle_cargo_bonus()
	EventBus.notification_pushed.emit("%s destroyed! Auto-dismounted safely." % vname, "#fb7185")


func _on_contraption_fire(origin: Vector3, dir: Vector3, dmg: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 125.0)
	var hit: Dictionary = space.intersect_ray(q)
	var end_pos: Vector3 = hit["position"] if not hit.is_empty() else (origin + dir * 125.0)
	vfx_pool.spawn_tracer(origin, end_pos, Color("#22d3ee"), 0.10)
	if not hit.is_empty():
		vfx_pool.spawn_burst(end_pos, Color("#22d3ee"), 8, 6.0)
		var col: Object = hit["collider"]
		if col is Node:
			if col.has_method("apply_hit"):
				col.call("apply_hit", dmg, "Shock", false, {})
			elif col.is_in_group("salvage_prop"):
				var sidx: int = int(col.get_meta("salvage_idx", -1))
				if sidx >= 0 and sidx < salvage_props.size():
					_hit_salvage_prop(salvage_props[sidx], dmg)
			elif col.is_in_group("explosive_barrel"):
				var bidx: int = int(col.get_meta("barrel_idx", -1))
				if bidx >= 0 and bidx < barrels.size():
					_detonate_barrel(barrels[bidx])


func _on_contraption_drill(world_pos: Vector3) -> void:
	vfx_pool.spawn_burst(world_pos, Color("#f59e0b"), 8, 5.5)
	for rn: Dictionary in resource_nodes:
		if bool(rn.get("alive", false)) and (rn["pos"] as Vector3).distance_to(world_pos) <= 5.8:
			_hit_resource_node(rn, {})
			break
	for sp: Dictionary in salvage_props:
		if bool(sp.get("alive", false)) and (sp["pos"] as Vector3).distance_to(world_pos) <= 5.5:
			_hit_salvage_prop(sp, 45.0)
			break
	for e: CharacterBody3D in enemies:
		if is_instance_valid(e) and e.alive and e.global_position.distance_to(world_pos) <= 4.5:
			e.apply_hit(42.0, "Kinetic", false, {})


func _on_contraption_ram(world_pos: Vector3, speed: float, ram_mult: float) -> void:
	var dmg: float = speed * 4.5 * ram_mult
	var hit_any: bool = false
	for e: CharacterBody3D in enemies:
		if is_instance_valid(e) and e.alive and e.global_position.distance_to(world_pos) <= 4.0:
			var eid: int = e.get_instance_id()
			if _ram_hit_cds.has(eid):
				continue
			_ram_hit_cds[eid] = 0.45
			e.apply_hit(dmg, "Kinetic", false, {})
			e.stun_timer = maxf(e.stun_timer, 1.0)
			hit_any = true
	for sp: Dictionary in salvage_props:
		if bool(sp.get("alive", false)) and (sp["pos"] as Vector3).distance_to(world_pos) <= 4.0:
			_hit_salvage_prop(sp, dmg)
			hit_any = true
	for b: Dictionary in barrels:
		if bool(b.get("alive", false)) and (b["pos"] as Vector3).distance_to(world_pos) <= 4.2:
			_detonate_barrel(b)
			hit_any = true
	if hit_any:
		AudioManager.play_sfx_3d("contraption_ram", world_pos)
		vfx_pool.spawn_burst(world_pos, Color("#f59e0b"), 14, 9.0)


func request_abandon_raid() -> void:
	finish_raid_with_reason("ABANDONED")


func _finish_raid(extracted: bool) -> void:
	finish_raid_with_reason("EXTRACTED" if extracted else "KIA")


func finish_raid_with_reason(reason: String) -> void:
	if _raid_ended:
		return
	# Lock session outcome atomically BEFORE any signal or snapshot
	if not _is_direct_preview:
		if not GameState.session.request_outcome(_run_id, reason):
			return
	_raid_ended = true

	# Stop player & vehicle controls and cancel any active medical channel immediately
	if is_instance_valid(player):
		if player.has_method("cancel_med_channel"):
			player.call("cancel_med_channel", true)
		if is_instance_valid(player.mounted_contraption):
			player.mounted_contraption.mounted = false
			player.mounted_contraption = null
		player.velocity = Vector3.ZERO

	# Reconcile deployed vehicle Cargo Pod contents into Raid Bag before extraction snapshot
	if reason == "EXTRACTED":
		for cv: Node3D in contraptions:
			if is_instance_valid(cv) and cv.has_method("return_cargo_to_player"):
				cv.call("return_cargo_to_player", false)

	var summary: Dictionary = GameState.resolve_raid_outcome(reason, {
		"exit_type": raid_loop.extract_type if reason == "EXTRACTED" else "Perimeter",
	})

	if _is_direct_preview:
		if reason == "EXTRACTED":
			EventBus.raid_extracted.emit(summary)
		else:
			EventBus.raid_failed.emit(summary)
		return

	# Persist settled payload explicitly (bypassing departure checkpoint selector)
	var settled_payload: Dictionary = GameState.serialize()
	GameState.session.record_settlement_result(summary, settled_payload)
	var saved: bool = SaveManager.save_game(settled_payload)
	if not saved:
		GameState.session.mark_save_failed(SaveManager.last_error)
		var main_node: Node = get_tree().current_scene
		if is_instance_valid(main_node) and main_node.has_method("show_settlement_save_retry"):
			main_node.call("show_settlement_save_retry", summary, SaveManager.last_error)
		return

	GameState.session.confirm_saved(summary)
	if reason == "EXTRACTED":
		EventBus.raid_extracted.emit(summary)
	else:
		EventBus.raid_failed.emit(summary)
