class_name EquipmentKit
extends RefCounted
## The unsuffixed ID is the original v2 copy. Subsequent copies use model~serial.
## Weapon stats retain their original per-key storage; never copy them when moving.

var next_serial := 1
var magazines := {"ar_vanguard":36}
var origins := {"ar_vanguard":"Issued", "tool_chrono":"Issued"}
var worn := {}
var stored_condition := {}
var armor_extensions := {}
var layouts := {}
var shortcuts := {"4":"Field Medkit", "5":"Nano-Shield Cell", "6":"Bandage Roll"}
var field_weapons := {}
var field_armor := {}
var emergency := 0

func serialize() -> Dictionary:
	return {"version":1, "armor_extensions":armor_extensions, "serial":next_serial, "magazines":magazines, "origins":origins,
		"worn":worn, "stored_condition":stored_condition, "layouts":layouts,
		"shortcuts":shortcuts}.duplicate(true)

func restore(data: Dictionary) -> void:
	next_serial = maxi(1, int(data.get("serial", 1)))
	for key: String in ["magazines", "origins", "worn", "stored_condition", "armor_extensions", "shortcuts", "layouts"]:
		if data.get(key) is Dictionary:
			set(key, data[key].duplicate(true))
	for uid in stored_condition.keys():
		var v: Variant=stored_condition[uid]
		stored_condition[uid]=clampf(float(v),0,100) if typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(v) else 0.0
	for name: String in layouts.keys():
		if not layouts[name] is Array: layouts.erase(name)
	for uid: String in GameState.unlocked_weapons:
		var capacity := mag_capacity(uid)
		magazines[uid] = clampi(int(magazines.get(uid, capacity)), 0, capacity)
		if data.is_empty():
			# Legacy unlocks were reusable. Preserve all installed copies, no extra loose copy.
			for aid: String in GameState.weapon_attachments.get(uid, {}).values():
				GameState.unlocked_attachments.erase(aid)
	for slot: String in ["Helm", "Chest", "Boots"]:
		var base := str(GameState.equipped_armor.get(slot,"scavenger")) + "_" + slot
		if str(worn.get(slot, "")).get_slice("~", 0) != base or not GameState.unlocked_armor.has(worn.get(slot, "")):
			worn[slot] = base
	if data.is_empty():
		for family: String in PackGrid.ROUNDS:
			var key := family + " rounds"
			if not GameState.stash.has(key): GameState.stash[key] = PackGrid.ROUNDS[family]

func _new_id(model: String) -> String:
	var uid := model + "~" + str(next_serial)
	next_serial += 1
	while GameState.unlocked_weapons.has(uid) or GameState.unlocked_armor.has(uid) or origins.has(uid) or field_armor.has(uid) or GameState.discovered_armor.has(uid):
		uid = model + "~" + str(next_serial)
		next_serial += 1
	return uid

func issue_weapon(model: String, origin: String, field := false) -> String:
	if not Registry.WEAPONS.has(model): return ""
	var uid := _new_id(model) if field or GameState.unlocked_weapons.has(model) else model
	var found := origin == "Recovered"
	GameState.weapon_durability[uid] = DurabilityEngine.get_max_durability(uid) * (0.72 if found else 1.0)
	magazines[uid] = ceili(float(Registry.WEAPONS[model].mag) * 0.5) if found else int(Registry.WEAPONS[model].mag)
	origins[uid] = origin
	if field: field_weapons[uid] = true
	else: bank_weapon(uid)
	return uid

func bank_weapon(uid: String) -> void:
	var model := uid.get_slice("~", 0)
	if not GameState.unlocked_weapons.has(uid): GameState.unlocked_weapons.append(uid)
	if not GameState.discovered_weapons.has(model): GameState.discovered_weapons.append(model)
	field_weapons.erase(uid)

func armor_uid(slot: String) -> String:
	var base := str(GameState.equipped_armor.get(slot, "scavenger")) + "_" + slot
	var uid := str(worn.get(slot, base))
	return uid if uid.get_slice("~",0) == base else base

func armor_condition(uid: String) -> float:
	var slot := uid.get_slice("~",0).rsplit("_",true,1)[-1]
	if slot in ArmorEngine.SLOTS and armor_uid(slot)==uid: return float(GameState.armor_durability[slot])
	return clampf(float(stored_condition.get(uid,100.0)),0,100)

