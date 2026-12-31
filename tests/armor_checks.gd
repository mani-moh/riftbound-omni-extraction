extends RefCounted

func run(main,gs,expect: Callable) -> void:
	var tree=main.get_tree()
	gs.reset_to_fresh_defaults()
	var shop=gs.workshop
	expect.call(shop.fuel("blast_furnace","Coal Coke")=="" and shop.craft("blast_furnace","copper_ingot").ok,"prepare copper")
	shop.tick(30.0)
	shop.collect("blast_furnace")
	expect.call(shop.craft("workbench","steel_alloy_plate").ok and shop.craft("loom_tailor","vanguard_Chest").ok,"fresh Vanguard bill")
	expect.call(gs.credits==370 and gs.stash.Iron==7 and gs.stash.Coal==6 and gs.stash.Copper==6,"exact bill and fuel")
	var original: String="vanguard_Chest"
	expect.call(gs.kit.wear(original),"equip original")
	var spare: String=gs.kit.issue_armor(original)
	gs.kit.stored_condition[spare]=87.0
	gs.armor_durability.Chest=60.0
	SaveManager.save_game()
	main.open_modal("deploy")
	for i in 3: await tree.process_frame
	SaveManager.simulate_local_write_failure=true
	for b in main.active_modal.find_children("*","Button",true,false):
		if b.text.begins_with("REPAIR ARMOR"):
			b.pressed.emit()
			break
	SaveManager.simulate_local_write_failure=false
	expect.call(not SaveManager.last_local_ok and gs.credits==370 and gs.armor_durability.Chest==60,"failed Hub repair restores both debit and wear")
	main.close_all_modals()
	SaveManager.load_game()
	expect.call(gs.purchase_insurance().ok and gs.credits==220,"insure exact manufactured piece")
	gs.pack_item_from_home("stash","Iron",2)
	gs.pack_item_from_home("stash","Wood",1)
	main.load_raid()
	await tree.process_frame
	var w=main.current_world
	var p=w.player
	p._invuln_timer=0
	var before: Dictionary=gs.armor_durability.duplicate()
	p.health=100
	for n in 40:
		p.shield=100
		p.take_damage(20,Vector3.LEFT)
	expect.call(gs.armor_durability==before and p.shield==80 and p.health==100,"shield-only impacts leave equipment intact")
	expect.call(not p.is_bleeding and not p.is_fractured,"shield-only impacts never injure")
	gs.armor_durability=before.duplicate()
	p.shield=20
	p.take_damage(50,Vector3.FORWARD)
	expect.call(is_equal_approx(p.health,72.664) and p.shield==0,"30 impact at 8.88% resistance")
	expect.call(gs.armor_durability.Helm==100 and gs.armor_durability.Boots==100 and gs.armor_durability.Chest<60,"unknown location wears torso only")
	var worn: float=gs.armor_durability.Chest
	expect.call(gs.repair_all_armor()==0 and gs.credits==220,"no paid field restoration")
	gs.armor_durability.Chest=worn
	var found: String=gs.kit.found_armor(LootEngine.get_item_meta("armor_vanguard_chest"))
	gs.raid_bag[found]=1
	expect.call(gs.kit.swap_armor(found)=="" and gs.kit.stored_condition[original]==worn,"swap saves original wear")
	var loom: String=gs.workshop.register_piece({"type":"loom_tailor","id":97})
	expect.call(gs.workshop.service(loom,"repair:armor:"+original)=="" and gs.kit.stored_condition[original]==75,"patch exact displaced original to cap")
	expect.call(gs.workshop.service(loom,"repair:armor:"+spare)!="" and gs.kit.stored_condition[spare]==87,"field cannot reach spare")
	w._finish_raid(false)
	var summary: Dictionary=gs.session.get_committed_summary()
	expect.call(summary.lost_gear!=summary.recovered_gear and str(summary.lost_gear).contains("#2"),"receipt distinguishes insured and recovered copies")
	expect.call(summary.has("armor_report"),"condition ledger included")
	main._on_debrief_return_citadel()
	SaveManager.load_game()
	expect.call(gs.kit.stored_condition[original]==75 and gs.kit.stored_condition[spare]==87 and not gs.unlocked_armor.has(found.trim_prefix("armor:")),"KIA and reload preserve only correct copies")
	gs.reset_to_fresh_defaults()
	for slot in ["Helm","Chest","Boots"]: gs.kit.wear(gs.kit.issue_armor("vanguard_"+slot))
	main.load_raid()
	await tree.process_frame
	p=main.current_world.player
	p.shield=0
	p.shield_regen_delay=0
	p._physics_process(0.1)
	expect.call(is_equal_approx(p.shield,0.805),"Vanguard regeneration bonus")
	expect.call(p.has_method("receive_impact"),"typed regional impact entry point")
	main.current_world.request_abandon_raid()
	main._on_debrief_return_citadel()
