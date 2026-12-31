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

func matrix(gs,expect: Callable) -> void:
	var expected := {"scavenger":0.0,"vanguard":0.12,"hazmat":0.10,"shadow":0.14,"chrono_aegis":0.25}
	var regions := {"Helm":"head","Chest":"torso","Boots":"lower"}
	for sid in expected:
		gs.reset_to_fresh_defaults()
		for slot in regions:
			var id: String=sid+"_"+slot
			var label: String=id+" • "
			var def: Dictionary=Registry.ARMOR_SETS[sid]
			expect.call(gs.workshop.recipes[id].target==id and gs.workshop.recipes[id].cost==def.piece_cost,label+"recipe identity and price")
			var meta:=LootEngine.get_item_meta("armor:"+id)
			expect.call(meta.armor_slot==slot and meta.armor_set==sid,label+"loot identity")
			var uid: String=gs.kit.issue_armor(id)
			expect.call(gs.kit.wear(uid) and gs.kit.armor_uid(slot)==uid,label+"exact craft equip")
			for condition in [0.0,1.0,25.0,50.0,60.0,99.0,100.0]:
				gs.kit.set_armor_condition(uid,condition)
				var r:=DamageResolver.resolve(50,20,100,"kinetic",regions[slot],def,condition)
				var desc: String=label+str(condition)+"% "
				expect.call(r.slot==slot and r.shield==20,desc+"location and shield")
				expect.call(is_equal_approx(r.health,30*(1-expected[sid]*(0.35+0.0065*condition))),desc+"protection curve")
				expect.call(is_equal_approx(r.armor+r.health+r.shield,50),desc+"damage conserved")
				expect.call(r.wear==minf(condition,3.0) and r.injury,desc+"wear capped and trauma allowed")
				expect.call(gs.kit.armor_condition(uid)==condition,desc+"preview never mutates")
				var blocked:=DamageResolver.resolve(50,50,100,"kinetic",regions[slot],def,condition)
				expect.call(blocked.wear==0 and blocked.health==0 and not blocked.injury,desc+"exact shield block")
				var hazard:=DamageResolver.resolve(50,20,100,"thermal",regions[slot],def,condition,0.5)
				expect.call(hazard.health==5 and hazard.wear==0 and not hazard.injury,desc+"hazard resistance applied once")
		var totals:=ArmorEngine.compute_armor_stats(gs.equipped_armor)
		expect.call(totals.active_set_id==sid,sid+" active bonus")
		var first: String=gs.kit.armor_uid("Chest")
		gs.kit.set_armor_condition(first,0)
		var cap: int=gs.get_backpack_capacity()
		var snap: Dictionary=JSON.parse_string(JSON.stringify(gs.serialize()))
		gs.hydrate(snap)
		expect.call(gs.kit.armor_uid("Chest")==first and gs.kit.armor_condition(first)==0 and cap==gs.get_backpack_capacity(),sid+" broken copy and capacity survive JSON")
	gs.reset_to_fresh_defaults()
	var old_quote: Dictionary=gs.equipped_repair_quote()
	gs.armor_durability.Helm=50
	expect.call(gs.repair_all_armor(old_quote)==0 and gs.credits==650,"outdated repair quote rejected")
	var detail: String=Engine.get_main_loop().current_scene.modals.InventoryModal._detail("armor:scavenger_Helm")
	expect.call(detail.contains("Kinetic") and detail.contains("50"),"inventory effective protection")
	expect.call(gs.kit.has_method("compare_armor"),"capacity aware armor comparison available")
	expect.call(Registry.get("armor_catalog")!=null,"indexed armor catalog available")
	if Registry.get("armor_catalog")!=null: stress(gs,expect)