func set_armor_condition(uid: String, value: float) -> void:
	var slot := uid.get_slice("~",0).rsplit("_",true,1)[-1]
	if slot in ArmorEngine.SLOTS and armor_uid(slot)==uid:
		GameState.armor_durability[slot]=clampf(value,0,100)
	else: stored_condition[uid]=clampf(value,0,100)

func armor_snapshot() -> Dictionary:
	var out := {}
	for uid in field_armor: out[uid] = armor_condition(uid)
	for slot in ArmorEngine.SLOTS:
		var uid := armor_uid(slot)
		out[uid] = armor_condition(uid)
	return out

func armor_piece(uid: String) -> Dictionary:
	var model: Dictionary=Registry.armor_catalog.models.get(uid.get_slice("~",0),{})
	if model.is_empty(): return {}
	var ext: Variant=armor_extensions.get(uid,{})
	return Registry.armor_catalog.resolve_piece(model.family,model.slot,ext if ext is Dictionary else {})

func issue_armor(base: String) -> String:
	if not Registry.armor_catalog.models.has(base): return ""
	var uid := _new_id(base) if GameState.unlocked_armor.has(base) or GameState.discovered_armor.has(base) else base
	GameState.unlocked_armor[uid] = true
	GameState.discovered_armor[base] = true
	stored_condition[uid] = 100.0
	return uid

func found_armor(meta: Dictionary) -> String:
	var uid := _new_id(str(meta.armor_set) + "_" + str(meta.armor_slot))
	field_armor[uid] = true
	stored_condition[uid] = 72.0
	return "armor:" + uid

func bank_armor(uid: String) -> void:
	GameState.unlocked_armor[uid] = true
	GameState.discovered_armor[uid.get_slice("~",0)] = true
	field_armor.erase(uid)

func compare_armor(uid: String, craft := false) -> Dictionary:
	var model: Dictionary=Registry.armor_catalog.models.get(uid.get_slice("~",0),{})
	if model.is_empty(): return {}
	var slot: String=model.slot
	var old := armor_uid(slot)
	var worn_now := old==uid and not craft
	var sets := GameState.equipped_armor.duplicate()
	var a := ArmorEngine.compute_armor_stats(sets)
	sets[slot]=model.family
	var b := ArmorEngine.compute_armor_stats(sets)
	var cap := GameState.get_backpack_capacity()+int(b.bag_slots)-int(a.bag_slots)
	var rig := GameState.get_tactical_rig_capacity(sets)
	var next := GameState.raid_bag.duplicate()
	var error := ""
	var field := GameState.session.can_use_field_items()
	if not worn_now:
		if field and not craft:
			next.erase("armor:"+uid)
			next["armor:"+old]=1
		if PackGrid.overflow(PackGrid.arrange(next,"raid_bag",cap,layouts.get("raid_bag",[]))): error="Free backpack space."
		elif PackGrid.overflow(PackGrid.arrange(GameState.tactical_rig,"tactical_rig",rig,layouts.get("tactical_rig",[]))): error="Free tactical rig space."
		elif not field and GameState.is_gear_insured(): error="Cancel insurance before changing gear."
		elif GameState.session.can_edit_home() and not craft:
			var stash := stock("stash")
			stash.erase("armor:"+uid)
			stash["armor:"+old]=1
			if not can_fit("stash",stash): error="Free stash space for previous armor."
	var piece: Dictionary=Registry.armor_catalog.families[model.family] if craft else armor_piece(uid)
	var condition := 100.0 if craft else armor_condition(uid)
	var resistance := ArmorEngine.effective_resistance(piece.kinetic_resist,condition)
	var old_resist := ArmorEngine.effective_resistance(armor_piece(old).kinetic_resist,armor_condition(old))
	var state := "Worn" if worn_now else ("Fits" if error=="" else error)
	var policy := "Protected" if model.family=="scavenger" else ("Insured" if not craft and GameState.insurance_record.get("armor_keys",[]).has(uid) else ("At risk" if field else "Insurable"))
	var weight := InventoryEngine.get_item_weight("armor:"+uid)-InventoryEngine.get_item_weight("armor:"+old)
	var summary := "Kinetic %.2f / %.1f%% (%+.2f)  •  %.1f%%  •  %s\nHP %+.1f   Shield %+.1f   Hazard %+.1f   Speed %+.1f%%\nBag %d   Rig %d   %+.1f kg   Set %d/%d   %s" % [resistance*100,piece.kinetic_resist*100,(resistance-old_resist)*100,condition,policy,b.hp-a.hp,b.shield-a.shield,(b.hazard_resist-a.hazard_resist)*100,(b.speed_bonus-a.speed_bonus)*100,cap,rig,weight,sets.values().count(model.family),piece.required,state]
	var bonus := "%s: %s" % [piece.set_name,piece.set_desc]
	if a.active_set_id!="" and a.active_set_id!=b.active_set_id: bonus="Lose "+a.active_set_name+" • "+bonus
	elif b.active_set_id!="": bonus=("Gain " if a.active_set_id=="" else "Active ")+bonus
	return {"summary":summary,"bonus":bonus,"error":error,"next":next,"resistance":resistance,"condition":condition,"price":GameState.specialist_price(100-condition),"bag":cap,"rig":rig,"old":old,"slot":slot}

