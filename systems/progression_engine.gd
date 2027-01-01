class_name ProgressionEngine
extends RefCounted
## Data-driven account progression, challenge access, goals and specialization helpers.

const SKILLS: Array[String] = ["Combat", "Survival", "Crafting", "Engineering", "Tech", "Exploration"]
const SPECIALIZATIONS: Dictionary = {
	"Vanguard": {"name": "Vanguard", "desc": "Direct combat and survival."},
	"Pathfinder": {"name": "Pathfinder", "desc": "Movement, extraction and discovery."},
	"Engineer": {"name": "Engineer", "desc": "Construction, drones and abilities."},
}
const SPECIALIZATION_NODES: Dictionary = {
	"vanguard_breach": {"discipline": "Vanguard", "level": 3, "stat": "weapon_dmg_mult", "amount": 0.04, "name": "Breach Doctrine"},
	"vanguard_ironwill": {"discipline": "Vanguard", "level": 6, "stat": "max_hp_mult", "amount": 0.05, "name": "Iron Will"},
	"vanguard_recovery": {"discipline": "Vanguard", "level": 10, "stat": "stamina_regen_mult", "amount": 0.12, "name": "Second Wind"},
	"vanguard_precision": {"discipline":"Vanguard", "level":15, "skill":"Combat", "stat":"crit_bonus", "amount":0.05, "name":"Precision"},
	"pathfinder_stride": {"discipline": "Pathfinder", "level": 3, "stat": "move_speed_mult", "amount": 0.04, "name": "Long Stride"},
	"pathfinder_scan": {"discipline": "Pathfinder", "level": 6, "stat": "scan_duration_mult", "amount": 0.25, "name": "Deep Survey"},
	"pathfinder_extract": {"discipline": "Pathfinder", "level": 10, "stat": "extract_speed_mult", "amount": 0.08, "name": "Clean Route"},
	"pathfinder_trade": {"discipline":"Pathfinder", "level":15, "skill":"Exploration", "stat":"loot_value_mult", "amount":0.1, "name":"Appraiser"},
	"engineer_battery": {"discipline": "Engineer", "level": 3, "stat": "drone_battery_mult", "amount": 0.10, "name": "Power Routing"},
	"engineer_cooldown": {"discipline": "Engineer", "level": 6, "stat": "ability_cd_mult", "amount": -0.05, "name": "Overclocked Logic"},
	"engineer_build": {"discipline": "Engineer", "level": 10, "stat": "build_hp_mult", "amount": 0.08, "name": "Reinforced Frames"},
	"engineer_turret": {"discipline":"Engineer", "level":15, "skill":"Engineering", "stat":"turret_dmg_mult", "amount":0.12, "name":"Fire Control"},
}
const RESPEC_COST := 25
const NODE_LIMIT := 3
const STAT_LABELS := {"weapon_dmg_mult":"weapon damage", "max_hp_mult":"max health", "stamina_regen_mult":"stamina regeneration", "crit_bonus":"crit bonus", "move_speed_mult":"movement speed", "scan_duration_mult":"Recon duration", "extract_speed_mult":"extraction speed", "loot_value_mult":"trade value", "drone_battery_mult":"drone battery", "ability_cd_mult":"ability cooldown", "build_hp_mult":"field build health", "turret_dmg_mult":"turret damage"}
const SOURCES := {"Combat":"defeat hostiles • damage", "Survival":"treat injuries • health and stamina", "Crafting":"harvest or manufacture • bonus yield", "Engineering":"construct field modules • structures and turrets", "Tech":"cast or hack • cooldowns and drones", "Exploration":"extract or complete contracts • speed and trade"}
const DIFFICULTY_ACCESS: Dictionary = {
	"Standard": {"level": 1, "trophies": 0, "extracts": 0, "s_rank": 0},
	"Veteran": {"level": 3, "trophies": 0, "extracts": 2, "s_rank": 0},
	"Nightmare": {"level": 8, "trophies": 2, "extracts": 0, "s_rank": 0},
	"Chaos": {"level": 15, "trophies": 6, "extracts": 0, "s_rank": 1},
}
const MUTATOR_ACCESS: Dictionary = {
	"Low Gravity": {"level": 1, "risk": 1, "group": "movement"},
	"Double Loot": {"level": 3, "extracts":2, "risk": 2, "group": "economy"},
	"Blood Moon": {"level": 1, "risk": 2, "group": "weather"},
	"Infinite Swarm": {"level": 8, "risk": 3, "group": "combat"},
	"Blade Mastery": {"level": 1, "risk": 2, "group": "combat_style"},
	"Overcharge": {"level": 5, "risk": 2, "group": "combat_style"},
	"Fast Collapse": {"level": 1, "risk": 2, "group": "storm"},
}