func stress(gs,expect: Callable) -> void:
	var catalog=Registry.armor_catalog.get_script().new()
	var start:=Time.get_ticks_msec()
	for i in 5000:
		var def: Dictionary=Registry.ARMOR_SETS.vanguard.duplicate(true)
		def.id="family_%d"%i
		if not catalog.register_family(def).is_empty():
			expect.call(false,"synthetic family accepted")
			return
	for i in 50000:
		var err: String=catalog.register_modifier("mod_%d"%i,"family_%d"%(i%5000),"kinetic_resist",0.001)
		if err!="":
			expect.call(false,err)
			return
	expect.call(catalog.modifiers.size()==50000 and catalog.families.size()==5000,"catalog stress shape")
	expect.call(catalog.compatible("family_4999").size()==10,"indexed compatibility")
	expect.call(catalog.register_modifier("bad","missing","kinetic_resist",0.1)!="","reject missing family")
	expect.call(catalog.register_modifier("mod_1","family_1","kinetic_resist",0.1)!="","reject duplicate modifier")
	expect.call(catalog.register_family(catalog.families.family_0)!="","reject duplicate model")
	var sample: Dictionary=catalog.resolve_piece("family_4999","Chest",{"level":1000,"modifiers":["mod_4999","mod_4999","mod_2"]})
	expect.call(is_equal_approx(sample.kinetic_resist,0.121),"ignore duplicate and incompatible modifiers")
	var timer:=Time.get_ticks_usec()
	for i in 10000: catalog.resolve_piece("family_4999","Chest",{"level":i%1000+1,"modifiers":["mod_4999"]})
	print("Armor stress • 5000 families / 50000 modifiers / 1000 levels • total ms ",Time.get_ticks_msec()-start," • 10k lookups µs ",Time.get_ticks_usec()-timer)
	var data: Dictionary=gs.serialize()
	data.equipment_kit.armor_extensions={"future_Chest~99":{"level":1000,"extension":{"rare":true}}}
	data.unlocked_armor["future_Chest~99"]=true
	gs.hydrate(data)
	expect.call(gs.serialize().equipment_kit.armor_extensions==data.equipment_kit.armor_extensions and gs.unlocked_armor.has("future_Chest~99"),"unavailable expansion copy retained")

