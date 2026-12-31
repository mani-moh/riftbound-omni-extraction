class_name WorkshopGear
extends RefCounted
## A service quote binds the action, target copy, cost and resulting state.
## Generate a fresh quote at commit so stale menus cannot act on lost gear.

const TEMPER_NAMES := ["Reinforced","Precision Tuned","Advanced Alloy","Aether Forged","Riftmaster"]

static func _quote(id: String, group: String, title: String, desc: String, cost := 0, mats := {}, essence := 0, confirm := false) -> Dictionary:
	var error := ""
	var check := GameState.plan_material_consumption(mats)
	if not check.ok: error = "Missing " + UiTheme.format_mats(check.missing)
	elif GameState.credits < cost: error = "Need %d more credits." % (cost-GameState.credits)
	elif GameState.essence < essence: error = "Need %d more Essence." % (essence-GameState.essence)
	return {"id":id,"group":group,"name":title,"desc":desc,"cost":cost,"mats":mats,"essence":essence,"error":error,"confirm":confirm}

static func options(key: String) -> Array:
	if not GameState.workshop.access(key): return []
	var station := key.get_slice("@",0)
	var field := GameState.session.is_active()
	var tier := int(GameState.workshop.state(key).tier)
	var out := []
	var weapons: Array = (GameState.hotbar_weapons if field else GameState.unlocked_weapons).duplicate()
	var armor := GameState.unlocked_armor.keys()
	if field:
		armor.clear()
		for slot in GameState.equipped_armor: armor.append(GameState.kit.armor_uid(slot))
		for k: String in GameState.raid_bag:
			if k.begins_with("gun:"): weapons.append(k.trim_prefix("gun:"))
			if k.begins_with("armor:"): armor.append(k.trim_prefix("armor:"))
	if station == "arcane_table" and not field:
		if GameState.enchanting_offers.is_empty(): GameState.enchanting_offers = EnchantingEngine.roll_offers()
		out.append(_quote("reroll","infusion_reroll","Reroll offers","Draw three new offers shared by eligible weapons. Direct selection stays available at tier II.",0,{},EnchantingEngine.REROLL_ESSENCE_COST,true))
	for uid: String in weapons:
		if uid.is_empty(): continue
		if station == "anvil_reforger": _weapon(out,uid,tier,field)
		if station in ["workbench","anvil_reforger"] and not field:
			var p := scrap_preview(uid)
			var q := _quote("scrap:"+uid,"disassembly","Dismantle • "+PackGrid.label("gun:"+uid),p.desc,0,{},0,true)
			q.error = p.error
			q.recover = p.recover
			out.append(q)
		if station == "arcane_table" and not field: _infusions(out,uid,tier)
	if station in ["loom_tailor","anvil_reforger"]:
		for uid: String in armor: _armor(out,uid,field)
	return out

static func _weapon(out: Array, uid: String, tier: int, field: bool) -> void:
	var level := int(GameState.weapon_temper.get(uid,0))
	var maximum := DurabilityEngine.get_max_durability(uid,level)
	var current := float(GameState.weapon_durability.get(uid,maximum))
	var parts: Dictionary = GameState.weapon_attachments.get(uid,{})
	var stats := CombatPipeline.compute_weapon_stats(uid,parts,level,current/maximum)
	var title := PackGrid.label("gun:"+uid)
	var location := "Equipped" if uid in GameState.hotbar_weapons else ("Backpack" if field else "Stash")
	var info := "%s  /  %s  /  Temper +%d\n%.1f / %.1f durability • %.1f damage × %d • %.2f/s\n%s • %d fitted • %d loaded" % [location,GameState.kit.origins.get(uid,"Legacy"),level,current,maximum,stats.dmg,stats.pellets,stats.rof,GameState.weapon_infusions.get(uid,{}).get("name","Uninfused"),parts.size(),GameState.kit.remaining(uid)]
	out.append(_quote("inspect:weapon:"+uid,"inspection",title,info))
	_repairs(out,"weapon:"+uid,title,current,maximum,DurabilityEngine.get_repair_cost(current,maximum),field)
	if field: return
	var next := DurabilityEngine.get_next_temper_spec(level)
	if next.is_empty(): return
	var upgraded := CombatPipeline.compute_weapon_stats(uid,parts,next.to)
	var desc := "%s • %s\nDamage %.1f → %.1f • fire rate %.2f → %.2f\nDurability %.1f → %.1f • restores full condition" % [title,TEMPER_NAMES[level],stats.dmg,upgraded.dmg,stats.rof,upgraded.rof,current,DurabilityEngine.get_max_durability(uid,next.to)]
	var q := _quote("temper:%s:%d" % [uid,next.to],"tempering","Temper +%d • %s" % [next.to,title],desc,next.cost,next.primary,0,true)
	var need := 1 if level < 2 else (2 if level < 4 else 3)
	if need > tier: q.error = "Requires Anvil tier %d." % need
	out.append(q)

