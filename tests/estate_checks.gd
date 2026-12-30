extends RefCounted

func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	var b := BuildingEngine.new()
	b.place_piece("solar_panel",Vector3.ZERO)
	b.place_piece("turret",Vector3(4,0,0))
	b.place_piece("shield_gen",Vector3(8,0,0))
	var grid := PowerGridEngine.solve_grid(b.pieces)
	expect.call(grid.get("requested")==35,"grid reports 35W requested even when short")
	b.place_piece("solar_panel",Vector3(200,0,0))
	grid = PowerGridEngine.solve_grid(b.pieces)
	expect.call(grid.powered_count==1,"isolated solar panel cannot power distant devices")
	var duplicate := b.place_piece("turret",Vector3(4,0,0))
	expect.call(duplicate.is_empty(),"reject colocated turrets")
	b.clear()
	b.place_piece("campfire",Vector3.ZERO)
	var roof := b.place_piece("roof",Vector3(4,3.2,0))
	expect.call(roof.is_empty(),"campfire cannot support a floating roof")
	var preview := BlueprintEngine.validate_stamp([{"type":"roof","pos":Vector3(0,10,0)}],{},{"Wood":2},true)
	expect.call(not preview.can_place,"unsupported roof rejected before charging")
	preview = BlueprintEngine.validate_stamp([{"type":"foundation","theme":"Crystal","pos":Vector3.ZERO}],{},{"Wood":2},true)
	expect.call(not preview.can_place,"Crystal blueprint includes material cost")
	for name in ["placement","power","geometry"]:
		load("res://tests/"+name+"_checks.gd").new().run(expect)
	await _estate(main,gs,expect)
	await _operations(main,gs,expect)

func piece(kind: String,at: Vector3,rot:=0,theme:="Timber") -> Dictionary:
	return {"type":kind,"pos":at,"rot":rot,"theme":theme}

func lab(base: Vector3) -> Array:
	return [piece("roof",base+Vector3(0,3.7,0)),piece("foundation",base),
		piece("wall",base+Vector3(0,0.5,-2)),piece("doorway",base+Vector3(0,0.5,2)),
		piece("manual_door",base+Vector3(0,0.5,2)),piece("wall",base+Vector3(-2,0.5,0),90),piece("window",base+Vector3(2,0.5,0),90),
		piece("blast_furnace",base+Vector3(0,0.5,-0.5)),piece("solar_panel",base+Vector3(4,0,0))]

