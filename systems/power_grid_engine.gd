class_name PowerGridEngine
extends RefCounted
## BFS Base Power Grid solver: Solar Panel (+30W), Rift Generator (+85W), Power Relay (24m),
## Generator link radius (18m), and powered consumer bonus allocation.


static func solve_grid(pieces: Dictionary) -> Dictionary:
	var generators: Array[int] = []
	var relays: Array[int] = []
	var consumers: Array[int] = []

	for pid: int in pieces.keys():
		var p: Dictionary = pieces[pid]
		p["powered"] = false
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(p["type"]), {})
		if float(spec.get("power_gen", 0.0)) > 0.0:
			generators.append(pid)
		elif bool(spec.get("is_relay", false)):
			relays.append(pid)
		elif float(spec.get("power_draw", 0.0)) > 0.0:
			consumers.append(pid)

	var visited: Dictionary = {}
	var links: Array[Dictionary] = []
	var queue: Array[int] = []
	var total_gen: float = 0.0

	for gid: int in generators:
		visited[gid] = true
		queue.append(gid)
		var gspec: Dictionary = Registry.BUILD_PIECES[str(pieces[gid]["type"])]
		total_gen += float(gspec["power_gen"])

	var head: int = 0
	while head < queue.size():
		var cur_id: int = queue[head]
		head += 1
		var cur_p: Dictionary = pieces[cur_id]
		var cur_spec: Dictionary = Registry.BUILD_PIECES.get(str(cur_p["type"]), {})
		var radius: float = Registry.RELAY_LINK_RADIUS if bool(cur_spec.get("is_relay", false)) else Registry.GENERATOR_LINK_RADIUS
		var cur_pos: Vector3 = cur_p["pos"]

		for target_id: int in relays + consumers:
			if visited.has(target_id):
				continue
			var t_pos: Vector3 = pieces[target_id]["pos"]
			if cur_pos.distance_to(t_pos) <= radius:
				visited[target_id] = true
				links.append({"from": cur_pos, "to": t_pos, "from_id": cur_id, "to_id": target_id})
				if relays.has(target_id):
					queue.append(target_id)

	var total_draw: float = 0.0
	var powered_count: int = 0
	for cid: int in consumers:
		if not visited.has(cid):
			continue
		var cspec: Dictionary = Registry.BUILD_PIECES[str(pieces[cid]["type"])]
		var draw: float = float(cspec["power_draw"])
		if total_draw + draw <= total_gen:
			total_draw += draw
			pieces[cid]["powered"] = true
			powered_count += 1

	return {
		"total_gen": total_gen,
		"total_draw": total_draw,
		"powered_count": powered_count,
		"overclock_mult": Registry.OVERCLOCK_BONUS_MULT,
		"links": links,
	}
