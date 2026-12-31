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