static func _armor(out: Array, uid: String, field: bool) -> void:
	var meta := LootEngine.get_item_meta("armor:"+uid)
	if not meta.has("armor_slot"): return
	var worn := GameState.kit.armor_uid(meta.armor_slot)==uid
	var current := GameState.kit.armor_condition(uid)
	var title := PackGrid.label("armor:"+uid)
	out.append(_quote("inspect:armor:"+uid,"inspection",title,"%s • %.1f / 100 durability\nFull set: %s" % ["Worn" if worn else ("Carried" if field else "Stored"),current,Registry.armor_catalog.families[meta.armor_set].set_desc]))
	_repairs(out,"armor:"+uid,title,current,100.0,GameState.armor_repair_price(100.0-current),field)

static func _repairs(out: Array, target: String,title: String,current: float,maximum: float,price: int,field: bool) -> void:
	var limit := minf(0.75*maximum,current+30.0) if field else maximum
	var material := {"Iron":2,"Wood":1} if field else {"Tempered Steel Alloy":1}
	var q := _quote("repair:"+target,"repair","Repair • "+title,"%s • %.1f → %.1f durability" % ["Emergency patch (75% cap)" if field else "Component repair",current,maxf(limit,current)],0,material)
	q.limit = limit
	q.condition = current
	if limit <= current: q.error = "Above field repair limit." if field else "Already at full condition."
	out.append(q)
	if not field and price>0:
		if GameState.estate_rooms.get("armory",false): price=maxi(1,roundi(price*0.9))
		var paid := _quote("specialist:"+target,"specialist","Specialist • "+title,"Restore %.1f → %.1f durability for credits." % [current,maximum],price)
		paid.limit = maximum
		paid.condition = current
		out.append(paid)

static func resale_price(uid: String) -> int:
	var maximum := DurabilityEngine.get_max_durability(uid,GameState.weapon_temper.get(uid,0))
	var ratio := clampf(float(GameState.weapon_durability.get(uid,maximum))/maximum,0.2,1.0)
	var basis := float(Registry.get_weapon(uid).cost)*0.4
	var recipe: Dictionary = GameState.workshop.recipes.get(uid.get_slice("~",0),{})
	if recipe.get("kind") == "weapon": basis = minf(basis,recipe.cost*0.8)
	return roundi(basis*ratio)

static func sale_preview(uid: String) -> Dictionary:
	if not GameState.session.can_edit_home() or not GameState.unlocked_weapons.has(uid) or uid in GameState.hotbar_weapons or GameState.is_weapon_protected(uid) or uid in GameState.insurance_record.get("weapons",[]):
		return {"error":"Select an unprotected, uninsured spare."}
	var stock := GameState.kit.stock("stash")
	stock.erase("gun:"+uid)
	var rounds := GameState.kit.remaining(uid)
	var parts: Dictionary = GameState.weapon_attachments.get(uid,{}).duplicate()
	for aid: String in parts.values(): WorkshopJobs.add(stock,"part:"+aid,1)
	var family := GameState.get_ammo_class_for_weapon(uid)
	if rounds > 0 and family != "": WorkshopJobs.add(stock,family+" rounds",rounds)
	if not GameState.kit.can_fit("stash",stock): return {"error":"Free space for rounds and fittings."}
	return {"error":"","uid":uid,"price":resale_price(uid),"rounds":rounds,"family":family,"parts":parts,"condition":GameState.weapon_durability.get(uid,0)}

