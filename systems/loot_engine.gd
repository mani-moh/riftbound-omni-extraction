class_name LootEngine
extends RefCounted
## Unified 6-Category Loot & Rarity Engine for Riftbound: Omni-Extraction.
## Supports: contraband, weapon, consumable, gear, intel, material.
## Extensible via LootEngine.register_loot_pool(pool_id, entries).

const CATEGORIES: Array[String] = [
	"contraband", "weapon", "consumable", "gear", "intel", "material",
]

const CATEGORY_COLORS: Dictionary = {
	"contraband": "#fbbf24",
	"weapon": "#fb7185",
	"consumable": "#4ade80",
	"gear": "#38bdf8",
	"intel": "#c084fc",
	"material": "#94a3b8",
}

const CONTRABAND_ITEMS: Array[Dictionary] = [
	{"id": "contraband_drive", "name": "Encrypted Hard Drive", "category": "contraband", "rarity": "Uncommon", "base_value": 140, "stackable": true},
	{"id": "contraband_capacitor", "name": "Chrono-Capacitor", "category": "contraband", "rarity": "Rare", "base_value": 260, "stackable": true},
	{"id": "contraband_bullion", "name": "Gold Bullion Bar", "category": "contraband", "rarity": "Rare", "base_value": 380, "stackable": true},
	{"id": "contraband_chip", "name": "Syndicate Biometric Chip", "category": "contraband", "rarity": "Epic", "base_value": 520, "stackable": true},
	{"id": "contraband_relic", "name": "Sovereign Rift Relic", "category": "contraband", "rarity": "Legendary", "base_value": 950, "stackable": true},
	{"id": "contraband_artifact", "name": "Zero-Point Artifact", "category": "contraband", "rarity": "Rift-Mythic", "base_value": 1600, "stackable": true},
]

const CONSUMABLE_ITEMS: Array[Dictionary] = [
	{"id": "cons_medkit", "name": "Field Medkit", "category": "consumable", "rarity": "Common", "base_value": 85, "stackable": true},
	{"id": "cons_shield_cell", "name": "Nano-Shield Cell", "category": "consumable", "rarity": "Uncommon", "base_value": 110, "stackable": true},
	{"id": "cons_bandage", "name": "Bandage Roll", "category": "consumable", "rarity": "Common", "base_value": 40, "stackable": true},
	{"id": "cons_ammo_crate", "name": "Ammo Crate", "category": "consumable", "rarity": "Uncommon", "base_value": 95, "stackable": true},
	{"id": "cons_combat_stim", "name": "Combat Stim", "category": "consumable", "rarity": "Rare", "base_value": 155, "stackable": true},
	{"id": "cons_thermal_tonic", "name": "Thermal Tonic", "category": "consumable", "rarity": "Uncommon", "base_value": 130, "stackable": true},
]

const INTEL_ITEMS: Array[Dictionary] = [
	{"id": "intel_vault_keycard", "name": "Vault Keycard", "category": "intel", "rarity": "Rare", "base_value": 220, "stackable": true},
	{"id": "intel_patrol_map", "name": "Sector Patrol Map", "category": "intel", "rarity": "Uncommon", "base_value": 165, "stackable": true},
	{"id": "intel_extract_token", "name": "Extraction Beacon Token", "category": "intel", "rarity": "Rare", "base_value": 240, "stackable": true},
	{"id": "intel_dogtag", "name": "Enemy Dogtag", "category": "intel", "rarity": "Common", "base_value": 95, "stackable": true},
]

# Rarity weights by threat tier (1=Green Perimeter, 2=Amber POI, 3=Red Core/Vault)
const TIER_RARITY_WEIGHTS: Dictionary = {
	1: {"Common": 48.0, "Uncommon": 32.0, "Rare": 14.0, "Epic": 4.5, "Legendary": 1.2, "Rift-Mythic": 0.3},
	2: {"Common": 20.0, "Uncommon": 30.0, "Rare": 28.0, "Epic": 15.0, "Legendary": 5.5, "Rift-Mythic": 1.5},
	3: {"Common": 5.0, "Uncommon": 14.0, "Rare": 27.0, "Epic": 28.0, "Legendary": 18.0, "Rift-Mythic": 8.0},
}

