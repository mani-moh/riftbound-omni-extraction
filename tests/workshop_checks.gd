extends RefCounted

const OVEN := "blast_furnace"
const LAB := "brewing_lab"

func run(main: Node, gs: Node, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	var w = gs.workshop
	var station_ids := {}
	var cycles := []
	var bad := []
	var edges := []
	for r: Dictionary in w.recipes.values():
		if w.project(r.id).cycle: cycles.append(r.id)
		station_ids[r.station] = true
		for k in r.mats:
			if not (k in Registry.MATERIALS or k in Registry.PROVISIONS or w.producer(k) != "") or r.mats[k] <= 0: bad.append([r.id,k])
			if not r.id in w.uses(k): edges.append([k,r.id])
		if r.time > 0 and (r.cost or r.qty != 1): bad.append(r.id)
		if r.pattern.size() and ShapedCrafting.get_recipe_ingredients(r) != r.mats: bad.append(r.id)
	expect.call(cycles.is_empty(),"every bill terminates: "+str(cycles))
	expect.call(bad.is_empty(),"ingredient sources, shapes, timed ledger and positive bills: "+str(bad))
	expect.call(edges.is_empty(),"reverse links for every bill")
	expect.call(station_ids.size() == 9,"hand and eight stations have products")
	for r: Dictionary in Registry.SMELT_RECIPES:
		expect.call(not w.uses(r.name).is_empty(),"downstream use for "+r.name)
	for tier in 3:
		for mat in w.UPGRADE_MATS[tier]:
			expect.call(w.recipes[w.producer(mat)].tier <= tier+1,"upgrade prereq reachable • "+mat)
	var blocked := []
	var old_diagnostics: bool = SaveManager.diagnostics_only
	SaveManager.diagnostics_only = true
	for recipe in w.recipes.values():
		gs.reset_to_fresh_defaults()
		var bench = gs.workshop
		gs.credits = 10000
		gs.stash = recipe.mats.duplicate()
		if recipe.kind == "upgrade" and recipe.target != "rig": gs.backpack_level = int(recipe.target)
		if recipe.station != "field_craft": bench.home[recipe.station].tier = recipe.tier
		var res: Dictionary = bench.craft(recipe.station,recipe.id)
		if not res.ok or not gs.stash.is_empty() and (gs.stash.size()!=1 or gs.stash.get(recipe.name,0)!=recipe.qty):
			blocked.append(recipe.id)
		elif recipe.time > 0 and bench.home[recipe.station].queue.size()!=1:
			blocked.append(recipe.id)
		elif recipe.kind != "upgrade" and recipe.time == 0:
			var produced := 0
			var stock: Dictionary = gs.kit.stock("stash")
			for key: String in stock:
				if PackGrid.label(key).get_slice(" #",0) == recipe.name or key==recipe.name: produced += int(stock[key])
			if produced < recipe.qty: blocked.append(recipe.id)
	print("Manufacturing bills: ",w.recipes.size()-blocked.size(),"/",w.recipes.size())
	SaveManager.diagnostics_only = old_diagnostics
	expect.call(blocked.is_empty(),"each bill can manufacture at the advertised tier: "+str(blocked))
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	var initial: Dictionary = gs.serialize()
	var fuels: Array = w.home[OVEN].fuels
	for i in 20: fuels.append(WorkshopJobs.fuel_batch("Timber Fuel"))
	gs.stash.Uranium=1
	expect.call(w.fuel(OVEN,"Uranium Cell")=="","a hopper full of cold batches cannot deadlock high heat")
	gs.hydrate(initial)
	w = gs.workshop
	initial = gs.serialize()
	expect.call(not w.preview(OVEN,"bandage_roll").ok,"wrong station")
	expect.call(not w.craft("field_craft","bandage_roll",0).ok,"zero batches")
	expect.call(not w.craft("field_craft","bandage_roll",-1).ok,"negative batches")
	expect.call(not w.craft("field_craft","bandage_roll",100).ok,"unbounded batches")
	expect.call(not w.craft("field_craft","steel_alloy_plate").ok,"3x3 requires bench")
	expect.call(not w.craft("workbench","sg_breach").ok,"no refined metal bypass")
	expect.call(w.maximum("field_craft","bandage_roll") == 7,"max reflects doubled ingredients")
	expect.call(not w.craft("workbench","bandage_roll",8).ok,"insufficient batch inputs")
	expect.call(initial == gs.serialize(),"preview and failed actions pure")
	expect.call(w.craft("field_craft","reinforced_plank").ok,"make two planks")
	expect.call(w.craft(OVEN,"forged_iron_bar").ok,"reserve iron")
	expect.call(gs.stash.Iron == 7,"pay twice only for two distinct recipes")
	w.tick(1.0)
	expect.call(not w.running(OVEN) and w.state(OVEN).queue[0].progress == 0,"no fuel no progress")
	expect.call(w.fuel(OVEN,"Timber Fuel")=="" and w.fuel(OVEN,"Coal Coke")=="","separate fuels")
	w.tick(8.0)
	var machine: Dictionary = w.state(OVEN)
	expect.call(machine.fuels[0].seconds == 8 and machine.fuels[1].seconds == 35,"only active batch burns; no excess on completion")
	expect.call(w.collect(OVEN)=="" and gs.stash.has("Forged Iron Bar"),"transfer smelt")
	expect.call(w.collect(OVEN)!="","no duplicate collection")
	expect.call(w.upgrade(OVEN,true).ok and machine.tier == 2,"upgrade with refined materials")
	expect.call(not w.upgrade(OVEN,true).ok,"upgrade requires next bill")
	gs.stash.Uranium = 3
	expect.call(w.craft(OVEN,"enriched_uranium_rod").ok,"queue high temp job")
	w.tick(5.0)
	expect.call(machine.queue[0].progress == 0 and machine.fuels[0].seconds==8,"normal fuel preserved on heat mismatch")
	w.fuel(OVEN,"Uranium Cell")
	w.tick(1.0)
	expect.call(machine.queue[0].progress > 2 and machine.fuels[2].seconds==89,"select compatible high heat batch")
	w.tick(50.0)
	expect.call(machine.tray.has("Enriched Uranium Rod") and not machine.fuels[0].high_temp,"temperature never leaks into wood")
	gs.stash_fir_items.Copper = 8
	w.craft(OVEN,"copper_ingot",3)
	w.craft(OVEN,"forged_iron_bar")
	var first: int = machine.queue[0].job_id
	expect.call(w.move_job(OVEN,1,-1)=="" and machine.queue[1].job_id == first,"reorder reserved jobs")
	expect.call(w.cancel(OVEN,0,first)!="" and machine.queue.size()==2,"stale cancellation blocked")
	w.move_job(OVEN,1,-1)
	w.tick(6.0)
	expect.call(machine.queue[0].qty==2,"batch decrements only on completion")
	expect.call(w.cancel(OVEN,0,first)=="" and machine.tray.Copper==4,"partial cancel refunds outstanding bill")
	w.collect(OVEN,"Copper")
	expect.call(gs.stash.Copper == 6 and gs.stash_fir_items.Copper == 6,"cancel restores only paid provenance")
	expect.call(not gs.stash_fir_items.has("Copper Ingot"),"crafted components never gain FiR")
	SaveManager.simulate_local_write_failure = true
	var before: Dictionary = gs.serialize()
	expect.call(not w.craft("field_craft","bandage_roll").ok,"write failure reported")
	SaveManager.simulate_local_write_failure = false
	expect.call(gs.stash == before.stash and gs.workshop.serialize()==before.workshop,"write failure rolls back paid resources and machine state")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	var legacy: Dictionary = gs.serialize()
	legacy.erase("workshop")
	legacy.brewing_queue = [BrewingEngine.enqueue_potion([],"thermal_tonic","Aether Shard")]
	legacy.brewing_queue[0].output_name = "Concentrated Thermal Tonic"
	legacy.brewing_queue[0].progress = 7
	gs.hydrate(legacy)
	w = gs.workshop
	expect.call(w.home[LAB].queue[0].name == "Aether-Infused Thermal Tonic", "recover old catalyst from serialized duration")
	expect.call(w.cancel(LAB,0) != "", "do not invent refunds for unrecorded legacy costs")
	w.tick(3.0)
	expect.call(w.home[LAB].tray.get("Aether-Infused Thermal Tonic")==1, "finish paid legacy brew once")
	var restored: Dictionary = gs.serialize()
	restored.brewing_queue = legacy.brewing_queue
	gs.hydrate(restored)
	expect.call(gs.workshop.home[LAB].queue.is_empty(),"canonical state wins over obsolete queue")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	w.home[OVEN].tier=4
	w.craft(OVEN,"copper_ingot")
	w.craft(OVEN,"forged_iron_bar")
	w.fuel(OVEN,"Timber Fuel")
	w.tick(5.2)
	expect.call(w.home[OVEN].tray.size()==2,"prestige parallel chambers share heat")
	w.collect(OVEN,"Copper Ingot")
	expect.call(gs.skill_xp.Crafting==20,"partial tray claim only pays XP for claimed product")
	w.collect(OVEN,"Forged Iron Bar")
	expect.call(gs.skill_xp.Crafting==40,"final tray claim pays remaining XP once")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	var rec := {"type":OVEN,"id":50,"pos":[28,0,8]}
	var built: String = w.register_piece(rec)
	gs.citadel_builds.append(rec)
	w.craft(built,"copper_ingot",2)
	w.fuel(built,"Coal Coke")
	w.tick(2.0)
	w.toggle("mk2_salvage",true)
	w.toggle("bandage_roll",false)
	var candidate: Dictionary = JSON.parse_string(JSON.stringify(gs.serialize()))
	expect.call(SaveManager.validate_import_candidate(candidate).ok,"valid reservation imports after JSON round-trip")
	var queue: Array = candidate.workshop.home[built].queue
	queue.append(queue[0].duplicate(true))
	expect.call(not SaveManager.validate_import_candidate(candidate).ok,"duplicate job ID rejected")
	queue.pop_back()
	queue[0].mats.Copper = 1
	expect.call(not SaveManager.validate_import_candidate(candidate).ok,"modified refund ledger rejected")
	gs.hydrate(JSON.parse_string(JSON.stringify(gs.serialize())))
	w = gs.workshop
	expect.call(w.home.has(built) and w.home[built].queue[0].progress==2.5,"stable built ID and exact progress")
	expect.call(w.home[built].fuels[0].seconds==33 and w.home[OVEN].queue.is_empty(),"individual fuel and queue survive reload")
	expect.call(w.pins==["mk2_salvage"] and w.favorites==["bandage_roll"],"pinned and favorite projects survive reload")
	w.remove_piece(built)
	expect.call(not w.access(built) and w.home[OVEN].tray.Copper==4,"collapsed home machine returns reservations to fixed tray")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	gs.stash = {"Iron":2,"Coal":2}
	gs.meals_owned.clear()
	gs.potions_owned.clear()
	gs.gadgets_owned.clear()
	gs.drones_owned.clear()
	gs.unlocked_attachments.clear()
	for n in 78: gs.stash["parcel "+str(n)] = 1
	expect.call(w.craft(OVEN,"forged_iron_bar").ok,"full stash can still reserve inputs")
	w.fuel(OVEN,"Coal Coke")
	gs.stash.Wood=1
	w.tick(10.0)
	expect.call(w.collect(OVEN)!="" and w.home[OVEN].tray.has("Forged Iron Bar"),"full stash leaves output in protected tray")
	gs.stash.erase("parcel 1")
	expect.call(w.collect(OVEN)=="" and w.home[OVEN].tray.is_empty(),"free space and collect once")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	gs.credits=2000
	gs.stash["Steel Alloy Plate"]=2
	gs.stash["Copper Ingot"]=2
	expect.call(w.craft("loom_tailor","vanguard_Chest",2).ok,"fabricate two spare vests")
	expect.call(gs.unlocked_armor.size()==5 and gs.equipped_armor.Chest=="scavenger","two independent pieces, no auto-equip")
	gs.stash["Forged Iron Bar"]=4
	gs.stash["Copper Ingot"]=2
	expect.call(w.craft("workbench","sg_breach",2).ok,"two rifles in one order")
	expect.call(gs.unlocked_weapons.size()==4 and gs.kit.remaining("sg_breach")==0,"unique IDs and no free ammo")
	gs.stash["Rift Greens"]=1
	gs.stash["Sun Cap"]=1
	expect.call(w.craft("campfire","rift_stew").ok and gs.meals_owned["Rift Stew"]==3,"kitchen consumes provisions and routes meal")
	gs.stash["Optical Scope Core"]=1
	expect.call(w.craft("electronics_bench","holo_sight").ok and gs.unlocked_attachments.count("holo_sight")==2,"real loose fitting")
	gs.stash["Reinforced Timber Plank"]=1
	gs.stash["Copper Ingot"]=1
	var cap: int = gs.get_tactical_rig_capacity()
	expect.call(w.craft("loom_tailor","rig_webbing").ok and gs.get_tactical_rig_capacity()==cap+2,"webbing expands rig")
	expect.call(not w.craft("loom_tailor","rig_webbing").ok,"webbing cannot be purchased twice")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	w.craft(OVEN,"copper_ingot")
	w.fuel(OVEN,"Coal Coke")
	SaveManager.simulate_local_write_failure = true
	w.tick(6.0)
	expect.call(w.home[OVEN].tray.get("Copper Ingot")==1 and not SaveManager.last_save_ok,"failed background write keeps live output")
	SaveManager.simulate_local_write_failure = false
	w.tick(10.0)
	var durable: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveManager.SAVE_PATH))
	expect.call(durable.workshop.home[OVEN].tray.get("Copper Ingot")==1 and durable.workshop.home[OVEN].queue.is_empty(),"retry persists completion without replay")
	gs.reset_to_fresh_defaults()
	w=gs.workshop
	gs.stash = {"Copper":2,"Silicon":1}
	gs.meals_owned.clear()
	gs.potions_owned.clear()
	gs.gadgets_owned.clear()
	gs.drones_owned.clear()
	gs.unlocked_attachments.clear()
	for i in 78: gs.stash["crate "+str(i)]=1
	expect.call(w.craft("field_craft","nano_shield_cell").ok and gs.stash["Nano-Shield Cell"]==1,"instant output fits only after spending last Silicon")
	gs.stash={"Copper":3,"Silicon":2}
	for i in 78: gs.stash["crate "+str(i)]=1
	expect.call(not w.craft("field_craft","nano_shield_cell").ok and gs.stash.Copper==3,"instant output rejected without partial debit when both stacks remain")
	gs.reset_to_fresh_defaults()
	w=gs.workshop
	gs.stash={"Copper":100,"Coal":10}
	w.craft(OVEN,"copper_ingot",50)
	for i in 10: w.fuel(OVEN,"Coal Coke")
	w.tick(400)
	var oven: Dictionary = w.home[OVEN]
	expect.call(not w.running(OVEN) and oven.tray["Copper Ingot"]==40 and oven.queue[0].qty==10,"tray limit pauses remaining batches")
	w.collect(OVEN)
	w.tick(100)
	expect.call(oven.queue.is_empty() and oven.tray["Copper Ingot"]>=10,"clearing tray resumes processing")
	gs.reset_to_fresh_defaults()
	w = gs.workshop
	w.home[LAB].tier = 3
	gs.stash.Quartz=1
	expect.call(not w.craft(LAB,"thermal_tonic_quartz").ok and gs.stash.Coal==8,"combined catalyst and base costs")
	gs.stash.Quartz=4
	gs.stash["Aether Shard"]=1
	for suffix in ["","_quartz","_aether"]: expect.call(w.craft(LAB,"thermal_tonic"+suffix).ok,"brew grade "+suffix)
	w.tick(40.0)
	expect.call(w.home[LAB].tray.size()==3 and w.collect(LAB)=="","three separate brew grades")
	gs.hydrate(JSON.parse_string(JSON.stringify(gs.serialize())))
	w=gs.workshop
	for prefix in ["","Concentrated ","Aether-Infused "]:
		expect.call(gs.pack_item_from_home("potions_owned",prefix+"Thermal Tonic",1,"raid_bag").ok,"pack "+prefix+"brew")
	w.toggle("mk2_salvage",true)
	w.craft(OVEN,"copper_ingot")
	w.fuel(OVEN,"Coal Coke")
	w.set_auto(OVEN,true)
	main.load_raid()
	var player = main.current_world.player
	for prefix in ["","Concentrated ","Aether-Infused "]:
		var factor: float = {"":1.0,"Concentrated ":1.35,"Aether-Infused ":1.65}[prefix]
		expect.call(player.drink_potion(prefix+"Thermal Tonic") and is_equal_approx(gs.active_buffs.thermal_resist,45.0*factor),"drink "+prefix+"brew from pack")
	gs.add_item_to_active_storage("Gold",1,true)
	gs.add_item_to_active_storage("Cobalt",2,true)
	expect.call(w.project("mk2_salvage").transit.get("Gold")==1,"carried gold remains at risk")
	expect.call(not w.access(OVEN) and not w.craft("workbench","steel_alloy_plate").ok,"no remote facilities")
	var a: String = w.register_piece({"type":OVEN,"id":21})
	var b: String = w.register_piece({"type":OVEN,"id":22})
	gs.material_pouch.Iron=6
	gs.material_pouch.Coal=2
	gs.safe_pocket.Sulfur=2
	expect.call(not w.craft("field_craft","scrap_ammo_pack").ok,"safe pocket never funds emergency crafting")
	gs.material_pouch.Sulfur=2
	expect.call(w.craft("field_craft","scrap_ammo_pack").ok,"emergency field ammunition")
	var source := "tactical_rig" if gs.tactical_rig.has("Scrap Ammo Pack") else "raid_bag"
	expect.call(gs.unpack_ammo_crate(source,"Scrap Ammo Pack").ok and gs.raid_ammo_reserve.Kinetic==30,"field craft becomes finite usable reserve")
	w.fuel(a,"Coal Coke")
	w.craft(a,"forged_iron_bar")
	w.craft(b,"forged_iron_bar")
	w.tick(10.0)
	expect.call(w.field[a].tray.has("Forged Iron Bar") and w.field[b].queue[0].progress==0,"two independent machines only one fueled")
	var checkpoint: Dictionary = SaveManager.get_durable_save_payload()
	expect.call(checkpoint.workshop.home[OVEN].tray.has("Copper Ingot") and not checkpoint.stash.has("Copper Ingot"),"home auto delivery waits until return")
	expect.call(not checkpoint.material_pouch.has("Gold") and not checkpoint.workshop.home.has(a),"durable checkpoint excludes loot and field orders")
	var previous: Dictionary = w.field.duplicate(true)
	main.get_node("UILayer/DiagnosticsOverlay").run_all_sanity_checks()
	expect.call(is_same(gs.workshop,w) and w.field==previous,"F9 leaves live orders, trays and fuel untouched")
	w.remove_piece(b)
	expect.call(w.lost.size()==1 and not w.access(b) and w.has_contents(a),"destroy just one field queue")
	expect.call(w.collect(a)=="" and gs.raid_bag.has("Forged Iron Bar"),"physical field pickup")
	main.current_world._finish_raid(true)
	expect.call(w.field.is_empty() and gs.stash.has("Gold"),"settlement clears temporary stations and banks loot")
	main._on_debrief_return_citadel()
	expect.call(w.home[OVEN].tray.is_empty() and gs.stash.has("Copper Ingot"),"auto delivery resumes on return")
	gs.stash.Quartz=2
	expect.call(w.parts("mk2_salvage",true).ok,"extracted project ready for refining")
	expect.call(not w.parts("mk2_salvage",true).ok,"no duplicate reservation of pending parts")
	w.tick(25.0)
	expect.call(w.craft("electronics_bench","mk2_salvage").ok,"assemble with actual extracted goods")
	expect.call(gs.pack_item_from_home("drones_owned","mk2_salvage",1,"raid_bag").ok,"pack manufactured drone")
	main.load_raid()
	main.current_world.deploy_collector_drone("mk2_salvage")
	expect.call(main.current_world.drone.runtime_state.get("id")=="mk2_salvage" and gs.get_available_drone_count("mk2_salvage")==0,"deploy the finished drone once")
	main.current_world.request_abandon_raid()
	main._on_debrief_return_citadel()
