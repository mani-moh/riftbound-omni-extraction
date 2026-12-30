class_name InventoryEngine
extends RefCounted
## Pure container transfer, loot valuation, carry weight & encumbrance, capacity checks, and quick-heal resolution.


static func transfer_item(from_bag: Dictionary, to_bag: Dictionary, item_name: String, qty: int, to_max_slots: int) -> bool:
	if qty <= 0:
		return false
	var have: int = int(from_bag.get(item_name, 0))
	if have < qty:
		return false
	if not to_bag.has(item_name) and to_bag.size() >= to_max_slots:
		return false
	have -= qty
	if have <= 0:
		from_bag.erase(item_name)
	else:
		from_bag[item_name] = have
	to_bag[item_name] = int(to_bag.get(item_name, 0)) + qty
	return true


static func compute_bag_value(bag: Dictionary) -> int:
	var total: int = 0
	for k: String in bag.keys():
		total += Registry.get_item_value(k) * int(bag[k])
	return total


static func get_item_weight(item_name: String) -> float:
	if GameState.is_potion_item(item_name): return 0.45
	if item_name.ends_with(" rounds"):
		return {"Kinetic":0.012, "Energy":0.018, "Shells":0.04, "Heavy":0.08}.get(item_name.trim_suffix(" rounds"), 0.02)
	if Registry.MATERIALS.has(item_name):
		return 0.25
	match item_name:
		"Bandage Roll":
			return 0.4
		"Field Medkit":
			return 0.8
		"Nano-Shield Cell":
			return 0.6
		"Ammo Crate", "Scrap Ammo Pack":
			return 0.8
		"Combat Stim", "Thermal Tonic":
			return 0.45
		"Vault Keycard", "Extraction Beacon Token", "Sector Patrol Map", "Enemy Dogtag":
			return 0.25
	var meta: Dictionary = LootEngine.get_item_meta(item_name)
	if not meta.is_empty():
		var cat: String = str(meta.get("category", ""))
		match cat:
			"weapon":
				var wid: String = str(meta.get("weapon_id", ""))
				var wspec: Dictionary = Registry.WEAPONS.get(wid, {})
				var wcls: String = str(wspec.get("class", "Rifle"))
				if wcls in ["LMG", "Launcher", "Sniper"]:
					return 4.5
				elif wcls in ["Shotgun", "DMR", "Energy"]:
					return 3.4
				elif wcls == "Pistol":
					return 1.5
				return 2.8
			"gear":
				if meta.has("armor_set"):
					return 3.5
				if meta.has("attachment_id"):
					return 0.6
				return 1.5
			"contraband":
				var rk: int = LootEngine.get_rarity_rank(str(meta.get("rarity", "Uncommon")))
				return clampf(1.5 + float(rk - 1) * 0.5, 1.5, 4.0)
			"consumable":
				return 0.6
			"intel":
				return 0.25
			"material":
				return 0.25
	return 0.75


static func weapon_weight(wid: String, fittings: Dictionary = {}) -> float:
	wid = wid.get_slice("~", 0)
	if not Registry.WEAPONS.has(wid):
		return 0.0
	var kg := get_item_weight("weapon_" + wid)
	for aid: String in fittings.values():
		if Registry.ATTACHMENTS.has(aid):
			kg += get_item_weight("att_" + aid)
	return kg


static func compute_carry_weight(raid_bag: Dictionary, tactical_rig: Dictionary, material_pouch: Dictionary, max_kg: float = 32.0, pocket: Dictionary = {}, equipped_kg: float = 0.0) -> Dictionary:
	var weight_kg: float = equipped_kg
	for bag: Dictionary in [raid_bag, tactical_rig, material_pouch, pocket]:
		for k: String in bag.keys():
			var qty: int = int(bag[k])
			if qty > 0:
				weight_kg += get_item_weight(k) * float(qty)
	var eff_max: float = maxf(1.0, max_kg)
	var ratio: float = weight_kg / eff_max
	var state: String = "LIGHT"
	if ratio > 0.90:
		state = "OVERWEIGHT"
	elif ratio >= 0.65:
		state = "HEAVY"
	return {
		"equipped_kg": snappedf(equipped_kg, 0.01),
		"weight_kg": snappedf(weight_kg, 0.01),
		"max_kg": snappedf(eff_max, 0.01),
		"ratio": snappedf(ratio, 0.001),
		"state": state,
	}


