class_name BuildingEngine
extends RefCounted
## Structural base-building engine: 4m snap grid, 7 theme tiers, BFS support stability (MAX_SUPPORT_HOPS=3),
## cascade collapse detection, and zipline range validation.

var pieces: Dictionary = {} # piece_id -> Dictionary
var _next_id: int = 1

const BASES := ["foundation", "triangle_foundation"]
const DECKS := ["floor", "quarter_floor", "catwalk"]
const ROOFS := ["roof", "roof_corner", "sloped_roof", "glass_dome"]
const WALLS := ["wall", "half_wall", "doorway", "window", "partition", "fence", "railing"]
const POSTS := ["wall", "half_wall", "doorway", "window", "partition", "pillar", "beam"]
const DOORS := ["blast_door", "manual_door"]
const FLIGHTS := ["stairs", "ramp", "steps"]
const LIGHTS := ["wall_light", "ceiling_light"]
const EPS := 0.015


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


static func _themed(kind: String) -> bool:
	return Registry.BUILD_PIECES[kind].cat in ["Structure", "Access"]


static func bill(ptype: String, theme: String = "Timber") -> Dictionary:
	if not Registry.BUILD_PIECES.has(ptype):
		return {}
	var cost: Dictionary = Registry.BUILD_PIECES[ptype].mats.duplicate()
	if _themed(ptype):
		var extra: Dictionary = Registry.get_build_theme(theme).mats
		for mat: String in extra:
			cost[mat] = int(cost.get(mat, 0)) + int(extra[mat])
	return cost


static func _groundable(kind: String) -> bool:
	return kind not in DECKS and kind not in ROOFS and kind not in DOORS and kind not in LIGHTS and kind != "beam"


func place_piece(piece_type: String, world_pos: Vector3, rot_deg: int = 0, theme: String = "Timber", grounded: Variant = null) -> Dictionary:
	var entry := {"type":piece_type, "pos":world_pos, "rot":rot_deg, "theme":theme}
	if grounded != null:
		entry.grounded = grounded
	var preview := stage([entry])
	if not preview.ok:
		return {}
	# Keep references returned by earlier place_piece calls live.
	for old_id: int in pieces:
		if not preview.pieces[old_id].has("hops"):
			continue
		pieces[old_id].hops = preview.pieces[old_id].hops
		pieces[old_id].stability = preview.pieces[old_id].stability
	var pid: int = preview.ids[0]
	pieces[pid] = preview.pieces[pid]
	_next_id = preview.next_id
	return pieces[pid]


func _reject(reason: String, count: int = 0) -> Dictionary:
	return {"ok":false, "error":reason, "pieces":{}, "ids":[], "next_id":_next_id, "overlap_count":count}


func stage(entries: Array) -> Dictionary:
	if entries.is_empty():
		return _reject("Empty blueprint")
	var graph := pieces.duplicate(true)
	var cursor := _next_id
	for pid: int in graph:
		cursor = maxi(cursor, pid + 1)
	var reserved := {}
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.get("pos") is Vector3 or not entry.pos.is_finite():
			return _reject("Invalid position")
		if entry.has("id"):
			if not entry.id is int or entry.id <= 0 or graph.has(entry.id) or reserved.has(entry.id):
				return _reject("Invalid piece ID")
			reserved[entry.id] = true
	var ids: Array[int] = []
	var overlaps := 0
	for entry: Dictionary in entries:
		var kind := str(entry.get("type", ""))
		var spec: Dictionary = Registry.BUILD_PIECES.get(kind, {})
		if spec.is_empty() or spec.cat == "Vehicle":
			return _reject("Not a building piece: " + kind)
		var theme := str(entry.get("theme", "Timber"))
		if Registry.get_build_theme(theme).id != theme:
			return _reject("Unknown theme")
		if not _themed(kind):
			theme = "Timber"
		if not entry.get("rot", 0) is int or int(entry.get("rot", 0)) % 90 != 0:
			return _reject("Use quarter turns")
		if not entry.get("grounded", false) is bool or not entry.get("enabled", true) is bool:
			return _reject("Invalid piece flags")
		if not entry.get("priority", 2) is int or int(entry.get("priority", 2)) not in [0, 1, 2, 3]:
			return _reject("Invalid priority")
		if not entry.get("wire_index", -1) is int:
			return _reject("Invalid wire")
		var wire: int = entry.get("wire_index", -1)
		if wire < -2 or wire >= entries.size() or wire == ids.size():
			return _reject("Invalid wire target")
		while reserved.has(cursor):
			cursor += 1
		var pid: int = entry.get("id", cursor)
		cursor = maxi(cursor, pid + 1)
		var hp := float(spec.hp) * float(Registry.get_build_theme(theme).hp_mult)
		var pos: Vector3 = entry.pos
		var rec := {
			"id":pid, "type":kind, "pos":pos, "rot":posmod(int(entry.get("rot", 0)), 360),
			"theme":theme, "hp":hp, "max_hp":hp, "out_of_combat_t":6.0, "powered":false,
			"grounded":_groundable(kind) and bool(entry.get("grounded", absf(pos.y) <= EPS)),
			"enabled":entry.get("enabled", true),
		}
		if entry.has("priority"):
			rec.priority = entry.priority
		for other: Dictionary in graph.values():
			if _overlaps(rec, other):
				overlaps += 1
				break
		graph[pid] = rec
		ids.append(pid)
	if overlaps > 0:
		return _reject("Blocked: %d overlapping piece(s)" % overlaps, overlaps)
	# Resolve forward references only after every ID is known.
	for i: int in ids.size():
		var wire: int = entries[i].get("wire_index", -1)
		graph[ids[i]].wire_to = ids[wire] if wire >= 0 else wire
	var unsupported := _solve_support(graph)
	if not unsupported.is_empty():
		return _reject("Unsupported: " + str(graph[unsupported[0]].get("type", "piece")))
	return {"ok":true, "error":"", "pieces":graph, "ids":ids, "next_id":cursor, "overlap_count":0}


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
	if not pieces.has(piece_id) or not _themed(pieces[piece_id].type):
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


