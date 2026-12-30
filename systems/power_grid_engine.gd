class_name PowerGridEngine
extends RefCounted
## One transient solver per pass. Only the piece records retain state across ticks.

const EXTRACTION := {"power_draw": 20.0}
var _pieces: Dictionary
var _specs: Dictionary = {}
var _backbone: Array[int] = []
var _loads: Array[int] = []
var _links: Array[Dictionary] = []
var _networks: Array[Dictionary] = []
var _network_by_id: Dictionary = {}


static func default_priority(type: String) -> int:
	match type:
		"grid_load": return 0
		"shield_gen", "healing_beacon", "blast_door", "turret", "cryo_turret", "laser_tripwire": return 1
		"ceiling_light", "wall_light": return 3
		_: return 2


static func solve_grid(pieces: Dictionary, delta: float = 0.0) -> Dictionary:
	return PowerGridEngine.new()._solve(pieces, delta if is_finite(delta) and delta > 0 else 0.0)


func _solve(pieces: Dictionary, delta: float) -> Dictionary:
	_pieces = pieces
	var requested := 0.0
	var ids := pieces.keys()
	ids.sort()
	for id: int in ids:
		var p: Dictionary = pieces[id]
		var kind := str(p.type)
		var spec: Dictionary = EXTRACTION if kind == "grid_load" else Registry.BUILD_PIECES.get(kind, {})
		_specs[id] = spec
		p.powered = false
		p.network = 0
		p.reason = "No connection"
		if spec.has("max_rate"):
			var charge := float(p.get("charge", 0.0))
			p.charge = clampf(charge, 0.0, spec.capacity) if is_finite(charge) else 0.0
		if not p.get("enabled", true):
			p.reason = "Disabled"
			continue
		requested += float(spec.get("power_draw", 0.0))
		if _wire(id) == -2:
			p.reason = "Isolated"
		elif spec.has("power_gen") or spec.has("max_rate") or spec.get("is_relay", false):
			_backbone.append(id)
		elif spec.has("power_draw") or kind == "power_monitor":
			_loads.append(id)
		else:
			p.reason = "No power required"

	_build_networks()
	_attach_loads()
	var grid := {"requested": requested, "total_gen": 0.0, "total_draw": 0.0, "powered_count": 0,
		"charge": 0.0, "capacity": 0.0, "flow": 0.0, "networks": _networks, "links": _links,
		"overclock_mult": Registry.OVERCLOCK_BONUS_MULT}
	for net: Dictionary in _networks:
		grid.powered_count += _dispatch(net, delta)
		for field: String in ["total_gen", "total_draw", "charge", "capacity", "flow"]:
			grid[field] += net[field]
	grid.unserved = requested - float(grid.total_draw)
	return grid


func _wire(id: int) -> int:
	return int(_pieces[id].get("wire_to", -1))


func _range(id: int) -> float:
	return Registry.RELAY_LINK_RADIUS if _specs[id].get("is_relay", false) else Registry.GENERATOR_LINK_RADIUS


func _distance(a: int, b: int) -> float:
	return _pieces[a].pos.distance_to(_pieces[b].pos)


func _link(a: int, b: int) -> Dictionary:
	return {"from": _pieces[a].pos, "to": _pieces[b].pos, "from_id": a, "to_id": b}


# Start only at auto roots. A pinned device can be visited only via its exact
# parent; missing parents, open switches and circular wires stay disconnected.
func _build_networks() -> void:
	var visited := {}
	for root: int in _backbone:
		if visited.has(root) or _wire(root) != -1:
			continue
		var members: Array[int] = [root]
		var edges: Array[Dictionary] = []
		var generation := 0.0
		var capacity := 0.0
		var charge := 0.0
		visited[root] = true
		var head := 0
		while head < members.size():
			var a := members[head]
			head += 1
			generation += float(_specs[a].get("power_gen", 0.0))
			if _specs[a].has("max_rate"):
				capacity += float(_specs[a].capacity)
				charge += float(_pieces[a].charge)
			for b: int in _backbone:
				if visited.has(b):
					continue
				var radius := _range(a)
				if _wire(b) != a:
					if _wire(a) != -1 or _wire(b) != -1:
						continue
					radius = minf(radius, _range(b))
				if _distance(a, b) <= radius:
					members.append(b)
					visited[b] = true
					edges.append(_link(a, b))
		if generation == 0 and capacity == 0:
			continue
		var net := {"id": root, "members": members, "total_gen": generation, "total_draw": 0.0,
			"requested": 0.0, "charge": charge, "capacity": capacity, "flow": 0.0}
		_networks.append(net)
		_network_by_id[root] = net
		_links.append_array(edges)
		for id: int in members:
			var p: Dictionary = _pieces[id]
			p.network = root
			p.powered = generation > 0 or charge > 0
			p.reason = "Online" if p.powered else "Storage empty"


