extends Node
const TutorialEngine=preload("res://systems/tutorial_engine.gd")
## Single source of truth for Riftbound: Omni-Extraction player progression, inventory, stations, and raid state.

var schema_version: int = 2

# Core progression
var credits: int = 650:
	set(value):
		if session != null and session.is_active():
			session.field_earnings += maxi(0,value-credits)
			session.field_expenses += maxi(0,credits-value)
		credits = value
var essence: int = 120
var xp: int = 0
var level: int = 1
var skill_xp: Dictionary = {
	"Combat": 0, "Survival": 0, "Crafting": 0,
	"Engineering": 0, "Tech": 0, "Exploration": 0,
}
var progression_state: Dictionary = ProgressionEngine.default_state()
var crew_duties: Dictionary = {}
var faction_rep: Dictionary = {
	"vanguard": 0, "synth_guild": 0, "wildkeepers": 0,
	"black_market": 0, "chrono_order": 0,
}

# Tiers
var backpack_level: int = 1
var safe_pocket_level: int = 1
var stash_level: int = 1
var queue_speed_level: int = 1
var hydroponics_level: int = 1
var multitool_tier: int = 1

var session: RaidSession = RaidSession.new()
var kit := EquipmentKit.new()

# Unlocks & Loadout
var unlocked_weapons: Array[String] = ["ar_vanguard", "tool_chrono"]
var discovered_weapons: Array[String] = ["ar_vanguard", "tool_chrono"]
var hotbar_weapons: Array[String] = ["ar_vanguard", "", "tool_chrono"]
var active_hotbar_slot: int = 0

var unlocked_attachments: Array[String] = ["holo_sight"]
var weapon_attachments: Dictionary = {} # weapon_id -> {Optic, Barrel, Mag, Ammo}
var weapon_durability: Dictionary = {"ar_vanguard": 120.0, "tool_chrono": 150.0}
var weapon_temper: Dictionary = {} # weapon_id -> int (0..5)
var weapon_infusions: Dictionary = {} # weapon_id -> {name: String, level: int}

var unlocked_abilities: Array[String] = ["phase_blink", "void_vortex", "recon_pulse", "orbital_rail"]
var equipped_abilities: Dictionary = {
	"Movement": "phase_blink",
	"Tactical": "void_vortex",
	"Utility": "recon_pulse",
	"Ultimate": "orbital_rail",
}
var ability_presets: Dictionary = {
	"Expedition": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
	"Siege": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
	"Custom": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
}
var active_ability_preset: String = "Expedition"

var unlocked_companions: Array[String] = ["none", "robo_dog"]
var equipped_companion: String = "robo_dog"

var unlocked_armor: Dictionary = {"scavenger_Helm": true, "scavenger_Chest": true, "scavenger_Boots": true}
var discovered_armor: Dictionary = {"scavenger_Helm": true, "scavenger_Chest": true, "scavenger_Boots": true}
var equipped_armor: Dictionary = {"Helm": "scavenger", "Chest": "scavenger", "Boots": "scavenger"}
var armor_durability: Dictionary = {"Helm": 100.0, "Chest": 100.0, "Boots": 100.0}

# Inventories: item_name -> qty
var stash: Dictionary = {
	"Kinetic rounds":60, "Energy rounds":40, "Shells rounds":16, "Heavy rounds":8,
	"Wood": 14, "Stone": 12, "Coal": 8, "Copper": 8, "Iron": 10,
	"Sulfur": 4, "Silicon": 4, "Quartz": 4, "Field Medkit": 3, "Nano-Shield Cell": 2,
	"Bandage Roll": 4, "Ammo Crate": 2,
}
var tactical_rig: Dictionary = {"Field Medkit": 1, "Bandage Roll": 2, "Nano-Shield Cell": 1}
var raid_bag: Dictionary = {}
var safe_pocket: Dictionary = {}
var material_pouch: Dictionary = {}
var raid_fir_items: Dictionary = {} # item_name -> FiR qty acquired during active raid
var stash_fir_items: Dictionary = {} # item_name -> FiR qty banked in Citadel stash
var packed_stash_fir: Dictionary = {} # item_name -> stash FiR qty packed at HOME (restored if unpacked pre-launch, cleared on deploy)
var raid_ammo_reserve: Dictionary = {"Kinetic":0, "Energy":0, "Shells":0, "Heavy":0}
var potions_owned: Dictionary = {"Antidote Vial": 1, "Thermal Tonic": 1}
var meals_owned: Dictionary = {"Rift Stew": 2}
var drones_owned: Dictionary = {"mk1_quarry": 1}
var gadgets_owned: Dictionary = {"vault_bypass_keycard": 1}

var workshop := Workshop.new()
var enchanting_offers: Array[Dictionary] = []

# Contracts, Trophies, Lore, Blueprints & Citadel Builds
var pinned_contract := ""
var contract_progress: Dictionary = {} # contract_id -> int
var completed_contracts: Array[String] = []
var earned_trophies: Array[String] = []
var unlocked_lore: Array[String] = []
var custom_blueprints: Array[Dictionary] = []
var citadel_builds: Array[Dictionary] = []
var estate := EstateData.defaults()
var estate_rooms := {}

func save_estate_preferences(previous: Dictionary) -> bool:
	if not (session.is_home() or session.is_active()) or not SaveManager.save_game():
		estate = previous
		EventBus.notification_pushed.emit("Could not save construction preferences.","#fb7185")
		return false
	EventBus.inventory_changed.emit()
	return true

func pin_construction(bp: Dictionary) -> String:
	var mats:=BlueprintEngine.action_cost(bp)
	if mats.is_empty(): return "This design has no material bill."
	var before := estate.duplicate(true)
	var id := str(bp.get("id",bp.get("name","Plan")))
	var label := str(bp.get("name","Plan")).left(48)
	var plans := {id:{"name":label,"mats":mats}}
	plans.merge(estate.plans)
	estate.plans = plans
	if not save_estate_preferences(before): return "Could not pin construction project."
	EventBus.notification_pushed.emit("Tracking "+label+" • manage on the Citadel map [M]", "#38bdf8")
	return ""
var raids_completed: int = 0
var bosses_defeated_count: int = 0

# Live Raid Configuration & Transient State
var in_raid: bool = false
var selected_biome: String = "shattered_metropolis"
var selected_difficulty: String = "Standard"
var selected_raid_mode: String = "tactical_extraction"
var selected_mutators: Array[String] = []
var selected_trade_faction: String = "black_market"
var market_stock := {}
var gear_insured: bool = false
var insurance_record: Dictionary = {} # {"active": bool, "weapons": Array, "armor_keys": Array, "armor_labels": Array, "premium_paid": int}
var active_buffs: Dictionary = {} # buff_id -> remaining_seconds
var current_weather: String = "Clear"
var raid_has_vault_core: bool = false
var raid_boss_defeated: bool = false
var raid_kills: int = 0
var raid_harvests: int = 0
var raid_vaults_hacked: int = 0
var raid_builds_placed: int = 0
var vehicle_cargo_bonus_slots: int = 0

# Settings Sliders (live-applied & saved)
var settings: Dictionary = {
	"fov": 72.0,
	"move_speed": 8.5,
	"jump_force": 9.2,
	"max_health": 160.0,
	"max_shield": 110.0,
	"storm_duration": 280.0,
	"disable_storm_damage": false,
	"extract_hold": 12.0,
	"double_jump": true,
	"perf_tier": "balanced",
	"master_vol": 0.85,
	"sfx_vol": 0.85,
	"music_vol": 0.55,
	"muted": false,
	"show_touch_controls": false,
	"touch_auto_sprint": true,
	"toggle_sprint": false,
}
var onboarding_state: Dictionary={"status":"not_started","step_id":"citadel_interact","completed_steps":[],"eligible":true}
var accessibility: Dictionary={"text_scale":1.0,"high_contrast":false,"reduced_motion":false,"reduced_flashes":false,"touch_scale":1.0,"touch_opacity":0.82,"touch_handedness":"right"}
var control_bindings: Dictionary={}


func get_active_weapon_id() -> String:
	if active_hotbar_slot >= 0 and active_hotbar_slot < hotbar_weapons.size():
		var wid: String = hotbar_weapons[active_hotbar_slot]
		if not wid.is_empty():
			return wid
	return "ar_vanguard"


func get_active_biome_id() -> String:
	if session.is_active() or session.is_settling():
		var mb: String = str(session.get_manifest_field("biome_id", ""))
		if not mb.is_empty():
			return mb
	return selected_biome


func get_active_difficulty() -> String:
	if session.is_active() or session.is_settling():
		var md: String = str(session.get_manifest_field("difficulty", ""))
		if not md.is_empty():
			return md
	return selected_difficulty


func get_active_raid_mode() -> String:
	if session.is_active() or session.is_settling():
		var mm: String = str(session.get_manifest_field("mode_id", ""))
		if not mm.is_empty():
			return mm
	return selected_raid_mode


func get_active_raid_mode_spec() -> Dictionary:
	if session.is_active() or session.is_settling():
		var ms: Variant = session.get_manifest_field("mode_spec", {})
		if ms is Dictionary and not (ms as Dictionary).is_empty():
			return (ms as Dictionary).duplicate(true)
	return RaidDirector.get_raid_mode(selected_raid_mode)


func get_active_mutators() -> Array[String]:
	if session.is_active() or session.is_settling():
		var m_arr: Variant = session.get_manifest_field("mutators", [])
		if m_arr is Array:
			var out: Array[String] = []
			for mv: Variant in m_arr:
				out.append(str(mv))
			return out
	return selected_mutators.duplicate()


func get_active_rule_setting(key: String, default_val: Variant) -> Variant:
	if session.is_active() or session.is_settling():
		var r_dict: Variant = session.get_manifest_field("rule_settings", {})
		if r_dict is Dictionary and (r_dict as Dictionary).has(key):
			return (r_dict as Dictionary)[key]
	return settings.get(key, default_val)


func _get_effective_phase_for_access() -> int:
	if in_raid and session.is_home():
		return RaidSession.Phase.ACTIVE
	if not in_raid and session.is_active():
		return RaidSession.Phase.HOME
	return session.phase


func get_compartment_dict(comp_name: String) -> Dictionary:
	match comp_name:
		"stash": return stash
		"tactical_rig": return tactical_rig
		"raid_bag": return raid_bag
		"safe_pocket": return safe_pocket
		"material_pouch": return material_pouch
		"potions_owned": return potions_owned
		"meals_owned": return meals_owned
		"gadgets_owned": return gadgets_owned
		"drones_owned": return drones_owned
		_: return {}


func get_compartment_capacity(comp_name: String) -> int:
	match comp_name:
		"stash": return get_stash_capacity()
		"tactical_rig": return get_tactical_rig_capacity()
		"raid_bag": return get_backpack_capacity()
		"safe_pocket": return get_safe_pocket_capacity()
		"material_pouch": return get_material_pouch_capacity()
		_: return 9999


func get_legal_sources(action: String = "") -> Array[String]:
	return RaidSession.resolve_legal_sources(_get_effective_phase_for_access(), action)


func get_accessible_item_count(item_name: String, action: String = "") -> int:
	var srcs: Array[String] = get_legal_sources(action)
	var total: int = 0
	for sname: String in srcs:
		var d: Dictionary = get_compartment_dict(sname)
		total += maxi(0, int(d.get(item_name, 0)))
	return total


func get_packed_item_count(item_name: String) -> int:
	return (
		maxi(0, int(tactical_rig.get(item_name, 0)))
		+ maxi(0, int(raid_bag.get(item_name, 0)))
		+ maxi(0, int(safe_pocket.get(item_name, 0)))
		+ maxi(0, int(material_pouch.get(item_name, 0)))
	)


func get_total_item_count(item_name: String) -> int:
	return get_accessible_item_count(item_name, "")


func get_combined_inventory(action: String = "") -> Dictionary:
	var combined: Dictionary = {}
	var srcs: Array[String] = get_legal_sources(action)
	for sname: String in srcs:
		var bag: Dictionary = get_compartment_dict(sname)
		for k: Variant in bag.keys():
			var ks: String = str(k)
			var q: int = int(bag[k])
			if q > 0:
				combined[ks] = int(combined.get(ks, 0)) + q
	return combined


func get_backpack_capacity() -> int:
	var idx: int = clampi(backpack_level - 1, 0, Registry.BACKPACK_TIERS.size() - 1)
	var base_slots: int = int(Registry.BACKPACK_TIERS[idx]["slots"])
	return base_slots + get_armor_bag_bonus()


func get_tactical_rig_capacity(sets: Dictionary = equipped_armor) -> int:
	var upgraded_vest: bool = (
		str(sets.get("Chest", "scavenger")) != "scavenger"
		or str(sets.get("Helm", "scavenger")) != "scavenger"
	)
	return 6 + (2 if upgraded_vest else 0) + (2 if workshop.webbing else 0)


func get_material_pouch_capacity() -> int:
	return 8 + ((backpack_level - 1) + (multitool_tier - 1)) * 4


func get_safe_pocket_capacity() -> int:
	var idx: int = clampi(safe_pocket_level - 1, 0, Registry.SAFE_POCKET_TIERS.size() - 1)
	return int(Registry.SAFE_POCKET_TIERS[idx]["slots"])


func get_stash_capacity() -> int:
	var idx: int = clampi(stash_level - 1, 0, Registry.STASH_TIERS.size() - 1)
	var lockers := 0
	for r in citadel_builds:
		if r.get("type")=="loot_crate_storage": lockers+=1
	return int(Registry.STASH_TIERS[idx]["slots"]) + mini(6,lockers)*10


func get_max_carry_weight() -> float:
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "weight"})
	return 32.0 + float(backpack_level - 1) * 6.0 + float(eff.get("max_weight_bonus", 0.0))


func get_carry_weight_info() -> Dictionary:
	var equipped_kg := 0.0
	for wid: String in hotbar_weapons:
		if not wid.is_empty():
			equipped_kg += InventoryEngine.weapon_weight(wid, weapon_attachments.get(wid, {}))
			equipped_kg += kit.remaining(wid) * InventoryEngine.get_item_weight(get_ammo_class_for_weapon(wid) + " rounds")
	for family: String in raid_ammo_reserve:
		equipped_kg += int(raid_ammo_reserve[family]) * InventoryEngine.get_item_weight(family + " rounds")
	for key: String in raid_bag:
		if key.begins_with("gun:"):
			var uid := key.trim_prefix("gun:")
			equipped_kg += kit.remaining(uid) * InventoryEngine.get_item_weight(get_ammo_class_for_weapon(uid) + " rounds")
			equipped_kg += InventoryEngine.weapon_weight(uid, weapon_attachments.get(uid, {})) - InventoryEngine.get_item_weight(key)
	for slot: String in equipped_armor:
		var set_id: String = equipped_armor[slot]
		equipped_kg += InventoryEngine.get_item_weight("armor_%s_%s" % [set_id, slot.to_lower()])
	return InventoryEngine.compute_carry_weight(raid_bag, tactical_rig, material_pouch, get_max_carry_weight(), safe_pocket, equipped_kg)


func is_raw_material(item_name: String) -> bool:
	return Registry.MATERIALS.has(item_name)


func compartment_error(dest: String, item: String, qty: int) -> String:
	if qty < 1 or item.is_empty():
		return "Invalid stack."
	var bag := get_compartment_dict(dest)
	match dest:
		"tactical_rig":
			if not is_rig_consumable(item):
				return "Rig accepts quick-use supplies only."
		"material_pouch":
			if not is_raw_material(item):
				return "Pouch accepts raw materials only."
		"safe_pocket":
			var meta := LootEngine.get_item_meta(item)
			if meta.has("weapon_id") or meta.has("armor_set") or meta.has("drone_id") or RaidSession.AMMO_CRATE_GRANTS.has(item):
				return "Too large for the Safe Pocket."
			var limit := 3 if is_raw_material(item) else (2 if is_rig_consumable(item) else 1)
			if int(bag.get(item, 0)) + qty > limit:
				return "Safe limit: %d. Move smaller quantities from your pack." % limit
		"raid_bag": pass
		_: return "Unknown compartment."
	var projected := bag.duplicate()
	projected[item] = int(bag.get(item,0)) + qty
	if not kit.can_fit(dest, projected): return "No space for this stack. Try sorting or rotating gear."
	return ""


func is_potion_item(item_name: String) -> bool:
	var base_n: String = item_name.trim_prefix("Concentrated ").trim_prefix("Aether-Infused ")
	for p: Dictionary in Registry.POTIONS:
		if str(p.get("name", "")) == base_n:
			return true
	return false


func is_meal_item(item_name: String) -> bool:
	for m: Dictionary in Registry.MEALS:
		if str(m.get("name", "")) == item_name:
			return true
	return false


