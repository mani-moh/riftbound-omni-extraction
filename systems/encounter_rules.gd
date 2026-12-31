class_name EncounterRules
extends RefCounted

const LIMIT := 40
const REPORT_RANGE := 24.0
const ROSTER := [
	["grunt","Raiders"], ["rusher","Raiders"], ["sniper","Syndicate"],
	["drone","Automata"], ["hound","Wildlife"], ["cultist","Cultists"],
	["assassin","Syndicate"]
]
# Dot threshold for initial acquisition, confirmation seconds, hearing multiplier.
const SENSES := {
	"Raiders":Vector3(0.5,0.35,1.0), "Automata":Vector3(0.15,0.42,0.9),
	"Wildlife":Vector3(0.35,0.3,1.35), "Cultists":Vector3(0.55,0.45,1.15),
	"Syndicate":Vector3(0.45,0.30,1.0)
}
const SUPPLIES := {
	"grunt":"cons_ammo_crate", "rusher":"cons_bandage", "sniper":"cons_ammo_crate",
	"drone":"cons_shield_cell", "hound":"cons_bandage", "cultist":"cons_thermal_tonic",
	"assassin":"cons_combat_stim"
}

static func favor_supply(items: Array[Dictionary], role: String, tier: int) -> void:
	if not SUPPLIES.has(role): return
	var slot := -1
	for i in items.size():
		if items[i].id == SUPPLIES[role]: return
		if items[i].category == "consumable" and str(items[i].id).begins_with("cons_"): slot = i
	if slot < 0: return
	var supply := LootEngine._make_rolled_entry(LootEngine.get_item_meta(SUPPLIES[role]),1)
	if supply.is_empty() or not LootEngine._tier_legal(supply,tier): return
	supply.source_container = "enemy_satchel"
	supply.source_tier = tier
	items[slot] = supply
