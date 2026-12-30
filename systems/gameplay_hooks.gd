class_name GameplayHooks
extends RefCounted
## Unified Tag-Driven Modifier & Capability Aggregator for Riftbound: Omni-Extraction.
## Deterministically folds Armor, Skills, Boss Trophies, Active Buffs, Mutators,
## Companion Passives, Raid Mode modifiers, Faction Trade Perks, and registered
## plugin providers into one unified stat dictionary.

static var _providers: Dictionary = {} # provider_id: String -> Callable

static func workshop_yield() -> float:
	return compute_effective_stats({"action":"smelt"}).smelt_bonus


static func register_modifier_provider(provider_id: String, callback: Callable) -> void:
	if provider_id.is_empty() or not callback.is_valid():
		return
	_providers[provider_id] = callback


static func unregister_modifier_provider(provider_id: String) -> void:
	_providers.erase(provider_id)


static func get_registered_providers() -> Array[String]:
	var out: Array[String] = []
	var keys: Array = _providers.keys()
	keys.sort()
	for k: Variant in keys:
		out.append(str(k))
	return out


static func clear_modifier_providers() -> void:
	_providers.clear()


static func compute_effective_stats(context: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = {
		"damage_mult": 1.0,
		"crit_bonus": 0.0,
		"move_speed_mult": 1.0,
		"sprint_stamina_mult": 1.0,
		"noise_mult": 1.0,
		"loot_luck": 1.0,
		"extract_speed_mult": 1.0,
		"hazard_resist": 0.0,
		"max_weight_bonus": 0.0,
		"heal_speed_mult": 1.0,
		"reload_speed_mult": 1.0,
		"contraband_value_mult": 1.0,
	}

	# 1. Exo-Armor stats & 3-piece set bonuses
	var armor_stats: Dictionary = ArmorEngine.compute_armor_stats(GameState.equipped_armor)
	stats["move_speed_mult"] = float(stats["move_speed_mult"]) * (1.0 + float(armor_stats.get("speed_bonus", 0.0)))
	stats["crit_bonus"] = float(stats["crit_bonus"]) + float(armor_stats.get("crit_bonus", 0.0))
	stats["hazard_resist"] = float(stats["hazard_resist"]) + float(armor_stats.get("hazard_resist", 0.0))
	stats["noise_mult"] = float(stats["noise_mult"]) * float(armor_stats.get("detect_mult", 1.0))
	var arm_reload_mult: float = maxf(0.25, float(armor_stats.get("reload_mult", 1.0)))
	stats["reload_speed_mult"] = float(stats["reload_speed_mult"]) * (1.0 / arm_reload_mult)
	stats["extract_speed_mult"] = float(stats["extract_speed_mult"]) * (1.0 + float(armor_stats.get("extract_bonus", 0.0)))

	# 2. Skill track bonuses
	var sb: Dictionary = GameState.compute_skill_bonuses()
	stats["smelt_bonus"] = sb.bonus_yield_chance
	var surv_lv: float = float(sb.get("survival_level", 0))
	var expl_lv: float = float(sb.get("exploration_level", 0))
	stats["damage_mult"] = float(stats["damage_mult"]) * float(sb.get("weapon_dmg_mult", 1.0))
	stats["move_speed_mult"] = float(stats["move_speed_mult"]) * float(sb.get("move_speed_mult", 1.0))
	stats["sprint_stamina_mult"] = float(stats["sprint_stamina_mult"]) * maxf(0.55, 1.0 - 0.02 * surv_lv)
	stats["heal_speed_mult"] = float(stats["heal_speed_mult"]) * (1.0 + 0.025 * surv_lv)
	stats["loot_luck"] = float(stats["loot_luck"]) * (1.0 + 0.03 * expl_lv)
	stats["contraband_value_mult"] = float(stats["contraband_value_mult"]) * float(sb.get("loot_value_mult", 1.0))
	stats["max_weight_bonus"] = float(stats["max_weight_bonus"]) + surv_lv * 0.5

	# 3. Boss Trophy permanent perks
	var tp: Dictionary = GameState.compute_trophy_perks()
	stats["damage_mult"] = float(stats["damage_mult"]) * float(tp.get("weapon_dmg_mult", 1.0))
	stats["crit_bonus"] = float(stats["crit_bonus"]) + float(tp.get("crit_bonus", 0.0))
	stats["move_speed_mult"] = float(stats["move_speed_mult"]) * float(tp.get("move_speed_mult", 1.0))
	var trophy_loot: float = float(tp.get("loot_value_mult", 1.0))
	stats["loot_luck"] = float(stats["loot_luck"]) + (trophy_loot - 1.0) * 0.5
	stats["contraband_value_mult"] = float(stats["contraband_value_mult"]) * trophy_loot

	# 4. Active Buffs (Potions & Meals)
	var buffs: Dictionary = GameState.active_buffs
	if buffs.has("speed_boost"):
		stats["move_speed_mult"] = float(stats["move_speed_mult"]) * 1.38
		stats["sprint_stamina_mult"] = float(stats["sprint_stamina_mult"]) * 0.72
	if buffs.has("dmg_boost"):
		stats["damage_mult"] = float(stats["damage_mult"]) * 1.32
		stats["reload_speed_mult"] = float(stats["reload_speed_mult"]) * 1.25
	if buffs.has("stealth"):
		stats["noise_mult"] = float(stats["noise_mult"]) * 0.45
	if buffs.has("thermal_resist"):
		stats["hazard_resist"] = float(stats["hazard_resist"]) + 0.45
	if buffs.has("acid_immune"):
		stats["hazard_resist"] = float(stats["hazard_resist"]) + 0.25
	if buffs.has("shield_regen"):
		stats["heal_speed_mult"] = float(stats["heal_speed_mult"]) * 1.15

	# 5. Selected Raid Mutators
	if GameState.has_mutator("Double Loot"):
		stats["loot_luck"] = float(stats["loot_luck"]) * 1.35
	if GameState.has_mutator("Overcharge"):
		stats["damage_mult"] = float(stats["damage_mult"]) * 1.30
	if GameState.has_mutator("Fast Collapse"):
		stats["extract_speed_mult"] = float(stats["extract_speed_mult"]) * 1.15

	# 6. Equipped Companion passive
	var comp_id: String = GameState.equipped_companion
	var cspec: Dictionary = Registry.COMPANIONS.get(comp_id, {})
	if not cspec.is_empty():
		var comp_loot: float = float(cspec.get("loot_bonus", 0.0))
		if comp_loot > 0.0:
			stats["loot_luck"] = float(stats["loot_luck"]) + comp_loot
		match comp_id:
			"crystal_fox":
				stats["contraband_value_mult"] = float(stats["contraband_value_mult"]) * 1.08
			"mini_drone":
				stats["hazard_resist"] = float(stats["hazard_resist"]) + 0.08
				stats["heal_speed_mult"] = float(stats["heal_speed_mult"]) * 1.10
			"robo_dog":
				stats["damage_mult"] = float(stats["damage_mult"]) * 1.04
			"hover_cat":
				stats["move_speed_mult"] = float(stats["move_speed_mult"]) * 1.05
				stats["noise_mult"] = float(stats["noise_mult"]) * 0.90
			"wolf":
				stats["crit_bonus"] = float(stats["crit_bonus"]) + 0.05
				stats["sprint_stamina_mult"] = float(stats["sprint_stamina_mult"]) * 0.92

	# 7. Active Raid Mode modifiers (when in raid or mode context requested)
	if GameState.in_raid or context.has("raid_mode"):
		var mode_spec: Dictionary = RaidDirector.get_raid_mode(str(context["raid_mode"])) if context.has("raid_mode") else GameState.get_active_raid_mode_spec()
		stats["loot_luck"] = float(stats["loot_luck"]) * float(mode_spec.get("loot_luck_mult", 1.0))
		stats["contraband_value_mult"] = float(stats["contraband_value_mult"]) * float(mode_spec.get("contraband_mult", 1.0))

	# 8. Faction Rank Trade Perks
	if GameState.has_method("get_faction_trade_perks"):
		var fperks: Dictionary = GameState.get_faction_trade_perks()
		var sell_bonus: float = float(fperks.get("contraband_sell_bonus", 0.0))
		if sell_bonus > 0.0:
			stats["contraband_value_mult"] = float(stats["contraband_value_mult"]) * (1.0 + sell_bonus)

	# 9. Custom Registered Modifier Providers (deterministic sorted order)
	if not _providers.is_empty():
		var keys: Array = _providers.keys()
		keys.sort()
		for pid: Variant in keys:
			var cb: Callable = _providers[pid]
			if not cb.is_valid():
				continue
			var res: Variant = cb.call(stats, context)
			if res is Dictionary and res != stats:
				var rdict: Dictionary = res as Dictionary
				for sk: Variant in rdict.keys():
					var skey: String = str(sk)
					if stats.has(skey):
						stats[skey] = float(rdict[sk])

	# 10. Clamp to safe gameplay bounds
	stats["smelt_bonus"] = clampf(float(stats["smelt_bonus"]),0.0,0.95)
	stats["damage_mult"] = clampf(float(stats["damage_mult"]), 0.10, 6.0)
	stats["crit_bonus"] = clampf(float(stats["crit_bonus"]), 0.0, 0.95)
	stats["move_speed_mult"] = clampf(float(stats["move_speed_mult"]), 0.25, 3.5)
	stats["sprint_stamina_mult"] = clampf(float(stats["sprint_stamina_mult"]), 0.25, 3.0)
	stats["noise_mult"] = clampf(float(stats["noise_mult"]), 0.15, 3.0)
	stats["loot_luck"] = clampf(float(stats["loot_luck"]), 0.50, 5.0)
	stats["extract_speed_mult"] = clampf(float(stats["extract_speed_mult"]), 0.50, 3.0)
	stats["hazard_resist"] = clampf(float(stats["hazard_resist"]), 0.0, 0.90)
	stats["max_weight_bonus"] = maxf(0.0, float(stats["max_weight_bonus"]))
	stats["heal_speed_mult"] = clampf(float(stats["heal_speed_mult"]), 0.40, 3.0)
	stats["reload_speed_mult"] = clampf(float(stats["reload_speed_mult"]), 0.40, 3.0)
	stats["contraband_value_mult"] = clampf(float(stats["contraband_value_mult"]), 0.50, 5.0)
	return stats
