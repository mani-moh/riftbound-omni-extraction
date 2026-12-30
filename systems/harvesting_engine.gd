class_name HarvestingEngine
extends RefCounted
## 6-tier multitool hardness gating, swing speed, damage, yield scaling, and Auto-Smelt.


static func get_tool_spec(tier: int) -> Dictionary:
	var idx: int = clampi(tier - 1, 0, Registry.MULTITOOLS.size() - 1)
	return Registry.MULTITOOLS[idx]


static func can_harvest(material_id: String, tool_tier: int) -> bool:
	var mat_info: Dictionary = Registry.MATERIALS.get(material_id, {"tier": 1})
	var mat_tier: int = int(mat_info.get("tier", 1))
	var tool: Dictionary = get_tool_spec(tool_tier)
	return int(tool.get("max_tier", 2)) >= mat_tier


static func resolve_harvest_swing(material_id: String, tool_tier: int, node_hp: float, auto_smelt_level: int = 0, mutators: Array = []) -> Dictionary:
	if not can_harvest(material_id, tool_tier):
		return {
			"ok": false,
			"reason": "Requires higher Multitool tier for %s" % material_id,
			"dmg": 0.0,
			"remaining_hp": node_hp,
			"depleted": false,
			"yield_item": material_id,
			"yield_qty": 0,
		}
	var tool: Dictionary = get_tool_spec(tool_tier)
	var dmg: float = 28.0 * float(tool.get("dmg_mult", 1.0))
	var rem: float = maxf(0.0, node_hp - dmg)
	var depleted: bool = rem <= 0.0
	var qty: int = 0
	var yield_item: String = material_id
	if depleted:
		var base_qty: float = 2.0 * float(tool.get("yield_mult", 1.0))
		if mutators.has("Double Loot") or mutators.has("double_loot"):
			base_qty *= 2.0
		qty = maxi(1, int(round(base_qty)))
		if auto_smelt_level > 0:
			var lv_idx: int = clampi(auto_smelt_level - 1, 0, 2)
			qty += int(Registry.INFUSIONS["Auto-Smelt"]["values"][lv_idx])
			if material_id == "Iron":
				yield_item = "Forged Iron Bar"
			elif material_id == "Copper":
				yield_item = "Copper Ingot"
	return {
		"ok": true,
		"reason": "",
		"dmg": dmg,
		"remaining_hp": rem,
		"depleted": depleted,
		"yield_item": yield_item,
		"yield_qty": qty,
	}
