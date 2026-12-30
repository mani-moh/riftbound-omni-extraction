class_name BrewingEngine
extends RefCounted
## Brewing Lab logic: 8 potions, queued brewing, Quartz/Aether Shard catalyst, and active buff ticking.


const POTION_ALIASES: Dictionary = {
	"potion_antidote": "antidote_vial",
	"potion_thermal": "thermal_tonic",
	"potion_nightvision": "night_vision_brew",
	"potion_kinetic_speed": "kinetic_speed_serum",
	"potion_stealth": "phantom_stealth_elixir",
	"potion_lowgrav": "astral_low_grav_flask",
	"potion_berserker": "berserker_overdrive_stim",
	"potion_chrono_shield": "chrono_shield_elixir",
}


static func get_potion(potion_id: String) -> Dictionary:
	potion_id = potion_id.trim_prefix("Concentrated ").trim_prefix("Aether-Infused ")
	var resolved: String = str(POTION_ALIASES.get(potion_id, potion_id))
	for p: Dictionary in Registry.POTIONS:
		if str(p["id"]) == resolved or str(p["name"]) == resolved or str(p["id"]) == potion_id or str(p["name"]) == potion_id:
			return p
	return {}


static func enqueue_potion(queue: Array, potion_id: String, catalyst: String = "") -> Dictionary:
	var p: Dictionary = get_potion(potion_id)
	if p.is_empty():
		return {}
	var concentrated: bool = catalyst == "Quartz" or catalyst == "Aether Shard"
	var prefix := "Aether-Infused " if catalyst == "Aether Shard" else ("Concentrated " if concentrated else "")
	var item_name: String = prefix + str(p["name"])
	var job: Dictionary = {
		"id": str(p["id"]),
		"output_name": item_name,
		"effect": str(p["effect"]),
		"buff_duration": duration(item_name),
		"brew_time": float(p["brew_time"]),
		"progress": 0.0,
		"concentrated": concentrated,
	}
	queue.append(job)
	return job


static func duration(item: String) -> float:
	var base := float(get_potion(item).get("duration",0.0))
	if item.begins_with("Aether-Infused "): return base*1.65
	if item.begins_with("Concentrated "): return base*1.35
	return base


static func tick_buffs(active_buffs: Dictionary, delta: float) -> void:
	var expired: Array[String] = []
	for k: String in active_buffs.keys():
		var rem: float = float(active_buffs[k]) - delta
		if rem <= 0.0:
			expired.append(k)
		else:
			active_buffs[k] = rem
	for k: String in expired:
		active_buffs.erase(k)