func _estate(main,gs,expect: Callable) -> void:
	var ctl: Construction=main.current_world.construction
	var tree: SceneTree=main.get_tree()
	var base:=Vector3(-28,0,-8)
	for k in Registry.MATERIALS: gs.stash[k]=40
	gs.stash["Reinforced Timber Plank"]=12
	gs.stash["Forged Iron Bar"]=8
	gs.stash["Heavy Shield Battery"]=2
	gs.stash["Copper Ingot"]=4
	gs.credits=4000
	var stock: Dictionary=gs.stash.duplicate()
	var cursor:=ctl.engine._next_id
	var assembly:=lab(base)
	var denied:=ctl.place(assembly+[assembly[0]])
	expect.call(denied!="" and gs.stash==stock and ctl.engine.pieces.is_empty(),"blueprint collision rolls back all materials")
	expect.call(ctl.place([piece("wall",Vector3.ZERO)])!="","protect Core spawn")
	expect.call(ctl.place([piece("wall",Vector3(55,0,0))])!="","locked platform boundary")
	SaveManager.simulate_local_write_failure=true
	var err:=ctl.place(assembly)
	SaveManager.simulate_local_write_failure=false
	expect.call(err.contains("Save failed") and gs.stash==stock and ctl.world.build_nodes.is_empty() and ctl.engine._next_id==cursor,"simulated failed save restores bill, IDs and colliders: "+err)
	var quote:=ctl.propose(assembly)
	expect.call(quote.ok,"complete sheltered laboratory: "+quote.error)
	if not quote.ok: return
	expect.call(ctl.place(assembly)=="" and ctl.engine.pieces.size()==9,"out-of-order full building commits together")
	for k in quote.total_cost: expect.call(gs.stash[k]==stock[k]-quote.total_cost[k],"charged quoted "+k+" once")
	var furnace: int=quote.ids[7]
	var key: String=ctl.world._station_keys[furnace]
	expect.call(gs.workshop.state(key).powered,"placed furnace supplied")
	expect.call(ctl.rooms.rooms[0].enclosed,"closed bay recognized")
	var plan:=ctl.capture("area")
	var code:=BlueprintEngine.encode_share_code(BlueprintEngine.capture_cluster(ctl.engine.pieces,base,"Factory"))
	plan=BlueprintEngine.decode_share_code(code)
	expect.call(plan.pieces.size()==9 and not plan.pieces[7].has("paid"),"capture exports layout without ownership")
	gs.pin_construction(plan)
	expect.call(not gs.estate.plans.is_empty(),"pin a planned base")
	gs.workshop.fuel(key,"Coal Coke")
	gs.workshop.craft(key,"copper_ingot",2)
	gs.workshop.tick(1.0)
	var machine: Dictionary=gs.workshop.state(key).duplicate(true)
	expect.call(not ctl.demolition(quote.ids[1]).ok,"no manual collapse under running station")
	var position:=base+Vector3(-8,0,0)
	var paid: Dictionary=gs.stash.duplicate()
	expect.call(ctl.place([piece("blast_furnace",position)],furnace)=="","relocate running station to valid deck")
	expect.call(gs.workshop.state(key)==machine and paid==gs.stash,"move preserves fuel, progress and materials")
	expect.call(ctl.place([piece("blast_furnace",base+Vector3(4,0,0))],furnace)!="" and ctl.engine.pieces[furnace].pos==position,"blocked move leaves machine intact")
	expect.call(ctl.configure(furnace,"priority",0)=="" and ctl.configure(furnace,"wire_to",quote.ids[8])=="","save priority and cable")
	var bank_id:=ctl.engine._next_id
	expect.call(ctl.place([piece("battery_bank",base+Vector3(4,0,4))])=="","install battery")
	ctl.power_tick(1.0)
	expect.call(ctl.engine.pieces[bank_id].charge>0,"surplus charges battery")
	var locker:=ctl.engine._next_id
	var start_cap: int=gs.get_stash_capacity()
	expect.call(ctl.place([piece("loot_crate_storage",base+Vector3(8,0,4))])=="" and gs.get_stash_capacity()==start_cap+10,"physical locker adds capacity")
	ctl.configure(locker,"group","Ammo")
	ctl.configure(locker,"label","Shells")
	var rack:=ctl.engine._next_id
	var uid: String=gs.kit.issue_weapon("sg_breach","Crafted")
	var other: String=gs.kit.issue_weapon("sg_breach","Crafted")
	expect.call(ctl.place([piece("weapon_rack",base+Vector3(0,0,6))])=="","place rack")
	expect.call(ctl.configure(rack,"display","gun:"+other)=="" and gs.kit.stock("stash").has("gun:"+other),"display references exact spare")
	expect.call(ctl.configure(rack,"display","gun:ar_vanguard")!="","equipped weapon cannot be displayed")
	var encoded:=SaveManager.export_save_json()
	var duplicate_profile: Dictionary=JSON.parse_string(encoded)
	var bad_machine: Dictionary=duplicate_profile.citadel_builds.filter(func(row): return row.id==furnace)[0].duplicate(true)
	bad_machine.type="brewing_lab"
	bad_machine.id=499
	duplicate_profile.citadel_builds.append(bad_machine)
	expect.call(not SaveManager.validate_import_candidate(duplicate_profile).ok,"duplicate installed machine IDs rejected before queue restore")
	var legacy_profile: Dictionary=JSON.parse_string(encoded)
	legacy_profile.erase("workshop")
	legacy_profile.citadel_builds[7].workshop_id=1
	legacy_profile.citadel_builds[8].workshop_id=1
	expect.call(SaveManager.import_save_json(JSON.stringify(legacy_profile)).ok,"legacy profile with duplicate station IDs imports")
	var normalized_ids := {}
	for row in gs.citadel_builds:
		if Registry.BUILD_PIECES.get(row.get("type"),{}).get("station","")!="":
			expect.call(not normalized_ids.has(row.get("workshop_id",0)),"legacy station IDs normalized before save")
			normalized_ids[row.get("workshop_id",0)]=true
	expect.call(SaveManager.load_game(),"normalized legacy profile reloads")
	var profile_b: Dictionary=JSON.parse_string(encoded)
	for row in profile_b.citadel_builds:
		if row.id==rack: row.display="gun:"+uid
	profile_b.unlocked_weapons.erase(other)
	expect.call(SaveManager.import_save_json(JSON.stringify(profile_b)).ok and main.current_world.build_engine.pieces[rack].get("display")=="gun:"+uid,"profile replacement cannot clear another profile's mount")
	expect.call(SaveManager.import_save_json(encoded).ok,"fully developed estate imports")
	ctl=main.current_world.construction
	expect.call(ctl.world._station_keys[furnace]==key and gs.workshop.state(key).queue[0].progress==machine.queue[0].progress,"import retains machine and progress")
	expect.call(ctl.engine.pieces[bank_id].charge>0 and ctl.engine.pieces[furnace].priority==0 and ctl.engine.pieces[furnace].wire_to==quote.ids[8],"import retains battery and circuit settings")
	expect.call(ctl.engine.pieces[locker].group=="Ammo" and ctl.engine.pieces[locker].label=="Shells","locker organization survives restart")
	expect.call(ctl.engine.pieces[rack].display=="gun:"+other and gs.unlocked_weapons.has(uid),"copy on rack survives import")
	gs.equip_weapon_to_slot(other,1)
	expect.call(not ctl.engine.pieces[rack].has("display"),"equipping clears rack")
	var prev:=int(gs.stash.Iron)
	var kit_id:=ctl.engine._next_id
	gs.stash["Tactical Turret Kit"]=1
	var nest: Dictionary=Registry.OUTPOST_PREFABS[1]
	var nest_cost:=BlueprintEngine.action_cost(nest)
	expect.call(nest_cost.get("Tactical Turret Kit")==1 and nest_cost.get("Iron",0)==0 and nest_cost.Copper==4,"kit substitution shown for defense nest")
	gs.pin_construction(nest)
	expect.call(gs.estate.plans[nest.id].mats==nest_cost,"pin reflects kit substitution")
	expect.call(ctl.place([piece("turret",base+Vector3(-4,0,4))])=="","actual kit charge on direct construction")
	expect.call(ctl.dismantle(kit_id)!="" and ctl.engine.pieces.has(kit_id),"first dismantle click previews")
	expect.call(ctl.dismantle(kit_id,true)=="" and gs.stash.Iron==prev and gs.stash.get("Tactical Turret Kit")==1,"only actual kit refunded")
	expect.call(ctl.dismantle(kit_id,true)!="" and gs.stash.get("Tactical Turret Kit")==1,"cannot refund twice")
	expect.call(ctl.expand()!="","raid gate on platform")
	gs.raids_completed=1
	expect.call(ctl.expand()=="" and gs.estate.level==2,"unlock first expansion")
	expect.call(ctl.place([piece("foundation",EstateData.WINGS[0])])=="","build on extended platform")
	main.open_modal("construction")
	await tree.process_frame
	var catalog=main.active_modal
	expect.call(catalog.name=="ConstructionCatalog" and catalog._grid.get_child_count()>0,"construction catalogue populates")
	catalog._filter.text="doorway"
	catalog._restart()
	expect.call(catalog._grid.has_node("doorway"),"search by piece name")
	catalog._select("doorway")
	catalog._assign(1)
	expect.call(gs.estate.slots[1]=="doorway","assign second construction hotkey")
	catalog._place()
	expect.call(ctl.world.player.build_mode and ctl.world.player.selected_build_piece=="doorway","selection activates placement")
	main.open_modal("tactical_map")
	await tree.process_frame
	expect.call(main.active_modal.name=="EstateConsole","home map is the estate console")
	for section in ["Rooms","Grid","Projects","Estate"]: main.active_modal._select(section)
	main.active_modal._choose(furnace)
	main.close_active_modal()
	main.load_raid()
	await tree.process_frame
	ctl=main.current_world.construction
	var at:=Vector3(210,0,221)
	at.y=BiomeKits.get_terrain_height(at.x,at.z)
	var stamp:=BlueprintEngine.compute_rotated_stamp(plan,at,90)
	var bill: Dictionary=BlueprintEngine.compute_blueprint_meta(plan).total_cost
	gs.material_pouch=bill.duplicate()
	var result:=ctl.place(stamp)
	expect.call(result=="" and gs.material_pouch.is_empty(),"reconstruct paid rotated lab in raid: "+result)
	if result=="":
		var field_key: String=ctl.world._station_keys.values()[0]
		expect.call(gs.workshop.field[field_key].powered,"new field stamp syncs furnace before first tick")
		expect.call(gs.workshop.field[field_key].queue.is_empty() and gs.workshop.field[field_key].fuels.is_empty(),"stamp has no paid jobs or fuel")
	var loop:=RaidLoop.new()
	loop.start_extraction("Powered",false,4.0,at)
	loop.step(1,at,true)
	loop.step(6,at,false)
	expect.call(loop.extract_progress==1 and loop.elapsed==7,"power loss pauses only extraction")
	expect.call(loop.step(3,at,true).extracted_now,"restored transit resumes hold")
	main.current_world.request_abandon_raid()
	main._on_debrief_return_citadel()