func get_gadget_id_for_display_name(item_name: String) -> String:
	if item_name == "Vault Keycard" or item_name == "Vault Bypass Keycard":
		return "vault_bypass_keycard"
	for g: Dictionary in Registry.TECH_GADGETS:
		if str(g.get("name", "")) == item_name or str(g.get("id", "")) == item_name:
			return str(g["id"])
	return ""


func get_gadget_display_name(gadget_id: String) -> String:
	var canon: String = normalize_gadget_id(gadget_id)
	for g: Dictionary in Registry.TECH_GADGETS:
		if str(g.get("id", "")) == canon:
			return str(g["name"])
	return canon


func get_drone_id_for_display_name(item_name: String) -> String:
	for did: String in Registry.COLLECTOR_DRONES.keys():
		var d: Dictionary = Registry.COLLECTOR_DRONES[did]
		if str(d.get("name", "")) == item_name or did == item_name:
			return did
	return ""


func get_drone_display_name(drone_id: String) -> String:
	if Registry.COLLECTOR_DRONES.has(drone_id):
		return str(Registry.COLLECTOR_DRONES[drone_id].get("name", drone_id))
	return drone_id


func resolve_supply_meta(item_key: String, hint_store: String = "") -> Dictionary:
	# Determines exact home store, canonical home key, carried display key, and legal field compartment
	if hint_store == "potions_owned" or is_potion_item(item_key):
		return {
			"home_store": "potions_owned",
			"home_key": item_key,
			"carried_key": item_key,
			"preferred_comp": "tactical_rig",
			"fallback_comp": "raid_bag",
		}
	if hint_store == "meals_owned" or is_meal_item(item_key):
		return {
			"home_store": "meals_owned",
			"home_key": item_key,
			"carried_key": item_key,
			"preferred_comp": "tactical_rig",
			"fallback_comp": "raid_bag",
		}
	var did: String = get_drone_id_for_display_name(item_key)
	if hint_store == "drones_owned" or not did.is_empty():
		var canon_d: String = did if not did.is_empty() else item_key
		return {
			"home_store": "drones_owned",
			"home_key": canon_d,
			"carried_key": get_drone_display_name(canon_d),
			"preferred_comp": "raid_bag",
			"fallback_comp": "",
		}
	var gid: String = get_gadget_id_for_display_name(item_key)
	if hint_store == "gadgets_owned" or not gid.is_empty():
		var canon_g: String = normalize_gadget_id(gid if not gid.is_empty() else item_key)
		return {
			"home_store": "gadgets_owned",
			"home_key": canon_g,
			"carried_key": get_gadget_display_name(canon_g),
			"preferred_comp": "tactical_rig",
			"fallback_comp": "raid_bag",
		}
	if is_raw_material(item_key):
		return {
			"home_store": "stash",
			"home_key": item_key,
			"carried_key": item_key,
			"preferred_comp": "material_pouch",
			"fallback_comp": "",
		}
	if is_rig_consumable(item_key):
		return {
			"home_store": "stash",
			"home_key": item_key,
			"carried_key": item_key,
			"preferred_comp": "tactical_rig",
			"fallback_comp": "raid_bag",
		}
	return {
		"home_store": "stash",
		"home_key": item_key,
		"carried_key": item_key,
		"preferred_comp": "raid_bag",
		"fallback_comp": "",
	}


func is_rig_consumable(item_name: String) -> bool:
	if item_name.ends_with(" rounds"): return true
	if item_name in [
		"Field Splint", "Bandage Roll", "Field Medkit", "Nano-Shield Cell", "Ammo Crate",
		"Scrap Ammo Pack", "Combat Stim", "Thermal Tonic", "Vault Keycard",
		"Vault Bypass Keycard", "Tactical Signal Flare", "Portable EMP Mine",
		"Flare Beacon", "Cryo Grenade Pack", "Extraction Beacon Token",
	]:
		return true
	if is_potion_item(item_name) or is_meal_item(item_name):
		return true
	if not get_gadget_id_for_display_name(item_name).is_empty():
		return true
	var meta: Dictionary = LootEngine.get_item_meta(item_name)
	if not meta.is_empty():
		var cat: String = str(meta.get("category", ""))
		if cat == "consumable" or meta.has("gadget_id"):
			return true
	return false


func mark_item_fir(item_name: String, qty: int = 1) -> void:
	if qty <= 0:
		return
	raid_fir_items[item_name] = int(raid_fir_items.get(item_name, 0)) + qty


func is_item_fir(item_name: String) -> bool:
	return int(raid_fir_items.get(item_name, 0)) > 0


func get_fir_count(item_name: String) -> int:
	return int(raid_fir_items.get(item_name, 0))


func get_ammo_class_for_weapon(weapon_id: String) -> String:
	var w: Dictionary = Registry.get_weapon(weapon_id)
	if bool(w.get("is_melee", false)) or weapon_id == "tool_chrono":
		return ""
	var cls: String = str(w.get("class", "Rifle"))
	match cls:
		"Shotgun":
			return "Shells"
		"Launcher", "Sniper":
			return "Heavy"
		"Energy", "Bow":
			return "Energy"
		_:
			return "Kinetic"


func replenish_raid_ammo(kinetic: int = 45, energy: int = 35, shells: int = 12, heavy: int = 8) -> void:
	raid_ammo_reserve["Kinetic"] = int(raid_ammo_reserve.get("Kinetic", 0)) + kinetic
	raid_ammo_reserve["Energy"] = int(raid_ammo_reserve.get("Energy", 0)) + energy
	raid_ammo_reserve["Shells"] = int(raid_ammo_reserve.get("Shells", 0)) + shells
	raid_ammo_reserve["Heavy"] = int(raid_ammo_reserve.get("Heavy", 0)) + heavy


func unpack_ammo_crate(source_comp: String, item_key: String) -> Dictionary:
	if not session.can_use_field_items() and not in_raid:
		return {"ok": false, "error": "Ammo crates can only be unpacked during an active raid."}
	if not (source_comp in ["tactical_rig", "raid_bag"]):
		return {"ok": false, "error": "Move ammo crate to Tactical Rig or Backpack before unpacking."}
	if not RaidSession.AMMO_CRATE_GRANTS.has(item_key):
		return {"ok": false, "error": "Item is not an unpackable ammo crate."}
	var bag: Dictionary = get_compartment_dict(source_comp)
	var have: int = int(bag.get(item_key, 0))
	if have <= 0:
		return {"ok": false, "error": "No %s remaining in %s." % [item_key, source_comp]}
	# Deduct BEFORE replenishing reserve
	if have - 1 <= 0:
		bag.erase(item_key)
	else:
		bag[item_key] = have - 1
	_clamp_raid_fir_to_carried(item_key)
	var grant: Dictionary = RaidSession.AMMO_CRATE_GRANTS[item_key]
	replenish_raid_ammo(
		int(grant["Kinetic"]),
		int(grant["Energy"]),
		int(grant["Shells"]),
		int(grant["Heavy"])
	)
	EventBus.inventory_changed.emit()
	return {"ok": true, "grant": grant.duplicate(true)}


func get_average_armor_durability() -> float:
	var total: float = 0.0
	for slot: String in ["Helm", "Chest", "Boots"]:
		total += clampf(float(armor_durability.get(slot, 100.0)), 0.0, 100.0)
	return total / 3.0


func get_armor_repair_cost() -> int:
	var missing: float = 0.0
	for slot: String in ["Helm", "Chest", "Boots"]:
		missing += maxf(0.0, 100.0 - clampf(float(armor_durability.get(slot, 100.0)), 0.0, 100.0))
	return specialist_price(missing)

func specialist_price(missing: float) -> int:
	var price := armor_repair_price(missing)
	var discount: float = 0.10 if estate_rooms.get("armory",false) else 0.0
	if not get_crew_duty("armory").is_empty(): discount=minf(0.15,discount+0.05)
	return roundi(float(price)*(1.0-discount))


func get_crew_duty(slot: String) -> Dictionary:
	return CrewEngine.duty_for_slot(get_active_crew_duties(),slot)


func get_field_vehicle_repair_iron_cost() -> int:
	return maxi(1,2-int(round(get_crew_modifier("field_repair_iron_cost","contraption_garage"))))

func armor_repair_price(missing: float) -> int:
	if missing <= 0.1:
		return 0
	return maxi(10, int(round(missing * 1.2)))


func equipped_repair_quote() -> Dictionary:
	return {"pieces":kit.armor_snapshot(),"cost":get_armor_repair_cost()}

func repair_all_armor(expected: Dictionary = {}) -> int:
	if not session.can_edit_home(): return 0
	if not expected.is_empty() and expected != equipped_repair_quote(): return 0
	var cost: int = get_armor_repair_cost()
	if cost <= 0 or credits < cost:
		return 0
	var old := armor_durability.duplicate()
	credits -= cost
	for slot in ArmorEngine.SLOTS: armor_durability[slot] = 100.0
	if not SaveManager.save_game():
		credits += cost
		armor_durability = old
		EventBus.notification_pushed.emit("Repair save failed • credits and condition restored", "#fb7185")
		return 0
	EventBus.inventory_changed.emit()
	return cost


func is_weapon_protected(weapon_id: String) -> bool:
	if weapon_id.is_empty() or weapon_id == "ar_vanguard" or weapon_id == "tool_chrono":
		return true
	var inf: Dictionary = weapon_infusions.get(weapon_id, {})
	if str(inf.get("name", "")) == "Soulbound":
		return true
	return false


func is_gear_insured() -> bool:
	return bool(insurance_record.get("active", false))


func compute_risked_loadout() -> Dictionary:
	var risked_weapons: Array[String] = []
	var protected_weapons: Array[String] = []
	var risked_armor: Array[String] = []
	var risked_armor_keys: Array[String] = []
	var risked_val: int = 0
	for wid: String in hotbar_weapons:
		if wid.is_empty():
			continue
		if is_weapon_protected(wid):
			if not protected_weapons.has(wid):
				protected_weapons.append(wid)
		elif not risked_weapons.has(wid):
			risked_weapons.append(wid)
			risked_val += maxi(150, int(Registry.get_weapon(wid).get("cost", 250)))
	for slot: String in ["Helm", "Chest", "Boots"]:
		var sid: String = str(equipped_armor.get(slot, "scavenger"))
		if sid != "scavenger" and Registry.ARMOR_SETS.has(sid):
			risked_armor.append(PackGrid.label("armor:"+kit.armor_uid(slot)))
			risked_armor_keys.append(kit.armor_uid(slot))
			risked_val += int(Registry.ARMOR_SETS[sid].get("piece_cost", 200))
	var rig_val: int = InventoryEngine.compute_bag_value(tactical_rig)
	var has_eligible: bool = (not risked_weapons.is_empty()) or (not risked_armor_keys.is_empty())
	var fperks: Dictionary = get_faction_trade_perks()
	var disc: float = float(fperks.get("insurance_discount", 0.0))
	var ins_cost: int = 0
	var relief := 0
	if has_eligible:
		var base_ins: float = float(maxi(Registry.GEAR_INSURANCE_COST, int(round(float(risked_val) * 0.12))))
		ins_cost = maxi(40, int(round(base_ins * (1.0 - disc))))
		if progression_state.recovery_cache.kind=="insurance":
			relief=mini(40,ins_cost-40)
			ins_cost-=relief
	return {
		"weapons": risked_weapons,
		"protected_weapons": protected_weapons,
		"armor": risked_armor,
		"armor_keys": risked_armor_keys,
		"rig_value": rig_val,
		"eligible_value": risked_val,
		"total_value": risked_val + rig_val,
		"has_eligible_gear": has_eligible,
		"insurance_cost": ins_cost,
		"recovery_discount": relief,
		"insurance_discount_pct": int(round(disc * 100.0)),
	}


func purchase_insurance(expected := {}) -> Dictionary:
	if not session.can_edit_home():
		return {"ok": false, "error": "Insurance can only be purchased in the Citadel."}
	if is_gear_insured():
		return {"ok": false, "error": "Loadout is already insured."}
	var risk: Dictionary = compute_risked_loadout()
	if not expected.is_empty() and expected != risk: return {"ok":false,"error":"Coverage changed. Review your gear and premium."}
	if not bool(risk["has_eligible_gear"]):
		return {"ok": false, "error": "No eligible non-starter gear to insure."}
	var cost: int = int(risk["insurance_cost"])
	if credits < cost:
		return {"ok": false, "error": "Need %d cr to insure loadout." % cost}
	var prev_credits: int = credits
	var prev_rec: Dictionary = insurance_record.duplicate(true)
	var prev_recovery: Dictionary = progression_state.recovery_cache.duplicate(true)
	credits -= cost
	insurance_record = {
		"active": true,
		"weapons": (risk["weapons"] as Array).duplicate(),
		"armor_keys": (risk["armor_keys"] as Array).duplicate(),
		"armor_labels": (risk["armor"] as Array).duplicate(),
		"premium_paid": cost,
		"recovery_discount":risk.recovery_discount,
	}
	gear_insured = true
	if progression_state.recovery_cache.get("kind", "") == "insurance":
		progression_state.recovery_cache = {"available": false, "kind": ""}
	if has_node("/root/SaveManager"):
		var saved: bool = SaveManager.save_game()
		if not saved:
			credits = prev_credits
			insurance_record = prev_rec
			gear_insured = bool(prev_rec.get("active", false))
			progression_state.recovery_cache = prev_recovery
			return {"ok": false, "error": "Local save failed; insurance purchase rolled back."}
	EventBus.inventory_changed.emit()
	return {"ok": true, "premium_paid": cost}


func cancel_insurance(expected := {}) -> Dictionary:
	if not expected.is_empty() and expected != insurance_record: return {"ok":false,"error":"Policy changed. Review coverage."}
	if not session.can_edit_home():
		return {"ok": false, "error": "Insurance cannot be cancelled during a raid."}
	if not is_gear_insured():
		return {"ok": false, "error": "No active insurance policy."}
	var refund: int = maxi(0, int(insurance_record.get("premium_paid", 0)))
	var prev_credits: int = credits
	var prev_rec: Dictionary = insurance_record.duplicate(true)
	credits += refund
	insurance_record = {}
	gear_insured = false
	if has_node("/root/SaveManager"):
		var saved: bool = SaveManager.save_game()
		if not saved:
			credits = prev_credits
			insurance_record = prev_rec
			gear_insured = true
			return {"ok": false, "error": "Local save failed; cancellation rolled back."}
	EventBus.inventory_changed.emit()
	return {"ok": true, "refund": refund}


func equip_weapon_to_slot(weapon_id: String, slot_idx: int) -> Dictionary:
	if not session.can_edit_home():
		return {"ok": false, "error": "Equipment cannot be changed during a raid."}
	if is_gear_insured():
		return {"ok": false, "error": "Cancel active insurance before modifying loadout."}
	if slot_idx not in [0,1] or weapon_id == "tool_chrono":
		return {"ok": false, "error": "Invalid hotbar slot."}
	if not weapon_id.is_empty() and not unlocked_weapons.has(weapon_id):
		return {"ok": false, "error": "Weapon not owned (replace lost weapon first)."}
	var prev_idx := hotbar_weapons.find(weapon_id) if not weapon_id.is_empty() else -1
	if prev_idx >= 0: hotbar_weapons[prev_idx] = hotbar_weapons[slot_idx]
	hotbar_weapons[slot_idx] = weapon_id
	repair_loadout_invariants()
	if not hotbar_weapons[slot_idx].is_empty():
		active_hotbar_slot = slot_idx
	EventBus.active_weapon_changed.emit(active_hotbar_slot, get_active_weapon_id())
	EventBus.inventory_changed.emit()
	return {"ok": true, "slot": slot_idx}


func change_attachment(slot: int, expected_weapon: String, aid: String) -> String:
	if not session.can_edit_home() or slot < 0 or slot >= hotbar_weapons.size() or hotbar_weapons[slot] != expected_weapon:
		return "Loadout changed. Select a weapon again."
	if is_gear_insured():
		return "Cancel insurance before changing your loadout."
	if not CombatPipeline.accepts_attachment(expected_weapon, aid):
		return "This attachment does not fit."
	var part: Dictionary = Registry.ATTACHMENTS[aid]
	var fittings: Dictionary = weapon_attachments.get(expected_weapon, {}).duplicate()
	var removing: bool = fittings.get(part.slot, "") == aid
	var buying := not removing and not unlocked_attachments.has(aid)
	var price: int = part.cost if buying else 0
	if credits < price:
		return "Need %d more credits." % (price - credits)
	var previous := weapon_attachments.duplicate(true)
	var previous_parts := unlocked_attachments.duplicate()
	var old: String = fittings.get(part.slot, "")
	if not old.is_empty(): unlocked_attachments.append(old)
	if removing:
		fittings.erase(part.slot)
	else:
		fittings[part.slot] = aid
		if not buying: unlocked_attachments.erase(aid)
	weapon_attachments[expected_weapon] = fittings
	if kit.remaining(expected_weapon) > kit.mag_capacity(expected_weapon):
		weapon_attachments = previous
		unlocked_attachments = previous_parts
		return "Unload the magazine before reducing capacity."
	if buying:
		credits -= price
	if not SaveManager.save_game():
		weapon_attachments = previous
		unlocked_attachments = previous_parts
		if buying:
			credits += price
		return "Could not save. Fitting unchanged."
	if slot == active_hotbar_slot:
		EventBus.active_weapon_changed.emit(slot, expected_weapon)
	EventBus.inventory_changed.emit()
	return ""