static func _size(rec: Dictionary) -> Vector3:
	var size: Vector3 = Registry.BUILD_PIECES[rec.type].size
	return Vector3(size.z, size.y, size.x) if _turned(rec) else size


static func _turned(rec: Dictionary) -> bool:
	return int(rec.get("rot", 0)) % 180 != 0


static func _forward(rot: int) -> Vector3:
	return [Vector3.FORWARD, Vector3.LEFT, Vector3.BACK, Vector3.RIGHT][floori(posmod(rot, 360) / 90.0)]


static func _contains(rec: Dictionary, point: Vector3) -> bool:
	var d: Vector3 = point - rec.pos
	var half := _size(rec) * 0.5
	if absf(d.x) > half.x + EPS or absf(d.z) > half.z + EPS:
		return false
	if rec.type == "triangle_foundation":
		var front := _forward(rec.get("rot", 0))
		return d.dot(front + front.cross(Vector3.UP)) <= EPS
	return true


static func _outside_diagonal(tri: Dictionary, other: Dictionary) -> bool:
	# The X/Z tests already ran; only the triangle's sloping edge remains.
	var front := _forward(tri.get("rot", 0))
	var normal := front + front.cross(Vector3.UP)
	var min_proj := normal.dot(other.pos - tri.pos)
	if other.type == "triangle_foundation" and posmod(int(tri.get("rot", 0)) - int(other.get("rot", 0)), 360) == 180:
		return min_proj >= -EPS
	var half := _size(other) * 0.5
	return min_proj >= half.x + half.z - EPS


static func _fits_frame(frame: Dictionary, door: Dictionary) -> bool:
	return frame.type == "doorway" and door.type in DOORS and _turned(frame) == _turned(door) and frame.pos.distance_to(door.pos) <= EPS


static func _trim_fits(trim: Dictionary, rec: Dictionary) -> bool:
	var d: Vector3 = (trim.pos - rec.pos).abs()
	var half := _size(rec) * 0.5
	if trim.type in DECKS and rec.type in POSTS + ["ladder"]:
		return absf(trim.pos.y + _size(trim).y - rec.pos.y - half.y * 2.0) <= EPS
	if trim.type == "pillar" and rec.type in WALLS + ["beam"]:
		return absf(d.z - half.z) <= EPS if _turned(rec) else absf(d.x - half.x) <= EPS
	if trim.type in WALLS + ["beam"] and rec.type in FLIGHTS:
		return absf(d.x - half.x) <= EPS if _turned(trim) else absf(d.z - half.z) <= EPS
	if trim.type == "beam" and rec.type in POSTS and rec.type != "beam":
		return absf(trim.pos.y + _size(trim).y - rec.pos.y - half.y * 2.0) <= EPS
	if trim.type == "rug" and rec.type != "rug" and not _themed(rec.type):
		return d.y <= EPS
	return false


static func _overlaps(a: Dictionary, b: Dictionary) -> bool:
	var delta: Vector3 = (a.pos - b.pos).abs()
	if not Registry.BUILD_PIECES.has(b.get("type", "")):
		return delta.length() < 1.2 # Legacy position-only obstacle.
	if delta.x > 5 or delta.z > 5 or delta.y > 4:
		return false
	var sa := _size(a)
	var sb := _size(b)
	if a.pos.y >= b.pos.y + sb.y - EPS or b.pos.y >= a.pos.y + sa.y - EPS:
		return false
	var penetration := (sa + sb) * 0.5 - delta
	if penetration.x <= EPS or penetration.z <= EPS:
		return false
	if a.type == "triangle_foundation" and _outside_diagonal(a, b):
		return false
	if b.type == "triangle_foundation" and _outside_diagonal(b, a):
		return false
	if _fits_frame(a, b) or _fits_frame(b, a):
		return false
	if a.type in WALLS and b.type in WALLS and _turned(a) != _turned(b):
		return penetration.x > 0.2 and penetration.z > 0.2
	return not (_trim_fits(a, b) or _trim_fits(b, a))


