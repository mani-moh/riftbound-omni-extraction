class_name BossBehaviors
extends RefCounted
## Multi-phase Apex Boss attack pattern & telegraphed hazard generator for all 12 sector bosses.
## Hard-capped at Registry.MAX_BOSS_HAZARDS (28) active hazards.


static func get_phase(hp: float, max_hp: float) -> int:
	if max_hp <= 0.0:
		return 3
	var r: float = hp / max_hp
	if r <= 0.33:
		return 3
	elif r <= 0.66:
		return 2
	return 1


static func generate_attack_hazards(attack_id: String, boss_pos: Vector3, player_pos: Vector3, phase: int, current_count: int) -> Array[Dictionary]:
	var hazards: Array[Dictionary] = []
	var budget: int = maxi(0, Registry.MAX_BOSS_HAZARDS - current_count)
	if budget <= 0:
		return hazards
	var count: int = mini(budget, 2 + phase * 2)
	var dir: Vector3 = (player_pos - boss_pos)
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()

	match attack_id:
		"mortar_salvo", "lava_meteors", "starfall_volley", "boulder_slam":
			for i: int in range(count):
				var angle: float = float(i) * (TAU / float(maxi(1, count)))
				var r: float = 0.0 if i == 0 else 4.0 + float(i % 3) * 4.5
				var target: Vector3 = player_pos + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
				hazards.append({"shape": "ring", "pos": target, "radius": 3.4, "telegraph": 1.15, "dmg": 28.0 + phase * 6.0, "attack": attack_id})
		"cyber_laser_sweep", "solar_beams", "flame_breath_cone", "ramming_charge":
			for i: int in range(mini(budget, phase + 1)):
				var spread_ang: float = (float(i) - float(phase) * 0.5) * 0.35
				var lane_dir: Vector3 = dir.rotated(Vector3.UP, spread_ang)
				var mid: Vector3 = boss_pos + lane_dir * 14.0
				hazards.append({"shape": "lane", "pos": mid, "dir": lane_dir, "radius": 2.8, "length": 28.0, "telegraph": 1.0, "dmg": 32.0 + phase * 7.0, "attack": attack_id})
		"emp_pulse_ring", "cryo_spike_ring", "rift_sky_pulse", "steam_vent_blast":
			hazards.append({"shape": "ring", "pos": boss_pos, "radius": 10.0 + phase * 3.5, "telegraph": 1.25, "dmg": 34.0 + phase * 8.0, "attack": attack_id})
		"gravity_vortex", "blizzard_spiral", "sandstorm_blind":
			hazards.append({"shape": "vortex", "pos": player_pos, "radius": 7.5 + phase * 1.5, "telegraph": 1.0, "dmg": 22.0 + phase * 5.0, "pull": 9.0, "attack": attack_id})
		"hydro_geysers", "toxic_spore_pools":
			for i: int in range(count):
				var off: Vector3 = Vector3(cos(float(i) * 1.7) * 8.0, 0.0, sin(float(i) * 1.7) * 8.0)
				hazards.append({"shape": "pool", "pos": player_pos + off, "radius": 3.8, "telegraph": 0.9, "dmg": 18.0 + phase * 4.0, "duration": 4.5, "attack": attack_id})
		"stalker_summon":
			hazards.append({"shape":"summon","pos":boss_pos-dir*8.0,"radius":2.0,"telegraph":1.5,"dmg":0.0,"attack":attack_id})
		_:
			# Burst, thorn, torpedo, flak and saw volleys.
			for i: int in range(count):
				var ang: float = (float(i) - float(count) * 0.5) * 0.25
				var pdir: Vector3 = dir.rotated(Vector3.UP, ang)
				hazards.append({"shape": "projectile", "pos": boss_pos + Vector3.UP*1.35, "vel": Vector3(pdir.x,clampf((player_pos.y-boss_pos.y)/maxf(1.0,player_pos.distance_to(boss_pos)),-0.6,0.6),pdir.z).normalized() * (22.0 + phase * 4.0), "radius": 1.6, "telegraph": 0.35, "dmg": 24.0 + phase * 5.0, "attack": attack_id})
	return hazards


static func inside(h: Dictionary, point: Vector3) -> bool:
	var offset: Vector3 = point-h.pos
	offset.y = 0.0
	var radius: float = h.get("radius",3.2)
	if h.get("shape") == "lane":
		var axis: Vector3 = h.dir
		return absf(offset.dot(axis)) <= h.length*0.5 and absf(offset.dot(axis.cross(Vector3.UP))) <= radius
	return offset.length_squared() <= radius*radius