# Container roll counts [min_items, max_items] and category weights
const CONTAINER_PROFILES: Dictionary = {
	"supply_crate": {
		"title": "Supply Crate",
		"min_items": 3, "max_items": 4,
		"weights": {"material": 34.0, "consumable": 26.0, "contraband": 18.0, "intel": 10.0, "gear": 8.0, "weapon": 4.0},
	},
	"weapon_case": {
		"title": "Tactical Weapon Case",
		"min_items": 3, "max_items": 5,
		"weights": {"weapon": 36.0, "gear": 28.0, "consumable": 16.0, "contraband": 10.0, "material": 6.0, "intel": 4.0},
	},
	"medical_box": {
		"title": "Field Medical Box",
		"min_items": 3, "max_items": 4,
		"weights": {"consumable": 58.0, "contraband": 16.0, "intel": 12.0, "material": 10.0, "gear": 4.0, "weapon": 0.0},
	},
	"tech_locker": {
		"title": "Syndicate Tech Locker",
		"min_items": 3, "max_items": 5,
		"weights": {"gear": 30.0, "contraband": 28.0, "intel": 20.0, "material": 14.0, "consumable": 6.0, "weapon": 2.0},
	},
	"vault_cache": {
		"title": "Locked Vault Cache",
		"min_items": 5, "max_items": 6,
		"weights": {"contraband": 34.0, "weapon": 20.0, "gear": 18.0, "material": 14.0, "intel": 8.0, "consumable": 6.0},
	},
	"airdrop_pod": {
		"title": "Golden Airdrop Pod",
		"min_items": 4, "max_items": 6,
		"weights": {"contraband": 30.0, "weapon": 22.0, "gear": 18.0, "material": 14.0, "consumable": 10.0, "intel": 6.0},
	},
	"enemy_satchel": {
		"title": "Enemy Loot Satchel",
		"min_items": 2, "max_items": 4,
		"weights": {"consumable": 28.0, "material": 24.0, "intel": 18.0, "contraband": 16.0, "gear": 9.0, "weapon": 5.0},
	},
	"boss_chest": {
		"title": "Apex Boss Sanctum Chest",
		"min_items": 5, "max_items": 6,
		"weights": {"contraband": 34.0, "weapon": 24.0, "gear": 20.0, "material": 12.0, "intel": 6.0, "consumable": 4.0},
	},
}

static var _meta_cache: Dictionary = {}
static var _custom_pools: Dictionary = {} # pool_id -> Array[Dictionary]


