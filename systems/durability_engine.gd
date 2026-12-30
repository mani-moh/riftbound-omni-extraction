class_name DurabilityEngine
extends RefCounted
## Anvil Reforger logic: Rarity-based max durability, PRISTINE/SCUFFED/WORN condition,
## per-shot wear with Unbreaking, Repair/Repair All, and Tempering +0..+5 Masterwork.


static func get_max_durability(weapon_id: String, temper_level: int = 0) -> float:
	var w: Dictionary = Registry.get_weapon(weapon_id)
	var rarity: String = str(w.get("rarity", "Common"))
	var base_max: float = float(Registry.RARITIES.get(rarity, Registry.RARITIES["Common"])["base_durability"])
	return base_max + float(clampi(temper_level, 0, 5)) * 25.0


static func get_condition(current_dur: float, max_dur: float) -> String:
	if max_dur <= 0.0:
		return "PRISTINE"
	var ratio: float = current_dur / max_dur
	if ratio >= 0.65:
		return "PRISTINE"
	elif ratio >= 0.25:
		return "SCUFFED"
	return "WORN"


static func apply_shot_wear(current_dur: float, unbreaking_level: int = 0) -> float:
	var wear: float = 0.65
	if unbreaking_level > 0:
		var idx: int = clampi(unbreaking_level - 1, 0, 2)
		var reduction: float = float(Registry.INFUSIONS["Unbreaking"]["values"][idx])
		wear *= (1.0 - reduction)
	return maxf(0.0, current_dur - wear)


static func get_repair_cost(current_dur: float, max_dur: float) -> int:
	var missing: float = maxf(0.0, max_dur - current_dur)
	if missing <= 0.5:
		return 0
	return maxi(10, int(ceil(missing * 0.65)))


static func get_next_temper_spec(current_temper: int) -> Dictionary:
	if current_temper >= 5:
		return {}
	for t: Dictionary in Registry.TEMPER_TIERS:
		if int(t["from"]) == current_temper:
			return t
	return {}
