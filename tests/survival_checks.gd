extends RefCounted

func run(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	var shop=gs.workshop
	for id in ["field_medkit","nano_shield_cell","bandage_roll","field_splint"]:
		expect.call(shop.craft("field_craft",id).ok,"fresh recipe "+id)
	expect.call(gs.stash.Wood==9 and gs.stash.Iron==9 and gs.stash.Copper==6 and gs.stash.Silicon==3 and gs.stash.Coal==7,"survival bill")
	expect.call(gs.pack_item_from_home("stash","Field Splint",1,"tactical_rig").ok,"pack splint")
	main.load_raid()
	await main.get_tree().process_frame
	var w=main.current_world
	var p=w.player
	var base: Dictionary=gs.tactical_rig.duplicate()
	var events=[]
	var cb:=func(h,s): events.append([h,s])
	EventBus.player_healed.connect(cb)
	p.health=p.max_health-1
	p.use_quick_heal()
	expect.call(not p.med_channel_active,"avoid automatic waste")
	p.cancel_med_channel(true)
	p.use_bound_item("4")
	p._complete_med_channel()
	expect.call(events==[[1.0,0.0]],"report actual capped healing")
	gs.tactical_rig=base.duplicate()
	p.shield-=10
	p.use_bound_item("5")
	p.shield=p.max_shield
	p._complete_med_channel()
	expect.call(gs.tactical_rig==base and gs.skill_xp.Survival==18,"full shield keeps cell, no xp")
	gs.tactical_rig=base.duplicate()
	p.health=50
	p.use_quick_heal()
	p.med_channel_spec.run_id+=1
	p._complete_med_channel()
	expect.call(p.health==50 and gs.tactical_rig==base,"wrong run cannot heal")
	gs.tactical_rig=base.duplicate()
	p.health=0.01
	p.is_bleeding=true
	p.use_quick_heal()
	p.med_channel_timer=0.01
	p._physics_process(0.02)
	expect.call(p.health==0 and base==gs.tactical_rig,"lethal bleed precedes completion")
	gs.tactical_rig=base.duplicate()
	p.health=4
	p.is_bleeding=true
	p.is_fractured=true
	p.use_quick_heal()
	expect.call(p.med_channel_spec.get("id")=="Bandage Roll","choose survivable trauma control")
	p.cancel_med_channel(true)
	p.health=100
	p.use_bound_item("4")
	expect.call(not gs.transfer_raid_item("tactical_rig","raid_bag","Field Medkit",1).ok,"reserve pending supply")
	p.cancel_med_channel(true)
	gs.raid_bag.clear()
	gs.tactical_rig=base.duplicate()
	p.use_bound_item("6")
	p._complete_med_channel()
	expect.call(p.health==135 and p.is_fractured and not p.is_bleeding,"partial trauma control")
	var injured=w.route_preview("Powered")
	p.use_carried_item("tactical_rig","Field Splint")
	p._complete_med_channel()
	expect.call(p.health==135 and not p.is_fractured,"splint clears fracture only")
	p.is_fractured=false
	expect.call(is_equal_approx(injured.travel*0.78,w.route_preview("Powered").travel),"map prices fracture")
	gs.raid_bag["Thermal Tonic"]=1
	gs.tactical_rig["Thermal Tonic"]=1
	p.use_carried_item("raid_bag","Thermal Tonic")
	expect.call(not gs.raid_bag.has("Thermal Tonic") and gs.tactical_rig.has("Thermal Tonic"),"selected potion source")
	gs.tactical_rig["Thermal Tonic"]=1
	var xp=gs.skill_xp.Survival
	p.use_carried_item("tactical_rig","Thermal Tonic")
	expect.call(gs.tactical_rig.has("Thermal Tonic") and gs.skill_xp.Survival==xp,"no useless refresh")
	for pair in [[20.79,"LIGHT"],[20.80,"LOADED"],[27.2,"LOADED"],[27.21,"HEAVY"],[32,"HEAVY"],[32.01,"OVERWEIGHT"]]:
		expect.call(InventoryEngine.compute_carry_weight({},{},{},32,{},pair[0]).state==pair[1],"weight "+str(pair))
	p.stamina=4
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for n in 30: p._physics_process(1.0/60)
	expect.call(p.stamina==0,"sprint lock")
	expect.call(p.exhausted,"exhaustion state is explicit")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	for n in 150: p._physics_process(1.0/60)
	expect.call(p.stamina>=25 and not p.exhausted,"exhaustion recovers at a stable threshold")
	EventBus.player_healed.disconnect(cb)
	w._finish_raid(true)
	main._on_debrief_return_citadel()
	SaveManager.load_game()
	expect.call(gs.stash.get("Field Splint",0)==0 and gs.stash["Bandage Roll"]==7,"unused returned once")
	gs.reset_to_fresh_defaults()
