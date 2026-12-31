class_name CombatPipeline
extends RefCounted
## Deterministic weapon stat aggregation, elemental priming/reactions, weakpoints, and infusion procs.

const CLASS_DEFAULTS := {"Rifle":{"penetration":0.20,"falloff_floor":0.55,"recoil":0.12},"Pistol":{"penetration":0.12,"falloff_floor":0.50,"recoil":0.10},"SMG":{"penetration":0.12,"falloff_floor":0.48,"recoil":0.08},"Shotgun":{"penetration":0.10,"falloff_floor":0.35,"recoil":0.18},"DMR":{"penetration":0.42,"falloff_floor":0.62,"recoil":0.16},"Sniper":{"penetration":0.60,"falloff_floor":0.70,"recoil":0.20},"LMG":{"penetration":0.24,"falloff_floor":0.52,"recoil":0.14},"Energy":{"penetration":0.28,"falloff_floor":0.58,"recoil":0.11},"Launcher":{"penetration":0.30,"falloff_floor":0.50,"recoil":0.19},"Bow":{"penetration":0.28,"falloff_floor":0.64,"recoil":0.09},"Melee":{"penetration":0.35,"falloff_floor":1.0,"recoil":0.05}}


static func accepts_attachment(wid: String, aid: String) -> bool:
	wid = wid.get_slice("~", 0)
	if not Registry.WEAPONS.has(wid) or not Registry.ATTACHMENTS.has(aid):
		return false
	var weapon: Dictionary = Registry.WEAPONS[wid]
	if weapon.get("is_melee", false):
		return false
	var socket: String = Registry.ATTACHMENTS[aid].slot
	if weapon["class"] in ["Bow", "Launcher"]:
		return socket in ["Optic", "Ammo"]
	return true


static func compute_weapon_stats(weapon_id: String, attachments: Dictionary = {}, temper_level: int = 0, durability_ratio: float = 1.0, active_buffs: Dictionary = {}, mutators: Array = []) -> Dictionary:
	var base: Dictionary = Registry.get_weapon(weapon_id)
	var dmg: float = float(base.get("dmg", 25.0))
	var rof: float = float(base.get("rof", 5.0))
	var mag: int = int(base.get("mag", 24))
	var reload: float = float(base.get("reload", 1.2))
	var rng: float = float(base.get("range", 80.0))
	var spread: float = float(base.get("spread", 0.015))
	var element: String = str(base.get("element", "Kinetic"))
	var class_defaults: Dictionary = CLASS_DEFAULTS.get(str(base.get("class", "Rifle")), CLASS_DEFAULTS.Rifle)
	var crit_chance: float = 0.12

	# Apply 4-slot attachments
	for slot: String in attachments.keys():
		var att_id: String = str(attachments[slot])
		if not accepts_attachment(weapon_id, att_id) or Registry.ATTACHMENTS[att_id].slot != slot:
			continue
		var att: Dictionary = Registry.ATTACHMENTS[att_id]
		dmg *= float(att.get("dmg_mult", 1.0))
		rof *= float(att.get("rof_mult", 1.0))
		spread *= float(att.get("spread_mult", 1.0))
		rng += float(att.get("range_add", 0.0))
		mag = maxi(1, mag + int(att.get("mag_add", 0)))
		if att.has("element"):
			element = str(att["element"])

	# Apply Tempering (+7% DMG, +4% RoF, +1% Crit per level)
	var tl: int = clampi(temper_level, 0, 5)
	if tl > 0:
		dmg *= (1.0 + 0.07 * float(tl))
		rof *= (1.0 + 0.04 * float(tl))
		crit_chance += 0.01 * float(tl)

	# Durability wear efficiency (worn reduces efficiency, never destroys)
	if durability_ratio < 0.25:
		dmg *= 0.80
	elif durability_ratio < 0.55:
		dmg *= 0.92

	# Buffs & Mutators
	if active_buffs.has("dmg_boost"):
		dmg *= 1.32
		reload *= 0.80
	if mutators.has("Overcharge") or mutators.has("overcharge"):
		dmg *= 1.30
	if bool(base.get("is_melee", false)) and (mutators.has("Blade Mastery") or mutators.has("melee_only")):
		dmg *= 2.20

	return {
		"id": weapon_id,
		"name": str(base.get("name", weapon_id)),
		"class": str(base.get("class", "Rifle")),
		"rarity": str(base.get("rarity", "Common")),
		"element": element,
		"dmg": dmg,
		"rof": rof,
		"mag": mag,
		"reload": reload,
		"range": rng,
		"spread": spread,
		"pellets": int(base.get("pellets", 1)),
		"is_melee": bool(base.get("is_melee", false)),
		"crit_chance": crit_chance,
		"penetration": float(base.get("penetration", class_defaults.penetration)),
		"falloff_floor": float(base.get("falloff_floor", class_defaults.falloff_floor)),
		"recoil": float(base.get("recoil", class_defaults.recoil)),
		"special": str(base.get("special", "")),
		"innate": str(base.get("innate", "")),
	}


static func resolve_hit(base_dmg: float, attack_element: String, target_primed_element: String, is_weakpoint: bool = false, is_stealth_backstab: bool = false, infusion: Dictionary = {}, bonus_crit_pct: float = 0.0) -> Dictionary:
	var dmg: float = base_dmg
	var is_crit: bool = false
	if is_weakpoint:
		dmg *= (1.65 + bonus_crit_pct)
		is_crit = true
	if is_stealth_backstab:
		dmg *= 1.85
		is_crit = true

	var reaction_name: String = ""
	var reaction_color: String = ""
	var reaction_mult: float = 1.0
	var next_prime: String = attack_element

	if not target_primed_element.is_empty() and target_primed_element != attack_element:
		var react: Dictionary = Registry.get_reaction(target_primed_element, attack_element)
		if not react.is_empty():
			reaction_name = str(react["name"])
			reaction_color = str(react["color"])
			reaction_mult = float(react["mult"])
			if str(infusion.get("name", "")) == "Overcharge":
				var lv: int = clampi(int(infusion.get("level", 1)) - 1, 0, 2)
				var bonus: float = float(Registry.INFUSIONS["Overcharge"]["values"][lv])
				reaction_mult *= (1.0 + bonus)
			dmg *= reaction_mult
			next_prime = ""

	var lifesteal: float = 0.0
	var frostbite_slow: float = 0.0
	var inf_name: String = str(infusion.get("name", ""))
	var inf_lv: int = clampi(int(infusion.get("level", 1)) - 1, 0, 2)
	if inf_name == "Vampiric":
		lifesteal = dmg * float(Registry.INFUSIONS["Vampiric"]["values"][inf_lv])
	elif inf_name == "Frostbite":
		frostbite_slow = float(Registry.INFUSIONS["Frostbite"]["values"][inf_lv])
		if reaction_name.is_empty():
			next_prime = "Ice"

	return {
		"final_dmg": dmg,
		"is_crit": is_crit,
		"element": attack_element,
		"reaction_name": reaction_name,
		"reaction_color": reaction_color,
		"reaction_mult": reaction_mult,
		"next_prime": next_prime,
		"lifesteal": lifesteal,
		"frostbite_slow": frostbite_slow,
	}