func _press(tree: SceneTree,code: Key) -> void:
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=code
		key.pressed=down
		Input.parse_input_event(key)
		await tree.process_frame

func _operations(main,gs,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	var tree: SceneTree=main.get_tree()
	await tree.process_frame
	var w=main.current_world
	var ctl: Construction=w.construction
	await _press(tree,KEY_B)
	expect.call(main.active_modal==main.modals.ConstructionCatalog,"physical B opens catalogue from visible home cursor")
	main.close_active_modal()
	var held: String=gs.get_active_weapon_id()
	await _press(tree,KEY_2)
	expect.call(w.player.selected_build_piece=="wall" and gs.get_active_weapon_id()==held,"build slots do not select weapons")
	await _press(tree,KEY_R)
	expect.call(w.player.build_rot_deg==90 and w.player.reload_timer<=0,"rotate instead of reload")
	await _press(tree,KEY_ESCAPE)
	expect.call(not w.player.build_mode and main.active_modal==null,"escape exits construction instead of opening hub")
	main.close_active_modal()
	w.player.build_mode=false
	for k in Registry.MATERIALS: gs.stash[k]=40
	gs.stash["Silicon Wafer"]=3
	gs.stash["Heavy Shield Battery"]=2
	gs.stash["Copper Ingot"]=5
	var base:=Vector3(12,0,28)
	var room:=lab(base).slice(0,7)
	room.append_array([piece("battery_bank",base+Vector3(0,0.5,-1)),piece("power_monitor",base+Vector3(-1.25,0.5,0.5)),piece("power_relay",base+Vector3(1.25,0.5,0.5)),piece("solar_panel",base+Vector3(4,0,0))])
	var err:=ctl.place(room)
	expect.call(err=="" and ctl.rooms.power,"power room recognized after construction: "+err)
	var site:=Vector3(-28,0,12)
	gs.stash.Wood=75
	var armory:=lab(site).slice(0,7)
	armory.append_array([piece("weapon_rack",site+Vector3(0,0.5,-1.4)),piece("armor_stand",site+Vector3(-1.1,0.5,0)),piece("anvil_reforger",site+Vector3(0.85,0.5,-0.25))])
	err=ctl.place(armory)
	expect.call(err=="" and gs.estate_rooms.armory,"armory recognized after construction: "+err)
	gs.armor_durability.Chest=50.0
	expect.call(gs.get_armor_repair_cost()==54,"single 10 percent armory discount")
	var bay:=Vector3(28,0,-16)
	var workshop:=lab(bay).slice(0,7)
	workshop.remove_at(6)
	workshop.append_array([piece("foundation",bay+Vector3(4,0,0)),piece("roof",bay+Vector3(4,3.7,0)),piece("wall",bay+Vector3(4,0.5,-2)),piece("wall",bay+Vector3(4,0.5,2)),piece("window",bay+Vector3(6,0.5,0),90),piece("workbench",bay+Vector3(0,0.5,-1)),piece("blast_furnace",bay+Vector3(4,0.5,-0.7)),piece("loot_crate_storage",bay+Vector3(2,0.5,1.2)),piece("solar_panel",bay+Vector3(-4,0,0))])
	var first:=ctl.engine._next_id
	err=ctl.place(workshop)
	expect.call(err=="" and ctl.rooms.members.get(first,{}).get("name")=="Industrial workshop","two-bay industrial room: "+err)
	if err=="":
		var key: String=w._station_keys[first+12]
		expect.call(gs.workshop.state(key).industrial and gs.workshop.state(key).powered,"industrial acceleration is bound to actual machine")
		ctl.dismantle(first)
		ctl.dismantle(first,true)
		expect.call(not gs.workshop.state(key).industrial,"removing roof clears benefit immediately")
		w.player.global_position=bay+Vector3(0,0.52,0)
		w.player.pitch=0.32
		w.player.head.rotation.x=0.32
		w.player.build_rot_deg=0
		await tree.physics_frame
		w.stamp_blueprint({"pieces":[{"type":"roof","offset":[0,0,0]}]})
		var socket: Vector3=ctl.point()
		expect.call(is_equal_approx(socket.y,3.7),"single roof ghost uses wall sockets: "+str(socket))
		w._cancel_ghost_stamp()
	# Exercise the actual CharacterBody capsule against the generated staircase.
	var stairs:=Vector3(-20,0,-24)
	err=ctl.place([piece("stairs",stairs),piece("floor",stairs+Vector3(0,2.95,-4))])
	expect.call(err=="","stairs accept elevated landing: "+err)
	w.player.global_position=stairs+Vector3(0,0.03,3)
	w.player.velocity=Vector3.ZERO
	w.player.rotation.y=0
	Input.action_press("move_forward")
	for i in 75:
		await tree.physics_frame
		if w.player.global_position.z<=stairs.z-3.2: break
	Input.action_release("move_forward")
	expect.call(w.player.global_position.y>3.1 and w.player.global_position.z<stairs.z-2.2,"walk upstairs onto real second floor: "+str(w.player.global_position))
	w.player.global_position=base+Vector3(0,0.56,0.9)
	w.player.velocity=Vector3.ZERO
	expect.call(ctl.toggle_door({"piece_id":5}),"manual door opens")
	for i in 3: await tree.physics_frame
	Input.action_press("move_back")
	for i in 36: await tree.physics_frame
	Input.action_release("move_back")
	expect.call(w.player.global_position.z>base.z+2.6,"walk out of doorway")
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	main.load_raid()
	await tree.process_frame
	w=main.current_world
	ctl=w.construction
	var dest:={"pos":Vector3(180,0,133),"breaker_flipped":false}
	var pos: Vector3=dest.pos+Vector3.RIGHT*8
	pos.y=BiomeKits.get_terrain_height(pos.x,pos.z)
	gs.material_pouch={"Silicon":4,"Copper":4}
	expect.call(not ctl.can_extract(dest),"powered exit requires real supply")
	err=ctl.place([piece("solar_panel",pos)])
	expect.call(err=="" and ctl.can_extract(dest),"nearby supply can feed transit: "+err)
	ctl.transit=dest
	ctl._solve(0,true)
	expect.call(w.power_grid_state.total_draw==20,"extraction holds a real 20W load")
	ctl.configure(1,"enabled",false)
	expect.call(ctl.outage and not ctl.can_extract(dest),"lost generator pauses active transit")
	dest.breaker_flipped=true
	ctl.power_tick(0.3)
	expect.call(not ctl.outage and ctl.can_extract(dest),"breaker alternative restores transit")
	ctl.dismantle(1)
	expect.call(ctl.dismantle(1,true)=="" and gs.material_pouch=={"Silicon":3,"Copper":3},"field refund is half paid amount")
	expect.call(gs.raid_fir_items.is_empty(),"no fabricated provenance on returns")
	w.request_abandon_raid()
	main._on_debrief_return_citadel()