static func _ensure_meta_cache() -> void:
	if not _meta_cache.is_empty():
		return
	for item: Dictionary in CONTRABAND_ITEMS:
		_register_meta_entry(item)
	for item: Dictionary in CONSUMABLE_ITEMS:
		_register_meta_entry(item)
	for item: Dictionary in INTEL_ITEMS:
		_register_meta_entry(item)
	for food: String in Registry.PROVISIONS:
		_register_meta_entry({"id":"provision_"+food.to_lower().replace(" ","_"),"name":food,"category":"consumable","provision_id":food,"base_value":15,"rarity":"Rare" if food == "Aether Berry" else "Common"})
	for r: Dictionary in Registry.SMELT_RECIPES + Registry.SHAPED_RECIPES_3X3 + Registry.SHAPED_RECIPES_2X2:
		if not _meta_cache.has(r.name):
			_register_meta_entry({"name":r.name,"category":"material","base_value":r.value,"rarity":r.rarity})

	# Register all 16 crafting materials
	for mat_name: String in Registry.MATERIALS.keys():
		var m: Dictionary = Registry.MATERIALS[mat_name]
		_register_meta_entry({
			"id": "mat_%s" % mat_name.to_lower().replace(" ", "_"),
			"name": mat_name,
			"category": "material",
			"rarity": str(m.get("rarity", "Common")),
			"base_value": int(m.get("value", 25)),
			"stackable": true,
		})

	# Register lootable weapons
	for wid: String in Registry.WEAPONS.keys():
		var w: Dictionary = Registry.WEAPONS[wid]
		var wname: String = str(w.get("name", wid))
		var base_v: int = maxi(160, int(round(float(w.get("cost", 300)) * 0.65)))
		_register_meta_entry({
			"id": "weapon_%s" % wid,
			"name": wname,
			"category": "weapon",
			"rarity": str(w.get("rarity", "Rare")),
			"base_value": base_v,
			"stackable": false,
			"weapon_id": wid,
		})

	# Register attachments
	for aid: String in Registry.ATTACHMENTS.keys():
		var a: Dictionary = Registry.ATTACHMENTS[aid]
		var aname: String = str(a.get("name", aid))
		var rar: String = "Epic" if int(a.get("cost", 200)) >= 400 else ("Rare" if int(a.get("cost", 200)) >= 300 else "Uncommon")
		_register_meta_entry({
			"id": "att_%s" % aid,
			"name": aname,
			"category": "gear",
			"rarity": rar,
			"base_value": int(round(float(a.get("cost", 220)) * 0.75)),
			"stackable": false,
			"attachment_id": aid,
		})

	# Register armor pieces
	for set_id: String in Registry.armor_catalog.families.keys():
		var aset: Dictionary = Registry.armor_catalog.families[set_id]
		var sname: String = str(aset.get("name", set_id))
		var srar: String = str(aset.get("rarity", "Uncommon"))
		var sval: int = maxi(120, int(round(float(aset.get("piece_cost", 200)) * 0.75)))
		for slot: String in aset.slots:
			var full_name: String = "%s %s" % [sname, slot]
			_register_meta_entry({
				"id": "armor_%s_%s" % [set_id, slot.to_lower()],
				"name": full_name,
				"category": "gear",
				"rarity": srar,
				"base_value": sval,
				"stackable": false,
				"armor_set": set_id,
				"armor_slot": slot,
			})

	# Register collector drones
	for did: String in Registry.COLLECTOR_DRONES.keys():
		var dr: Dictionary = Registry.COLLECTOR_DRONES[did]
		var drar: String = "Rift-Mythic" if did == "mk3_chrono" else ("Epic" if did == "mk2_salvage" else "Rare")
		_register_meta_entry({
			"id": "drone_%s" % did,
			"name": str(dr.get("name", did)),
			"category": "gear",
			"rarity": drar,
			"base_value": int(round(float(dr.get("cost", 260)) * 0.8)),
			"stackable": true,
			"drone_id": did,
		})

	# Register tech gadgets
	for g: Dictionary in Registry.TECH_GADGETS:
		var gid: String = str(g.get("id", ""))
		_register_meta_entry({
			"id": "gadget_%s" % gid,
			"name": str(g.get("name", gid)),
			"category": "gear",
			"rarity": "Rare",
			"base_value": int(g.get("cost", 180)),
			"stackable": true,
			"gadget_id": gid,
		})


static func _register_meta_entry(entry: Dictionary) -> void:
	var rec: Dictionary = entry.duplicate(true)
	var rar: String = str(rec.get("rarity", "Common"))
	var rar_spec: Dictionary = Registry.RARITIES.get(rar, Registry.RARITIES["Common"])
	rec["color"] = str(rec.get("color", rar_spec.get("color", "#cbd5e1")))
	rec["base_value"] = int(rec.get("base_value", 65))
	rec["stackable"] = bool(rec.get("stackable", true))
	var id_k: String = str(rec.get("id", ""))
	var name_k: String = str(rec.get("name", id_k))
	if not id_k.is_empty():
		_meta_cache[id_k] = rec
	if not name_k.is_empty():
		_meta_cache[name_k] = rec


static func register_loot_pool(pool_id: String, entries: Array) -> void:
	_ensure_meta_cache()
	if pool_id.is_empty():
		return
	var clean: Array[Dictionary] = []
	for e: Variant in entries:
		if not (e is Dictionary):
			continue
		var d: Dictionary = (e as Dictionary).duplicate(true)
		if not d.has("name"):
			d["name"] = str(d.get("id", "Unknown Item"))
		if not d.has("id"):
			d["id"] = str(d["name"]).to_lower().replace(" ", "_")
		if not d.has("category"):
			d["category"] = "contraband"
		if not d.has("rarity"):
			d["rarity"] = "Rare"
		if not d.has("base_value"):
			d["base_value"] = 120
		if not d.has("weight"):
			d["weight"] = 10.0
		_register_meta_entry(d)
		clean.append(d)
	_custom_pools[pool_id] = clean


