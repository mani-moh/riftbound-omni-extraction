class_name BlueprintEngine
extends RefCounted
## Capture connected player-built clusters, rotate/validate stamps, and encode/decode Share Codes.

const SHARE_PREFIX: String = "RB-BP1:"


static func capture_cluster(pieces: Dictionary, anchor_pos: Vector3, bp_name: String) -> Dictionary:
	var rel_pieces: Array[Dictionary] = []
	if pieces.is_empty():
		return {
			"id": "custom_%d" % Time.get_ticks_msec(),
			"name": bp_name,
			"category": "Custom",
			"pieces": rel_pieces,
		}

	# Find the nearest placed piece to anchor_pos
	var seed_id: int = -1
	var best_d: float = 24.0
	for pid: int in pieces.keys():
		var p: Dictionary = pieces[pid]
		var pos: Vector3 = p["pos"]
		var d: float = pos.distance_to(anchor_pos)
		if d < best_d:
			best_d = d
			seed_id = pid

	if seed_id < 0:
		return {
			"id": "custom_%d" % Time.get_ticks_msec(),
			"name": bp_name,
			"category": "Custom",
			"pieces": rel_pieces,
		}

	# BFS-connected structural cluster (up to 40 pieces, 6.0m adjacency)
	var visited: Dictionary = {seed_id: true}
	var queue: Array[int] = [seed_id]
	var cluster_ids: Array[int] = [seed_id]
	var head: int = 0
	while head < queue.size() and cluster_ids.size() < 40:
		var cur_id: int = queue[head]
		head += 1
		var cur_pos: Vector3 = pieces[cur_id]["pos"]
		for other_id: int in pieces.keys():
			if visited.has(other_id):
				continue
			var other_pos: Vector3 = pieces[other_id]["pos"]
			if cur_pos.distance_to(other_pos) <= 6.0:
				visited[other_id] = true
				queue.append(other_id)
				cluster_ids.append(other_id)
				if cluster_ids.size() >= 40:
					break

	var seed_pos: Vector3 = pieces[seed_id]["pos"]
	var min_y: float = seed_pos.y
	for cid: int in cluster_ids:
		min_y = minf(min_y, (pieces[cid]["pos"] as Vector3).y)
	var ref_origin: Vector3 = Vector3(seed_pos.x, min_y, seed_pos.z)

	for cid: int in cluster_ids:
		var p: Dictionary = pieces[cid]
		var off: Vector3 = (p["pos"] as Vector3) - ref_origin
		rel_pieces.append({
			"type": str(p["type"]),
			"offset": [snappedf(off.x, 0.01), snappedf(off.y, 0.01), snappedf(off.z, 0.01)],
			"rot": int(p.get("rot", 0)),
			"theme": str(p.get("theme", "Timber")),
		})

	return {
		"id": "custom_%d" % Time.get_ticks_msec(),
		"name": bp_name,
		"category": "Custom",
		"pieces": rel_pieces,
	}


static func compute_blueprint_meta(blueprint: Dictionary) -> Dictionary:
	var total_cost: Dictionary = {}
	var pieces_arr: Array = blueprint.get("pieces", [])
	var count: int = 0
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF

	for entry: Variant in pieces_arr:
		if not (entry is Dictionary):
			continue
		count += 1
		var ptype: String = str(entry.get("type", "foundation"))
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		var mats: Dictionary = spec.get("mats", {})
		for mk: String in mats.keys():
			var qty: int = int(mats[mk])
			if qty > 0:
				total_cost[mk] = int(total_cost.get(mk, 0)) + qty
		var off_raw: Variant = entry.get("offset", Vector3.ZERO)
		var off: Vector3 = Vector3.ZERO
		if off_raw is Vector3:
			off = off_raw
		elif off_raw is Array and off_raw.size() >= 3:
			off = Vector3(float(off_raw[0]), float(off_raw[1]), float(off_raw[2]))
		var sz: Vector3 = spec.get("size", Vector3(2.0, 1.0, 2.0))
		var rot: int = ((int(entry.get("rot", 0)) % 360) + 360) % 360
		var hx: float = (sz.z if (rot == 90 or rot == 270) else sz.x) * 0.5
		var hz: float = (sz.x if (rot == 90 or rot == 270) else sz.z) * 0.5
		min_x = minf(min_x, off.x - hx)
		max_x = maxf(max_x, off.x + hx)
		min_z = minf(min_z, off.z - hz)
		max_z = maxf(max_z, off.z + hz)

	var fw: float = maxf(1.0, ceilf(max_x - min_x)) if count > 0 else 0.0
	var fd: float = maxf(1.0, ceilf(max_z - min_z)) if count > 0 else 0.0
	return {
		"piece_count": count,
		"footprint_w": fw,
		"footprint_d": fd,
		"total_cost": total_cost,
	}