func equip_newly_acquired_weapon(weapon_id: String) -> int:
	if not session.can_edit_home() or is_gear_insured() or not unlocked_weapons.has(weapon_id):
		return -1
	if not discovered_weapons.has(weapon_id):
		discovered_weapons.append(weapon_id)
	for i: int in range(hotbar_weapons.size()):
		if hotbar_weapons[i] == weapon_id:
			return i
	for i: int in range(hotbar_weapons.size()):
		if hotbar_weapons[i].is_empty():
			hotbar_weapons[i] = weapon_id
			EventBus.active_weapon_changed.emit(active_hotbar_slot, get_active_weapon_id())
			EventBus.inventory_changed.emit()
			return i
	return -1


func clear_lost_weapon_state(weapon_id: String) -> void:
	clear_display("gun:"+weapon_id)
	kit.magazines.erase(weapon_id)
	kit.origins.erase(weapon_id)
	weapon_durability.erase(weapon_id)
	weapon_temper.erase(weapon_id)
	weapon_attachments.erase(weapon_id)
	weapon_infusions.erase(weapon_id)

func clear_display(key: String) -> void:
	for r in citadel_builds:
		if r.get("display")==key: r.erase("display")


func repair_loadout_invariants() -> void:
	if not unlocked_weapons.has("ar_vanguard"):
		unlocked_weapons.append("ar_vanguard")
	if not unlocked_weapons.has("tool_chrono"):
		unlocked_weapons.append("tool_chrono")
	for wid: String in unlocked_weapons:
		var model := wid.get_slice("~", 0)
		if not discovered_weapons.has(model): discovered_weapons.append(model)
	var active := get_active_weapon_id()
	if hotbar_weapons.size() != 3 or hotbar_weapons[2] != "tool_chrono":
		var guns: Array[String] = []
		for uid: String in hotbar_weapons:
			if uid != "tool_chrono" and unlocked_weapons.has(uid) and not guns.has(uid): guns.append(uid)
		if guns.size() > 2 and guns.has("ar_vanguard"): guns.erase("ar_vanguard")
		guns.resize(2)
		guns.append("tool_chrono")
		hotbar_weapons = guns
	for i in 2:
		if not unlocked_weapons.has(hotbar_weapons[i]) or hotbar_weapons.find(hotbar_weapons[i]) != i or hotbar_weapons[i] == "tool_chrono": hotbar_weapons[i] = ""
	active_hotbar_slot = hotbar_weapons.find(active)
	if active_hotbar_slot < 0:
		active_hotbar_slot = 0 if not hotbar_weapons[0].is_empty() else (1 if not hotbar_weapons[1].is_empty() else 2)
	# Ensure starter armor is owned and equipped armor is valid
	for aslot: String in ["Helm", "Chest", "Boots"]:
		var skey: String = "scavenger_%s" % aslot
		unlocked_armor[skey] = true
		discovered_armor[skey] = true
		var current_uid := kit.armor_uid(aslot)
		if not Registry.armor_catalog.models.has(current_uid.get_slice("~",0)) or not bool(unlocked_armor.get(current_uid, false)):
			if unlocked_armor.get(current_uid,false): kit.stored_condition[current_uid]=armor_durability[aslot]
			equipped_armor[aslot] = "scavenger"
			kit.worn[aslot]=skey
			armor_durability[aslot]=kit.stored_condition.get(skey,100.0)
			kit.stored_condition.erase(skey)
	for ak: Variant in unlocked_armor.keys():
		if bool(unlocked_armor[ak]):
			discovered_armor[str(ak)] = true
	gear_insured = bool(insurance_record.get("active", false))


func get_queue_speed_mult() -> float:
	var idx: int = clampi(queue_speed_level - 1, 0, Registry.QUEUE_SPEED_TIERS.size() - 1)
	return float(Registry.QUEUE_SPEED_TIERS[idx]["speed_mult"])


func get_armor_bag_bonus() -> int:
	return int(ArmorEngine.compute_armor_stats(equipped_armor)["bag_slots"])


func has_mutator(mut_id: String) -> bool:
	var muts: Array[String] = get_active_mutators()
	if muts.has(mut_id):
		return true
	var canon: String = str(RaidSession.MUTATOR_ALIASES.get(mut_id, mut_id))
	return muts.has(canon)


func get_skill_level(skill_name: String) -> int:
	var sxp: int = maxi(0, int(skill_xp.get(skill_name, 0)))
	return mini(20, sxp / 150)


func get_active_crew_duties() -> Dictionary:
	if session.is_active() or session.is_settling():
		var manifest: Dictionary=session.get_departure_manifest()
		if manifest.get("crew_duties") is Dictionary: return CrewEngine.normalize(manifest.crew_duties)
	return CrewEngine.normalize(crew_duties)


func get_crew_modifier(effect: String, station: String="") -> float:
	return CrewEngine.modifier(self,effect,station)


func get_crew_roster() -> Array[Dictionary]:
	return CrewEngine.roster(self)


func preview_crew_duty(duty_id: String) -> Dictionary:
	return CrewEngine.preview(self,duty_id)


func commission_crew_duty(duty_id: String, expected: Dictionary) -> Dictionary:
	var quote: Dictionary=CrewEngine.preview(self,duty_id)
	if not quote.get("ok",false): return quote
	if expected!=quote: return {"ok":false,"error":"Crew terms changed. Review the current commissioning bill."}
	if credits<int(quote.cost): return {"ok":false,"error":"Need %d more credits." % (int(quote.cost)-credits)}
	for item: String in quote.mats:
		if int(stash.get(item,0))<int(quote.mats[item]): return {"ok":false,"error":"Need %s in Citadel stash." % item}
	var before:=CitadelMarket.snapshot(["credits","stash","crew_duties"])
	credits-=int(quote.cost)
	for item: String in quote.mats:
		stash[item]=int(stash[item])-int(quote.mats[item])
		if stash[item]<=0: stash.erase(item)
	if not str(quote.replaces).is_empty(): crew_duties.erase(str(quote.slot))
	crew_duties[str(quote.slot)]=duty_id
	if not SaveManager.save_game():
		for key in before: set(key,before[key])
		return {"ok":false,"error":"Commission save failed. Credits, materials and staff were restored."}
	EventBus.inventory_changed.emit()
	return {"ok":true,"duty_id":duty_id,"station":quote.station,"cost":quote.cost,"mats":quote.mats}


func preview_clear_crew_duty(slot: String) -> Dictionary:
	return CrewEngine.clear_preview(self,slot)


func clear_crew_duty(slot: String, expected: Dictionary) -> Dictionary:
	var quote:=CrewEngine.clear_preview(self,slot)
	if not quote.get("ok",false): return quote
	if expected!=quote: return {"ok":false,"error":"Duty changed. Review before clearing."}
	var before:=CitadelMarket.snapshot(["crew_duties"])
	crew_duties.erase(slot)
	if not SaveManager.save_game():
		crew_duties=before.crew_duties
		return {"ok":false,"error":"Clear failed. Previous assignment restored."}
	return {"ok":true,"refund":0}


func get_trophy_record() -> Dictionary:
	return CrewEngine.trophy_record(self)


func get_progression_snapshot() -> Dictionary:
	return ProgressionEngine.progression_snapshot(self)


func _save_progression(before: Dictionary) -> Dictionary:
	if not SaveManager.save_game():
		for key in before: set(key,before[key])
		return {"ok":false,"error":"Save failed. Your previous choices and stock were restored."}
	EventBus.inventory_changed.emit()
	EventBus.settings_changed.emit()
	return {"ok":true}


func select_challenge(difficulty: String, mods: Array, mode: String) -> Dictionary:
	if not session.can_edit_home(): return {"ok":false,"error":"Return to the Citadel first."}
	var config:=RaidSession.validate_departure_config(selected_biome,difficulty,mode,mods)
	if not config.ok: return config
	var before:=CitadelMarket.snapshot(["selected_difficulty","selected_mutators","selected_raid_mode"])
	selected_difficulty=difficulty
	selected_mutators=config.mutators
	selected_raid_mode=mode
	return _save_progression(before)


func select_specialization(name: String) -> Dictionary:
	var chosen := name.strip_edges()
	if not session.can_edit_home() or not ProgressionEngine.SPECIALIZATIONS.has(chosen):
		return {"ok": false, "error": "Choose a valid Citadel specialization."}
	if not progression_state.selected_specialization.is_empty():
		return {"ok":false,"error":"Reset your discipline before choosing again."}
	if not ProgressionEngine.can_specialize(self):
		return {"ok": false, "error": "Reach level 3 or complete two extractions first."}
	var before := CitadelMarket.snapshot(["progression_state"])
	progression_state["selected_specialization"] = chosen
	ProgressionEngine.refresh_nodes(self)
	return _save_progression(before)


func equip_specialization_node(node_id: String) -> Dictionary:
	if not session.can_edit_home() or not ProgressionEngine.SPECIALIZATION_NODES.has(node_id):
		return {"ok": false, "error": "That specialization node is unavailable."}
	var node: Dictionary = ProgressionEngine.SPECIALIZATION_NODES[node_id]
	if node.discipline != progression_state.selected_specialization or not ProgressionEngine.node_ready(self,node):
		return {"ok": false, "error": "Meet the node prerequisites first."}
	var equipped: Array = progression_state.get("equipped_nodes", []) as Array
	if equipped.has(node_id):
		return {"ok":false,"error":"Already equipped."}
	if equipped.size() >= ProgressionEngine.NODE_LIMIT:
		return {"ok": false, "error": "Only three specialization nodes may be equipped."}
	var before := CitadelMarket.snapshot(["progression_state"])
	equipped.append(node_id)
	return _save_progression(before)


func respec_specialization() -> Dictionary:
	const RESPEC_COST := ProgressionEngine.RESPEC_COST
	if not session.can_edit_home() or str(progression_state.get("selected_specialization", "")).is_empty():
		return {"ok": false, "error": "No active specialization to respec."}
	if essence < RESPEC_COST:
		return {"ok": false, "error": "Need %d Essence to respec." % RESPEC_COST}
	var before := CitadelMarket.snapshot(["progression_state","essence"])
	progression_state["selected_specialization"] = ""
	progression_state["equipped_nodes"] = []
	essence -= RESPEC_COST
	return _save_progression(before)


func _record_raid_progression(reason: String, grade: String, manifest: Dictionary) -> void:
	if reason == "EXTRACTED":
		progression_state["recovery_streak"] = 0
		progression_state["recovery_cache"] = {"available": false, "kind": ""}
		if grade == "S":
			progression_state["s_rank_extractions"] = int(progression_state.get("s_rank_extractions", 0)) + 1
			if manifest.get("difficulty")=="Chaos" and manifest.get("biome_id")=="zero_rift": progression_state.zero_rift_mastered=true
	elif reason in ["KIA", "ABANDONED"]:
		if manifest.get("insurance",{}).get("recovery_discount",0)>0: progression_state.recovery_cache.kind=""
		progression_state["recovery_streak"] = mini(99, int(progression_state.get("recovery_streak", 0)) + 1)
		if progression_state.recovery_streak == 2:
			progression_state.recovery_cache = {"available":true,"kind":"offer"}
	ProgressionEngine.refresh_nodes(self)


func recovery_offer() -> Dictionary:
	var items := {}
	var limits := {"Field Medkit":1,"Kinetic rounds":30}
	for item in limits:
		var missing: int=limits[item]-int(stash.get(item,0))-get_packed_item_count(item)
		if missing>0: items[item]=missing
	return items


func claim_recovery_cache(expected: Variant=null) -> Dictionary:
	if not session.can_edit_home() or not bool(progression_state.get("recovery_cache", {}).get("available", false)):
		return {"ok": false, "error": "No Recovery Cache is available."}
	var items:=recovery_offer()
	if expected!=null and items!=expected: return {"ok":false,"error":"Stock changed. Review your cache."}
	if items.is_empty() and is_gear_insured(): return {"ok":false,"error":"Cancel your current policy before reserving relief."}
	var capacity_candidate:=kit.stock("stash")
	for item in items: capacity_candidate[item]=int(capacity_candidate.get(item,0))+items[item]
	if not items.is_empty() and not kit.can_fit("stash", capacity_candidate):
		return {"ok": false, "error": "Free Citadel stash space before claiming the Recovery Cache."}
	var before:=CitadelMarket.snapshot(["progression_state","stash"])
	for item in items: stash[item]=int(stash.get(item,0))+items[item]
	progression_state.recovery_cache={"available":false,"kind":"insurance" if items.is_empty() else ""}
	return _save_progression(before)


func _validated_ability_presets(raw: Variant) -> Dictionary:
	var result: Dictionary = {
		"Expedition": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
		"Siege": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
		"Custom": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
	}
	if not raw is Dictionary:
		return result
	for key: Variant in (raw as Dictionary).keys():
		var name := str(key).strip_edges()
		if name.is_empty() or name.length() > 24:
			continue
		result[name] = AbilityEngine.normalize_preset((raw as Dictionary)[key])
	return result


func save_ability_preset(name: String = "Custom") -> Dictionary:
	var preset_name := name.strip_edges()
	if preset_name.is_empty() or preset_name.length() > 24:
		return {"ok": false, "error": "Preset name must be 1-24 characters."}
	var previous := serialize()
	ability_presets[preset_name] = AbilityEngine.validate_loadout(equipped_abilities)
	if not SaveManager.save_game():
		hydrate(previous)
		return {"ok": false, "error": "Preset was not saved; changes were rolled back."}
	return {"ok": true, "name": preset_name}


func load_ability_preset(name: String) -> Dictionary:
	if not ability_presets.has(name):
		return {"ok": false, "error": "Unknown ability preset."}
	var previous := serialize()
	equipped_abilities = AbilityEngine.validate_loadout(ability_presets[name])
	active_ability_preset = name
	if not SaveManager.save_game():
		hydrate(previous)
		return {"ok": false, "error": "Preset load failed; active build was restored."}
	return {"ok": true, "name": name}


func delete_ability_preset(name: String) -> Dictionary:
	if not ability_presets.has(name) or ability_presets.size() <= 1:
		return {"ok": false, "error": "That preset cannot be deleted."}
	var previous := serialize()
	ability_presets.erase(name)
	if active_ability_preset == name:
		active_ability_preset = str(ability_presets.keys().front())
		equipped_abilities = AbilityEngine.validate_loadout(ability_presets[active_ability_preset])
	if not SaveManager.save_game():
		hydrate(previous)
		return {"ok": false, "error": "Preset deletion failed; changes were rolled back."}
	return {"ok": true}


func compute_skill_bonuses() -> Dictionary:
	var combat_lv: int = get_skill_level("Combat")
	var survival_lv: int = get_skill_level("Survival")
	var crafting_lv: int = get_skill_level("Crafting")
	var engineering_lv: int = get_skill_level("Engineering")
	var tech_lv: int = get_skill_level("Tech")
	var exploration_lv: int = get_skill_level("Exploration")
	var result := {
		"combat_level": combat_lv,
		"survival_level": survival_lv,
		"crafting_level": crafting_lv,
		"engineering_level": engineering_lv,
		"tech_level": tech_lv,
		"exploration_level": exploration_lv,
		"weapon_dmg_mult": 1.0 + 0.03 * float(combat_lv),
		"max_hp_mult": 1.0 + 0.05 * float(survival_lv),
		"stamina_regen_mult": 1.0 + 0.04 * float(survival_lv),
		"bonus_yield_chance": minf(0.95, 0.05 * float(crafting_lv)),
		"build_hp_mult": 1.0 + 0.06 * float(engineering_lv),
		"turret_dmg_mult": 1.0 + 0.06 * float(engineering_lv),
		"ability_cd_mult": maxf(0.40, 1.0 - 0.03 * float(tech_lv)),
		"drone_battery_mult": 1.0 + 0.08 * float(tech_lv),
		"scan_duration_mult":1.0, "extract_speed_mult":1.0, "crit_bonus":0.0,
		"move_speed_mult": 1.0 + 0.02 * float(exploration_lv),
		"loot_value_mult": 1.0 + 0.05 * float(exploration_lv),
	}
	var specialization := ProgressionEngine.compute_specialization_modifiers(self)
	for stat: String in specialization.keys():
		if result.has(stat):
			result[stat] = float(result[stat]) + float(specialization[stat])
	return result