static func pick_best_quick_heal(raid_bag: Dictionary, stash: Dictionary, meals_owned: Dictionary, tactical_rig: Dictionary = {}, has_trauma: bool = false) -> Dictionary:
	# 1. If bleeding or fractured, prioritize trauma-clearing meds from Tactical Rig first, then Raid Bag
	if has_trauma:
		for item_name: String in ["Field Medkit", "Bandage Roll"]:
			if int(tactical_rig.get(item_name, 0)) > 0:
				return _heal_spec_for_item("tactical_rig", item_name)
		for item_name: String in ["Field Medkit", "Bandage Roll"]:
			if int(raid_bag.get(item_name, 0)) > 0:
				return _heal_spec_for_item("raid_bag", item_name)

	# 2. Pull from Tactical Rig FIRST before Backpack!
	for item_name: String in ["Field Medkit", "Bandage Roll", "Nano-Shield Cell"]:
		if int(tactical_rig.get(item_name, 0)) > 0:
			return _heal_spec_for_item("tactical_rig", item_name)

	# 3. Then Raid Bag consumables
	for item_name: String in ["Field Medkit", "Nano-Shield Cell", "Bandage Roll"]:
		if int(raid_bag.get(item_name, 0)) > 0:
			return _heal_spec_for_item("raid_bag", item_name)

	# 4. Then Meals
	for m: Dictionary in Registry.MEALS:
		var m_name: String = str(m["name"])
		if int(meals_owned.get(m_name, 0)) > 0:
			return {
				"source": "meal",
				"id": m_name,
				"hp": float(m["hp"]),
				"shield": float(m["shield"]),
				"buff": str(m["buff"]),
				"duration": float(m["duration"]),
				"channel_time": 2.8,
				"clears_bleed": false,
				"clears_fracture": false,
			}

	# 5. Finally Stash (Citadel fallback)
	for item_name: String in ["Field Medkit", "Nano-Shield Cell", "Bandage Roll"]:
		if int(stash.get(item_name, 0)) > 0:
			return _heal_spec_for_item("stash", item_name)
	return {}