static func validate_stamp(transformed_pieces: Array, existing_pieces: Dictionary, inventory: Dictionary, is_hub: bool) -> Dictionary:
	var total_cost: Dictionary = {}
	var overlap_count: int = 0
	for entry: Variant in transformed_pieces:
		if not (entry is Dictionary):
			continue
		var ptype: String = str(entry.get("type", "foundation"))
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		var mats: Dictionary = spec.get("mats", {})
		for mk: String in mats.keys():
			var qty: int = int(mats[mk])
			if qty > 0:
				total_cost[mk] = int(total_cost.get(mk, 0)) + qty
		var ppos: Vector3 = entry.get("pos", Vector3.ZERO)
		for pid: Variant in existing_pieces.keys():
			var ex: Variant = existing_pieces[pid]
			if ex is Dictionary and ex.has("pos"):
				if ppos.distance_to(ex["pos"] as Vector3) < 1.2:
					overlap_count += 1
					break

	var missing_mats: Dictionary = {}
	for mk: String in total_cost.keys():
		var need: int = int(total_cost[mk])
		var have: int = int(inventory.get(mk, 0))
		if have < need:
			missing_mats[mk] = need - have

	var can_afford: bool = missing_mats.is_empty()
	var can_place: bool = (not transformed_pieces.is_empty()) and can_afford and overlap_count == 0
	var reason: String = ""
	if transformed_pieces.is_empty():
		reason = "Empty blueprint"
	elif overlap_count > 0:
		reason = "Blocked: %d overlapping piece(s)" % overlap_count
	elif not can_afford:
		reason = "Insufficient materials"
	return {
		"can_place": can_place,
		"can_afford": can_afford,
		"has_overlap": overlap_count > 0,
		"overlap_count": overlap_count,
		"total_cost": total_cost,
		"missing_mats": missing_mats,
		"is_hub": is_hub,
		"reason": reason,
	}


static func compute_rotated_stamp(blueprint: Dictionary, origin: Vector3, rot_deg: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rad: float = deg_to_rad(float(rot_deg))
	var cos_r: float = cos(rad)
	var sin_r: float = sin(rad)
	for entry: Variant in blueprint.get("pieces", []):
		if not (entry is Dictionary):
			continue
		var off_raw: Variant = entry.get("offset", Vector3.ZERO)
		var off: Vector3 = Vector3.ZERO
		if off_raw is Vector3:
			off = off_raw
		elif off_raw is Array and off_raw.size() >= 3:
			off = Vector3(float(off_raw[0]), float(off_raw[1]), float(off_raw[2]))
		var rx: float = off.x * cos_r - off.z * sin_r
		var rz: float = off.x * sin_r + off.z * cos_r
		out.append({
			"type": str(entry.get("type", "foundation")),
			"pos": origin + Vector3(rx, off.y, rz),
			"rot": (int(entry.get("rot", 0)) + rot_deg) % 360,
			"theme": str(entry.get("theme", "Timber")),
		})
	return out


static func encode_share_code(blueprint: Dictionary) -> String:
	var clean_pieces: Array[Dictionary] = []
	for p: Variant in blueprint.get("pieces", []):
		if not (p is Dictionary):
			continue
		var off_raw: Variant = p.get("offset", [0, 0, 0])
		var off_arr: Array = [0.0, 0.0, 0.0]
		if off_raw is Vector3:
			off_arr = [snappedf(off_raw.x, 0.01), snappedf(off_raw.y, 0.01), snappedf(off_raw.z, 0.01)]
		elif off_raw is Array and off_raw.size() >= 3:
			off_arr = [float(off_raw[0]), float(off_raw[1]), float(off_raw[2])]
		clean_pieces.append({
			"type": str(p.get("type", "foundation")),
			"offset": off_arr,
			"rot": int(p.get("rot", 0)),
			"theme": str(p.get("theme", "Timber")),
		})
	var payload: Dictionary = {
		"name": str(blueprint.get("name", "Shared Blueprint")),
		"category": str(blueprint.get("category", "Custom")),
		"is_vehicle": bool(blueprint.get("is_vehicle", false)),
		"pieces": clean_pieces,
	}
	var raw_bytes: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	return SHARE_PREFIX + Marshalls.raw_to_base64(raw_bytes)


static func decode_share_code(code: String) -> Dictionary:
	var trimmed: String = code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX):
		return {}
	var b64: String = trimmed.substr(SHARE_PREFIX.length())
	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(b64)
	var json_str: String = raw_bytes.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_str)
	if parsed is Dictionary and parsed.get("pieces") is Array:
		return parsed
	return {}