func compute_trophy_perks() -> Dictionary:
	var shield_pct: float = 0.0
	var crit_pct: float = 0.0
	var loot_pct: float = 0.0
	var speed_pct: float = 0.0
	var dmg_pct: float = 0.0
	var xp_pct: float = 0.0
	for b: Dictionary in Registry.BIOMES:
		var trophy: Dictionary = b["boss"]["trophy"]
		if earned_trophies.has(str(trophy["id"])):
			var st: String = str(trophy["stat"])
			var amt: float = float(trophy["amount"])
			match st:
				"shield_pct":
					shield_pct += amt
				"crit_pct":
					crit_pct += amt
				"loot_pct":
					loot_pct += amt
				"speed_pct":
					speed_pct += amt
				"dmg_pct":
					dmg_pct += amt
				"xp_pct":
					xp_pct += amt
				"loot_xp_pct":
					loot_pct += amt
					xp_pct += amt
	return {
		"max_shield_mult": 1.0 + shield_pct,
		"crit_bonus": crit_pct,
		"loot_value_mult": 1.0 + loot_pct,
		"move_speed_mult": 1.0 + speed_pct,
		"weapon_dmg_mult": 1.0 + dmg_pct,
		"extract_xp_mult": 1.0 + xp_pct,
	}


func get_trophy_bonus(stat_key: String) -> float:
	var perks: Dictionary = compute_trophy_perks()
	match stat_key:
		"shield_pct":
			return float(perks["max_shield_mult"]) - 1.0
		"crit_pct":
			return float(perks["crit_bonus"])
		"loot_pct":
			return float(perks["loot_value_mult"]) - 1.0
		"speed_pct":
			return float(perks["move_speed_mult"]) - 1.0
		"dmg_pct":
			return float(perks["weapon_dmg_mult"]) - 1.0
		"xp_pct":
			return float(perks["extract_xp_mult"]) - 1.0
		_:
			return 0.0


func get_effective_max_health() -> float:
	var base_hp: float = float(get_active_rule_setting("max_health", 160.0))
	base_hp += float(ArmorEngine.compute_armor_stats(equipped_armor)["hp"])
	var sb: Dictionary = compute_skill_bonuses()
	return base_hp * float(sb["max_hp_mult"])


func get_effective_max_shield() -> float:
	var base_sh: float = float(get_active_rule_setting("max_shield", 110.0))
	base_sh += float(ArmorEngine.compute_armor_stats(equipped_armor)["shield"])
	var tp: Dictionary = compute_trophy_perks()
	return base_sh * float(tp["max_shield_mult"])


func predict_field_route(item_name: String, qty: int = 1) -> String:
	var meta: Dictionary = resolve_supply_meta(item_name)
	var pref: String = str(meta.get("preferred_comp", "raid_bag"))
	var fb: String = str(meta.get("fallback_comp", ""))
	if compartment_error(pref, item_name, qty).is_empty():
		return pref
	if not fb.is_empty() and compartment_error(fb, item_name, qty).is_empty(): return fb
	return ""


func add_item_to_active_storage(item_name: String, qty: int, mark_fir: bool = false, count_as_world_loot: bool = false) -> bool:
	if qty <= 0 or item_name.is_empty():
		return false
	var gadget_id := get_gadget_id_for_display_name(item_name)
	if not gadget_id.is_empty():
		item_name = get_gadget_display_name(normalize_gadget_id(gadget_id))
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var dest_comp: String = predict_field_route(item_name, qty)
		if dest_comp.is_empty():
			return false
		var dest_bag: Dictionary = get_compartment_dict(dest_comp)
		var meta := LootEngine.get_item_meta(item_name)
		if meta.has("weapon_id") and not item_name.begins_with("gun:"):
			for i in qty:
				var key := "gun:" + kit.issue_weapon(meta.weapon_id, "Recovered", true)
				dest_bag[key] = 1
				if mark_fir: mark_item_fir(key)
				session.record_world_acquisition(key, 1)
			EventBus.inventory_changed.emit()
			return true
		if meta.has("armor_slot") and not item_name.begins_with("armor:"):
			for i in qty:
				var key := kit.found_armor(meta)
				dest_bag[key] = 1
				if mark_fir: mark_item_fir(key)
				session.record_world_acquisition(key,1)
			EventBus.inventory_changed.emit()
			return true
		dest_bag[item_name] = int(dest_bag.get(item_name, 0)) + qty
		if mark_fir:
			mark_item_fir(item_name, qty)
			session.record_world_acquisition(item_name, qty)
		elif count_as_world_loot:
			session.record_world_acquisition(item_name, qty)
		# NOTE: Sealed Ammo Crates & Scrap Ammo Packs never auto-replenish reserve on pickup!
	else:
		stash[item_name] = int(stash.get(item_name, 0)) + qty
	EventBus.inventory_changed.emit()
	return true


func collect_salvage(drops: Dictionary) -> bool:
	# Validate the complete bundle before opening the source. A partial payout
	# would either erase the remainder or let a retry duplicate the first stack.
	if not session.can_use_field_items() or drops.is_empty():
		return false
	var projected := material_pouch.duplicate()
	for item: String in drops:
		if not is_raw_material(item) or int(drops[item]) <= 0:
			return false
		projected[item] = int(projected.get(item,0)) + int(drops[item])
	if not kit.can_fit("material_pouch", projected):
		return false
	for item: String in drops:
		var qty := int(drops[item])
		material_pouch[item] = int(material_pouch.get(item, 0)) + qty
		session.record_world_acquisition(item, qty)
	EventBus.inventory_changed.emit()
	return true


func _clamp_raid_fir_to_carried(item_name: String) -> void:
	if not raid_fir_items.has(item_name):
		return
	var carried_total: int = get_packed_item_count(item_name)
	var cur_fir: int = int(raid_fir_items.get(item_name, 0))
	if cur_fir > carried_total:
		if carried_total <= 0:
			raid_fir_items.erase(item_name)
		else:
			raid_fir_items[item_name] = carried_total


func plan_material_consumption(mats: Dictionary, action: String = "") -> Dictionary:
	var srcs: Array[String] = get_legal_sources(action)
	var plan: Array[Dictionary] = []
	var missing: Dictionary = {}
	for k_v: Variant in mats.keys():
		var k: String = str(k_v)
		var need: int = int(mats[k_v])
		if need < 0:
			return {"ok": false, "plan": [], "missing": {k: need}, "error": "Negative material cost rejected."}
		if need == 0:
			continue
		var rem: int = need
		for sname: String in srcs:
			if rem <= 0:
				break
			var bag: Dictionary = get_compartment_dict(sname)
			var have: int = maxi(0, int(bag.get(k, 0)))
			if have > 0:
				var take: int = mini(have, rem)
				plan.append({"source": sname, "item": k, "qty": take})
				rem -= take
		if rem > 0:
			missing[k] = rem
	return {
		"ok": missing.is_empty(),
		"plan": plan,
		"missing": missing,
		"error": "" if missing.is_empty() else "Insufficient materials.",
	}


func has_materials(mats: Dictionary, action: String = "") -> bool:
	return bool(plan_material_consumption(mats, action).get("ok", false))


func consume_materials(mats: Dictionary, action: String = "", notify := true) -> bool:
	var check: Dictionary = plan_material_consumption(mats, action)
	if not bool(check.get("ok", false)):
		return false
	var plan: Array = check.get("plan", [])
	for step_v: Variant in plan:
		var step: Dictionary = step_v as Dictionary
		var sname: String = str(step["source"])
		var item_k: String = str(step["item"])
		var take: int = int(step["qty"])
		var bag: Dictionary = get_compartment_dict(sname)
		var rem_have: int = int(bag.get(item_k, 0)) - take
		if rem_have <= 0:
			bag.erase(item_k)
		else:
			bag[item_k] = rem_have
		if sname == "stash":
			var sfir: int = int(stash_fir_items.get(item_k, 0))
			if sfir > rem_have:
				if rem_have <= 0:
					stash_fir_items.erase(item_k)
				else:
					stash_fir_items[item_k] = rem_have
		elif _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
			_clamp_raid_fir_to_carried(item_k)
	if notify: EventBus.inventory_changed.emit()
	return true


func pack_item_from_home(source_store: String, item_key: String, qty: int, target_comp: String = "") -> Dictionary:
	if not session.can_edit_home():
		return {"ok": false, "error": "Packing is only available in the Citadel."}
	if source_store not in ["stash", "potions_owned", "meals_owned", "gadgets_owned", "drones_owned"]:
		return {"ok": false, "error": "Select an item from a Citadel store."}
	if qty <= 0 or item_key.is_empty():
		return {"ok": false, "error": "Invalid quantity."}
	var src_dict: Dictionary = get_compartment_dict(source_store)
	var have: int = int(src_dict.get(item_key, 0))
	if have < qty:
		return {"ok": false, "error": "Not enough stock in %s." % source_store}
	var smeta: Dictionary = resolve_supply_meta(item_key, source_store)
	var carried_key: String = str(smeta["carried_key"])
	var dest_comp: String = target_comp
	if dest_comp.is_empty():
		dest_comp = predict_field_route(carried_key, qty)
	if dest_comp.is_empty() or dest_comp == source_store:
		return {"ok": false, "error": "Destination compartment is full."}
	var error := compartment_error(dest_comp, carried_key, qty)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var dest_dict: Dictionary = get_compartment_dict(dest_comp)
	# Deduct source & credit destination
	var new_have: int = have - qty
	if new_have <= 0:
		src_dict.erase(item_key)
	else:
		src_dict[item_key] = new_have
	dest_dict[carried_key] = int(dest_dict.get(carried_key, 0)) + qty
	# Track FiR movement from stash so unpack before launch restores FiR
	if source_store == "stash":
		var sfir: int = int(stash_fir_items.get(item_key, 0))
		if sfir > new_have:
			var moved_fir: int = sfir - new_have
			if new_have <= 0:
				stash_fir_items.erase(item_key)
			else:
				stash_fir_items[item_key] = new_have
			packed_stash_fir[carried_key] = int(packed_stash_fir.get(carried_key, 0)) + moved_fir
	EventBus.inventory_changed.emit()
	return {"ok": true, "dest": dest_comp, "carried_key": carried_key, "qty": qty}


func unpack_item_to_home(source_comp: String, item_key: String, qty: int) -> Dictionary:
	if not session.can_edit_home():
		return {"ok": false, "error": "Unpacking to Citadel is only available at HOME."}
	if qty <= 0 or item_key.is_empty():
		return {"ok": false, "error": "Invalid quantity."}
	if not (source_comp in ["tactical_rig", "raid_bag", "safe_pocket", "material_pouch"]):
		return {"ok": false, "error": "Invalid source compartment."}
	var src_dict: Dictionary = get_compartment_dict(source_comp)
	var have: int = int(src_dict.get(item_key, 0))
	if have < qty:
		return {"ok": false, "error": "Not enough carried stock."}
	if item_key.begins_with("part:") and Registry.ATTACHMENTS.has(item_key.trim_prefix("part:")):
		src_dict[item_key] -= qty
		if src_dict[item_key] == 0: src_dict.erase(item_key)
		_return_item_to_home_once(item_key,qty,0)
		EventBus.inventory_changed.emit()
		return {"ok":true,"qty":qty,"dest":"unlocked_attachments"}
	var smeta: Dictionary = resolve_supply_meta(item_key)
	var home_store: String = str(smeta["home_store"])
	var home_key: String = str(smeta["home_key"])
	var home_dict: Dictionary = get_compartment_dict(home_store)
	if home_store == "stash":
		var scap: int = get_stash_capacity()
		if not home_dict.has(home_key) and home_dict.size() >= scap:
			return {"ok": false, "error": "Citadel Stash is full (%d/%d)." % [home_dict.size(), scap]}
	var new_have: int = have - qty
	if new_have <= 0:
		src_dict.erase(item_key)
	else:
		src_dict[item_key] = new_have
	home_dict[home_key] = int(home_dict.get(home_key, 0)) + qty
	# Restore FiR tag if this stack was packed from stash FiR before launch
	if home_store == "stash" and int(packed_stash_fir.get(item_key, 0)) > 0:
		var restore_fir: int = mini(qty, int(packed_stash_fir[item_key]))
		packed_stash_fir[item_key] = int(packed_stash_fir[item_key]) - restore_fir
		if int(packed_stash_fir[item_key]) <= 0:
			packed_stash_fir.erase(item_key)
		stash_fir_items[home_key] = int(stash_fir_items.get(home_key, 0)) + restore_fir
	EventBus.inventory_changed.emit()
	return {"ok": true, "home_store": home_store, "home_key": home_key, "qty": qty}


func transfer_raid_item(from_comp: String, to_comp: String, item_key: String, qty: int) -> Dictionary:
	if not session.can_use_field_items() and not session.can_edit_home():
		return {"ok": false, "error": "Kit is locked."}
	if from_comp == to_comp or qty <= 0 or item_key.is_empty():
		return {"ok": false, "error": "Invalid transfer."}
	var valid_comps: Array[String] = ["tactical_rig", "raid_bag", "safe_pocket", "material_pouch"]
	if not (from_comp in valid_comps) or not (to_comp in valid_comps):
		return {"ok": false, "error": "Invalid field compartment."}
	var error := compartment_error(to_comp, item_key, qty)
	if not error.is_empty():
		return {"ok": false, "error": error}
	if session.reserved(from_comp,item_key,qty): return {"ok":false,"error":"Treatment in progress. Cancel it to move this supply."}
	var from_d: Dictionary = get_compartment_dict(from_comp)
	var to_d: Dictionary = get_compartment_dict(to_comp)
	var cap: int = get_compartment_capacity(to_comp)
	if not InventoryEngine.transfer_item(from_d, to_d, item_key, qty, cap):
		return {"ok": false, "error": "Destination %s is full or insufficient stock." % to_comp}
	EventBus.inventory_changed.emit()
	return {"ok": true, "from": from_comp, "to": to_comp, "qty": qty}


func normalize_gadget_id(gadget_id: String) -> String:
	match gadget_id:
		"gadget_vault_keycard":
			return "vault_bypass_keycard"
		"gadget_signal_flare":
			return "tactical_signal_flare"
		"gadget_emp_mine":
			return "portable_emp_mine"
		_:
			return gadget_id


func _get_gadget_carried_keys(canon_id: String) -> Array[String]:
	var dname: String = get_gadget_display_name(canon_id)
	var keys: Array[String] = [dname]
	if canon_id == "vault_bypass_keycard" and not keys.has("Vault Keycard"):
		keys.append("Vault Keycard")
	return keys


func get_gadget_count(gadget_id: String) -> int:
	var canon: String = normalize_gadget_id(gadget_id)
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var total_f: int = 0
		var ckeys: Array[String] = _get_gadget_carried_keys(canon)
		for bag: Dictionary in [tactical_rig, raid_bag]:
			for ck: String in ckeys:
				total_f += maxi(0, int(bag.get(ck, 0)))
		return total_f
	var total: int = int(gadgets_owned.get(canon, 0))
	if canon != gadget_id:
		total += int(gadgets_owned.get(gadget_id, 0))
	return total


func consume_gadget(gadget_id: String, qty: int = 1) -> bool:
	if qty <= 0 or get_gadget_count(gadget_id) < qty:
		return false
	var canon: String = normalize_gadget_id(gadget_id)
	var rem: int = qty
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var ckeys: Array[String] = _get_gadget_carried_keys(canon)
		for bag: Dictionary in [tactical_rig, raid_bag]:
			for ck: String in ckeys:
				if rem <= 0:
					break
				var have: int = int(bag.get(ck, 0))
				if have > 0:
					var take: int = mini(have, rem)
					var left: int = have - take
					if left <= 0:
						bag.erase(ck)
					else:
						bag[ck] = left
					_clamp_raid_fir_to_carried(ck)
					rem -= take
		EventBus.inventory_changed.emit()
		return rem == 0
	for key: String in [canon, gadget_id]:
		if rem <= 0:
			break
		var have: int = int(gadgets_owned.get(key, 0))
		if have > 0:
			var take: int = mini(have, rem)
			var left: int = have - take
			if left <= 0:
				gadgets_owned.erase(key)
			else:
				gadgets_owned[key] = left
			rem -= take
	EventBus.inventory_changed.emit()
	return rem == 0