static func default_state() -> Dictionary:
	return {
		"total_xp": 0,
		"selected_specialization": "",
		"equipped_nodes": [],
		"unlocked_nodes": [],
		"recovery_streak": 0,
		"recovery_cache": {"available": false, "kind": ""},
		"acknowledged_goals": [],
		"s_rank_extractions": 0,
		"zero_rift_mastered": false,
		"legacy_challenge_access": {},
	}


static func normalize_state(raw: Variant) -> Dictionary:
	var result := default_state()
	if not raw is Dictionary:
		return result
	var data: Dictionary = raw as Dictionary
	for field in ["total_xp","s_rank_extractions","recovery_streak"]:
		if typeof(data.get(field)) in [TYPE_FLOAT,TYPE_INT]: result[field]=maxi(0,int(data[field]))
	result.zero_rift_mastered = data.get("zero_rift_mastered") == true
	var selected := str(data.get("selected_specialization", "")).strip_edges()
	if SPECIALIZATIONS.has(selected):
		result["selected_specialization"] = selected
	for key: String in ["equipped_nodes", "unlocked_nodes", "acknowledged_goals"]:
		if data.get(key) is Array:
			var values := {}
			for raw_id: Variant in data[key]:
				if not raw_id is String: continue
				var id := str(raw_id).strip_edges()
				if not id.is_empty() and id.length() <= 64: values[id]=true
			result[key] = values.keys()
	result.recovery_streak = mini(result.recovery_streak,99)
	var cache: Variant = data.get("recovery_cache", {})
	if cache is Dictionary and result.recovery_streak>=2:
		if cache.get("available")==true: result.recovery_cache={"available":true,"kind":"offer"}
		elif cache.get("kind")=="insurance": result.recovery_cache.kind="insurance"
	var legacy: Variant = data.get("legacy_challenge_access", {})
	if legacy is Dictionary:
		if DIFFICULTY_ACCESS.has(legacy.get("difficulty")): result.legacy_challenge_access.difficulty=legacy.difficulty
		if legacy.get("mutators") is Array: result.legacy_challenge_access.mutators=RaidSession.normalize_mutators_lossy(legacy.mutators)
	return result


static func account_total_xp(level: int, remainder_xp: int) -> int:
	return 125 * level * (level-1) + maxi(0,remainder_xp)


static func trophy_count(state: Node) -> int:
	var count := 0
	for biome: Dictionary in Registry.BIOMES:
		if biome.boss.trophy.id in state.earned_trophies: count += 1
	return count


static func can_specialize(state: Node) -> bool:
	return state.level >= 3 or state.raids_completed >= 2


static func node_ready(state: Node, node: Dictionary) -> bool:
	if node.level == 3: return can_specialize(state)
	return state.level >= node.level and (not node.has("skill") or state.get_skill_level(node.skill)>=1)


static func refresh_nodes(state: Node) -> void:
	var data: Dictionary = state.progression_state
	if not can_specialize(state): data.selected_specialization=""
	var valid: Array = []
	for id in data.equipped_nodes:
		if not SPECIALIZATION_NODES.has(id):
			if id not in data.unlocked_nodes: data.unlocked_nodes.append(id)
			continue
		var node: Dictionary = SPECIALIZATION_NODES[id]
		if valid.size()<NODE_LIMIT and node.discipline==data.selected_specialization and node_ready(state,node) and id not in valid: valid.append(id)
	data.equipped_nodes=valid
	for id in SPECIALIZATION_NODES:
		var node: Dictionary = SPECIALIZATION_NODES[id]
		if node.discipline==data.selected_specialization and node_ready(state,node) and id not in data.unlocked_nodes: data.unlocked_nodes.append(id)