func swap_armor(key: String) -> String:
	if not GameState.session.can_use_field_items() or GameState.raid_bag.get(key,0)!=1: return "Select carried armor."
	var meta := LootEngine.get_item_meta(key)
	if not meta.has("armor_slot"): return "Not an armor piece."
	var slot: String = meta.armor_slot
	var old := armor_uid(slot)
	var preview := compare_armor(key.trim_prefix("armor:") if key.begins_with("armor:") else meta.armor_set+"_"+slot+"~preview")
	if preview.is_empty() or old==key.trim_prefix("armor:"): return "Invalid armor."
	if preview.error!="": return preview.error
	var next: Dictionary=preview.next
	next.erase(key)
	var uid := key.trim_prefix("armor:") if key.begins_with("armor:") else found_armor(meta).trim_prefix("armor:")
	GameState.raid_bag = next
	field_armor[old] = true
	GameState.unlocked_armor.erase(old)
	GameState.unlocked_armor[uid] = true
	_set_worn(uid,old,meta,slot)
	return ""

func wear(uid: String) -> bool:
	if not GameState.session.can_edit_home() or GameState.is_gear_insured() or not GameState.unlocked_armor.has(uid): return false
	var meta := LootEngine.get_item_meta("armor:" + uid)
	if not meta.has("armor_slot"): return false
	var slot: String = meta.armor_slot
	var old := armor_uid(slot)
	if old == uid: return true
	if compare_armor(uid).error!="": return false
	_set_worn(uid,old,meta,slot)
	return true

func _set_worn(uid: String, old: String, meta: Dictionary, slot: String) -> void:
	stored_condition[old] = GameState.armor_durability[slot]
	worn[slot] = uid
	GameState.equipped_armor[slot] = meta.armor_set
	GameState.armor_durability[slot] = clampf(float(stored_condition.get(uid, 100.0)), 0.0, 100.0)
	stored_condition.erase(uid)
	EventBus.settings_changed.emit()
	EventBus.inventory_changed.emit()

func mag_capacity(uid: String) -> int:
	return int(CombatPipeline.compute_weapon_stats(uid, GameState.weapon_attachments.get(uid, {})).mag)

func remaining(uid: String) -> int:
	return int(magazines.get(uid, 0))

func spare(family: String) -> int:
	var key := family + " rounds"
	return int(GameState.raid_ammo_reserve.get(family,0)) + int(GameState.tactical_rig.get(key,0)) + int(GameState.raid_bag.get(key,0))


func reload_preview(uid: String) -> Dictionary:
	var family: String = GameState.get_ammo_class_for_weapon(uid)
	var capacity: int = mag_capacity(uid)
	var loaded: int = remaining(uid)
	var available: int = 0
	var eligible: bool = false
	if family.is_empty() or capacity <= 0:
		return {"ok":false,"reason":"not_reloadable","family":"","loaded":loaded,"capacity":capacity,"available":0,"transfer":0}
	if GameState.session.can_use_field_items() and GameState.hotbar_weapons.has(uid):
		eligible = true
		available = spare(family)
	elif GameState.session.can_edit_home() and GameState.unlocked_weapons.has(uid):
		eligible = true
		available = int(GameState.stash.get(family + " rounds",0))
	if not eligible:
		return {"ok":false,"reason":"weapon_unavailable","family":family,"loaded":loaded,"capacity":capacity,"available":0,"transfer":0}
	var transfer: int = mini(maxi(0, capacity - loaded), maxi(0, available))
	var reason: String = "ready" if transfer > 0 else ("magazine_full" if loaded >= capacity else "no_reserve")
	return {"ok":transfer > 0,"reason":reason,"family":family,"loaded":loaded,"capacity":capacity,"available":available,"transfer":transfer}