func get_available_potions() -> Dictionary:
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var out: Dictionary = {}
		for bag: Dictionary in [tactical_rig, raid_bag]:
			for k_v: Variant in bag.keys():
				var ks: String = str(k_v)
				var q: int = int(bag[k_v])
				if q > 0 and is_potion_item(ks):
					out[ks] = int(out.get(ks, 0)) + q
		return out
	var home_out: Dictionary = {}
	for k_v: Variant in potions_owned.keys():
		var q: int = int(potions_owned[k_v])
		if q > 0:
			home_out[str(k_v)] = q
	return home_out


func consume_potion(potion_key: String, source := "") -> Dictionary:
	if not session.can_use_field_items() and not session.can_edit_home(): return {"ok":false}
	if source!="" and (source not in ["tactical_rig","raid_bag"] or not session.can_use_field_items()): return {"ok":false}
	if potion_key.is_empty():
		return {"ok": false}
	var is_conc: bool = potion_key.begins_with("Concentrated ") or potion_key.begins_with("Aether-Infused ")
	var base_name: String = potion_key.trim_prefix("Concentrated ").trim_prefix("Aether-Infused ")
	var pspec: Dictionary = BrewingEngine.get_potion(base_name)
	if pspec.is_empty():
		return {"ok": false}
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		# Explicit selection is bound to the source. Automatic use prefers the rig.
		for src_name: String in ([source] if source!="" else ["tactical_rig", "raid_bag"]):
			var bag: Dictionary = get_compartment_dict(src_name)
			var have: int = int(bag.get(potion_key, 0))
			if have > 0:
				if have - 1 <= 0:
					bag.erase(potion_key)
				else:
					bag[potion_key] = have - 1
				_clamp_raid_fir_to_carried(potion_key)
				EventBus.inventory_changed.emit()
				return {"ok": true, "source": src_name, "key": potion_key, "concentrated": is_conc, "spec": pspec}
		return {"ok": false}
	var have_h: int = int(potions_owned.get(potion_key, 0))
	if have_h <= 0:
		return {"ok": false}
	if have_h - 1 <= 0:
		potions_owned.erase(potion_key)
	else:
		potions_owned[potion_key] = have_h - 1
	EventBus.inventory_changed.emit()
	return {"ok": true, "source": "potions_owned", "key": potion_key, "concentrated": is_conc, "spec": pspec}


func get_available_drone_count(drone_id: String) -> int:
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var dname: String = get_drone_display_name(drone_id)
		return maxi(0, int(raid_bag.get(dname, 0)))
	return maxi(0, int(drones_owned.get(drone_id, 0)))


func consume_drone(drone_id: String) -> bool:
	if _get_effective_phase_for_access() == RaidSession.Phase.ACTIVE:
		var dname: String = get_drone_display_name(drone_id)
		var have: int = int(raid_bag.get(dname, 0))
		if have <= 0:
			return false
		if have - 1 <= 0:
			raid_bag.erase(dname)
		else:
			raid_bag[dname] = have - 1
		_clamp_raid_fir_to_carried(dname)
		EventBus.inventory_changed.emit()
		return true
	var have_h: int = int(drones_owned.get(drone_id, 0))
	if have_h <= 0:
		return false
	if have_h - 1 <= 0:
		drones_owned.erase(drone_id)
	else:
		drones_owned[drone_id] = have_h - 1
	EventBus.inventory_changed.emit()
	return true


func get_soulbound_level() -> int:
	var best_lv: int = 0
	var active_wid: String = get_active_weapon_id()
	var check_ids: Array[String] = [active_wid]
	for hw: String in hotbar_weapons:
		if not hw.is_empty() and not check_ids.has(hw):
			check_ids.append(hw)
	for wid: String in check_ids:
		var inf: Dictionary = weapon_infusions.get(wid, {})
		if str(inf.get("name", "")) == "Soulbound":
			best_lv = maxi(best_lv, clampi(int(inf.get("level", 1)), 1, 3))
	return best_lv


func has_soulbound_protection() -> bool:
	return get_soulbound_level() > 0


func get_soulbound_xp_bonus() -> float:
	var lv: int = get_soulbound_level()
	if lv <= 0:
		return 0.0
	var vals: Array = Registry.INFUSIONS["Soulbound"]["values"]
	return float(vals[clampi(lv - 1, 0, vals.size() - 1)])


func is_npc_passive_active(npc_id: String) -> bool:
	for npc: Dictionary in Registry.CITADEL_NPCS:
		if str(npc.get("id", "")) == npc_id:
			return true
	return false


func get_mystery_crate_cost() -> int:
	var base_cost: float = float(Registry.MYSTERY_CRATE_COST)
	if is_npc_passive_active("nyx"):
		base_cost *= 0.85
	var fperks: Dictionary = get_faction_trade_perks()
	base_cost *= (1.0 - float(fperks.get("shop_discount", 0.0)))
	return maxi(60, int(round(base_cost)))


func get_faction_rank_index(faction_id: String) -> int:
	return ProgressionEngine.rank_index(int(faction_rep.get(faction_id,0)))


func get_highest_faction_rank_index() -> int:
	var best: int = 0
	for fid: String in faction_rep.keys():
		best = maxi(best, get_faction_rank_index(fid))
	return best


func get_faction_trade_perks() -> Dictionary:
	var vg_rank: int = get_faction_rank_index("vanguard")
	var bm_rank: int = get_faction_rank_index("black_market")
	var best_rank: int = get_highest_faction_rank_index()
	var total_ranks: int = 0
	for fid: String in faction_rep.keys():
		total_ranks += get_faction_rank_index(fid)
	var ins_disc: float = minf(0.35, float(vg_rank) * 0.07 + float(best_rank) * 0.02)
	var sell_bonus: float = minf(0.45, float(bm_rank) * 0.08 + float(total_ranks) * 0.015)
	var shop_disc: float = minf(0.25, float(best_rank) * 0.05)
	return {
		"insurance_discount": ins_disc,
		"contraband_sell_bonus": sell_bonus,
		"shop_discount": shop_disc,
		"bonus_stock_unlocked": best_rank >= 1,
		"elite_stock_unlocked": best_rank >= 2,
		"highest_rank": best_rank,
	}


func quote_stash_sale(item_subset: Dictionary = {}, include_intel: bool = true) -> Dictionary:
	var entries: Array[Dictionary] = []
	var eff: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "trade"})
	var val_mult: float = float(eff.get("contraband_value_mult", 1.0))
	var keys: Array = item_subset.keys() if not item_subset.is_empty() else stash.keys()
	keys.sort()
	var total_items: int = 0
	var total_credits: int = 0
	var total_fir_bonus: int = 0
	var total_rep: int = 0
	for k: Variant in keys:
		var item_name: String = str(k)
		var have: int = maxi(0, int(stash.get(item_name, 0)))
		if have <= 0:
			continue
		var qty: int = mini(have, maxi(0, int(item_subset[k]))) if not item_subset.is_empty() else have
		if qty <= 0:
			continue
		var meta: Dictionary = LootEngine.get_item_meta(item_name)
		var cat: String = str(meta.get("category", ""))
		if cat != "contraband" and (not include_intel or cat != "intel"):
			continue
		var base_val: int = int(meta.get("base_value", 100))
		var stash_fir: int = clampi(int(stash_fir_items.get(item_name, 0)), 0, have)
		var fir_qty: int = mini(qty, stash_fir)
		if session.is_debrief():
			var awarded: Dictionary = session.get_committed_summary().get("fir_awarded",{})
			fir_qty = mini(fir_qty,int(awarded.get(item_name,0)))
			qty = mini(qty,have-stash_fir+fir_qty)
			if qty == 0: continue
		var non_fir_qty: int = qty - fir_qty
		var unit_base: float = float(base_val) * val_mult
		var unit_fir: float = unit_base * 1.35
		var total_price: int = int(round(unit_base * float(non_fir_qty) + unit_fir * float(fir_qty)))
		var fir_bonus_cr: int = int(round((unit_fir - unit_base) * float(fir_qty)))
		var base_rep_unit: float = 28.0 if item_name == "Enemy Dogtag" else maxf(10.0, float(base_val) * 0.14)
		var rep_v: int = maxi(qty * 8, int(round(base_rep_unit * float(non_fir_qty) + base_rep_unit * 1.35 * float(fir_qty))))
		total_items += qty
		total_credits += total_price
		total_fir_bonus += fir_bonus_cr
		total_rep += rep_v
		entries.append({
			"name": item_name,
			"qty": qty,
			"fir_qty": fir_qty,
			"category": cat,
			"rarity": str(meta.get("rarity", "Uncommon")),
			"base_value": base_val,
			"unit_sell_price": int(round(unit_fir if fir_qty > 0 else unit_base)),
			"total_sell_price": total_price,
			"fir_bonus_cr": fir_bonus_cr,
			"rep_value": rep_v,
		})
	return {
		"entries": entries,
		"items_count": total_items,
		"total_credits": total_credits,
		"total_fir_bonus": total_fir_bonus,
		"total_rep": total_rep,
		"val_mult": val_mult,
	}


func get_stash_contraband_and_intel() -> Array[Dictionary]:
	var q: Dictionary = quote_stash_sale({}, true)
	var out: Array[Dictionary] = []
	for e: Variant in q.get("entries", []):
		if e is Dictionary:
			out.append(e as Dictionary)
	return out


func commit_stash_sale(item_subset: Dictionary = {}, expected_total: int = -1, include_intel: bool = true, expected_lines := []) -> Dictionary:
	if not (session.is_home() or session.is_debrief()):
		return {"ok": false, "stale": false, "items_sold": 0, "credits_earned": 0, "fir_bonus": 0, "error": "Sales unavailable during an active raid."}
	if session.is_debrief():
		var extracted: Dictionary = session.get_committed_summary().get("contraband_items",{})
		if session.sale_complete or item_subset.is_empty() or item_subset != extracted:
			return {"ok":false,"credits_earned":0,"error":"Only this run’s unsold contraband can be sold here."}
		include_intel = false
	var quote: Dictionary = quote_stash_sale(item_subset, include_intel)
	var total_cr: int = int(quote["total_credits"])
	var total_items: int = int(quote["items_count"])
	if total_items <= 0:
		return {"ok": false, "stale": true, "items_sold": 0, "credits_earned": 0, "fir_bonus": 0, "new_quote": quote}
	if (expected_total >= 0 and total_cr != expected_total) or (not expected_lines.is_empty() and expected_lines != quote.entries):
		return {"ok": false, "stale": true, "items_sold": 0, "credits_earned": 0, "fir_bonus": 0, "new_quote": quote}
	var old_stash := stash.duplicate()
	var old_tags := stash_fir_items.duplicate()
	var sold_items: int = 0
	var sold_fir: int = int(quote["total_fir_bonus"])
	for e_v: Variant in quote.get("entries", []):
		var e: Dictionary = e_v as Dictionary
		var iname: String = str(e["name"])
		var qty: int = int(e["qty"])
		var fir_q: int = int(e["fir_qty"])
		var have: int = int(stash.get(iname, 0))
		var left: int = have - qty
		if left <= 0:
			stash.erase(iname)
		else:
			stash[iname] = left
		var cur_fir: int = int(stash_fir_items.get(iname, 0))
		var left_fir: int = mini(left, maxi(0, cur_fir - fir_q))
		if left_fir <= 0:
			stash_fir_items.erase(iname)
		else:
			stash_fir_items[iname] = left_fir
		sold_items += qty
	credits += total_cr
	if not SaveManager.save_game():
		credits -= total_cr
		stash = old_stash
		stash_fir_items = old_tags
		return {"ok":false,"save_failed":true,"items_sold":0,"credits_earned":0,"error":"Save failed. Goods restored."}
	if session.is_debrief(): session.sale_complete = true
	EventBus.inventory_changed.emit()
	return {"ok": true, "stale": false, "items_sold": sold_items, "credits_earned": total_cr, "fir_bonus": sold_fir}


func sell_all_contraband() -> Dictionary:
	return commit_stash_sale({}, -1, true)


func donate_contraband_to_faction(faction_id: String, expected_lines := []) -> Dictionary:
	if not session.can_edit_home():
		return {"items_donated": 0, "rep_gained": 0, "new_rep": int(faction_rep.get(faction_id, 0)), "new_rank": ProgressionEngine.get_faction_rank(int(faction_rep.get(faction_id, 0))), "rank_up": false}
	var entries: Array[Dictionary] = get_stash_contraband_and_intel()
	if not faction_rep.has(faction_id) or (not expected_lines.is_empty() and (entries != expected_lines or selected_trade_faction != faction_id)):
		return {"items_donated":0,"error":"Stock or recipient changed. Review your donation."}
	var before := CitadelMarket.snapshot(["stash","stash_fir_items","faction_rep"])
	if entries.is_empty():
		return {"items_donated": 0, "rep_gained": 0, "new_rep": int(faction_rep[faction_id]), "new_rank": ProgressionEngine.get_faction_rank(int(faction_rep[faction_id])), "rank_up": false}
	var old_rank: int = get_faction_rank_index(faction_id)
	var total_donated: int = 0
	var total_rep: int = 0
	for e: Dictionary in entries:
		var iname: String = str(e["name"])
		var qty: int = int(e["qty"])
		total_donated += qty
		total_rep += int(e["rep_value"])
		stash.erase(iname)
		stash_fir_items.erase(iname)
	faction_rep[faction_id] = int(faction_rep.get(faction_id, 0)) + total_rep
	var new_rep: int = int(faction_rep[faction_id])
	var new_rank_idx: int = get_faction_rank_index(faction_id)
	var new_rank: String = ProgressionEngine.get_faction_rank(new_rep)
	var error := CitadelMarket.persist(before)
	if error != "": return {"items_donated":0,"error":error}
	return {
		"items_donated": total_donated,
		"rep_gained": total_rep,
		"new_rep": new_rep,
		"new_rank": new_rank,
		"rank_up": new_rank_idx > old_rank,
	}


func grant_extraction_npc_yields() -> Array[String]:
	var notes: Array[String] = []
	if is_npc_passive_active("kora") and not Registry.MEALS.is_empty():
		var meal: Dictionary = Registry.MEALS[randi() % Registry.MEALS.size()]
		var mname: String = str(meal["name"])
		meals_owned[mname] = int(meals_owned.get(mname, 0)) + 1
		notes.append("Kora (Chef): +1 %s" % mname)
	if is_npc_passive_active("mirel"):
		if randi() % 2 == 0 and not Registry.POTIONS.is_empty():
			var pot: Dictionary = Registry.POTIONS[randi() % Registry.POTIONS.size()]
			var pname: String = str(pot["name"])
			potions_owned[pname] = int(potions_owned.get(pname, 0)) + 1
			notes.append("Mirel (Alchemist): +1 %s" % pname)
		else:
			stash["Field Medkit"] = int(stash.get("Field Medkit", 0)) + 1
			notes.append("Mirel (Alchemist): +1 Field Medkit")
	if is_npc_passive_active("sora"):
		stash["Wood"] = int(stash.get("Wood", 0)) + 2
		stash["Rift Greens"] = int(stash.get("Rift Greens", 0)) + 2
		notes.append("Sora (Botanist): +2 Wood & +2 Rift Greens")
	if not notes.is_empty():
		EventBus.inventory_changed.emit()
	return notes


func add_xp(amount: int, skill_name: String = "Combat") -> int:
	if amount <= 0:
		return 0
	var tp: Dictionary = compute_trophy_perks()
	var xp_mult: float = float(tp["extract_xp_mult"]) + get_soulbound_xp_bonus()
	var gained: int = maxi(1, int(round(float(amount) * xp_mult)))
	xp += gained
	progression_state.total_xp = ProgressionEngine.account_total_xp(level,xp)
	if skill_xp.has(skill_name):
		var old_lv: int = get_skill_level(skill_name)
		skill_xp[skill_name] = int(skill_xp[skill_name]) + gained
		var new_lv: int = get_skill_level(skill_name)
		if new_lv > old_lv:
			EventBus.settings_changed.emit()
			EventBus.notification_pushed.emit("%s Skill Lv.%d!" % [skill_name, new_lv], "#38bdf8")
	var needed: int = level * 250
	while xp >= needed:
		xp -= needed
		level += 1
		credits += 100
		essence += 25
		needed = level * 250
		EventBus.notification_pushed.emit("LEVEL UP! Level %d (+100 cr, +25 Essence)" % level, "#fbbf24")
	ProgressionEngine.refresh_nodes(self)
	return gained


func record_contract_event(event_type: String, amount := 1, run_id := 0) -> void:
	ContractBoard.add_field(event_type,amount,run_id)


func pin_contract(id: String) -> String:
	ContractBoard.prepare()
	if not session.can_edit_home(): return "Select a contract in the Citadel."
	if id != "" and not ContractBoard.eligible(ContractBoard.by_id.get(id,{})): return "Contract unavailable. Review its prerequisite."
	var before := pinned_contract
	pinned_contract = id
	if not SaveManager.save_game():
		pinned_contract = before
		return "Save failed. Contract selection restored."
	return ""