static func get_registered_pool(pool_id: String) -> Array:
	return _custom_pools.get(pool_id, [])


static func get_item_meta(item_key: String) -> Dictionary:
	_ensure_meta_cache()
	if item_key.begins_with("gun:"):
		item_key = "weapon_" + item_key.trim_prefix("gun:").get_slice("~", 0)
	elif item_key.begins_with("armor:"):
		item_key = "armor_" + item_key.trim_prefix("armor:").get_slice("~", 0).to_lower()
	elif item_key.begins_with("part:"):
		item_key = "att_" + item_key.trim_prefix("part:")
	if _meta_cache.has(item_key):
		return _meta_cache[item_key]
	return {}


static func is_contraband(item_name: String) -> bool:
	var meta: Dictionary = get_item_meta(item_name)
	return str(meta.get("category", "")) == "contraband"


static func get_container_title(container_kind: String) -> String:
	var prof: Dictionary = CONTAINER_PROFILES.get(container_kind, CONTAINER_PROFILES["supply_crate"])
	return str(prof.get("title", "Loot Container"))


static func get_rarity_rank(rarity: String) -> int:
	var spec: Dictionary = Registry.RARITIES.get(rarity, Registry.RARITIES["Common"])
	return int(spec.get("rank", 1))

static func max_rarity_rank(tier: int) -> int:
	return 3 if tier <= 1 else (4 if tier == 2 else 6)

static func _tier_legal(entry: Dictionary, tier: int) -> bool:
	return get_rarity_rank(str(entry.get("rarity", "Common"))) <= max_rarity_rank(tier)


static func get_highest_rarity(items: Array) -> String:
	var best_r: String = "Common"
	var best_rank: int = 0
	for it: Variant in items:
		if it is Dictionary:
			var r: String = str((it as Dictionary).get("rarity", "Common"))
			var rk: int = get_rarity_rank(r)
			if rk > best_rank:
				best_rank = rk
				best_r = r
	return best_r


