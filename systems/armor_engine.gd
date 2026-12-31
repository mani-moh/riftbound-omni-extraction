class_name ArmorEngine
extends RefCounted
## 3-slot Exo-Armor stat aggregation and 3-piece Set Bonus evaluation across all 5 sets.


const REGIONS := {"head":"Helm", "torso":"Chest", "lower":"Boots", "Helm":"Helm", "Chest":"Chest", "Boots":"Boots"}
const SLOTS := ["Helm","Chest","Boots"]
const DEFAULT_EFFECTS := {"storm_mult":1.0,"cd_mult":1.0,"extract_bonus":0.0,"reload_mult":1.0,
	"crit_bonus":0.0,"harvest_speed_bonus":0.0,"regen_mult":1.0,"backstab_mult":1.0}

static func effective_resistance(base: float, condition: float) -> float:
	return clampf(base,0,0.65)*lerpf(0.35,1.0,clampf(condition/100.0,0,1))

static func compute_armor_stats(equipped: Dictionary) -> Dictionary:
	var hp: float = 0.0
	var shield: float = 0.0
	var bag_slots: int = 0
	var kinetic_resist: float = 0.0
	var hazard_resist: float = 0.0
	var speed_bonus: float = 0.0
	var detect_mult: float = 1.0
	var set_counts: Dictionary = {}

	for slot: String in SLOTS:
		var set_id: String = str(equipped.get(slot, ""))
		if not Registry.armor_catalog.families.has(set_id):
			continue
		var s: Dictionary = Registry.armor_catalog.families[set_id]
		hp += float(s["hp"]) / 3.0
		shield += float(s["shield"]) / 3.0
		bag_slots += int(s["bag_slots"])
		kinetic_resist += float(s["kinetic_resist"]) / 3.0
		hazard_resist += float(s["hazard_resist"]) / 3.0
		speed_bonus += float(s["speed_bonus"]) / 3.0
		detect_mult *= lerpf(1.0, float(s["detect_mult"]), 0.34)
		set_counts[set_id] = int(set_counts.get(set_id, 0)) + 1

	var active_set_id: String = ""
	var active_set_name: String = ""
	var result := DEFAULT_EFFECTS.duplicate()
	for sid: String in set_counts:
		var definition: Dictionary = Registry.armor_catalog.families[sid]
		if set_counts[sid] >= int(definition.get("required",SLOTS.size())):
			active_set_id = sid
			active_set_name = definition.set_name
			result.merge(definition.effects,true)
	result.merge({
		"hp": hp,
		"shield": shield,
		"bag_slots": floori(bag_slots / 3.0),
		"kinetic_resist": clampf(kinetic_resist, 0.0, 0.65),
		"hazard_resist": clampf(hazard_resist, 0.0, 0.75),
		"speed_bonus": speed_bonus,
		"detect_mult": detect_mult,
		"active_set_id": active_set_id,
		"active_set_name": active_set_name,
	})
	return result