func load_mag(uid: String) -> int:
	var plan: Dictionary = reload_preview(uid)
	var family: String = str(plan.get("family", ""))
	var transfer: int = int(plan.get("transfer", 0))
	if transfer <= 0: return 0
	var key := family + " rounds"
	if GameState.session.can_use_field_items() and GameState.hotbar_weapons.has(uid):
		var reserve_loaded: int = mini(transfer, int(GameState.raid_ammo_reserve.get(family, 0)))
		var carried_needed: int = transfer - reserve_loaded
		if carried_needed > 0:
			var accessible: int = GameState.get_accessible_item_count(key, "field_consumable")
			if accessible < carried_needed or not GameState.consume_materials({key:carried_needed}, "field_consumable"):
				return 0
		GameState.raid_ammo_reserve[family] -= reserve_loaded
	elif GameState.session.can_edit_home() and GameState.unlocked_weapons.has(uid):
		if not GameState.consume_materials({key:transfer}, "home_craft"): return 0
	else:
		return 0
	magazines[uid] = remaining(uid) + transfer
	return transfer

func unload(uid: String) -> bool:
	var amount := remaining(uid)
	var family := GameState.get_ammo_class_for_weapon(uid)
	if uid == "ar_vanguard": amount -= emergency
	if amount <= 0 or family.is_empty(): return false
	var key := family + " rounds"
	if GameState.session.can_edit_home() and GameState.unlocked_weapons.has(uid):
		GameState.stash[key] = int(GameState.stash.get(key,0)) + amount
	elif GameState.session.can_use_field_items() and (GameState.hotbar_weapons.has(uid) or GameState.raid_bag.has("gun:" + uid)):
		GameState.raid_ammo_reserve[family] += amount
	else: return false
	magazines[uid] = remaining(uid) - amount
	EventBus.inventory_changed.emit()
	return true

func start_run() -> void:
	field_weapons.clear()
	field_armor.clear()
	emergency = 0
	if GameState.hotbar_weapons.has("ar_vanguard") and remaining("ar_vanguard") == 0 and spare("Kinetic") == 0:
		emergency = mini(36, mag_capacity("ar_vanguard"))
		magazines.ar_vanguard = emergency

func finish_run(success: bool, lost: Dictionary, returned: Dictionary) -> void:
	magazines.ar_vanguard = maxi(0, remaining("ar_vanguard") - emergency)
	emergency = 0
	for family: String in PackGrid.ROUNDS:
		var amount := int(GameState.raid_ammo_reserve.get(family,0))
		if amount <= 0: continue
		var key := family + " rounds"
		if success:
			GameState.stash[key] = int(GameState.stash.get(key,0)) + amount
			returned[key] = int(returned.get(key,0)) + amount
		else: lost[key] = int(lost.get(key,0)) + amount
	for uid: String in field_weapons.keys():
		if not GameState.unlocked_weapons.has(uid): GameState.clear_lost_weapon_state(uid)
	field_weapons.clear()
	for uid: String in field_armor:
		if not GameState.unlocked_armor.has(uid):
			stored_condition.erase(uid)
			armor_extensions.erase(uid)
	field_armor.clear()

func can_exchange(old: String, remove: String = "") -> bool:
	var next := GameState.raid_bag.duplicate()
	if remove != "": next.erase(remove)
	if not old.is_empty(): next["gun:" + old] = 1
	return can_fit("raid_bag", next)

func exchange_weapon(key: String, slot: int) -> String:
	if not GameState.session.can_use_field_items() or not GameState.raid_bag.has(key) or not key.begins_with("gun:") or slot not in [0,1]: return "Select a carried weapon."
	var uid := key.trim_prefix("gun:")
	var old: String = GameState.hotbar_weapons[slot]
	if not can_exchange(old,key): return "Make room in your backpack for the previous weapon."
	GameState.raid_bag.erase(key)
	equip_found(uid,slot)
	return ""

func equip_found(uid: String, slot: int) -> void:
	var old: String = GameState.hotbar_weapons[slot]
	if not old.is_empty():
		GameState.raid_bag["gun:" + old] = 1
		GameState.unlocked_weapons.erase(old)
		field_weapons[old] = true
	GameState.hotbar_weapons[slot] = uid
	if not GameState.unlocked_weapons.has(uid): GameState.unlocked_weapons.append(uid)
	GameState.active_hotbar_slot = slot
	EventBus.active_weapon_changed.emit(slot, uid)
	EventBus.inventory_changed.emit()