static func roll_container_loot(container_kind: String, threat_tier: int, luck_mult: float = 1.0, seed_val: int = 0) -> Array[Dictionary]:
	_ensure_meta_cache()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var tier: int = clampi(threat_tier, 1, 3)
	var prof: Dictionary = CONTAINER_PROFILES.get(container_kind, CONTAINER_PROFILES["supply_crate"])
	var min_c: int = int(prof.get("min_items", 3))
	var max_c: int = int(prof.get("max_items", 5))
	var count: int = rng.randi_range(min_c, max_c)
	var weights: Dictionary = prof.get("weights", {})
	var eff_luck: float = clampf(luck_mult, 0.5, 4.0)

	var out: Array[Dictionary] = []
	var used_names: Dictionary = {}

	# Guarantee signature item for high-value containers
	if container_kind == "weapon_case":
		var w_item: Dictionary = _roll_item_for_category("weapon", tier, eff_luck, rng)
		if not w_item.is_empty():
			out.append(w_item)
			used_names[str(w_item["name"])] = true
	elif container_kind in ["vault_cache", "boss_chest", "airdrop_pod"]:
		var c_item: Dictionary = _roll_item_for_category("contraband", tier, eff_luck * 1.25, rng)
		if not c_item.is_empty():
			out.append(c_item)
			used_names[str(c_item["name"])] = true
	elif container_kind == "enemy_satchel" and rng.randf() < 0.45:
		var dt: Dictionary = _make_rolled_entry(get_item_meta("intel_dogtag"), 1)
		out.append(dt)
		used_names[str(dt["name"])] = true

	if container_kind in ["supply_crate", "medical_box", "airdrop_pod"]:
		var food: String = Registry.PROVISIONS[rng.randi_range(0, 6 if tier >= 2 else 5)]
		out.append(_make_rolled_entry(get_item_meta(food), 2))
		used_names[food] = true

	# Inject custom registered pool item if matching container_kind or "global" exists
	var custom_cands: Array = []
	if _custom_pools.has(container_kind):
		custom_cands.append_array(_custom_pools[container_kind])
	if _custom_pools.has("global"):
		custom_cands.append_array(_custom_pools["global"])
	if not custom_cands.is_empty() and rng.randf() < 0.35:
		var picked_c: Dictionary = custom_cands[rng.randi() % custom_cands.size()]
		var c_entry: Dictionary = _make_rolled_entry(picked_c, 1)
		if not used_names.has(str(c_entry["name"])):
			out.append(c_entry)
			used_names[str(c_entry["name"])] = true

	var attempts: int = 0
	while out.size() < count and attempts < 24:
		attempts += 1
		var cat: String = _pick_weighted_key(weights, rng)
		var rolled: Dictionary = _roll_item_for_category(cat, tier, eff_luck, rng)
		if rolled.is_empty():
			continue
		var rname: String = str(rolled["name"])
		if used_names.has(rname):
			continue
		used_names[rname] = true
		out.append(rolled)
	var legal_out: Array[Dictionary] = []
	var legal_names := {}
	for entry: Dictionary in out:
		if not _tier_legal(entry, tier):
			var replacement := {}
			for retry in 12:
				var candidate := _roll_item_for_category(str(entry.get("category", "material")), tier, eff_luck, rng)
				if not candidate.is_empty() and _tier_legal(candidate, tier) and not legal_names.has(candidate.name):
					replacement = candidate
					break
			if replacement.is_empty(): continue
			entry = replacement
		if legal_names.has(entry.name):
			continue
		entry["definition_id"] = str(entry.get("id", ""))
		entry["source_container"] = container_kind
		entry["source_tier"] = tier
		legal_out.append(entry)
		legal_names[entry.name] = true

	return legal_out


static func _roll_rarity(tier: int, luck_mult: float, rng: RandomNumberGenerator) -> String:
	var base: Dictionary = TIER_RARITY_WEIGHTS.get(tier, TIER_RARITY_WEIGHTS[1])
	var adjusted: Dictionary = {}
	var max_rank: int = 3 if tier == 1 else (4 if tier == 2 else 6)
	for r: String in base.keys():
		if get_rarity_rank(r) > max_rank:
			continue
		var w: float = float(base[r])
		var rk: int = get_rarity_rank(r)
		if rk >= 3:
			w *= pow(luck_mult, float(rk - 2) * 0.65)
		adjusted[r] = w
	return _pick_weighted_key(adjusted, rng)