static func scrap_preview(uid: String) -> Dictionary:
	var p := {"error":"","desc":"","recover":{},"payout":0}
	if not GameState.session.can_edit_home() or not GameState.unlocked_weapons.has(uid): p.error = "Select a stored weapon."
	elif GameState.is_weapon_protected(uid): p.error = "Starter and Soulbound gear is protected."
	elif uid in GameState.hotbar_weapons: p.error = "Store this weapon first."
	elif uid in GameState.insurance_record.get("weapons",[]): p.error = "Insured weapon. Cancel coverage first."
	if p.error != "":
		p.desc = p.error
		return p
	var maximum := DurabilityEngine.get_max_durability(uid,GameState.weapon_temper.get(uid,0))
	var ratio := clampf(float(GameState.weapon_durability.get(uid,maximum))/maximum,0.0,1.0)
	p.payout = resale_price(uid)
	p.recover = {"Iron":1+floori(ratio*2.0),"Silicon":1 if ratio<0.7 else 2}
	var ammo := GameState.kit.remaining(uid)
	var family := GameState.get_ammo_class_for_weapon(uid)
	if ammo>0 and family!="": p.recover[family+" rounds"]=ammo
	for aid: String in GameState.weapon_attachments.get(uid,{}).values(): WorkshopJobs.add(p.recover,"part:"+aid,1)
	var projected := GameState.kit.stock("stash")
	projected.erase("gun:"+uid)
	var lines := []
	for k in p.recover:
		WorkshopJobs.add(projected,k,p.recover[k])
		lines.append("%s ×%d" % [PackGrid.label(k),p.recover[k]])
	if not GameState.kit.can_fit("stash",projected): p.error = "Clear space for the recovered parts."
	p.desc = "%.0f%% • Recover %s. Sale alternative: %d cr. Dismantling destroys the weapon and infusion." % [ratio*100,", ".join(lines),p.payout]
	return p

static func _compatible(name: String,uid: String) -> bool:
	var gun := Registry.get_weapon(uid)
	match name:
		"Auto-Smelt": return gun.has("harvest_tier")
		"Explosive Rounds","Chain Lightning": return not gun.get("is_melee",false)
		"Overcharge": return not gun.get("is_melee",false)
	return true

static func _infusions(out: Array,uid: String,tier: int) -> void:
	var cur: Dictionary = GameState.weapon_infusions.get(uid,{})
	var title := PackGrid.label("gun:"+uid)
	var current := str(cur.get("name","None"))
	var lv := int(cur.get("level",0))
	var warning := "Removing Soulbound ends death protection for this copy. " if current=="Soulbound" and uid not in ["ar_vanguard","tool_chrono"] else ""
	if lv > 0:
		if lv < 3:
			var q := _quote("upgrade:"+uid,"infusion_upgrade","Upgrade • "+title,"%s %d → %d • %s" % [current,lv,lv+1,Registry.INFUSIONS.get(current,{}).get("desc","")],0,{},EnchantingEngine.get_upgrade_cost(lv),true)
			if tier < lv: q.error="Requires tier %d." % lv
			out.append(q)
		out.append(_quote("remove_infusion:"+uid,"infusion_removal","Remove • "+title,warning+"Disenchant %s %d • recover %d Essence." % [current,lv,EnchantingEngine.get_disenchant_refund(lv)],0,{},0,true))
	var offers: Array = GameState.enchanting_offers.duplicate()
	for name in Registry.INFUSIONS: offers.append({"name":name,"level":1,"direct":true,"essence_cost":70})
	for offer in offers:
		var name: String = offer.name
		if not _compatible(name,uid): continue
		var direct := bool(offer.get("direct",false))
		var id := "%s:%s:%s:%d" % ["infuse_direct" if direct else "infuse",uid,name,offer.level]
		var desc := "%s • %s → %s %d\n%s%s" % [title,current,name,offer.level,warning if current!=name else "",Registry.INFUSIONS[name].desc]
		var q := _quote(id,"infusion_direct" if direct else "infusion","%s %d • %s" % [name,offer.level,title],desc,0,{"Aether Shard":1,"Rift Core":1} if direct else {},offer.essence_cost,true)
		if direct and tier<2: q.error = "Direct selection requires tier II."
		if name==current and lv>=offer.level: q.error = "Already fitted at this level or higher."
		out.append(q)

