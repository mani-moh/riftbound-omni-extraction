class_name SalvageEngine
extends RefCounted
## 6 destructible salvage prop archetypes with 3-stage fracture progression and biome-weighted drops.

const SOURCE_TIERS: Dictionary = {
	"supply_crate": 1,
	"fossil_mound": 1,
	"timber_stack": 1,
	"cable_conduit": 2,
	"derelict_frame": 3,
	"crystal_geode": 5,
}


static func get_archetype(arch_id: String) -> Dictionary:
	for a: Dictionary in Registry.SALVAGE_ARCHETYPES:
		if str(a["id"]) == arch_id:
			return a
	return Registry.SALVAGE_ARCHETYPES[0]


static func get_source_info(arch_id: String) -> Dictionary:
	var arch := get_archetype(arch_id)
	var tier := int(SOURCE_TIERS.get(arch_id, 1))
	return {"source_tier": tier, "sources": ["salvage", "vehicle", "drone"], "biomes": Registry.BIOMES.map(func(b: Dictionary) -> String: return str(b.id))}


static func resolve_salvage(arch_id: String, capability_tier: int, dmg: float, double_loot: bool = false) -> Dictionary:
	var info := get_source_info(arch_id)
	if capability_tier < int(info.source_tier):
		return {"ok": false, "broken": false, "reason": "Requires Multitool tier %d for this salvage." % int(info.source_tier), "source_tier": int(info.source_tier)}
	var result := apply_damage(arch_id, 1.0, dmg, double_loot)
	result["ok"] = true
	result["source_tier"] = int(info.source_tier)
	return result


static func get_fracture_stage(hp: float, max_hp: float) -> int:
	if max_hp <= 0.0:
		return 3
	var ratio: float = hp / max_hp
	if ratio > 0.66:
		return 0
	elif ratio > 0.33:
		return 1
	elif ratio > 0.0:
		return 2
	return 3


static func apply_damage(arch_id: String, current_hp: float, dmg: float, double_loot: bool = false) -> Dictionary:
	var arch: Dictionary = get_archetype(arch_id)
	var max_hp: float = float(arch["hp"])
	var next_hp: float = maxf(0.0, current_hp - dmg)
	var stage: int = get_fracture_stage(next_hp, max_hp)
	var broken: bool = next_hp <= 0.0
	var drops: Dictionary = {}
	if broken:
		var pool: Array = arch["drops"]
		for i: int in range(pool.size()):
			var mat: String = str(pool[i])
			var qty: int = (2 if i == 0 else 1) * (2 if double_loot else 1)
			drops[mat] = int(drops.get(mat, 0)) + qty
	return {
		"remaining_hp": next_hp,
		"fracture_stage": stage,
		"broken": broken,
		"drops": drops,
	}
