class_name BuildingEngine
extends RefCounted
## Structural base-building engine: 4m snap grid, 7 theme tiers, BFS support stability (MAX_SUPPORT_HOPS=3),
## cascade collapse detection, and zipline range validation.

var pieces: Dictionary = {} # piece_id -> Dictionary
var _next_id: int = 1


func clear() -> void:
	pieces.clear()
	_next_id = 1


static func snap_position(world_pos: Vector3) -> Vector3:
	var g: float = Registry.GRID_SIZE
	return Vector3(
		roundf(world_pos.x / g) * g,
		maxf(0.0, roundf(world_pos.y / 3.2) * 3.2),
		roundf(world_pos.z / g) * g
	)


func place_piece(piece_type: String, world_pos: Vector3, rot_deg: int = 0, theme: String = "Timber", grounded: bool = false) -> Dictionary:
	if not Registry.BUILD_PIECES.has(piece_type):
		return {}
	var spec: Dictionary = Registry.BUILD_PIECES[piece_type]
	var theme_spec: Dictionary = Registry.get_build_theme(theme)
	var max_hp: float = float(spec["hp"]) * float(theme_spec["hp_mult"])
	var pid: int = _next_id
	_next_id += 1
	var rec: Dictionary = {
		"id": pid,
		"type": piece_type,
		"pos": world_pos,
		"rot": rot_deg % 360,
		"theme": theme,
		"hp": max_hp,
		"max_hp": max_hp,
		"stability": 100,
		"hops": 0,
		"powered": false,
		"grounded": grounded,
		"out_of_combat_t": 6.0,
	}
	pieces[pid] = rec
	recompute_stability()
	return rec


func damage_piece(piece_id: int, amount: float) -> Array[int]:
	if not pieces.has(piece_id) or amount <= 0.0:
		return []
	var rec: Dictionary = pieces[piece_id]
	var theme_spec: Dictionary = Registry.get_build_theme(str(rec.get("theme", "Timber")))
	var resist: float = float(theme_spec.get("resist", 0.0))
	rec["out_of_combat_t"] = 0.0
	rec["hp"] = maxf(0.0, float(rec["hp"]) - amount * (1.0 - resist))
	if float(rec["hp"]) <= 0.0:
		return dismantle_piece(piece_id)
	return []


func tick_self_repair(delta: float) -> int:
	var repaired_count: int = 0
	for pid: int in pieces.keys():
		var rec: Dictionary = pieces[pid]
		var ooc: float = float(rec.get("out_of_combat_t", 6.0)) + delta
		rec["out_of_combat_t"] = ooc
		var theme_spec: Dictionary = Registry.get_build_theme(str(rec.get("theme", "Timber")))
		var rate: float = float(theme_spec.get("self_repair", 0.0))
		if rate > 0.0 and ooc >= 6.0 and float(rec["hp"]) < float(rec["max_hp"]):
			rec["hp"] = minf(float(rec["max_hp"]), float(rec["hp"]) + rate * delta)
			repaired_count += 1
	return repaired_count


func upgrade_piece(piece_id: int) -> Dictionary:
	if not pieces.has(piece_id):
		return {}
	var rec: Dictionary = pieces[piece_id]
	var next_t: Dictionary = Registry.get_next_build_theme(str(rec["theme"]))
	if next_t.is_empty():
		return {}
	var spec: Dictionary = Registry.BUILD_PIECES[str(rec["type"])]
	rec["theme"] = str(next_t["id"])
	rec["max_hp"] = float(spec["hp"]) * float(next_t["hp_mult"])
	rec["hp"] = rec["max_hp"]
	return rec


func dismantle_piece(piece_id: int) -> Array[int]:
	if not pieces.has(piece_id):
		return []
	pieces.erase(piece_id)
	return recompute_stability()


func recompute_stability() -> Array[int]:
	# BFS from ground-anchored pieces (y <= ANCHOR_GROUND_Y or terrain-grounded)
	var hops: Dictionary = {}
	var queue: Array[int] = []

	for pid: int in pieces.keys():
		var p: Dictionary = pieces[pid]
		var pos: Vector3 = p["pos"]
		if pos.y <= Registry.ANCHOR_GROUND_Y + 0.5 or bool(p.get("grounded", false)):
			hops[pid] = 0
			queue.append(pid)

	var head: int = 0
	while head < queue.size():
		var cur_id: int = queue[head]
		head += 1
		var cur_hop: int = int(hops[cur_id])
		if cur_hop >= Registry.MAX_SUPPORT_HOPS:
			continue
		var cur_pos: Vector3 = pieces[cur_id]["pos"]
		for other_id: int in pieces.keys():
			if hops.has(other_id):
				continue
			var other_pos: Vector3 = pieces[other_id]["pos"]
			if cur_pos.distance_to(other_pos) <= Registry.GRID_SIZE * 1.45:
				hops[other_id] = cur_hop + 1
				queue.append(other_id)

	var collapsed: Array[int] = []
	for pid: int in pieces.keys():
		var h: int = int(hops.get(pid, Registry.MAX_SUPPORT_HOPS + 1))
		if h > Registry.MAX_SUPPORT_HOPS:
			collapsed.append(pid)
		else:
			pieces[pid]["hops"] = h
			pieces[pid]["stability"] = Registry.STABILITY_BY_HOP[clampi(h, 0, 4)]

	for cid: int in collapsed:
		pieces.erase(cid)
	return collapsed


static func can_link_zipline(pos_a: Vector3, pos_b: Vector3) -> bool:
	var d: float = pos_a.distance_to(pos_b)
	return d >= 4.0 and d <= Registry.ZIP_MAX_DIST
