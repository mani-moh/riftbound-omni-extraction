class_name ArmorEngine
extends RefCounted
## 3-slot Exo-Armor stat aggregation and 3-piece Set Bonus evaluation across all 5 sets.


static func compute_armor_stats(equipped: Dictionary) -> Dictionary:
	var hp: float = 0.0
	var shield: float = 0.0
	var bag_slots: int = 0
	var kinetic_resist: float = 0.0
	var hazard_resist: float = 0.0
	var speed_bonus: float = 0.0
	var detect_mult: float = 1.0
	var set_counts: Dictionary = {}

	for slot: String in ["Helm", "Chest", "Boots"]:
		var set_id: String = str(equipped.get(slot, ""))
		if not Registry.ARMOR_SETS.has(set_id):
			continue
		var s: Dictionary = Registry.ARMOR_SETS[set_id]
		hp += float(s["hp"]) / 3.0
		shield += float(s["shield"]) / 3.0
		bag_slots += int(ceil(float(s["bag_slots"]) / 3.0))
		kinetic_resist += float(s["kinetic_resist"]) / 3.0
		hazard_resist += float(s["hazard_resist"]) / 3.0
		speed_bonus += float(s["speed_bonus"]) / 3.0
		detect_mult *= lerpf(1.0, float(s["detect_mult"]), 0.34)
		set_counts[set_id] = int(set_counts.get(set_id, 0)) + 1

	var active_set_id: String = ""
	var active_set_name: String = ""
	var storm_mult: float = 1.0
	var cd_mult: float = 1.0
	var extract_bonus: float = 0.0
	var reload_mult: float = 1.0
	var crit_bonus: float = 0.0
	var harvest_speed_bonus: float = 0.0

	for sid: String in set_counts.keys():
		if int(set_counts[sid]) >= 3:
			active_set_id = sid
			active_set_name = str(Registry.ARMOR_SETS[sid]["set_name"])
			match sid:
				"scavenger":
					harvest_speed_bonus = 0.10
				"vanguard":
					reload_mult = 0.85
				"hazmat":
					storm_mult = 0.60
				"shadow":
					crit_bonus = 0.25
				"chrono_aegis":
					cd_mult = 0.82
					extract_bonus = 0.15

	return {
		"hp": hp,
		"shield": shield,
		"bag_slots": bag_slots,
		"kinetic_resist": clampf(kinetic_resist, 0.0, 0.65),
		"hazard_resist": clampf(hazard_resist, 0.0, 0.75),
		"speed_bonus": speed_bonus,
		"detect_mult": detect_mult,
		"active_set_id": active_set_id,
		"active_set_name": active_set_name,
		"storm_mult": storm_mult,
		"cd_mult": cd_mult,
		"extract_bonus": extract_bonus,
		"reload_mult": reload_mult,
		"crit_bonus": crit_bonus,
		"harvest_speed_bonus": harvest_speed_bonus,
	}
