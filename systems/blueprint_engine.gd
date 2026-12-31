class_name BlueprintEngine
extends RefCounted
## Capture connected player-built clusters, rotate/validate stamps, and encode/decode Share Codes.

const SHARE_PREFIX: String = "RB-BP1:"
const MAX_PIECES := 128

static func normalize_offset(raw: Variant) -> Variant:
	if raw is Vector3:
		return [raw.x, raw.y, raw.z]
	if raw is Array and raw.size() >= 3 and _number(raw[0]) and _number(raw[1]) and _number(raw[2]):
		return [float(raw[0]), float(raw[1]), float(raw[2])]
	if raw is String:
		var text: String = raw.strip_edges().trim_prefix("(").trim_suffix(")")
		var values: PackedStringArray = text.split(",")
		if values.size() >= 3:
			var parsed: Array[float] = []
			for value in values.slice(0, 3):
				if not String(value).strip_edges().is_valid_float():
					return null
				parsed.append(float(String(value).strip_edges()))
			return parsed
	return null


static func validate_vehicle_blueprint(blueprint: Dictionary) -> String:
	if not bool(blueprint.get("is_vehicle", false)) or not blueprint.get("pieces") is Array:
		return "Not a vehicle blueprint."
	var chassis := 0
	var seats := 0
	var wheels := 0
	var lift := 0
	var offsets := {}
	for piece: Variant in blueprint.pieces:
		if not piece is Dictionary:
			return "Vehicle part entry is invalid."
		var ptype := str(piece.get("type", ""))
		if not Registry.BUILD_PIECES.has(ptype):
			return "Unknown vehicle part: %s." % ptype
		var spec: Dictionary = Registry.BUILD_PIECES[ptype]
		if spec.cat != "Vehicle" and ptype not in ["solar_panel", "shield_gen"]:
			return "Part %s cannot be mounted to a vehicle." % ptype
		var offset = normalize_offset(piece.get("offset", Vector3.ZERO))
		if offset == null:
			return "Vehicle part %s has invalid coordinates." % ptype
		var key := "%0.2f,%0.2f,%0.2f" % [offset[0], offset[1], offset[2]]
		if offsets.has(key):
			return "Vehicle parts overlap at %s." % key
		offsets[key] = true
		if absf(float(offset[0])) > 20.0 or absf(float(offset[1])) > 12.0 or absf(float(offset[2])) > 20.0:
			return "Vehicle part %s is outside the mounting envelope." % ptype
		match ptype:
			"dynamic_chassis": chassis += 1
			"driver_seat": seats += 1
			"power_wheel": wheels += 1
			"lift_balloon", "glider_wing": lift += 1
	if chassis != 1:
		return "A vehicle needs exactly one dynamic chassis."
	if seats != 1:
		return "A vehicle needs exactly one driver seat."
	if wheels == 0 and lift == 0:
		return "A vehicle needs wheels or lift."
	return ""
const MAX_CODE_LENGTH := 65536


static func capture_cluster(pieces: Dictionary, anchor_pos: Vector3, bp_name: String, all_selected := false) -> Dictionary:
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

	# Include nearby devices as well as structural contacts.
	var visited: Dictionary = {seed_id: true}
	var queue: Array[int] = [seed_id]
	var cluster_ids: Array[int] = [seed_id]
	var head: int = 0
	while head < queue.size() and cluster_ids.size() < MAX_PIECES:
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
				if cluster_ids.size() >= MAX_PIECES:
					break

	if all_selected: cluster_ids.assign(pieces.keys().slice(0,MAX_PIECES))
	var seed_pos: Vector3 = pieces[seed_id]["pos"]
	var min_y: float = seed_pos.y
	for cid: int in cluster_ids:
		min_y = minf(min_y, (pieces[cid]["pos"] as Vector3).y)
	var ref_origin: Vector3 = Vector3(seed_pos.x, min_y, seed_pos.z)

	for cid: int in cluster_ids:
		var p: Dictionary = pieces[cid]
		var off: Vector3 = (p["pos"] as Vector3) - ref_origin
		var wire: int = p.get("wire_to", -1)
		if wire >= 0:
			wire = cluster_ids.find(wire)
			if wire == -1:
				wire = -2 # Never silently reconnect to a different external circuit.
		var captured := {
			"type": str(p["type"]),
			"offset": [snappedf(off.x, 0.01), snappedf(off.y, 0.01), snappedf(off.z, 0.01)],
			"rot": int(p.get("rot", 0)),
			"theme": str(p.get("theme", "Timber")),
			"wire_index": wire,
			"enabled": bool(p.get("enabled", true)),
		}
		if p.has("priority"):
			captured.priority = int(p.priority)
		rel_pieces.append(captured)

	return {
		"id": "custom_%d" % Time.get_ticks_msec(),
		"name": bp_name,
		"category": "Custom",
		"pieces": rel_pieces,
	}


static func available_bill(entry: Dictionary,used: Dictionary) -> Dictionary:
	if entry.get("type")=="turret" and int(used.get("Tactical Turret Kit",0))<GameState.get_total_item_count("Tactical Turret Kit"):
		return {"Tactical Turret Kit":1}
	return BuildingEngine.bill(str(entry.get("type","")),str(entry.get("theme","Timber")))

static func action_cost(bp: Dictionary) -> Dictionary:
	if bp.get("is_vehicle",false): return compute_blueprint_meta(bp).total_cost
	var total: Dictionary={}
	for entry in bp.get("pieces",[]):
		var cost:=available_bill(entry,total)
		for k in cost: total[k]=int(total.get(k,0))+int(cost[k])
	return total