func reset_raid_transient_state() -> void:
	workshop.clear_field()
	# Resets ONLY per-run transient buffs, counters, ammo reserve, weather & vehicle bonuses.
	# NEVER clears prepared/carried field compartments (tactical_rig, raid_bag, safe_pocket, material_pouch)
	# and NEVER converts Ammo Crates implicitly!
	active_buffs.clear()
	raid_fir_items.clear()
	raid_ammo_reserve = {"Kinetic":0, "Energy":0, "Shells":0, "Heavy":0}
	raid_has_vault_core = false
	raid_boss_defeated = false
	raid_kills = 0
	raid_harvests = 0
	raid_vaults_hacked = 0
	raid_builds_placed = 0
	vehicle_cargo_bonus_slots = 0
	current_weather = "Clear"


func build_departure_manifest(validated_cfg: Dictionary) -> Dictionary:
	repair_loadout_invariants()
	var rule_snap: Dictionary = {}
	for rk: String in RaidSession.RULE_SETTING_KEYS:
		if settings.has(rk):
			rule_snap[rk] = settings[rk]
	var protected_ids: Array[String] = []
	var deployed_weapons: Array[String] = []
	for wid: String in hotbar_weapons:
		if wid.is_empty():
			continue
		if not deployed_weapons.has(wid):
			deployed_weapons.append(wid)
		if is_weapon_protected(wid) and not protected_ids.has(wid):
			protected_ids.append(wid)
	var packed_totals: Dictionary = {}
	for bag: Dictionary in [tactical_rig, raid_bag, safe_pocket, material_pouch]:
		for k_v: Variant in bag.keys():
			var ks: String = str(k_v)
			var q: int = maxi(0, int(bag[k_v]))
			if q > 0:
				packed_totals[ks] = int(packed_totals.get(ks, 0)) + q
	return {
		"biome_id": str(validated_cfg["biome_id"]),
		"difficulty": str(validated_cfg["difficulty"]),
		"mode_id": str(validated_cfg["mode_id"]),
		"mode_spec": (validated_cfg["mode_spec"] as Dictionary).duplicate(true),
		"mutators": (validated_cfg["mutators"] as Array).duplicate(),
		"risk_points": int(validated_cfg.get("risk_points", 0)),
		"specialization": progression_state.selected_specialization,
		"nodes":progression_state.equipped_nodes.duplicate(),
		"crew_duties":crew_duties.duplicate(true),
		"rule_settings": rule_snap,
		"equipped_companion": equipped_companion,
		"equipped_abilities": equipped_abilities.duplicate(true),
		"hotbar_weapons": hotbar_weapons.duplicate(),
		"deployed_weapons": deployed_weapons,
		"equipped_armor": equipped_armor.duplicate(true),
		"protected_ids": protected_ids,
		"insurance": insurance_record.duplicate(true),
		"packed_by_comp": {
			"tactical_rig": tactical_rig.duplicate(true),
			"raid_bag": raid_bag.duplicate(true),
			"safe_pocket": safe_pocket.duplicate(true),
			"material_pouch": material_pouch.duplicate(true),
		},
		"packed_totals": packed_totals,
		"home_stash_snapshot": stash.duplicate(true),
	}


func prepare_departure_commit() -> Dictionary:
	if not session.can_deploy():
		return {"ok": false, "error": "Deployment blocked in phase %s." % session.get_phase_name()}
	for place: String in PackGrid.FIELD:
		if not kit.can_fit(place, get_compartment_dict(place)):
			return {"ok":false,"error":"Sort or unpack overflow from %s before deploying." % place.replace("_"," ")}
	var v: Dictionary = RaidSession.validate_departure_config(
		selected_biome, selected_difficulty, selected_raid_mode, selected_mutators
	)
	if not bool(v["ok"]):
		return v
	# Normalize selected_mutators in case aliases/duplicates were present
	selected_mutators = (v["mutators"] as Array[String]).duplicate()
	var manifest: Dictionary = build_departure_manifest(v)
	var checkpoint_payload: Dictionary = serialize()
	var begin_res: Dictionary = session.begin_commit(manifest, checkpoint_payload)
	if not bool(begin_res["ok"]):
		return begin_res
	return {"ok": true, "run_id": int(begin_res["run_id"]), "manifest": manifest}


func confirm_departure_commit() -> bool:
	if not session.confirm_commit():
		return false
	# Confirmed launch strips old FiR tracking on packed home stock
	packed_stash_fir.clear()
	in_raid = true
	reset_raid_transient_state()
	kit.start_run()
	return true


func abort_departure_commit() -> void:
	session.abort_commit()
	in_raid = false


func _return_item_to_home_once(item_name: String, qty: int, fir_qty: int) -> Dictionary:
	## Routes an extracted item to its single canonical home destination without double-crediting.
	var res: Dictionary = {
		"banked_to_stash": false,
		"home_store": "stash",
		"home_key": item_name,
		"unlocked_label": "",
		"duplicate_credits": 0,
		"duplicate_item": "",
		"contraband_base_value": 0,
	}
	if qty <= 0:
		return res
	# Check typed home supplies first (potions, meals, drones, gadgets)
	if is_potion_item(item_name):
		potions_owned[item_name] = int(potions_owned.get(item_name, 0)) + qty
		res["home_store"] = "potions_owned"
		return res
	if is_meal_item(item_name):
		meals_owned[item_name] = int(meals_owned.get(item_name, 0)) + qty
		res["home_store"] = "meals_owned"
		return res
	var did: String = get_drone_id_for_display_name(item_name)
	if not did.is_empty():
		drones_owned[did] = int(drones_owned.get(did, 0)) + qty
		res["home_store"] = "drones_owned"
		res["home_key"] = did
		return res
	var gid: String = get_gadget_id_for_display_name(item_name)
	if not gid.is_empty():
		var canon_g: String = normalize_gadget_id(gid)
		gadgets_owned[canon_g] = int(gadgets_owned.get(canon_g, 0)) + qty
		res["home_store"] = "gadgets_owned"
		res["home_key"] = canon_g
		return res

	# Use LootEngine.process_extracted_item for weapons, attachments, armor, contraband, intel, materials
	var pres: Dictionary = LootEngine.process_extracted_item(item_name, qty)
	if bool(pres.get("banked_to_stash", false)):
		res["banked_to_stash"] = true
		if fir_qty > 0:
			stash_fir_items[item_name] = int(stash_fir_items.get(item_name, 0)) + fir_qty
	res["unlocked_label"] = str(pres.get("unlocked_label", ""))
	res["duplicate_credits"] = int(pres.get("duplicate_credits", 0))
	if int(res["duplicate_credits"]) > 0:
		res["duplicate_item"] = item_name
	res["contraband_base_value"] = int(pres.get("contraband_value", 0))
	# Ensure newly unlocked weapons/armor are also recorded in discovery lists
	var meta: Dictionary = LootEngine.get_item_meta(item_name)
	if meta.has("weapon_id"):
		var wid: String = str(meta["weapon_id"])
		if not discovered_weapons.has(wid):
			discovered_weapons.append(wid)
	elif meta.has("armor_set") and meta.has("armor_slot"):
		var akey: String = "%s_%s" % [str(meta["armor_set"]), str(meta["armor_slot"])]
		discovered_armor[akey] = true
	return res


func resolve_raid_outcome(reason: String, context: Dictionary = {}) -> Dictionary:
	## Authoritative single end-of-raid outcome resolver for EXTRACTED, KIA, and ABANDONED.
	## Must be called ONLY after session.request_outcome(...) has locked SETTLING.
	var extracted: bool = (reason == "EXTRACTED")
	var manifest: Dictionary = session.get_departure_manifest()
	var biome_id: String = str(manifest.get("biome_id", selected_biome))
	var biome_data: Dictionary = Registry.get_biome(biome_id)
	var diff_id: String = str(manifest.get("difficulty", selected_difficulty))
	var mode_id: String = str(manifest.get("mode_id", selected_raid_mode))
	var mode_spec: Dictionary = manifest.get("mode_spec", RaidDirector.get_raid_mode(mode_id)) as Dictionary
	var muts: Array = manifest.get("mutators", selected_mutators) as Array
	var actual_exit: String = str(context.get("exit_type", "Perimeter")) if extracted else "Perimeter"
	var mode_credit_mult: float = float(mode_spec.get("extract_credit_mult", 1.0))

	# Immutable snapshots of the 4 carried containers after lock
	var armor_before := kit.armor_snapshot()
	var snap_bag: Dictionary = raid_bag.duplicate(true)
	var snap_rig: Dictionary = tactical_rig.duplicate(true)
	var snap_pouch: Dictionary = material_pouch.duplicate(true)
	var snap_safe: Dictionary = safe_pocket.duplicate(true)
	var packed_totals: Dictionary = manifest.get("packed_totals", {}) as Dictionary
	var world_acq: Dictionary = session.world_acquired_counts.duplicate(true)
	var fir_budget: Dictionary = raid_fir_items.duplicate(true)

	# Collect uncollected field-only station outputs/jobs for disclosure
	var uncollected_field: Array[String] = workshop.lost.duplicate()
	for machine in workshop.field.values():
		uncollected_field.append_array(workshop.describe(machine,"Left behind"))

	var armor_stats: Dictionary = ArmorEngine.compute_armor_stats(equipped_armor)
	var trophy_perks: Dictionary = compute_trophy_perks()
	var mult: float = RaidLoop.compute_total_multiplier(
		diff_id, muts, actual_exit if extracted else "Loud",
		float(armor_stats["extract_bonus"]),
		float(trophy_perks["loot_value_mult"]) - 1.0
	) * mode_credit_mult

	var credits_before: int = credits
	var success_fee_info: Dictionary = {}
	var success_fee_cr: int = 0
	var duplicate_credits: int = 0
	var duplicate_items: Array[String] = []
	var contract_rows: Array[Dictionary] = []
	var contracts_lost := [] if extracted else ContractBoard.losses()
	var contract_xp := 0
	var returned_packed := {}
	var fir_awarded := {}
	var contract_credits: int = 0
	var level_up_credits: int = 0
	var unlocked_items: Array[String] = []
	var brought_home: Dictionary = {}
	var new_haul_items: Dictionary = {}
	var contraband_items: Dictionary = {}
	var npc_yields: Array[String] = []
	var hydro_yield: int = 0
	var lost_items: Dictionary = {}
	var lost_gear: Array[String] = []
	var recovered_gear: Array[String] = []
	var protected_bag_items: Dictionary = {}
	var secured_safe_items: Dictionary = {}
	var soulbound_saved: int = 0
	var insured_saved: bool = false
	var safe_pocket_fir_stripped: bool = false
	var new_haul_ref_value: int = 0
	var safe_ref_value: int = InventoryEngine.compute_bag_value(snap_safe)
	var xp_earned: int = 0
	var grade: String = "D"

	if extracted:
		# Combine all 4 compartments into one total per item so split stacks cannot multiply FiR or new-haul
		var combined_final: Dictionary = {}
		for comp: Dictionary in [snap_bag, snap_pouch, snap_rig, snap_safe]:
			for k_v: Variant in comp.keys():
				var ks: String = str(k_v)
				var q: int = maxi(0, int(comp[k_v]))
				if q > 0:
					combined_final[ks] = int(combined_final.get(ks, 0)) + q

		for uid in hotbar_weapons:
			if kit.field_weapons.has(uid): combined_final["gun:" + uid] = 1
		for slot: String in equipped_armor:
			var worn_uid := kit.armor_uid(slot)
			if kit.field_armor.has(worn_uid): combined_final["armor:" + worn_uid] = 1
		var haul_calc: Dictionary = RaidSession.compute_new_haul_and_fir(combined_final, packed_totals, world_acq, fir_budget)
		new_haul_items = haul_calc["new_haul"]
		fir_awarded = haul_calc["fir_awarded"]
		returned_packed = haul_calc.returned_packed
		new_haul_ref_value = InventoryEngine.compute_bag_value(new_haul_items)

		var keys_sorted: Array = combined_final.keys()
		keys_sorted.sort()
		for k_v: Variant in keys_sorted:
			var k: String = str(k_v)
			var qty: int = int(combined_final[k])
			var fir_q: int = int(fir_awarded.get(k, 0))
			var pres: Dictionary = _return_item_to_home_once(k, qty, fir_q)
			brought_home[PackGrid.label(k)] = int(brought_home.get(PackGrid.label(k),0))+qty
			var ulabel: String = str(pres.get("unlocked_label", ""))
			if not ulabel.is_empty():
				unlocked_items.append(ulabel)
			var dup_c: int = int(pres.get("duplicate_credits", 0))
			if dup_c > 0:
				duplicate_credits += dup_c
				duplicate_items.append("%s (+%d cr)" % [k, dup_c])
			if LootEngine.is_contraband(k) and bool(pres.get("banked_to_stash", false)):
				contraband_items[k] = int(contraband_items.get(k, 0)) + qty

		# Clear carried compartments after banking to home
		raid_bag.clear()
		material_pouch.clear()
		tactical_rig.clear()
		safe_pocket.clear()
		raid_fir_items.clear()

		# Explicit R1 success fee formula
		success_fee_info = RaidSession.compute_success_fee(raid_kills, raid_boss_defeated, actual_exit, mode_credit_mult)
		success_fee_cr = int(success_fee_info["total"])
		grade = RaidLoop.compute_grade(new_haul_ref_value, raid_kills, raid_boss_defeated, true)

		# Pay success fee + duplicate salvage (NO advance against contraband still in stash!)
		credits += success_fee_cr + duplicate_credits

		# Contracts: clean extract + c_loot_400 from new-haul reference value
		var cr_pre_contract: int = credits
		contract_rows = ContractBoard.settle(new_haul_ref_value)
		for reward in contract_rows:
			contract_credits += reward.credits
			contract_xp += reward.xp
		level_up_credits = credits - cr_pre_contract - contract_credits

		# Progression, hydroponics & NPC yields once
		raids_completed += 1
		var h_idx: int = clampi(hydroponics_level - 1, 0, Registry.HYDROPONICS_TIERS.size() - 1)
		hydro_yield = int(Registry.HYDROPONICS_TIERS[h_idx]["yield_per_raid"])
		stash["Wood"] = int(stash.get("Wood", 0)) + hydro_yield
		var planters := mini(4,int(estate_rooms.get("planters",0)))
		if planters: WorkshopJobs.add(stash,"Sun Cap",planters)
		npc_yields = grant_extraction_npc_yields()
		if planters: npc_yields.append("Powered planters: +%d Sun Cap" % planters)

		# Expire insurance policy on extraction (never refund on success)
		insurance_record = {}
		gear_insured = false

		# Extraction XP (track level-up credits separately)
		var base_xp: int = int(round(float(120 + raid_kills * 20 + (300 if raid_boss_defeated else 0)) * mult))
		var cr_pre_xp: int = credits
		xp_earned = add_xp(base_xp, "Exploration")
		level_up_credits += maxi(0, credits - cr_pre_xp)
	else:
		# KIA or ABANDONED: zero success fee, zero pocket-value payout, zero duplicate salvage, zero crew/hydroponics
		grade = "D"
		var protected_keys: Dictionary = {}
		# A weapon moved off the sling is still the exact insured or bound copy.
		var policy: Dictionary = manifest.get("insurance", {})
		for uid: String in kit.field_armor.keys():
			if equipped_armor.keys().any(func(slot: String) -> bool: return kit.armor_uid(slot) == uid): continue
			var covered: bool = policy.get("active",false) and policy.get("armor_keys",[]).has(uid)
			if covered or uid.begins_with("scavenger_"):
				kit.bank_armor(uid)
				snap_bag.erase("armor:" + uid)
				recovered_gear.append(PackGrid.label("armor:" + uid))
				insured_saved = insured_saved or covered
		for uid: String in kit.field_weapons.keys():
			if hotbar_weapons.has(uid): continue
			var covered: bool = policy.get("active",false) and policy.get("weapons",[]).has(uid)
			if covered or is_weapon_protected(uid):
				kit.bank_weapon(uid)
				snap_bag.erase("gun:" + uid)
				recovered_gear.append(PackGrid.label("gun:" + uid))
				insured_saved = insured_saved or covered
		var sb_lv: int = get_soulbound_level()
		if sb_lv > 0 and not snap_bag.is_empty():
			var keys_sorted: Array = snap_bag.keys()
			keys_sorted.sort_custom(func(a: Variant, b: Variant) -> bool:
				var sa: String = str(a)
				var sb: String = str(b)
				var va: int = Registry.get_item_value(sa) * int(snap_bag[sa])
				var vb: int = Registry.get_item_value(sb) * int(snap_bag[sb])
				if va != vb:
					return va > vb
				return sa < sb
			)
			var keep_slots: int = mini(keys_sorted.size(), sb_lv * 2)
			for si: int in range(keep_slots):
				var sk: String = str(keys_sorted[si])
				var sq: int = mini(int(snap_bag[sk]), PackGrid.limit(sk))
				_return_item_to_home_once(sk, sq, 0)
				protected_bag_items[PackGrid.label(sk)] = sq
				snap_bag[sk] -= sq
				if snap_bag[sk] == 0: protected_keys[sk] = true
				soulbound_saved += 1

		for lk_v: Variant in snap_bag.keys():
			var lk: String = str(lk_v)
			if not protected_keys.has(lk):
				lost_items[PackGrid.label(lk)] = int(lost_items.get(PackGrid.label(lk), 0)) + int(snap_bag[lk])
		for mk_v: Variant in snap_pouch.keys():
			var mk: String = str(mk_v)
			lost_items[mk] = int(lost_items.get(mk, 0)) + int(snap_pouch[mk])
		for rk_v: Variant in snap_rig.keys():
			var rk: String = str(rk_v)
			lost_items[rk] = int(lost_items.get(rk, 0)) + int(snap_rig[rk])

		raid_bag.clear()
		material_pouch.clear()
		tactical_rig.clear()

		# Safe Pocket survives in-place (NOT duplicated into stash!), FiR stripped
		secured_safe_items = snap_safe.duplicate(true)
		if not safe_pocket.is_empty() and not fir_budget.is_empty():
			for spk_v: Variant in safe_pocket.keys():
				if int(fir_budget.get(str(spk_v), 0)) > 0:
					safe_pocket_fir_stripped = true
					break
		raid_fir_items.clear()

		# Gear recovery vs uninsured loss (using departure manifest's insurance & deployed gear)
		var dep_ins: Dictionary = manifest.get("insurance", insurance_record) as Dictionary
		var ins_active: bool = bool(dep_ins.get("active", false))
		var covered_weapons: Array = dep_ins.get("weapons", []) as Array
		var covered_armor_keys: Array = dep_ins.get("armor_keys", []) as Array

		# Weapons on hotbar
		for i: int in range(hotbar_weapons.size()):
			var wid: String = hotbar_weapons[i]
			if wid.is_empty() or is_weapon_protected(wid):
				continue
			var wname: String = PackGrid.label("gun:" + wid)
			if ins_active and covered_weapons.has(wid):
				insured_saved = true
				recovered_gear.append(wname)
			else:
				lost_gear.append(wname)
				hotbar_weapons[i] = ""
				unlocked_weapons.erase(wid)
				var model := wid.get_slice("~", 0)
				if not discovered_weapons.has(model): discovered_weapons.append(model)
				clear_lost_weapon_state(wid)

		# Armor equipped
		for aslot: String in ["Helm", "Chest", "Boots"]:
			var sid: String = str(equipped_armor.get(aslot, "scavenger"))
			if sid == "scavenger":
				continue
			var akey: String = kit.armor_uid(aslot)
			var alabel := PackGrid.label("armor:"+akey)
			if ins_active and covered_armor_keys.has(akey):
				insured_saved = true
				recovered_gear.append(alabel)
			else:
				lost_gear.append(alabel)
				equipped_armor[aslot] = "scavenger"
				kit.worn.erase(aslot)
				armor_durability[aslot] = float(kit.stored_condition.get("scavenger_" + aslot, 100.0))
				kit.stored_condition.erase("scavenger_" + aslot)
				unlocked_armor.erase(akey)
				kit.armor_extensions.erase(akey)
				clear_display("armor:"+akey)
				discovered_armor[akey] = true

		# Expire insurance policy after settlement
		insurance_record = {}
		gear_insured = false
		repair_loadout_invariants()

		# KIA participation XP ONLY for actual KIA (never for ABANDONED)
		if reason == "KIA":
			var cr_pre_kia_xp: int = credits
			xp_earned = add_xp(45, "Exploration")
			level_up_credits = maxi(0, credits - cr_pre_kia_xp)

	# Unrecovered wrecks and failed vehicle loads are outside backpack protection.
	var cargo_lost: Dictionary = context.get("cargo_lost",{})
	for key: String in cargo_lost:
		var label := PackGrid.label(key)
		if key.begins_with("gun:") or key.begins_with("armor:"):
			if recovered_gear.has(label): continue
		lost_items[label] = int(lost_items.get(label,0))+int(cargo_lost[key])
	# Switch in_raid to false BEFORE publishing result & clear transient state
	var kills_final: int = raid_kills
	var armor_report: Array[Dictionary] = []
	var maintenance := 0
	for uid: String in armor_before:
		var kept := bool(unlocked_armor.get(uid,false))
		var insured: bool = manifest.get("insurance",{}).get("armor_keys",[]).has(uid)
		var outcome := "Lost"
		if kept:
			outcome = "Returned" if extracted else ("Insured" if insured else "Protected")
			maintenance += specialist_price(100.0-float(armor_before[uid]))
		armor_report.append({"uid":uid,"condition":armor_before[uid],"outcome":outcome})
	kit.finish_run(extracted, lost_items, brought_home)
	var boss_final: bool = raid_boss_defeated
	in_raid = false
	reset_raid_transient_state()
	_record_raid_progression(reason,grade,manifest)
	session.clear_field_runtime()
	EventBus.inventory_changed.emit()

	# Quote available-to-sell contraband subset using the common pricing path
	var sale_quote: Dictionary = quote_stash_sale(contraband_items, false) if (extracted and not contraband_items.is_empty()) else {"total_credits": 0, "total_fir_bonus": 0, "entries": []}

	var total_paid_now: int = maxi(0, credits - credits_before)
	return {
		"run_id": session.active_run_id,
		"reason": reason,
		"extracted": extracted,
		"biome_name": str(biome_data["name"]),
		"mode_name": str(mode_spec.get("name", mode_id)),
		"difficulty": diff_id,
		"risk_points":manifest.get("risk_points",0),
		"recovery_streak":progression_state.recovery_streak,
		"cache_ready":progression_state.recovery_cache.available,
		"account_level":level,"account_xp":xp,"next_xp":level*250,
		"s_ranks":progression_state.s_rank_extractions,
		"crew_duties":(manifest.get("crew_duties",{}) as Dictionary).duplicate(true),
		"exit_type": actual_exit,
		"grade": grade,
		"multiplier": snappedf(mult, 0.01),
		"kills": kills_final,
		"boss_ko": boss_final,
		"boss_trophy": biome_data.boss.trophy.duplicate() if boss_final else {},
		"credits": total_paid_now,
		"success_fee": success_fee_cr,
		"success_fee_info": success_fee_info,
		"contract_credits": contract_credits,
		"contracts":contract_rows,
		"contracts_lost":contracts_lost.size(),
		"contract_losses":contracts_lost,
		"level_up_credits": level_up_credits,
		"duplicate_credits": duplicate_credits,
		"duplicate_items": duplicate_items,
		"xp": xp_earned + contract_xp,
		"contract_xp":contract_xp,
		"opening_balance":session.opening_balance,
		"field_earnings":session.field_earnings,
		"field_expenses":session.field_expenses,
		"tokens_spent":session.tokens_spent,
		"final_balance":credits,
		"returned_packed":returned_packed,
		"fir_awarded":fir_awarded,
		"cargo_recovered":context.get("cargo_recovered",{}),
		"loot_value": new_haul_ref_value,
		"safe_value": safe_ref_value,
		"brought_home": brought_home,
		"new_haul_items": new_haul_items,
		"hydro_yield": hydro_yield,
		"npc_yields": npc_yields,
		"unlocked_items": unlocked_items,
		"contraband_items": contraband_items,
		"contraband_value": int(sale_quote.get("total_credits", 0)),
		"fir_contraband_bonus": int(sale_quote.get("total_fir_bonus", 0)),
		"lost_items": lost_items,
		"lost_gear": lost_gear,
		"armor_report":armor_report,"maintenance_estimate":maintenance,
		"recovered_gear": recovered_gear,
		"protected_bag_items": protected_bag_items,
		"secured_items": secured_safe_items,
		"soulbound_saved": soulbound_saved,
		"insured_saved": insured_saved,
		"safe_pocket_fir_stripped": safe_pocket_fir_stripped,
		"uncollected_field": uncollected_field,
	}