static func progression_snapshot(state: Node) -> Dictionary:
	var data: Dictionary = state.progression_state
	var total := account_total_xp(int(state.level), int(state.xp))
	var skills := {}
	for skill: String in SKILLS:
		skills[skill] = {"xp": maxi(0, int(state.skill_xp.get(skill, 0))), "level": state.get_skill_level(skill), "cap": 20}
	return {
		"level": int(state.level), "xp": int(state.xp), "next_xp": int(state.level) * 250,
		"total_xp": total, "skills": skills,
		"selected_specialization": str(data.get("selected_specialization", "")),
		"equipped_nodes": (data.get("equipped_nodes", []) as Array).duplicate(),
		"unlocked_nodes": (data.get("unlocked_nodes", []) as Array).duplicate(),
		"recovery_streak": int(data.get("recovery_streak", 0)),
		"recovery_cache": (data.get("recovery_cache", {}) as Dictionary).duplicate(true),
	}


static func difficulty_requirement(state: Node, difficulty: String) -> Dictionary:
	var req: Dictionary = DIFFICULTY_ACCESS.get(difficulty, {})
	var data: Dictionary = state.progression_state
	var legacy: Dictionary = data.get("legacy_challenge_access", {})
	if str(legacy.get("difficulty", "")) == difficulty:
		return {"ok": true, "legacy": true}
	if req.get("extracts",0)>0:
		if state.level>=req.level or state.raids_completed>=req.extracts: return {"ok":true}
		return {"ok":false,"error":"Reach level %d or extract %d times." % [req.level,req.extracts]}
	if int(state.level) < int(req.get("level", 1)):
		return {"ok": false, "error": "%s unlocks at account level %d." % [difficulty, int(req["level"])]}
	if req.trophies>0 and trophy_count(state) < req.trophies:
		return {"ok": false, "error": "%s requires %d boss trophies." % [difficulty, int(req["trophies"])]}
	if int(data.get("s_rank_extractions", 0)) < int(req.get("s_rank", 0)):
		return {"ok": false, "error": "%s requires an S-rank extraction." % difficulty}
	return {"ok": true, "legacy": false}


static func validate_challenge(state: Node, difficulty: String, mutators: Array) -> Dictionary:
	if not DIFFICULTY_ACCESS.has(difficulty):
		return {"ok": false, "error": "Unknown difficulty '%s'." % difficulty}
	var diff_result := difficulty_requirement(state, difficulty)
	if not bool(diff_result.get("ok", false)):
		return diff_result
	var data: Dictionary = state.progression_state
	var legacy: Dictionary = data.get("legacy_challenge_access", {})
	var legacy_mutators: Array = legacy.get("mutators", []) as Array
	var clean: Array[String] = []
	var groups: Dictionary = {}
	var risk := 0
	for raw_m: Variant in mutators:
		var raw_name := str(raw_m).strip_edges()
		var canonical := str(RaidSession.MUTATOR_ALIASES.get(raw_name, raw_name))
		if canonical.is_empty() or clean.has(canonical):
			continue
		if not Registry.MUTATORS.has(canonical) or not MUTATOR_ACCESS.has(canonical):
			return {"ok": false, "error": "Unknown mutator '%s'." % raw_name}
		var spec: Dictionary = MUTATOR_ACCESS[canonical]
		if int(state.level) < int(spec["level"]) and not legacy_mutators.has(canonical):
			if spec.has("extracts"):
				if state.raids_completed < spec.extracts: return {"ok":false,"error":"Reach level %d or extract %d times." % [spec.level,spec.extracts]}
			else: return {"ok": false, "error": "%s unlocks at account level %d." % [canonical, int(spec["level"])]}
		if clean.size() >= 3:
			return {"ok": false, "error": "At most three mutators may be active."}
		var group := str(spec["group"])
		if groups.has(group):
			return {"ok": false, "error": "%s conflicts with %s." % [canonical, str(groups[group])]}
		groups[group] = canonical
		clean.append(canonical)
		risk += int(spec["risk"])
	var cap := 8 if int(state.level) >= 15 else 6
	if risk > cap:
		return {"ok": false, "error": "Mutator risk %d exceeds the current cap of %d." % [risk, cap]}
	return {"ok": true, "difficulty": difficulty, "mutators": clean, "risk_points": risk, "cap":cap, "legacy": bool(diff_result.get("legacy", false))}


static func compute_specialization_modifiers(state: Node) -> Dictionary:
	var out: Dictionary = {}
	var data: Dictionary = state.progression_state
	for id in data.equipped_nodes:
		if not SPECIALIZATION_NODES.has(id):
			continue
		var node: Dictionary = SPECIALIZATION_NODES[id]
		if node.discipline != data.selected_specialization or not node_ready(state,node):
			continue
		var stat := str(node["stat"])
		out[stat] = float(out.get(stat, 0.0)) + float(node["amount"])
	return out