static func _add_cost(total: Dictionary, entry: Dictionary) -> void:
	var bill := BuildingEngine.bill(str(entry.get("type", "")), str(entry.get("theme", "Timber")))
	for mat: String in bill:
		total[mat] = int(total.get(mat, 0)) + int(bill[mat])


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
		_add_cost(total_cost, entry)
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
	var reason := ""
	for entry: Variant in transformed_pieces:
		if not (entry is Dictionary):
			reason = "Invalid blueprint entry"
			break
		var ptype: String = str(entry.get("type", ""))
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		_add_cost(total_cost, entry)
		if not is_hub and spec.get("cat", "") in ["Decor", "Storage"] and ptype not in BuildingEngine.LIGHTS and ptype != "loot_crate_storage":
			reason = "Citadel pieces only"
		if entry.has("id"):
			reason = "Blueprint cannot reuse a piece ID"
	var scratch := BuildingEngine.new()
	scratch.pieces = existing_pieces
	var candidate := scratch.stage(transformed_pieces) if reason.is_empty() else {}
	var overlap_count := int(candidate.get("overlap_count", 0))

	var missing_mats: Dictionary = {}
	for mk: String in total_cost.keys():
		var need: int = int(total_cost[mk])
		var have: int = int(inventory.get(mk, 0))
		if have < need:
			missing_mats[mk] = need - have

	var can_afford: bool = missing_mats.is_empty()
	if reason.is_empty():
		reason = candidate.error
	if reason.is_empty() and not can_afford:
		reason = "Insufficient materials"
	var result := {
		"can_place": reason.is_empty(),
		"can_afford": can_afford,
		"has_overlap": overlap_count > 0,
		"overlap_count": overlap_count,
		"total_cost": total_cost,
		"missing_mats": missing_mats,
		"is_hub": is_hub,
		"reason": reason,
	}
	if reason.is_empty():
		result.stage = candidate
	return result


static func compute_rotated_stamp(blueprint: Dictionary, origin: Vector3, rot_deg: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not origin.is_finite() or rot_deg % 90 != 0:
		return out
	var clean := _sanitize(blueprint)
	for entry: Dictionary in clean.get("pieces", []):
		var off := Vector3(entry.offset[0], entry.offset[1], entry.offset[2])
		# Use exact quarter turns (positive Godot yaw moves +X toward -Z).
		match posmod(rot_deg, 360):
			90: off = Vector3(off.z, off.y, -off.x)
			180: off = Vector3(-off.x, off.y, -off.z)
			270: off = Vector3(-off.z, off.y, off.x)
		entry.erase("offset")
		entry.pos = origin + off
		entry.rot = posmod(entry.rot + rot_deg, 360)
		out.append(entry)
	return out


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and absf(float(value)) <= 100000.0


static func _integer(value: Variant) -> bool:
	return _number(value) and float(value) == floorf(float(value))


static func _sanitize(blueprint: Dictionary) -> Dictionary:
	if not blueprint.get("pieces") is Array or blueprint.pieces.is_empty() or blueprint.pieces.size() > MAX_PIECES:
		return {}
	if not blueprint.get("is_vehicle", false) is bool or not blueprint.get("name", "") is String or not blueprint.get("category", "") is String:
		return {}
	var clean_pieces: Array[Dictionary] = []
	for p: Variant in blueprint.pieces:
		if not p is Dictionary or not p.get("type") is String or not Registry.BUILD_PIECES.has(p.type):
			return {}
		var theme := str(p.get("theme", "Timber"))
		if Registry.get_build_theme(theme).id != theme:
			return {}
		var raw: Variant = p.get("offset", Vector3.ZERO)
		if raw is Vector3:
			raw = [raw.x, raw.y, raw.z]
		if not raw is Array or raw.size() != 3 or not _number(raw[0]) or not _number(raw[1]) or not _number(raw[2]):
			return {}
		if not _integer(p.get("rot", 0)) or int(p.get("rot", 0)) % 90 != 0:
			return {}
		if not _integer(p.get("wire_index", -1)) or not p.get("enabled", true) is bool:
			return {}
		var wire := int(p.get("wire_index", -1))
		if wire < -2 or wire >= blueprint.pieces.size() or wire == clean_pieces.size():
			return {}
		var clean := {
			"type":p.type, "offset":[float(raw[0]), float(raw[1]), float(raw[2])],
			"rot":posmod(int(p.get("rot", 0)), 360), "theme":theme,
			"wire_index":wire, "enabled":p.get("enabled", true),
		}
		if p.has("priority"):
			if not _integer(p.priority) or int(p.priority) not in [0, 1, 2, 3]:
				return {}
			clean.priority = int(p.priority)
		clean_pieces.append(clean)
	return {
		"name": str(blueprint.get("name", "Shared Blueprint")).left(96),
		"category": str(blueprint.get("category", "Custom")).left(48),
		"is_vehicle": bool(blueprint.get("is_vehicle", false)),
		"pieces": clean_pieces,
	}


static func encode_share_code(blueprint: Dictionary) -> String:
	var payload := _sanitize(blueprint)
	if payload.is_empty():
		return ""
	var raw_bytes: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	return SHARE_PREFIX + Marshalls.raw_to_base64(raw_bytes)


static func decode_share_code(code: String) -> Dictionary:
	var trimmed: String = code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX) or trimmed.length() > MAX_CODE_LENGTH:
		return {}
	var b64: String = trimmed.substr(SHARE_PREFIX.length())
	if b64.is_empty() or b64.length() % 4 != 0:
		return {}
	for c: String in b64.trim_suffix("=").trim_suffix("="):
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+/".contains(c):
			return {}
	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(b64)
	var json_str := raw_bytes.get_string_from_utf8()
	if json_str.to_utf8_buffer() != raw_bytes:
		return {}
	var parsed: Variant = JSON.parse_string(json_str)
	if parsed is Dictionary:
		return _sanitize(parsed)
	return {}