# A load never joins two islands. Prefer the closest live endpoint, then
# the lowest ID (sorted above). A depleted island can still report demand.
func _attach_loads() -> void:
	for id: int in _loads:
		var p: Dictionary = _pieces[id]
		var best := 0
		var best_distance := INF
		for source: int in _backbone:
			if _wire(id) != -1 and _wire(id) != source:
				continue
			var endpoint: Dictionary = _pieces[source]
			if endpoint.network == 0:
				continue
			var radius := Registry.RELAY_LINK_RADIUS if p.type == "grid_load" else _range(source)
			var distance := _distance(id, source)
			if distance > radius:
				continue
			if best != 0 and endpoint.powered != _pieces[best].powered:
				if not endpoint.powered:
					continue
			elif distance >= best_distance:
				continue
			best = source
			best_distance = distance
		if best == 0:
			continue
		p.network = _pieces[best].network
		var net: Dictionary = _network_by_id[p.network]
		net.members.append(id)
		net.requested += float(_specs[id].get("power_draw", 0.0))
		_links.append(_link(best, id))
		if p.type == "power_monitor":
			p.powered = _pieces[best].powered
			p.reason = _pieces[best].reason


func _priority(id: int) -> int:
	var p: Dictionary = _pieces[id]
	if p.type == "grid_load":
		return 0
	return clampi(int(p.get("priority", default_priority(p.type))), 0, 3)


func _limit(id: int, available: float, delta: float) -> float:
	if available <= 0:
		return 0.0
	var rate := float(_specs[id].max_rate)
	return minf(rate, available / delta) if delta > 0 else rate


func _dispatch(net: Dictionary, delta: float) -> int:
	var banks: Array[int] = []
	var reserves: Array[int] = []
	var loads := [[], [], [], []]
	var supply := float(net.total_gen)
	var reserve := 0.0
	# ID order within a priority tier, with extraction (-100) first.
	net.members.sort()
	for id: int in net.members:
		var p: Dictionary = _pieces[id]
		if _specs[id].has("max_rate"):
			if p.type == "emergency_reserve":
				reserves.append(id)
				reserve += _limit(id, p.charge, delta)
			else:
				banks.append(id)
				supply += _limit(id, p.charge, delta)
		elif _specs[id].has("power_draw"):
			loads[_priority(id)].append(id)

	var count := 0
	for tier: int in range(4):
		var budget := supply + reserve if tier == 0 else supply
		for id: int in loads[tier]:
			var draw := float(_specs[id].power_draw)
			var p: Dictionary = _pieces[id]
			if net.total_draw + draw <= budget:
				net.total_draw += draw
				p.powered = true
				p.reason = "Powered"
				count += 1
			else:
				p.reason = "Insufficient power"
	net.unserved = net.requested - net.total_draw

	# Settle the final net balance once: never discharge one bank into another.
	# A preview reports instantaneous watts, but never advances stored joules.
	var balance := float(net.total_gen) - float(net.total_draw)
	net.charge = 0.0
	for id: int in banks + reserves:
		var p: Dictionary = _pieces[id]
		var capacity := float(_specs[id].capacity)
		var flow := 0.0
		if balance > 0:
			flow = minf(balance, _limit(id, capacity - p.charge, delta))
			p.reason = "Charging" if flow > 0 else "Full"
		elif balance < 0:
			flow = -minf(-balance, _limit(id, p.charge, delta))
			if flow < 0:
				p.reason = "Discharging"
		balance -= flow
		net.flow += flow
		p.charge = clampf(p.charge + flow * delta, 0, capacity)
		net.charge += p.charge
	return count