static func _roll_item_for_category(cat: String, tier: int, luck_mult: float, rng: RandomNumberGenerator) -> Dictionary:
	var target_rarity: String = _roll_rarity(tier, luck_mult, rng)
	var target_rank: int = get_rarity_rank(target_rarity)
	match cat:
		"contraband":
			var pool: Array[Dictionary] = []
			for c: Dictionary in CONTRABAND_ITEMS:
				if get_rarity_rank(str(c["rarity"])) <= target_rank + 1:
					pool.append(c)
			if pool.is_empty():
				pool = CONTRABAND_ITEMS.duplicate()
			# Bias toward closest rarity
			var best_pool: Array[Dictionary] = []
			for c2: Dictionary in pool:
				if abs(get_rarity_rank(str(c2["rarity"])) - target_rank) <= 1:
					best_pool.append(c2)
			var pick_src: Array[Dictionary] = best_pool if not best_pool.is_empty() else pool
			var chosen: Dictionary = pick_src[rng.randi() % pick_src.size()]
			return _make_rolled_entry(get_item_meta(str(chosen["id"])), 1)

		"weapon":
			var w_pool: Array[String] = []
			for wid: String in Registry.WEAPONS.keys():
				if wid == "tool_chrono" or wid == "ar_vanguard":
					continue
				var w: Dictionary = Registry.WEAPONS[wid]
				var wrk: int = get_rarity_rank(str(w.get("rarity", "Rare")))
				if abs(wrk - target_rank) <= 1 or (tier == 3 and wrk >= 4):
					w_pool.append(wid)
			if w_pool.is_empty():
				w_pool = ["pistol_volt", "smg_viper", "sg_breach", "dmr_glacier"]
			var chosen_wid: String = w_pool[rng.randi() % w_pool.size()]
			return _make_rolled_entry(get_item_meta("weapon_%s" % chosen_wid), 1)

		"consumable":
			var chosen_c: Dictionary = CONSUMABLE_ITEMS[rng.randi() % CONSUMABLE_ITEMS.size()]
			var qty: int = rng.randi_range(1, 2) if str(chosen_c["id"]) != "cons_vault_keycard" else 1
			return _make_rolled_entry(get_item_meta(str(chosen_c["id"])), qty)

		"intel":
			var chosen_i: Dictionary = INTEL_ITEMS[rng.randi() % INTEL_ITEMS.size()]
			var qty_i: int = rng.randi_range(1, 2) if str(chosen_i["id"]) == "intel_dogtag" else 1
			return _make_rolled_entry(get_item_meta(str(chosen_i["id"])), qty_i)

		"gear":
			var sub_roll: float = rng.randf()
			if sub_roll < 0.45:
				var aids: Array = Registry.ATTACHMENTS.keys()
				var aid: String = str(aids[rng.randi() % aids.size()])
				return _make_rolled_entry(get_item_meta("att_%s" % aid), 1)
			elif sub_roll < 0.75:
				var set_ids: Array = Registry.armor_catalog.pools[tier]
				if set_ids.is_empty(): return {}
				var sid_pick: String = set_ids[rng.randi() % set_ids.size()]
				var slots: Array = Registry.armor_catalog.families[sid_pick].slots
				var slot_pick: String = slots[rng.randi() % slots.size()]
				return _make_rolled_entry(get_item_meta("armor_%s_%s" % [sid_pick, slot_pick.to_lower()]), 1)
			elif sub_roll < 0.90:
				var g: Dictionary = Registry.TECH_GADGETS[rng.randi() % Registry.TECH_GADGETS.size()]
				return _make_rolled_entry(get_item_meta("gadget_%s" % str(g["id"])), 1)
			else:
				var dids: Array = Registry.COLLECTOR_DRONES.keys()
				var did: String = str(dids[mini(tier - 1, dids.size() - 1)])
				return _make_rolled_entry(get_item_meta("drone_%s" % did), 1)

		_: # "material"
			var max_mat_tier: int = 2 if tier == 1 else (4 if tier == 2 else 6)
			var min_mat_tier: int = 1 if tier == 1 else (2 if tier == 2 else 3)
			var m_pool: Array[String] = []
			for mk: String in Registry.MATERIALS.keys():
				var mt: int = int(Registry.MATERIALS[mk].get("tier", 1))
				if mt >= min_mat_tier and mt <= max_mat_tier:
					m_pool.append(mk)
			if m_pool.is_empty():
				m_pool = ["Iron", "Copper", "Silicon"]
			var m_pick: String = m_pool[rng.randi() % m_pool.size()]
			var m_tier: int = int(Registry.MATERIALS[m_pick].get("tier", 1))
			var bundle_qty: int = rng.randi_range(3, 6) if m_tier <= 2 else (rng.randi_range(2, 4) if m_tier <= 4 else rng.randi_range(1, 2))
			return _make_rolled_entry(get_item_meta(m_pick), bundle_qty)


static func _make_rolled_entry(meta: Dictionary, qty: int) -> Dictionary:
	if meta.is_empty():
		return {}
	var uval: int = int(meta.get("base_value", 65))
	var out: Dictionary = {
		"id": str(meta.get("id", "")),
		"name": str(meta.get("name", "Unknown")),
		"category": str(meta.get("category", "material")),
		"rarity": str(meta.get("rarity", "Common")),
		"color": str(meta.get("color", "#cbd5e1")),
		"qty": maxi(1, qty),
		"unit_value": uval,
		"total_value": uval * maxi(1, qty),
		"revealed": false,
	}
	out["definition_id"] = str(meta.get("id", ""))
	for extra_k: String in ["weapon_id", "attachment_id", "armor_set", "armor_slot", "drone_id", "gadget_id", "provision_id"]:
		if meta.has(extra_k):
			out[extra_k] = meta[extra_k]
	return out


