extends RefCounted

const DRIVE := "Encrypted Hard Drive"
const MARKET := "Market & Contracts"

func button(parent: Node, prefix: String) -> Button:
	for child in parent.get_children():
		if child.is_queued_for_deletion(): continue
		if child is Button and child.text.begins_with(prefix): return child
		var found := button(child, prefix)
		if found: return found
	return null

func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	main.open_modal("hub_command")
	var hub = main.active_modal
	for pair in [[MARKET,"Titanium Bundle"],[MARKET,"SELL ALL"],[MARKET,"DONATE TO"],[MARKET,"OPEN MYSTERY"],["Upgrades","UPGRADE -> Stone-Edge"],["Deploy","INSURE GEAR"],["Armory","Kinetic ×"]]:
		gs.reset_to_fresh_defaults()
		gs.stash[DRIVE] = 2
		gs.stash_fir_items[DRIVE] = 1
		gs.equip_weapon_to_slot(gs.kit.issue_weapon("pistol_volt","Purchased"),1)
		var quote: Dictionary = gs.quote_stash_sale()
		expect.call(quote.total_credits == 329 and quote.total_rep == 46, "mixed drive quote")
		hub._active_tab = pair[0]
		hub.refresh_ui()
		var b := button(hub,pair[1])
		expect.call(b != null and not b.disabled, "accessible action: "+pair[1])
		if not b: continue
		var before: Dictionary = gs.serialize()
		SaveManager.simulate_local_write_failure = true
		b.pressed.emit()
		SaveManager.simulate_local_write_failure = false
		var after: Dictionary = gs.serialize()
		var changed := []
		for key in before:
			if before[key] != after[key]: changed.append(key)
		expect.call(changed.is_empty(),"rollback "+pair[1]+": "+str(changed))
	gs.reset_to_fresh_defaults()
	hub._active_tab = MARKET
	gs.stash[DRIVE] = 1
	hub.refresh_ui()
	gs.stash["Gold Bullion Bar"] = 1
	button(hub,"SELL ALL").pressed.emit()
	expect.call(gs.credits == 650 and gs.stash.has(DRIVE) and gs.stash.has("Gold Bullion Bar"),"140 credit button cannot sell 520")
	gs.reset_to_fresh_defaults()
	hub.refresh_ui()
	var deal := button(hub,"Titanium Bundle")
	deal.pressed.emit()
	deal.pressed.emit()
	expect.call(gs.credits == 390 and gs.stash.get("Titanium") == 4, "daily purchase once")
	SaveManager.load_game()
	hub.refresh_ui()
	expect.call(button(hub,"Titanium Bundle").disabled and gs.credits == 390,"daily stock survives reload")
	gs.reset_to_fresh_defaults()
	gs.credits = 0
	hub.refresh_ui()
	var barter := button(hub,"Kinetic relief")
	if barter: barter.pressed.emit()
	expect.call(gs.stash.Copper == 7 and gs.stash.Coal == 7 and gs.stash["Kinetic rounds"] == 90 and gs.credits == 0,"zero credit barter")
	gs.reset_to_fresh_defaults()
	for recipe in Registry.STATION_WEAPON_RECIPES:
		var uid: String = gs.kit.issue_weapon(recipe.weapon_id,"Crafted")
		var q := WorkshopGear.scrap_preview(uid)
		expect.call(q.payout == roundi(recipe.cost*0.8),"craft buyback ceiling "+uid)
	main.close_active_modal()
	main.open_modal("fishing_pond")
	var fish = main.active_modal
	var old: Dictionary = gs.stash.duplicate()
	SaveManager.simulate_local_write_failure = true
	fish._on_reel()
	SaveManager.simulate_local_write_failure = false
	expect.call(gs.credits == 650 and old == gs.stash and gs.earned_trophies.is_empty(),"catch rollback")
	fish._on_reel()
	fish._on_reel()
	expect.call(gs.stash.get("River Fillet") == 1 and gs.credits > 650,"one payout per cast")
	main.close_active_modal()
	gs.reset_to_fresh_defaults()
	_boundaries(gs,expect)
	gs.reset_to_fresh_defaults()