func stock(place: String) -> Dictionary:
	if place != "stash": return GameState.get_compartment_dict(place).duplicate()
	if not GameState.session.can_edit_home(): return {}
	var items := GameState.stash.duplicate()
	for source: String in ["meals_owned", "potions_owned", "gadgets_owned", "drones_owned"]:
		var store := GameState.get_compartment_dict(source)
		for id: String in store:
			var name := str(GameState.resolve_supply_meta(id, source).carried_key)
			items[name] = int(items.get(name,0)) + int(store[id])
	for uid: String in GameState.unlocked_weapons:
		if not GameState.hotbar_weapons.has(uid): items["gun:" + uid] = 1
	for uid: String in GameState.unlocked_armor:
		var slot := uid.get_slice("~",0).rsplit("_",true,1)
		if slot.size() == 2 and GameState.unlocked_armor[uid] and Registry.ARMOR_SETS.has(slot[0]) and armor_uid(slot[1]) != uid: items["armor:" + uid] = 1
	for aid: String in GameState.unlocked_attachments:
		if Registry.ATTACHMENTS.has(aid): items["part:" + aid] = int(items.get("part:" + aid,0)) + 1
	return items

func field_fitting(uid: String, aid: String, remove: bool) -> String:
	if not GameState.session.can_use_field_items() or not CombatPipeline.accepts_attachment(uid,aid): return "Incompatible fitting."
	if not GameState.hotbar_weapons.has(uid) and not GameState.raid_bag.has("gun:"+uid): return "Weapon no longer carried."
	if GameState.insurance_record.get("weapons",[]).has(uid): return "Insured fittings are locked during a raid."
	var part: Dictionary = Registry.ATTACHMENTS[aid]
	var map: Dictionary = GameState.weapon_attachments.get(uid,{}).duplicate()
	var old: String = map.get(part.slot,"")
	var next := GameState.raid_bag.duplicate()
	if remove:
		if old != aid: return "Fitting changed."
		map.erase(part.slot)
	else:
		if int(next.get(part.name,0)) < 1: return "Move the part to your backpack."
		if old == aid: return "Already fitted."
		next[part.name] -= 1
		if next[part.name] == 0: next.erase(part.name)
		map[part.slot] = aid
	if old != "":
		var old_key: String = Registry.ATTACHMENTS[old].name
		next[old_key] = int(next.get(old_key,0))+1
	if remaining(uid) > int(CombatPipeline.compute_weapon_stats(uid,map).mag): return "Unload before reducing capacity."
	if not can_fit("raid_bag",next): return "Free backpack space for the removed part."
	GameState.raid_bag = next
	GameState.weapon_attachments[uid] = map
	if GameState.get_active_weapon_id() == uid: EventBus.active_weapon_changed.emit(GameState.active_hotbar_slot,uid)
	EventBus.inventory_changed.emit()
	return ""

func can_fit(place: String, items: Dictionary) -> bool:
	var cap := GameState.get_compartment_capacity(place)
	if PackGrid.cells(items) > cap: return false
	return not PackGrid.overflow(PackGrid.arrange(items, place, cap, layouts.get(place, [])))

func grid(place: String, sort := false) -> Array:
	var prior: Array = [] if sort else layouts.get(place, [])
	var rows := PackGrid.arrange(stock(place), place, GameState.get_compartment_capacity(place), prior)
	layouts[place] = rows
	return rows

func move_stack(source: String, dest: String, key: String, qty: int) -> String:
	if source == dest or qty < 1: return "Choose another container."
	if int(stock(source).get(key, 0)) < qty: return "Stack changed. Select again."
	var result: Dictionary
	if source == "stash":
		if key.begins_with("gun:") or key.begins_with("armor:"): return "Drag gear to an equipment slot."
		if key.begins_with("part:"): return "Fit this part to an equipped weapon."
		var supply := GameState.resolve_supply_meta(key)
		var store := "stash" if GameState.stash.has(key) else str(supply.home_store)
		result = GameState.pack_item_from_home(store, key if store == "stash" else supply.home_key, qty, dest)
	elif dest == "stash":
		var projected := stock("stash")
		projected[key] = int(projected.get(key,0)) + qty
		if not can_fit("stash", projected): return "Stash full. Sort or free space first."
		result = GameState.unpack_item_to_home(source, key, qty)
	else:
		result = GameState.transfer_raid_item(source, dest, key, qty)
	return "" if result.ok else str(result.error)