static func get_next_goal(state: Node) -> Dictionary:
	var data: Dictionary = state.progression_state
	if state.session.is_active():
		return {"id":"return","title":"Extract to keep your haul","detail":"Open the map and track an exit. Perimeter is free.","progress":"FIELD"}
	if data.recovery_cache.available:
		return {"id":"recovery","title":"Recovery Cache ready","detail":"Hub → Progression • review your supplies or insurance relief.","progress":"READY"}
	var count := trophy_count(state)
	if count == Registry.BIOMES.size():
		var chaos := difficulty_requirement(state,"Chaos")
		if not chaos.ok: return {"id":"chaos_unlock","title":"Unlock Chaos","detail":chaos.error,"progress":"S %d/1" % mini(1,data.s_rank_extractions)}
		if data.zero_rift_mastered: return {"id":"mastered","title":"Zero-Rift mastered","detail":"Try another discipline or finish your faction contracts.","progress":"S • CHAOS"}
		return {"id":"master_zero_rift","title":"Master the Zero-Rift","detail":"Extract with grade S in the Zero-Rift on Chaos.","progress":"0/1"}
	if data.selected_specialization.is_empty() and can_specialize(state):
		return {"id":"choose_specialization","title":"Choose a specialization","detail":"Hub → Progression • compare three disciplines.","progress":"READY"}
	if data.equipped_nodes.size()<NODE_LIMIT:
		for id in SPECIALIZATION_NODES:
			var node: Dictionary=SPECIALIZATION_NODES[id]
			if node.discipline==data.selected_specialization and node_ready(state,node) and id not in data.equipped_nodes:
				return {"id":"equip:"+id,"title":"Equip a specialization node","detail":"Hub → Progression • available: "+node.name,"progress":"READY"}
	if state.raids_completed==0:
		return {"id":"first_extraction","title":"Complete your first extraction","detail":"Hub → Deploy • track Perimeter on the map and hold the exit.","progress":"0/1"}
	if state.backpack_level < 2:
		return {"id": "backpack_2", "title": "Upgrade to Trail Pack (Lv.2)", "detail": "Gather 420 cr, 6 Iron & 4 Copper for a 20-cell backpack before armor bonuses.", "progress": "%d/420 cr" % state.credits}
	if state.multitool_tier < 2:
		return {"id": "multitool_2", "title": "Forge Stone-Edge Extractor (T2)", "detail": "Upgrade your Multitool in the Hub to harvest Tier 3 nodes (Iron, Silicon, Quartz).", "progress": "Tier %d/6" % state.multitool_tier}
	for biome: Dictionary in Registry.BIOMES:
		if biome.boss.trophy.id not in state.earned_trophies:
			return {"id":"boss:"+biome.id,"title":"Defeat "+biome.boss.name,"detail":biome.name+" • "+biome.boss.trophy.perk,"progress":"%d/%d" % [count,Registry.BIOMES.size()]}
	return {}


const CRATE_TABLE := [
	{"until":0.12,"item":"Aether Shard","qty":2,"rarity":"Rift-Mythic","bonus_credits":120},
	{"until":0.30,"item":"Mithril","qty":3,"rarity":"Legendary","bonus_credits":80},
	{"until":0.55,"item":"Titanium","qty":4,"rarity":"Epic","bonus_credits":60},
	{"until":0.80,"item":"Cobalt","qty":4,"rarity":"Epic","bonus_credits":45},
	{"until":1.0,"item":"Silicon","qty":5,"rarity":"Rare","bonus_credits":30},
]


static func roll_mystery_crate(seed_val: int = 0) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	var roll: float = rng.randf()
	for outcome: Dictionary in CRATE_TABLE:
		if roll < outcome.until: return outcome.duplicate()
	return CRATE_TABLE.back().duplicate()


const RANKS := ["Initiate","Friendly","Honored","Revered","Exalted"]
const THRESHOLDS := [0,50,150,300,500]

static func rank_index(rep: int) -> int:
	for i in range(THRESHOLDS.size()-1,0,-1):
		if rep >= THRESHOLDS[i]: return i
	return 0

static func get_faction_rank(rep: int) -> String:
	return RANKS[rank_index(rep)]