static func _light_fits(target: Dictionary, light: Dictionary) -> bool:
	var d: Vector3 = light.pos - target.pos
	var s := _size(target)
	var fixture := _size(light)
	if light.type == "ceiling_light":
		return (target.type in ROOFS or target.type in DECKS or target.type == "beam") and absf(d.y + fixture.y) <= EPS and _contains(target, light.pos)
	if target.type not in WALLS or _turned(target) != _turned(light) or d.y < 0 or d.y + fixture.y > s.y + EPS:
		return false
	var across := absf(d.z) if _turned(target) else absf(d.x)
	var depth := absf(d.x) if _turned(target) else absf(d.z)
	var face := (s.x + fixture.x if _turned(target) else s.z + fixture.z) * 0.5
	return across <= 1.5 + EPS and absf(depth - face) <= EPS


static func _landing(flight: Dictionary, deck_size: Vector3) -> Vector3:
	var front := _forward(flight.get("rot", 0))
	var size := _size(flight)
	return flight.pos + Vector3.UP * (size.y - deck_size.y) + front * (size + deck_size) * 0.5


static func _supports(a: Dictionary, b: Dictionary) -> bool:
	var delta: Vector3 = b.pos - a.pos
	if absf(delta.x) > 4.1 or absf(delta.z) > 4.1 or absf(delta.y) > 3.3:
		return false
	if b.type in BASES:
		return false
	if b.type in DOORS:
		return _fits_frame(a, b)
	if b.type in LIGHTS:
		return _light_fits(a, b)
	var sa := _size(a)
	var sb := _size(b)
	var top := absf(delta.y - sa.y) <= EPS
	var flush := absf(delta.y + sb.y - sa.y) <= EPS
	var contact := (sa + sb) * 0.5 - delta.abs()
	if contact.x < -EPS or contact.z < -EPS or maxf(contact.x, contact.z) < 0.1:
		return false
	if a.type in FLIGHTS:
		return b.type in DECKS and b.pos.distance_to(_landing(a, sb)) <= EPS
	if a.type in POSTS:
		if minf(contact.x, contact.z) <= EPS:
			return false # End-to-end contact does not carry an adjacent bay.
		if b.type in DECKS or b.type == "beam":
			return flush or top
		return top and (b.type in ROOFS or b.type in POSTS or b.type == "railing")
	if not (a.type in BASES or a.type in DECKS or a.type == "roof"):
		return false
	if b.type in DECKS:
		var edge: Vector3 = a.pos + delta.clamp(-sa * 0.5, sa * 0.5)
		return flush and (absf(contact.x) <= EPS or absf(contact.z) <= EPS) and _contains(a, edge)
	if not top or b.type in ROOFS or b.type == "beam":
		return false
	if b.type in FLIGHTS and not _contains(a, b.pos):
		var low_end: Vector3 = b.pos - _forward(b.get("rot", 0)) * sb * 0.5
		return _contains(a, low_end)
	return _contains(a, b.pos)


static func _solve_support(graph: Dictionary) -> Array[int]:
	# Directed contacts, not center distance. A load cannot support its own base.
	var hops: Dictionary = {}
	var queue: Array[int] = []
	var pending := {}
	for pid: int in graph:
		var p: Dictionary = graph[pid]
		var kind := str(p.get("type", ""))
		if not Registry.BUILD_PIECES.has(kind):
			continue
		if p.get("legacy_anchor", false) or (_groundable(kind) and p.get("grounded", absf(p.pos.y) <= EPS)):
			hops[pid] = 0
			queue.append(pid)
		else:
			pending[pid] = true

	var head: int = 0
	while head < queue.size():
		var cur_id: int = queue[head]
		head += 1
		var cur_hop: int = int(hops[cur_id])
		var source: Dictionary = graph[cur_id]
		if not _themed(source.type) or source.type in DOORS:
			continue
		for other_id: int in pending.keys():
			var target: Dictionary = graph[other_id]
			var load_only: bool = not _themed(target.type) or target.type in DOORS
			if cur_hop >= Registry.MAX_SUPPORT_HOPS and not load_only:
				continue
			if _supports(source, target):
				hops[other_id] = mini(cur_hop + 1, Registry.MAX_SUPPORT_HOPS)
				pending.erase(other_id)
				queue.append(other_id)
	for pid: int in hops:
		graph[pid].hops = hops[pid]
		graph[pid].stability = Registry.STABILITY_BY_HOP[hops[pid]]
	var unsupported: Array[int] = []
	unsupported.assign(pending.keys())
	return unsupported