func reset_to_fresh_defaults() -> void:
	market_stock = {}
	kit = EquipmentKit.new()
	schema_version = 2
	credits = 650
	essence = 120
	xp = 0
	level = 1
	skill_xp = {
		"Combat": 0, "Survival": 0, "Crafting": 0,
		"Engineering": 0, "Tech": 0, "Exploration": 0,
	}
	progression_state = ProgressionEngine.default_state()
	crew_duties = {}
	faction_rep = {
		"vanguard": 0, "synth_guild": 0, "wildkeepers": 0,
		"black_market": 0, "chrono_order": 0,
	}
	backpack_level = 1
	safe_pocket_level = 1
	stash_level = 1
	queue_speed_level = 1
	hydroponics_level = 1
	multitool_tier = 1
	unlocked_weapons = ["ar_vanguard", "tool_chrono"]
	discovered_weapons = ["ar_vanguard", "tool_chrono"]
	hotbar_weapons = ["ar_vanguard", "", "tool_chrono"]
	active_hotbar_slot = 0
	unlocked_attachments = ["holo_sight"]
	weapon_attachments = {}
	weapon_durability = {"ar_vanguard": 120.0, "tool_chrono": 150.0}
	weapon_temper = {}
	weapon_infusions = {}
	unlocked_abilities = ["phase_blink", "void_vortex", "recon_pulse", "orbital_rail"]
	equipped_abilities = {
		"Movement": "phase_blink",
		"Tactical": "void_vortex",
		"Utility": "recon_pulse",
		"Ultimate": "orbital_rail",
	}
	ability_presets = {
		"Expedition": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
		"Siege": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
		"Custom": AbilityEngine.DEFAULT_LOADOUT.duplicate(true),
	}
	active_ability_preset = "Expedition"
	unlocked_companions = ["none", "robo_dog"]
	equipped_companion = "robo_dog"
	unlocked_armor = {"scavenger_Helm": true, "scavenger_Chest": true, "scavenger_Boots": true}
	discovered_armor = {"scavenger_Helm": true, "scavenger_Chest": true, "scavenger_Boots": true}
	equipped_armor = {"Helm": "scavenger", "Chest": "scavenger", "Boots": "scavenger"}
	armor_durability = {"Helm": 100.0, "Chest": 100.0, "Boots": 100.0}
	stash = {
		"Kinetic rounds":60, "Energy rounds":40, "Shells rounds":16, "Heavy rounds":8,
		"Wood": 14, "Stone": 12, "Coal": 8, "Copper": 8, "Iron": 10,
		"Sulfur": 4, "Silicon": 4, "Quartz": 4, "Field Medkit": 3, "Nano-Shield Cell": 2,
		"Bandage Roll": 4, "Ammo Crate": 2,
	}
	tactical_rig = {"Field Medkit": 1, "Bandage Roll": 2, "Nano-Shield Cell": 1}
	raid_bag = {}
	safe_pocket = {}
	material_pouch = {}
	raid_fir_items = {}
	stash_fir_items = {}
	packed_stash_fir = {}
	potions_owned = {"Antidote Vial": 1, "Thermal Tonic": 1}
	meals_owned = {"Rift Stew": 2}
	drones_owned = {"mk1_quarry": 1}
	gadgets_owned = {"vault_bypass_keycard": 1}
	workshop = Workshop.new()
	enchanting_offers = []
	pinned_contract = ""
	contract_progress = {}
	completed_contracts = []
	earned_trophies = []
	unlocked_lore = []
	custom_blueprints = []
	citadel_builds = []
	estate = EstateData.defaults()
	estate_rooms = {}
	raids_completed = 0
	bosses_defeated_count = 0
	in_raid = false
	selected_biome = "shattered_metropolis"
	selected_difficulty = "Standard"
	selected_raid_mode = "tactical_extraction"
	selected_mutators = []
	selected_trade_faction = "black_market"
	gear_insured = false
	insurance_record = {}
	settings = {
		"fov": 72.0,
		"move_speed": 8.5,
		"jump_force": 9.2,
		"max_health": 160.0,
		"max_shield": 110.0,
		"storm_duration": 280.0,
		"disable_storm_damage": false,
		"extract_hold": 12.0,
		"double_jump": true,
		"perf_tier": "balanced",
		"master_vol": 0.85,
		"sfx_vol": 0.85,
		"music_vol": 0.55,
		"muted": false,
		"show_touch_controls": false,
		"touch_auto_sprint": true,
		"toggle_sprint": false,
	}
	onboarding_state={"status":"not_started","step_id":"citadel_interact","completed_steps":[],"eligible":true}
	accessibility={"text_scale":1.0,"high_contrast":false,"reduced_motion":false,"reduced_flashes":false,"touch_scale":1.0,"touch_opacity":0.82,"touch_handedness":"right"}
	control_bindings={}
	reset_raid_transient_state()
	session.reset_to_home(1)


func serialize() -> Dictionary:
	return {
		"equipment_kit": kit.serialize(),
		"schema_version": schema_version,
		"credits": credits,
		"essence": essence,
		"xp": xp,
		"level": level,
		"skill_xp": skill_xp.duplicate(true),
		"progression_state": progression_state.duplicate(true),
		"crew_duties": crew_duties.duplicate(true),
		"faction_rep": faction_rep.duplicate(true),
		"market_stock":market_stock.duplicate(true),
		"backpack_level": backpack_level,
		"safe_pocket_level": safe_pocket_level,
		"stash_level": stash_level,
		"queue_speed_level": queue_speed_level,
		"hydroponics_level": hydroponics_level,
		"multitool_tier": multitool_tier,
		"unlocked_weapons": unlocked_weapons.duplicate(),
		"discovered_weapons": discovered_weapons.duplicate(),
		"hotbar_weapons": hotbar_weapons.duplicate(),
		"active_hotbar_slot": active_hotbar_slot,
		"unlocked_attachments": unlocked_attachments.duplicate(),
		"weapon_attachments": weapon_attachments.duplicate(true),
		"weapon_durability": weapon_durability.duplicate(true),
		"weapon_temper": weapon_temper.duplicate(true),
		"weapon_infusions": weapon_infusions.duplicate(true),
		"unlocked_abilities": unlocked_abilities.duplicate(),
		"equipped_abilities": equipped_abilities.duplicate(true),
		"ability_presets": ability_presets.duplicate(true),
		"active_ability_preset": active_ability_preset,
		"unlocked_companions": unlocked_companions.duplicate(),
		"equipped_companion": equipped_companion,
		"unlocked_armor": unlocked_armor.duplicate(true),
		"discovered_armor": discovered_armor.duplicate(true),
		"equipped_armor": equipped_armor.duplicate(true),
		"armor_durability": armor_durability.duplicate(true),
		"stash": stash.duplicate(true),
		"stash_fir_items": stash_fir_items.duplicate(true),
		"packed_stash_fir": packed_stash_fir.duplicate(true),
		"tactical_rig": tactical_rig.duplicate(true),
		"raid_bag": raid_bag.duplicate(true),
		"safe_pocket": safe_pocket.duplicate(true),
		"material_pouch": material_pouch.duplicate(true),
		"selected_biome": selected_biome,
		"selected_difficulty": selected_difficulty,
		"selected_raid_mode": selected_raid_mode,
		"selected_mutators": selected_mutators.duplicate(),
		"gear_insured": is_gear_insured(),
		"insurance_record": insurance_record.duplicate(true),
		"next_run_number": session.next_run_number,
		"potions_owned": potions_owned.duplicate(true),
		"meals_owned": meals_owned.duplicate(true),
		"drones_owned": drones_owned.duplicate(true),
		"gadgets_owned": gadgets_owned.duplicate(true),
		"workshop": workshop.serialize(),
		"enchanting_offers": enchanting_offers.duplicate(true),
		"contract_progress": contract_progress.duplicate(true),
		"pinned_contract":pinned_contract,
		"completed_contracts": completed_contracts.duplicate(),
		"earned_trophies": earned_trophies.duplicate(),
		"unlocked_lore": unlocked_lore.duplicate(),
		"custom_blueprints": custom_blueprints.duplicate(true),
		"citadel_builds": citadel_builds.duplicate(true),
		"estate": estate.duplicate(true),
		"raids_completed": raids_completed,
		"bosses_defeated_count": bosses_defeated_count,
		"settings": settings.duplicate(true),
		"onboarding_state": onboarding_state.duplicate(true),
		"accessibility": accessibility.duplicate(true),
		"control_bindings": control_bindings.duplicate(true),
	}