static func _matching_quotes(key: String,id: String) -> Array:
	if not GameState.workshop.access(key): return []
	if id.get_slice(":",1)!="armor": return options(key)
	if key.get_slice("@",0) not in ["loom_tailor","anvil_reforger"]: return []
	var uid := id.get_slice(":",2)
	var field := GameState.session.can_use_field_items()
	if field:
		var carried := int(GameState.raid_bag.get("armor:"+uid,0))==1
		if not carried and not ArmorEngine.SLOTS.any(func(slot): return GameState.kit.armor_uid(slot)==uid): return []
	elif not GameState.unlocked_armor.get(uid,false): return []
	var rows := []
	_armor(rows,uid,field)
	return rows

static func apply(key: String,id: String,expected := {}) -> String:
	for q: Dictionary in _matching_quotes(key,id):
		if q.id != id: continue
		if not expected.is_empty() and q.has("condition"):
			for k in ["id","condition","mats","cost","limit"]:
				if expected.get(k)!=q[k]: return "Repair quote changed. Review the new price and condition."
		if q.error != "": return q.error
		var parts := id.split(":")
		var uid := parts[1] if parts.size()>1 else ""
		if parts[0]=="inspect": return "Inspection only."
		if not GameState.consume_materials(q.mats,"",false): return "Materials changed."
		GameState.credits -= q.cost
		GameState.essence -= q.essence
		match parts[0]:
			"repair","specialist":
				uid = parts[2]
				if parts[1]=="weapon": GameState.weapon_durability[uid]=q.limit
				else: GameState.kit.set_armor_condition(uid,q.limit)
			"temper":
				GameState.weapon_temper[uid]=int(parts[2])
				GameState.weapon_durability[uid]=DurabilityEngine.get_max_durability(uid,int(parts[2]))
			"scrap":
				for k: String in q.recover:
					if k.begins_with("part:"):
						for i in q.recover[k]: GameState.unlocked_attachments.append(k.trim_prefix("part:"))
					else: WorkshopJobs.add(GameState.stash,k,q.recover[k])
				GameState.unlocked_weapons.erase(uid)
				GameState.clear_lost_weapon_state(uid)
			"infuse","infuse_direct":
				GameState.weapon_infusions[uid]={"name":parts[2],"level":int(parts[3])}
				if parts[0]=="infuse": GameState.enchanting_offers=EnchantingEngine.roll_offers()
			"reroll": GameState.enchanting_offers=EnchantingEngine.roll_offers()
			"upgrade": GameState.weapon_infusions[uid].level+=1
			"remove_infusion":
				GameState.essence+=EnchantingEngine.get_disenchant_refund(GameState.weapon_infusions[uid].level)
				GameState.weapon_infusions.erase(uid)
		AudioManager.play_sfx(WorkshopCatalog.SOUNDS.get(key.get_slice("@",0),"anvil_strike"))
		return ""
	return "Service unavailable for this station or copy."