static func pick_best_quick_heal_for_state(
	tactical_rig: Dictionary,
	raid_bag: Dictionary,
	stash: Dictionary,
	meals_owned: Dictionary,
	has_bleed: bool,
	has_fracture: bool,
	need_hp: bool,
	need_shield: bool,
	allow_home_fallback: bool = false
) -> Dictionary:
	# Never consume a treatment at full health & full shield without a treatable injury
	if not has_bleed and not has_fracture and not need_hp and not need_shield:
		return {}

	var sources: Array[Dictionary] = [
		{"name": "tactical_rig", "bag": tactical_rig},
		{"name": "raid_bag", "bag": raid_bag},
	]
	if allow_home_fallback:
		sources.append({"name": "stash", "bag": stash})

	# 1. Fracture or combined trauma -> Field Medkit ONLY (Bandage Roll cannot clear fracture!)
	if has_fracture:
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			if int(b.get("Field Medkit", 0)) > 0:
				return _heal_spec_for_item(str(s["name"]), "Field Medkit")
		# If also bleeding, bandage can at least stop bleed; if fracture-only + full HP, reject bandage!
		if has_bleed:
			for s: Dictionary in sources:
				var b: Dictionary = s["bag"]
				if int(b.get("Bandage Roll", 0)) > 0:
					return _heal_spec_for_item(str(s["name"]), "Bandage Roll")
		if need_hp:
			for s: Dictionary in sources:
				var b: Dictionary = s["bag"]
				if int(b.get("Bandage Roll", 0)) > 0:
					return _heal_spec_for_item(str(s["name"]), "Bandage Roll")
			var meal_pick: Dictionary = _pick_carried_or_home_meal(tactical_rig, raid_bag, meals_owned, allow_home_fallback, true, false)
			if not meal_pick.is_empty():
				return meal_pick
		if need_shield:
			for s: Dictionary in sources:
				var b: Dictionary = s["bag"]
				if int(b.get("Nano-Shield Cell", 0)) > 0:
					return _heal_spec_for_item(str(s["name"]), "Nano-Shield Cell")
		return {}

	# 2. Bleed only (no fracture) -> Bandage Roll preferred, else Field Medkit
	if has_bleed:
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			if int(b.get("Bandage Roll", 0)) > 0:
				return _heal_spec_for_item(str(s["name"]), "Bandage Roll")
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			if int(b.get("Field Medkit", 0)) > 0:
				return _heal_spec_for_item(str(s["name"]), "Field Medkit")

	# 3. Shield only (HP is full, no bleed/fracture) -> Nano-Shield Cell preferred, else shield-granting meal/medkit
	if need_shield and not need_hp:
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			if int(b.get("Nano-Shield Cell", 0)) > 0:
				return _heal_spec_for_item(str(s["name"]), "Nano-Shield Cell")
		var sh_meal: Dictionary = _pick_carried_or_home_meal(tactical_rig, raid_bag, meals_owned, allow_home_fallback, false, true)
		if not sh_meal.is_empty():
			return sh_meal
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			if int(b.get("Field Medkit", 0)) > 0:
				return _heal_spec_for_item(str(s["name"]), "Field Medkit")
		return {}

	# 4. HP needed (with or without shield)
	if need_hp:
		for s: Dictionary in sources:
			var b: Dictionary = s["bag"]
			for item_name: String in ["Field Medkit", "Bandage Roll"]:
				if int(b.get(item_name, 0)) > 0:
					return _heal_spec_for_item(str(s["name"]), item_name)
		var hp_meal: Dictionary = _pick_carried_or_home_meal(tactical_rig, raid_bag, meals_owned, allow_home_fallback, true, false)
		if not hp_meal.is_empty():
			return hp_meal
		if need_shield:
			for s: Dictionary in sources:
				var b: Dictionary = s["bag"]
				if int(b.get("Nano-Shield Cell", 0)) > 0:
					return _heal_spec_for_item(str(s["name"]), "Nano-Shield Cell")
	return {}


static func _pick_carried_or_home_meal(tactical_rig: Dictionary, raid_bag: Dictionary, meals_owned: Dictionary, allow_home_fallback: bool, want_hp: bool, want_shield: bool) -> Dictionary:
	var meal_sources: Array[Dictionary] = [
		{"name": "tactical_rig", "bag": tactical_rig},
		{"name": "raid_bag", "bag": raid_bag},
	]
	if allow_home_fallback:
		meal_sources.append({"name": "meal", "bag": meals_owned})
	for src: Dictionary in meal_sources:
		var bag: Dictionary = src["bag"]
		var src_name: String = str(src["name"])
		for m: Dictionary in Registry.MEALS:
			var m_name: String = str(m["name"])
			if int(bag.get(m_name, 0)) <= 0:
				continue
			if want_hp and float(m.get("hp", 0.0)) <= 0.0:
				continue
			if want_shield and float(m.get("shield", 0.0)) <= 0.0:
				continue
			return {
				"source": src_name,
				"id": m_name,
				"hp": float(m["hp"]),
				"shield": float(m["shield"]),
				"buff": str(m["buff"]),
				"duration": float(m["duration"]),
				"channel_time": 2.8,
				"clears_bleed": false,
				"clears_fracture": false,
			}
	return {}


static func _heal_spec_for_item(src: String, item_name: String) -> Dictionary:
	match item_name:
		"Field Medkit":
			return {
				"source": src,
				"id": item_name,
				"hp": 75.0,
				"shield": 15.0,
				"buff": "",
				"duration": 0.0,
				"channel_time": 2.5,
				"clears_bleed": true,
				"clears_fracture": true,
			}
		"Nano-Shield Cell":
			return {
				"source": src,
				"id": item_name,
				"hp": 0.0,
				"shield": 75.0,
				"buff": "",
				"duration": 0.0,
				"channel_time": 2.0,
				"clears_bleed": false,
				"clears_fracture": false,
			}
		_:
			return {
				"source": src,
				"id": item_name,
				"hp": 35.0,
				"shield": 0.0,
				"buff": "",
				"duration": 0.0,
				"channel_time": 1.4,
				"clears_bleed": true,
				"clears_fracture": false,
			}