static func _pick_weighted_key(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for k: String in weights.keys():
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return str(weights.keys()[0]) if not weights.is_empty() else "material"
	var r: float = rng.randf() * total
	var acc: float = 0.0
	for k: String in weights.keys():
		acc += maxf(0.0, float(weights[k]))
		if r <= acc:
			return k
	return str(weights.keys()[weights.size() - 1])


static func process_extracted_item(item_name: String, qty: int) -> Dictionary:
	## Resolves special loot categories on successful extraction (weapons unlock or salvage,
	## attachments/armor unlock, drones/gadgets credit to owned dicts, contraband tracked for sale).
	var meta: Dictionary = get_item_meta(item_name)
	var cat: String = str(meta.get("category", "material"))
	var result: Dictionary = {
		"banked_to_stash": false,
		"unlocked_label": "",
		"duplicate_credits": 0,
		"contraband_value": 0,
	}
	if qty <= 0:
		return result

	if cat == "weapon" and meta.has("weapon_id"):
		if item_name.begins_with("gun:"):
			GameState.kit.bank_weapon(item_name.trim_prefix("gun:"))
		else:
			for i in qty:
				GameState.kit.issue_weapon(meta.weapon_id, "Recovered")
		result["unlocked_label"] = "Weapon: %s ×%d" % [PackGrid.label(item_name), qty]
		return result

	if cat == "gear":
		if meta.has("attachment_id"):
			var aid: String = str(meta["attachment_id"])
			for i in qty:
				GameState.unlocked_attachments.append(aid)
			result["unlocked_label"] = "Attachment: %s ×%d" % [item_name, qty]
			return result
		if meta.has("armor_set") and meta.has("armor_slot"):
			var akey: String = "%s_%s" % [str(meta["armor_set"]), str(meta["armor_slot"])]
			if item_name.begins_with("armor:"):
				GameState.kit.bank_armor(item_name.trim_prefix("armor:"))
			else:
				for i in qty: GameState.kit.issue_armor(akey)
			result["unlocked_label"] = "Armor: %s ×%d" % [item_name, qty]
			return result
		if meta.has("drone_id"):
			var did: String = str(meta["drone_id"])
			GameState.drones_owned[did] = int(GameState.drones_owned.get(did, 0)) + qty
			result["unlocked_label"] = "Drone: %s x%d" % [item_name, qty]
			return result
		if meta.has("gadget_id"):
			var gid: String = str(meta["gadget_id"])
			GameState.gadgets_owned[gid] = int(GameState.gadgets_owned.get(gid, 0)) + qty
			result["unlocked_label"] = "Gadget: %s x%d" % [item_name, qty]
			return result

	if item_name == "Vault Keycard":
		GameState.gadgets_owned["vault_bypass_keycard"] = int(GameState.gadgets_owned.get("vault_bypass_keycard", 0)) + qty
		result["unlocked_label"] = "Vault Bypass Keycard x%d" % qty
		return result

	if item_name == "Thermal Tonic":
		GameState.potions_owned["Thermal Tonic"] = int(GameState.potions_owned.get("Thermal Tonic", 0)) + qty
		return result

	if cat == "contraband":
		result["contraband_value"] = int(meta.get("base_value", 140)) * qty

	GameState.stash[item_name] = int(GameState.stash.get(item_name, 0)) + qty
	result["banked_to_stash"] = true
	return result


static func add_convoy_guarantees(items: Array[Dictionary]) -> void:
	var guarantees := {"contraband_bullion":1,"cons_ammo_crate":2}
	for id: String in guarantees:
		var quantity: int = guarantees[id]
		for i in range(items.size()-1,-1,-1):
			if items[i].id == id:
				quantity += items[i].qty
				items.remove_at(i)
		var row := _make_rolled_entry(get_item_meta(id),quantity)
		row.source_container = "airdrop_pod"
		row.source_tier = 3
		items.append(row)
