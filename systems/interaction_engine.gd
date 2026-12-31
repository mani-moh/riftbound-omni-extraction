class_name InteractionEngine
extends RefCounted
## Unified priority [E] contextual interaction resolver.

const PRIORITY_ORDER: Dictionary = {
	"extract": 100,
	"extract_breaker": 100,
	"vault": 95,
	"drop_pod": 90,
	"vehicle": 85,
	"station": 80,
	"npc": 78,
	"portal": 76,
	"teleporter": 72,
	"loot_container": 74,
	"crate": 70,
	"blast_door": 65,
	"zipline": 60,
	"fish_spot": 55,
	"campfire": 52,
	"lore": 50,
	"jump_pad": 45,
}


static func resolve_best_target(player_pos: Vector3, candidates: Array, max_range: float = 4.8) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -99999.0
	for c: Variant in candidates:
		if not (c is Dictionary):
			continue
		var pos: Vector3 = c.get("pos", Vector3.ZERO)
		var dist_sq: float = player_pos.distance_squared_to(pos)
		var req_range: float = float(c.get("range", max_range))
		if dist_sq > req_range * req_range:
			continue
		var kind: String = str(c.get("kind", "crate"))
		var prio: float = float(PRIORITY_ORDER.get(kind, 40))
		# The current winner bounds the distance at which a candidate can beat
		# it. Reject the common low-priority/far cases before taking a square root.
		var winning_distance: float = (prio - best_score) * 0.25
		if winning_distance <= 0.0 or dist_sq >= winning_distance * winning_distance:
			continue
		var dist: float = sqrt(dist_sq)
		var score: float = prio - dist * 4.0
		if score > best_score:
			best_score = score
			best = c
	return best