func hydrate(data: Dictionary) -> void:
	if data.is_empty():
		return
	# Reset to clean defaults first so missing fields NEVER inherit a prior resident profile's values!
	reset_to_fresh_defaults()

	credits = maxi(0, int(data.get("credits", credits)))
	market_stock = CitadelMarket.restore(data.get("market_stock"))
	essence = maxi(0, int(data.get("essence", essence)))
	xp = maxi(0, int(data.get("xp", xp)))
	level = maxi(1, int(data.get("level", level)))
	var had_progression_state: bool = data.has("progression_state")
	progression_state = ProgressionEngine.normalize_state(data.get("progression_state", {}))
	progression_state.total_xp = ProgressionEngine.account_total_xp(level,xp)
	crew_duties = CrewEngine.normalize(data.get("crew_duties", {}))
	if data.get("skill_xp") is Dictionary:
		for k: String in skill_xp.keys():
			skill_xp[k] = maxi(0, int(data["skill_xp"].get(k, 0)))
	if data.get("faction_rep") is Dictionary:
		for k: String in faction_rep.keys():
			faction_rep[k] = maxi(0, int(data["faction_rep"].get(k, 0)))
	backpack_level = clampi(int(data.get("backpack_level", 1)), 1, 4)
	safe_pocket_level = clampi(int(data.get("safe_pocket_level", 1)), 1, 3)
	stash_level = clampi(int(data.get("stash_level", 1)), 1, 4)
	queue_speed_level = clampi(int(data.get("queue_speed_level", 1)), 1, 4)
	hydroponics_level = clampi(int(data.get("hydroponics_level", 1)), 1, 4)
	multitool_tier = clampi(int(data.get("multitool_tier", 1)), 1, 6)

	if data.get("unlocked_weapons") is Array:
		unlocked_weapons.clear()
		for w: Variant in data["unlocked_weapons"]:
			var ws: String = str(w)
			if Registry.WEAPONS.has(ws.get_slice("~",0)) and not unlocked_weapons.has(ws):
				unlocked_weapons.append(ws)
	if data.get("discovered_weapons") is Array:
		discovered_weapons.clear()
		for dw: Variant in data["discovered_weapons"]:
			var dws: String = str(dw)
			if Registry.WEAPONS.has(dws) and not discovered_weapons.has(dws):
				discovered_weapons.append(dws)
	if data.get("hotbar_weapons") is Array:
		var arr: Array = data["hotbar_weapons"]
		hotbar_weapons.clear()
		for i: int in mini(9, arr.size()): hotbar_weapons.append(str(arr[i]))
	active_hotbar_slot = clampi(int(data.get("active_hotbar_slot", 0)), 0, 8)
	if data.get("unlocked_attachments") is Array:
		unlocked_attachments.clear()
		for a: Variant in data["unlocked_attachments"]:
			unlocked_attachments.append(str(a))
	if data.get("weapon_attachments") is Dictionary:
		weapon_attachments = data["weapon_attachments"].duplicate(true)
		# Preserve ownership of old fittings, but detach parts from incompatible sockets.
		for wid: String in weapon_attachments.keys():
			if not weapon_attachments[wid] is Dictionary:
				weapon_attachments.erase(wid)
				continue
			var fitted: Dictionary = weapon_attachments[wid]
			for socket: String in fitted.keys():
				var aid := str(fitted[socket])
				if not CombatPipeline.accepts_attachment(wid, aid) or Registry.ATTACHMENTS[aid].slot != socket:
					fitted.erase(socket)
	if data.get("weapon_durability") is Dictionary:
		weapon_durability = data["weapon_durability"].duplicate(true)
	if data.get("weapon_temper") is Dictionary:
		weapon_temper = data["weapon_temper"].duplicate(true)
	if data.get("weapon_infusions") is Dictionary:
		weapon_infusions = data["weapon_infusions"].duplicate(true)
	if data.get("unlocked_abilities") is Array:
		unlocked_abilities.clear()
		for ab: Variant in data["unlocked_abilities"]:
			unlocked_abilities.append(str(ab))
	if data.get("equipped_abilities") is Dictionary:
		equipped_abilities = AbilityEngine.validate_loadout(data["equipped_abilities"], equipped_abilities)
	if data.get("ability_presets") is Dictionary:
		ability_presets = _validated_ability_presets(data["ability_presets"])
	active_ability_preset = str(data.get("active_ability_preset", active_ability_preset))
	if not ability_presets.has(active_ability_preset):
		active_ability_preset = str(ability_presets.keys().front())
	if data.get("unlocked_companions") is Array:
		unlocked_companions.clear()
		for c: Variant in data["unlocked_companions"]:
			unlocked_companions.append(str(c))
	equipped_companion = str(data.get("equipped_companion", "robo_dog"))
	if data.get("unlocked_armor") is Dictionary:
		unlocked_armor = data["unlocked_armor"].duplicate(true)
	if data.get("discovered_armor") is Dictionary:
		discovered_armor = data["discovered_armor"].duplicate(true)
	if data.get("equipped_armor") is Dictionary:
		equipped_armor = data["equipped_armor"].duplicate(true)
	if data.get("armor_durability") is Dictionary:
		for aslot: String in ["Helm", "Chest", "Boots"]:
			armor_durability[aslot] = clampf(float(data["armor_durability"].get(aslot, 100.0)), 0.0, 100.0)

	# Preserve empty dictionaries & zero quantities intentionally when key is present!
	if data.has("stash") and data.get("stash") is Dictionary:
		stash = data["stash"].duplicate(true)
	if data.has("stash_fir_items") and data.get("stash_fir_items") is Dictionary:
		stash_fir_items = data["stash_fir_items"].duplicate(true)
	if data.has("packed_stash_fir") and data.get("packed_stash_fir") is Dictionary:
		packed_stash_fir = data["packed_stash_fir"].duplicate(true)
	if data.has("tactical_rig") and data.get("tactical_rig") is Dictionary:
		tactical_rig = data["tactical_rig"].duplicate(true)
	if data.has("raid_bag") and data.get("raid_bag") is Dictionary:
		raid_bag = data["raid_bag"].duplicate(true)
	if data.has("safe_pocket") and data.get("safe_pocket") is Dictionary:
		safe_pocket = data["safe_pocket"].duplicate(true)
	if data.has("material_pouch") and data.get("material_pouch") is Dictionary:
		material_pouch = data["material_pouch"].duplicate(true)
	if data.has("potions_owned") and data.get("potions_owned") is Dictionary:
		potions_owned = data["potions_owned"].duplicate(true)
	if data.has("meals_owned") and data.get("meals_owned") is Dictionary:
		meals_owned = data["meals_owned"].duplicate(true)
	if data.has("drones_owned") and data.get("drones_owned") is Dictionary:
		drones_owned = data["drones_owned"].duplicate(true)
	if data.has("gadgets_owned") and data.get("gadgets_owned") is Dictionary:
		gadgets_owned = data["gadgets_owned"].duplicate(true)

	if data.get("enchanting_offers") is Array:
		for offer in data.enchanting_offers:
			if offer is Dictionary and Registry.INFUSIONS.has(offer.get("name")):
				var lv := clampi(int(offer.get("level",1)),1,3)
				enchanting_offers.append({"name":offer.name,"level":lv,"essence_cost":35*lv,"desc":Registry.INFUSIONS[offer.name].desc})

	selected_biome = str(data.get("selected_biome", "shattered_metropolis"))
	selected_difficulty = str(data.get("selected_difficulty", "Standard"))
	selected_raid_mode = str(data.get("selected_raid_mode", "tactical_extraction"))
	if data.get("selected_mutators") is Array:
		selected_mutators = RaidSession.normalize_mutators_lossy(data["selected_mutators"])
	if not had_progression_state and (selected_difficulty != "Standard" or not selected_mutators.is_empty()):
		progression_state["legacy_challenge_access"] = {
			"difficulty": selected_difficulty,
			"mutators": selected_mutators.duplicate(),
		}

	if data.get("insurance_record") is Dictionary and not (data["insurance_record"] as Dictionary).is_empty():
		insurance_record = (data["insurance_record"] as Dictionary).duplicate(true)
		gear_insured = bool(insurance_record.get("active", false))
	elif bool(data.get("gear_insured", false)):
		# Legacy insured flag without paid record: never fabricate a refund!
		var risk_leg: Dictionary = compute_risked_loadout()
		insurance_record = {
			"active": true,
			"weapons": (risk_leg["weapons"] as Array).duplicate(),
			"armor_keys": (risk_leg["armor_keys"] as Array).duplicate(),
			"armor_labels": (risk_leg["armor"] as Array).duplicate(),
			"premium_paid": 0,
		}
		gear_insured = true
	else:
		insurance_record = {}
		gear_insured = false

	session.reset_to_home(maxi(1, int(data.get("next_run_number", 1))))

	ContractBoard.restore(data)
	if data.get("earned_trophies") is Array:
		earned_trophies.clear()
		for t: Variant in data["earned_trophies"]:
			if t is String and t not in earned_trophies: earned_trophies.append(t)
	if data.get("unlocked_lore") is Array:
		unlocked_lore.clear()
		for l: Variant in data["unlocked_lore"]:
			unlocked_lore.append(str(l))
	if data.get("custom_blueprints") is Array:
		custom_blueprints.clear()
		for bp: Variant in data["custom_blueprints"]:
			if bp is Dictionary:
				var restored := (bp as Dictionary).duplicate(true)
				if restored.get("pieces") is Array:
					for piece: Variant in restored.pieces:
						if piece is Dictionary:
							var normalized = BlueprintEngine.normalize_offset(piece.get("offset", Vector3.ZERO))
							if normalized != null:
								piece.offset = normalized
				custom_blueprints.append(restored)
	if data.get("citadel_builds") is Array:
		citadel_builds.clear()
		for cb: Variant in data["citadel_builds"]:
			if cb is Dictionary:
				citadel_builds.append((cb as Dictionary).duplicate(true))
	EstateData.normalize_machine_ids(citadel_builds)
	raids_completed = maxi(0, int(data.get("raids_completed", 0)))
	ProgressionEngine.refresh_nodes(self)
	bosses_defeated_count = maxi(0, int(data.get("bosses_defeated_count", 0)))
	if data.get("settings") is Dictionary:
		for sk: String in settings.keys():
			if data["settings"].has(sk):
				settings[sk] = data["settings"][sk]
	onboarding_state=TutorialEngine.normalize_state(data.get("onboarding_state",{}))
	accessibility=_normalize_accessibility(data.get("accessibility",{}))
	control_bindings=_normalize_control_bindings(data.get("control_bindings",{}))

	kit.restore(data.get("equipment_kit", {}) if data.get("equipment_kit") is Dictionary else {})
	estate = EstateData.restore(data)
	workshop.restore(data)
	repair_loadout_invariants()
	EventBus.settings_changed.emit()
	EventBus.inventory_changed.emit()


func get_tutorial_snapshot() -> Dictionary:
	return TutorialEngine.normalize_state(onboarding_state)


func _commit_tutorial_state(next_state: Dictionary) -> Dictionary:
	var previous: Dictionary=onboarding_state.duplicate(true)
	onboarding_state=TutorialEngine.normalize_state(next_state)
	if not SaveManager.save_game():
		onboarding_state=previous
		return {"ok":false,"error":SaveManager.last_error}
	return {"ok":true,"state":onboarding_state.duplicate(true)}


func start_tutorial() -> Dictionary:
	var next: Dictionary=get_tutorial_snapshot()
	if not bool(next.get("eligible",false)): return {"ok":false,"error":"The first-session guide is unavailable for this profile."}
	if str(next.status)=="skipped" or str(next.status)=="complete": return {"ok":false,"error":"Replay the guide from the Guidebook."}
	if str(next.status)=="not_started":
		next.status="active"
		onboarding_state=next
		return {"ok":true,"state":next.duplicate(true)}
	elif str(next.status)=="paused": next.status="active"
	return _commit_tutorial_state(next)


func complete_tutorial_step(step_id: String) -> Dictionary:
	var next: Dictionary=get_tutorial_snapshot()
	if str(next.status)!="active" or str(next.step_id)!=step_id or TutorialEngine.definition(step_id).is_empty():
		return {"ok":false,"error":"That lesson is no longer current."}
	var completed: Array=next.completed_steps
	if not completed.has(step_id): completed.append(step_id)
	var definitions: Array[Dictionary]=TutorialEngine.definitions()
	var index: int=-1
	for i: int in definitions.size():
		if str(definitions[i].id)==step_id: index=i; break
	if index<0 or index+1>=definitions.size():
		next.status="complete"
		next.step_id=""
	else:
		next.step_id=str(definitions[index+1].id)
	return _commit_tutorial_state(next)


func skip_tutorial() -> Dictionary:
	var next: Dictionary=get_tutorial_snapshot()
	if not bool(next.get("eligible",false)) or str(next.status) in ["skipped","complete"]:
		return {"ok":false,"error":"There is no active first-session guide to skip."}
	next.status="skipped"
	next.step_id=""
	return _commit_tutorial_state(next)


func pause_tutorial() -> Dictionary:
	var next: Dictionary=get_tutorial_snapshot()
	if str(next.status)!="active": return {"ok":false,"error":"No lesson is active."}
	next.status="paused"
	return _commit_tutorial_state(next)


func replay_tutorial() -> Dictionary:
	var next: Dictionary=get_tutorial_snapshot()
	next.eligible=true
	next.status="active"
	next.step_id="citadel_interact"
	next.completed_steps=[]
	return _commit_tutorial_state(next)


func update_accessibility(changes: Dictionary) -> Dictionary:
	var next: Dictionary=accessibility.duplicate(true)
	for key: Variant in changes.keys():
		var value: Variant=changes[key]
		match str(key):
			"text_scale":
				if not (value is float or value is int) or float(value)<0.85 or float(value)>1.5: return {"ok":false,"error":"Text scale must be between 85% and 150%."}
			"touch_scale":
				if not (value is float or value is int) or float(value)<0.85 or float(value)>1.4: return {"ok":false,"error":"Touch scale must be between 85% and 140%."}
			"touch_opacity":
				if not (value is float or value is int) or float(value)<0.35 or float(value)>1.0: return {"ok":false,"error":"Touch opacity must be between 35% and 100%."}
			"high_contrast","reduced_motion","reduced_flashes":
				if not (value is bool): return {"ok":false,"error":"Accessibility switches need a true or false value."}
			"touch_handedness":
				if not (value is String) or str(value) not in ["left","right"]: return {"ok":false,"error":"Choose left- or right-handed touch controls."}
			_:
				return {"ok":false,"error":"Unknown accessibility setting: "+str(key)}
		next[str(key)]=value
	var previous: Dictionary=accessibility.duplicate(true)
	accessibility=next
	if not SaveManager.save_game():
		accessibility=previous
		return {"ok":false,"error":SaveManager.last_error}
	EventBus.settings_changed.emit()
	return {"ok":true,"settings":accessibility.duplicate(true)}


func _normalize_accessibility(value: Variant) -> Dictionary:
	var out: Dictionary={"text_scale":1.0,"high_contrast":false,"reduced_motion":false,"reduced_flashes":false,"touch_scale":1.0,"touch_opacity":0.82,"touch_handedness":"right"}
	if not (value is Dictionary): return out
	var source: Dictionary=value
	for key: Variant in source.keys():
		var name: String=str(key)
		if out.has(name) or name.is_empty() or name.length()>64: continue
		var raw: Variant=source[key]
		if raw is String or raw is bool or raw is int or raw is float or raw is Array or raw is Dictionary:
			out[name]=raw.duplicate(true) if raw is Array or raw is Dictionary else raw
	out.text_scale=clampf(float(source.get("text_scale",1.0)),0.85,1.5)
	out.high_contrast=bool(source.get("high_contrast",false))
	out.reduced_motion=bool(source.get("reduced_motion",false))
	out.reduced_flashes=bool(source.get("reduced_flashes",false))
	out.touch_scale=clampf(float(source.get("touch_scale",1.0)),0.85,1.4)
	out.touch_opacity=clampf(float(source.get("touch_opacity",0.82)),0.35,1.0)
	var handed: String=str(source.get("touch_handedness","right"))
	out.touch_handedness=handed if handed in ["left","right"] else "right"
	return out


func _normalize_control_bindings(value: Variant) -> Dictionary:
	var out: Dictionary={}
	if not (value is Dictionary): return out
	for action: Variant in value.keys():
		var encoded: Variant=value[action]
		if encoded is Array:
			var valid: Array=[]
			for row: Variant in encoded:
				if row is Dictionary and valid.size()<4: valid.append(row.duplicate(true))
			if not valid.is_empty(): out[str(action)]=valid
	return out