func recompute_stability() -> Array[int]:
	var collapsed := _solve_support(pieces)
	for cid: int in collapsed:
		pieces.erase(cid)
	return collapsed


static func _deck_sockets(target: Dictionary, child: Dictionary, hit: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var s := _size(target)
	var size := _size(child)
	var top: Vector3 = target.pos + Vector3.UP * s.y
	var kind: String = child.type
	var front := _forward(child.rot)
	if kind in BASES or kind in DECKS:
		if kind in BASES and target.type not in BASES:
			return out
		if kind == "triangle_foundation" and target.type == kind and posmod(child.rot - int(target.get("rot", 0)), 360) == 180:
			out.append(target.pos)
		for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			if _contains(target, target.pos + axis * s * 0.5):
				out.append(top - Vector3.UP * size.y + axis * (s + size) * 0.5)
	elif kind in WALLS or kind == "ladder":
		for sign_dir: float in [-1.0, 1.0]:
			out.append(top + front * sign_dir * s * 0.5)
		if kind == "partition":
			out.append(top)
	elif kind == "pillar":
		for corner: Vector3 in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(1,0,1), Vector3(-1,0,1)]:
			out.append(top + corner * s * 0.5)
		out.append(top)
	elif kind in FLIGHTS:
		if kind == "steps" and target.type in BASES:
			# A low staircase climbs from terrain up to the foundation edge.
			out.append(target.pos - front * (s + size) * 0.5)
		out.append(top + front * (s + size) * 0.5)
		out.append(top)
	elif kind not in ROOFS and kind != "beam":
		# Snap small appliances to a 25 cm sub-grid inside the usable footprint.
		var reach := ((s - size) * 0.5).max(Vector3.ZERO)
		var offset := (hit - top).snapped(Vector3.ONE * 0.25).clamp(-reach, reach)
		offset.y = 0
		out.append(top + offset)
		if offset != Vector3.ZERO:
			out.append(top)
	return out


static func sockets(ptype: String, target: Dictionary, hit: Vector3, rotation: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not Registry.BUILD_PIECES.has(ptype) or not Registry.BUILD_PIECES.has(target.get("type", "")):
		return out
	if Registry.BUILD_PIECES[ptype].cat == "Vehicle" or rotation % 90 != 0 or not target.get("pos") is Vector3:
		return out
	var child := {"type":ptype, "rot":rotation}
	var s := _size(target)
	var size := _size(child)
	var top: Vector3 = target.pos + Vector3.UP * s.y
	var front := _forward(target.get("rot", 0))
	var candidates: Array[Vector3] = []
	if ptype in DOORS:
		candidates.append(target.pos)
	elif ptype == "ceiling_light":
		candidates.append(target.pos - Vector3.UP * size.y)
	elif ptype == "wall_light":
		var middle: Vector3 = target.pos + Vector3.UP * (s.y - size.y) * 0.65
		candidates.append(middle + front * (s + size) * 0.5)
		candidates.append(middle - front * (s + size) * 0.5)
	elif target.type in BASES or target.type in DECKS or target.type == "roof":
		candidates = _deck_sockets(target, child, hit)
	elif target.type in FLIGHTS and ptype in DECKS:
		candidates.append(_landing(target, size))
	elif target.type in POSTS:
		if ptype in ROOFS or ptype in DECKS:
			var mount := top if ptype in ROOFS else top - Vector3.UP * size.y
			if target.type == "pillar":
				for corner: Vector3 in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(1,0,1), Vector3(-1,0,1)]:
					candidates.append(mount + corner * size * 0.5)
				candidates.append(mount)
			else:
				candidates.append(mount + front * size * 0.5)
				candidates.append(mount - front * size * 0.5)
		elif ptype == "beam":
			var along := _forward(rotation).cross(Vector3.UP)
			candidates.append(top - Vector3.UP * size.y + along * size * 0.5)
			candidates.append(top - Vector3.UP * size.y - along * size * 0.5)
		elif ptype in WALLS or ptype == "pillar":
			candidates.append(top)
	for pos: Vector3 in candidates:
		child.pos = pos
		var terrain_socket: bool = ptype in BASES or (ptype == "steps" and target.type in BASES and absf(pos.y - target.pos.y) <= EPS)
		if (terrain_socket or _supports(target, child)) and not _overlaps(child, target):
			out.append(pos)
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(hit) < b.distance_squared_to(hit))
	return out


static func can_link_zipline(pos_a: Vector3, pos_b: Vector3) -> bool:
	var d: float = pos_a.distance_to(pos_b)
	return d >= 4.0 and d <= Registry.ZIP_MAX_DIST