func outcomes(main,gs,expect: Callable) -> void:
	var tree=main.get_tree()
	for reason in ["EXTRACTED","ABANDONED"]:
		gs.reset_to_fresh_defaults()
		var original: String=gs.kit.issue_armor("vanguard_Chest")
		gs.kit.wear(original)
		gs.armor_durability.Chest=40
		gs.purchase_insurance()
		main.load_raid()
		await tree.process_frame
		var w=main.current_world
		var p=w.player
		p._invuln_timer=0
		p.shield=0
		var event: Dictionary=p.receive_impact(10,Vector3.LEFT,"kinetic","head")
		expect.call(event.slot=="Helm" and gs.armor_durability.Helm==99 and gs.armor_durability.Chest==40,"only helmet worn")
		var found: String=gs.kit.found_armor(LootEngine.get_item_meta("armor_vanguard_chest"))
		gs.raid_bag[found]=1
		expect.call(gs.kit.swap_armor(found)=="",reason+" swap")
		if reason=="EXTRACTED":
			SaveManager.simulate_local_write_failure=true
			w._finish_raid(true)
			var frozen: Dictionary=gs.session.get_pending_summary()
			expect.call(frozen.armor_report.size()==4 and p.receive_impact(10,Vector3.ZERO,"kinetic").is_empty(),"freeze four exact pieces")
			SaveManager.simulate_local_write_failure=false
			main.post_raid_modal._on_retry_save()
			expect.call(gs.session.get_committed_summary().armor_report==frozen.armor_report,"identical retry")
		else: w.request_abandon_raid()
		expect.call(main.post_raid_modal._summary_label.text.contains("ARMOR REPORT"),reason+" visible receipt")
		main._on_debrief_return_citadel()
		SaveManager.load_game()
		expect.call(gs.kit.armor_condition(original)==40 and gs.unlocked_armor.has(found.trim_prefix("armor:"))==(reason=="EXTRACTED"),reason+" original kept and field copy settled")
	gs.reset_to_fresh_defaults()
	var uid: String=gs.kit.issue_armor("hazmat_Helm")
	gs.kit.stored_condition[uid]=50.0
	main.open_modal("loom_tailor")
	await tree.process_frame
	var modal=main.active_modal
	modal._switch("Service")
	var quote: Dictionary={}
	for row in modal._rows:
		if row.data.id=="specialist:armor:"+uid: quote=row.data
	gs.kit.stored_condition[uid]=10.0
	modal._apply(quote)
	expect.call(gs.credits==650 and gs.kit.armor_condition(uid)==10.0,"stale quote cannot increase debit")
	main.close_all_modals()
	gs.reset_to_fresh_defaults()
	for i in 80: gs.kit.issue_armor("hazmat_Helm")
	main.open_modal("loom_tailor")
	await tree.process_frame
	modal=main.active_modal
	modal._switch("Service")
	await tree.process_frame
	expect.call(modal._list.get_child_count()<=51,"service list has bounded page length")
	main.close_all_modals()
	gs.reset_to_fresh_defaults()

	var first: String=gs.kit.issue_armor("shadow_Boots")
	gs.kit.wear(first)
	main.load_raid()
	await tree.process_frame
	main.current_world.request_abandon_raid()
	main._on_debrief_return_citadel()
	SaveManager.load_game()
	var replacement: String=gs.kit.issue_armor("shadow_Boots")
	expect.call(first!=replacement,"lost serial is never reassigned to newly manufactured replacement")
	gs.reset_to_fresh_defaults()
	var bad: Dictionary=Registry.ARMOR_SETS.vanguard.duplicate(true)
	bad.id="invalid_resistance"
	bad.kinetic_resist=1.3
	expect.call(ArmorCatalog.new().register_family(bad)!="","reject impossible kinetic resistance")
	bad.kinetic_resist=0.1
	bad.wear_rate=-0.1
	expect.call(ArmorCatalog.new().register_family(bad)!="","reject negative wear rate")
	bad.wear_rate=0.1
	bad.growth={"kinetic_resist":0.0001}
	var c:=ArmorCatalog.new()
	expect.call(c.register_family(bad)=="" and is_equal_approx(c.resolve_piece(bad.id,"Helm",{"level":1000}).kinetic_resist,0.1999),"level 1000 calculated without generated levels")
	for pair in [[0.64,"lower"],[0.65,"torso"],[1.44,"torso"],[1.45,"head"],[1.81,"torso"]]:
		expect.call(DamageResolver.region_at_height(pair[0])==pair[1],"projectile region "+str(pair))
	var data: Dictionary=gs.serialize()
	data.equipment_kit.armor_extensions={"scavenger_Helm":{"level":"invalid"}}
	expect.call(not SaveManager.import_save_json(JSON.stringify(data)).ok,"reject malformed known level before replacing profile")
	gs.reset_to_fresh_defaults()
	gs.armor_durability.Helm=40
	gs.estate_rooms.armory=true
	var q: Dictionary=gs.equipped_repair_quote()
	expect.call(gs.repair_all_armor(q)==65 and gs.credits==585 and gs.repair_all_armor(q)==0,"bulk discount once and no replay")
	gs.reset_to_fresh_defaults()
	var vest: String=gs.kit.issue_armor("vanguard_Chest")
	gs.kit.stored_condition[vest]=60.0
	SaveManager.simulate_local_write_failure=true
	var error: String=gs.workshop.service("loom_tailor","specialist:armor:"+vest)
	SaveManager.simulate_local_write_failure=false
	expect.call(error!="" and gs.kit.armor_condition(vest)==60 and gs.credits==650,"stored specialist write failure restored")
	expect.call(gs.workshop.service("loom_tailor","specialist:armor:"+vest)=="" and gs.credits==602 and gs.kit.armor_condition(vest)==100,"stored repair retry charged once")
	gs.reset_to_fresh_defaults()