func _boundaries(gs, expect: Callable) -> void:
	var q := CitadelMarket.quote("deal_titanium")
	gs.faction_rep.vanguard = 500
	expect.call(CitadelMarket.purchase(q).error != "" and gs.credits == 650,"stale discount rejected")
	expect.call(CitadelMarket.quote("deal_titanium").cost == 208 and CitadelMarket.quote("crate").cost == 190,"Exalted prices")
	for outcome in ProgressionEngine.CRATE_TABLE:
		expect.call(outcome.bonus_credits < gs.get_mystery_crate_cost(),"crate cashback bounded")
	for model in Registry.WEAPONS:
		var price: int = Registry.WEAPONS[model].cost
		if price > 0: expect.call(WorkshopGear.resale_price(model)<price,"no retail profit: "+model)
	gs.market_stock = {"day":CitadelMarket.day()+1,"sold":{"deal_titanium":true}}
	expect.call(CitadelMarket.sold_today("deal_titanium"),"clock rewind holds stock")
	gs.market_stock.day = CitadelMarket.day()-1
	expect.call(not CitadelMarket.sold_today("deal_titanium"),"next day restocks")
	var legacy: Dictionary = gs.serialize()
	legacy.erase("market_stock")
	gs.hydrate(legacy)
	expect.call(gs.market_stock.is_empty(),"legacy market starts stocked")
	var uid: String = gs.kit.issue_weapon("sg_breach","Purchased")
	gs.equip_weapon_to_slot(uid,1)
	var risk: Dictionary = gs.compute_risked_loadout()
	gs.faction_rep.vanguard = 0
	expect.call(not gs.purchase_insurance(risk).ok,"policy requires current premium")
	expect.call(gs.purchase_insurance().ok and gs.credits == 500,"insurance debit")
	gs.faction_rep.vanguard = 500
	expect.call(gs.cancel_insurance().refund == 150 and gs.credits == 650,"exact refund after discount")
	gs.equip_weapon_to_slot("",1)
	gs.weapon_attachments[uid] = {"Optic":"holo_sight"}
	var offer := WorkshopGear.sale_preview(uid)
	expect.call(offer.parts.Optic == "holo_sight" and offer.rounds == 8 and offer.price == 160,"quote exact returned goods")
	gs.weapon_infusions[uid] = {"name":"Soulbound","level":1}
	expect.call(WorkshopGear.sale_preview(uid).error != "" and WorkshopGear.sale_preview("ar_vanguard").error != "","protected guns never for sale")
	gs.weapon_infusions.erase(uid)
	gs.stash.Wood = 1800
	var before: Dictionary = gs.serialize()
	for id in ["deal_titanium","clinic","crate","Kinetic"]:
		expect.call(CitadelMarket.purchase(CitadelMarket.quote(id)).error != "" and gs.serialize() == before,"overflow refuses "+id)
	expect.call(WorkshopGear.sale_preview(uid).error != "","no room for returned parts")
	gs.reset_to_fresh_defaults()
	gs.stash[DRIVE] = 1
	var lines: Array = gs.quote_stash_sale().entries
	gs.selected_trade_faction = "vanguard"
	expect.call(gs.donate_contraband_to_faction("black_market",lines).items_donated == 0,"reject stale faction")
	expect.call(gs.donate_contraband_to_faction("vanguard",lines).items_donated == 1 and SaveManager.load_game() and gs.faction_rep.vanguard == 20 and not gs.stash.has(DRIVE),"donate once and reload")
	gs.credits = 10000
	for ability in [false,true]:
		var defs := Registry.ABILITIES if ability else Registry.COMPANIONS
		var owned: Array = gs.unlocked_abilities if ability else gs.unlocked_companions
		for id in defs:
			if id in owned: continue
			var balance: int = gs.credits
			SaveManager.simulate_local_write_failure = true
			var error := CitadelMarket.recruit(id,ability,false)
			SaveManager.simulate_local_write_failure = false
			expect.call(error != "" and gs.credits == balance and id not in (gs.unlocked_abilities if ability else gs.unlocked_companions),"recruit rollback")
			expect.call(CitadelMarket.recruit(id,ability,false) == "" and CitadelMarket.recruit(id,ability,false) != "" and gs.credits == balance-defs[id].cost,"recruit once")
			break
	expect.call(CitadelMarket.upgrade("multitool_tier",1) == "" and CitadelMarket.upgrade("multitool_tier",1) != "" and gs.multitool_tier == 2,"stale tier cannot skip cost")
