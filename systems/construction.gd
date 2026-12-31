class_name Construction
extends Node
## The single construction transaction boundary for permanent and field worlds.
## Only committed records may create collision bodies, pay XP or publish events.

const Effects = preload("res://scenes/station_effects.gd")
const Views = preload("res://scenes/estate_views.gd")
var world
var engine: BuildingEngine
var field := false
var overlay := "Off"
var preview_info := ""
var moving := 0
var index := 0
var rooms := {}
var waypoint := {}
var visuals
var transit := {}
var outage := false
var _energy_time := 0.0
var _save_time := 0.0
var _home_grid := {}
var _home_rooms := {}
var _last_key := ""
var _last_time := 0.0
var _pending := {}
var _suspended := false

func setup(node, raid: bool) -> void:
	world=node
	field=raid
	engine=world.build_engine
	world.add_child(self)
	visuals=Views.new()
	add_child(visuals)
	visuals.setup(self)
	if field:
		for row in GameState.citadel_builds:
			if not row.has("id"): continue
			var r: Dictionary=row.duplicate(true)
			r.pos=Vector3(row.pos[0],row.pos[1],row.pos[2])
			_home_grid[int(row.id)]=r
		_home_rooms=EstateRooms.analyze(_home_grid)
	else:
		EstateData.deserialize(GameState.citadel_builds,engine)
		for r in engine.pieces.values(): GameState.workshop.register_piece(r)
		GameState.citadel_builds=EstateData.serialize_pieces(engine.pieces)
		visuals.build_wings()
		EventBus.inventory_changed.connect(_on_stock)
	_rebuild({})

func _live() -> bool:
	if not is_inside_tree() or world.is_queued_for_deletion(): return false
	if field: return GameState.session.is_run_current(world._run_id) and GameState.session.can_use_field_items()
	return GameState.session.can_edit_home()

func _on_stock() -> void:
	_last_key=""
	if field or not _live(): return
	var taken := {}
	for id in engine.pieces:
		var r: Dictionary=engine.pieces[id]
		if not r.has("display"): continue
		if taken.has(r.display) or r.display not in EstateData.display_choices(r.type):
			var original: String=r.display
			r.erase("display")
			for row in GameState.citadel_builds:
				if row.get("id")==id and row.get("display")==original: row.erase("display")
			_redraw(id)
		else: taken[r.display]=true

func _redraw(id: int) -> void:
	var r: Dictionary=engine.pieces[id]
	if world.build_nodes.has(id):
		var old: Node=world.build_nodes[id]
		world.build_container.remove_child(old)
		old.queue_free()
	var n := ArchitecturalKit.build_piece_node(r)
	world.build_container.add_child(n)
	world.build_nodes[id]=n
	var key := GameState.workshop.register_piece(r)
	if not key.is_empty():
		world._station_keys[id]=key
		Effects.new().setup(n,key,Vector3.UP*float(Registry.BUILD_PIECES[r.type].size.y)*0.5)
	visuals.decorate(n,r)

func _rebuild(prior: Dictionary) -> void:
	for id in world.build_nodes.keys():
		if not engine.pieces.has(id): world._remove_build_node(id)
	for rec in engine.pieces.values():
		if not rec.has("workshop_id"): GameState.workshop.register_piece(rec)
	rooms=EstateRooms.analyze(engine.pieces)
	_solve(0,true)
	for id in engine.pieces:
		var p: Dictionary=engine.pieces[id]
		var was: Dictionary=prior.get(id,{})
		if was.is_empty() or not world.build_nodes.has(id) or _model_changed(was,p): _redraw(id)
	if not field: _on_stock()
	_last_key=""
	visuals.overlay()

func _model_changed(before: Dictionary,after: Dictionary) -> bool:
	for k in ["pos","rot","theme","powered","display","label"]:
		if before.get(k)!=after.get(k): return true
	return false

func _network(pieces: Dictionary,delta: float,load_at: Dictionary) -> Dictionary:
	if not load_at.is_empty() and not load_at.get("breaker_flipped",false):
		pieces[-100]={"id":-100,"type":"grid_load","pos":load_at.pos,"priority":0,"enabled":true}
	var grid:=PowerGridEngine.solve_grid(pieces,delta)
	grid.transit=pieces.get(-100,{}).get("powered",true)
	pieces.erase(-100)
	return grid

func can_extract(entry: Dictionary) -> bool:
	if entry.get("breaker_flipped",false): return true
	return _network(engine.pieces.duplicate(true),0,entry).transit

func _solve(dt: float, topology := false) -> void:
	if field and topology and world.has_method("invalidate_routes"): world.invalidate_routes()
	var before := {}
	if not topology:
		for id in engine.pieces: before[id]=engine.pieces[id].get("powered",false)
	var grid := _network(engine.pieces,dt,transit)
	world.power_grid_state=grid
	EstateRooms.apply(engine.pieces,rooms,field)
	if topology:
		PowerKit.rebuild_conduits(world.conduit_container,grid.links)
		world.zipline_links = PowerKit.rebuild_ziplines(world.zipline_container,engine.pieces)
	else:
		for id in before:
			if before[id]!=engine.pieces[id].get("powered",false): _redraw(id)
	world.conduit_container.visible=overlay=="Power"
	EventBus.power_grid_updated.emit(grid.total_gen,grid.total_draw,grid.powered_count)
	if not transit.is_empty() and outage==bool(grid.transit):
		outage=not grid.transit
		_message("Transit paused • restore 20 W or flip the breaker" if outage else "Transit restored • countdown resumed",outage)

func power_tick(delta: float) -> void:
	if not _live(): return
	_energy_time+=delta
	_save_time+=delta
	if _energy_time<0.2: return
	var dt:=_energy_time
	_energy_time=0
	var charging := float(world.power_grid_state.get("capacity",0))>0
	if charging or not transit.is_empty(): _solve(dt)
	var bank := _home_grid if field else engine.pieces
	if field and not _home_grid.is_empty():
		var g:=PowerGridEngine.solve_grid(_home_grid,dt)
		charging=float(g.capacity)>0
		EstateRooms.apply(_home_grid,_home_rooms,false)
	if charging:
		for r in GameState.citadel_builds:
			if bank.has(r.get("id")) and bank[r.id].has("charge"): r.charge=bank[r.id].charge
		if _save_time>=10:
			_save_time=0
			if not SaveManager.save_game(): _message("Battery state not saved • retrying",true)

func _message(text: String, bad := false) -> void:
	EventBus.notification_pushed.emit(text,"#fda4af" if bad else "#67e8f9")

func _site_error(entry: Dictionary) -> String:
	var pos: Vector3=entry.pos
	var spec: Dictionary=Registry.BUILD_PIECES[entry.type]
	var size: Vector3=spec.size
	if int(entry.get("rot",0))%180!=0: size=Vector3(size.z,size.y,size.x)
	if field:
		if spec.cat in ["Decor","Storage"] and entry.type not in ["wall_light","ceiling_light"]: return "Citadel furnishing • build at home"
		if maxf(absf(pos.x)+size.x*0.5,absf(pos.z)+size.z*0.5)>Registry.MAP_HALF: return "Outside raid boundary"
	else:
		for x in [-0.5,0.5]:
			for z in [-0.5,0.5]:
				if not EstateData.inside(pos+Vector3(size.x*x,0,size.z*z),GameState.estate.level): return "Beyond the deck • expand your estate [M]"
		if Vector2(pos.x,pos.z).length()<10 or Vector2(pos.x,pos.z+24).length()<7: return "Keep the sanctuary and portal clear"
		if absf(pos.x)<3 and pos.z<0 and pos.z>-32: return "Keep the deployment route clear"
		if pos.y< -0.01 or pos.y>35: return "Outside estate height limits"
	var actors := [world.player.global_position]
	if is_instance_valid(world.companion): actors.append(world.companion.global_position)
	for v in world.contraptions:
		if is_instance_valid(v): actors.append(v.global_position)
	for actor: Vector3 in actors:
		var d := actor-pos
		if absf(d.x)<size.x*0.5+0.42 and absf(d.z)<size.z*0.5+0.42 and d.y<size.y+0.05 and d.y> -2: return "Player, companion or vehicle in the way"
	for it in world.interactables:
		if it.get("kind") not in ["station","portal","npc","vault","extract","extract_breaker","fish_spot"]: continue
		var d: Vector3=it.pos-pos
		if absf(d.x)<size.x*0.5+1.3 and absf(d.z)<size.z*0.5+1.3 and absf(d.y)<size.y+2: return "Access to a facility must stay clear"
	return ""

func _clearance(graph: Dictionary, changed: Array) -> String:
	for id in graph:
		var r: Dictionary=graph[id]
		var door: bool = r.type in ["doorway","manual_door","blast_door"]
		if not door and r.type not in WorkshopCatalog.STATIONS: continue
		var front:=Vector3.BACK.rotated(Vector3.UP,deg_to_rad(float(r.rot)))
		var depth: float=Registry.BUILD_PIECES[r.type].size.z*0.5
		for sign_dir in ([-1,1] if door else [1]):
			var probe: Vector3=r.pos+front*(depth+0.52)*sign_dir
			for other in graph:
				if other==id or id not in changed and other not in changed: continue
				var b: Dictionary=graph[other]
				if b.type in ["rug","steps","stairs","ramp","foundation","floor","quarter_floor","triangle_foundation","catwalk"]: continue
				var size: Vector3=Registry.BUILD_PIECES[b.type].size
				var d: Vector3=(probe-b.pos).rotated(Vector3.UP,-deg_to_rad(float(b.rot)))
				if d.y>-1.75 and d.y<size.y-0.08 and absf(d.x)<size.x*0.5+0.27 and absf(d.z)<size.z*0.5+0.27:
					return "Keep the %s entrance clear" % Registry.BUILD_PIECES[r.type].name
	return ""

func _fail(text: String) -> Dictionary:
	return {"ok":false,"error":text,"can_place":false,"reason":text,"total_cost":{},"missing_mats":{}}

func propose(entries: Array, move_id:=0) -> Dictionary:
	if not _live(): return _fail("Construction unavailable")
	if entries.is_empty() or entries.size()>128: return _fail("Choose a valid design (1–128 pieces)")
	var scratch:=BuildingEngine.new()
	scratch.pieces=engine.pieces.duplicate()
	scratch._next_id=engine._next_id
	var moved: Dictionary=engine.pieces.get(move_id,{})
	if move_id!=0:
		if field or moved.is_empty() or entries.size()!=1 or moved.type!=entries[0].type: return _fail("Relocation requires a Citadel piece")
		scratch.pieces.erase(move_id)
	var clean:=[]
	for raw in entries:
		if not raw is Dictionary or not Registry.BUILD_PIECES.has(raw.get("type")) or not raw.get("pos") is Vector3: return _fail("Invalid part")
		var row: Dictionary=raw.duplicate()
		row.erase("id")
		if move_id:
			row.id=move_id
			row.theme=moved.theme
		var reason:=_site_error(row)
		if not reason.is_empty(): return _fail(reason)
		var gy := BiomeKits.get_terrain_height(row.pos.x,row.pos.z) if field else 0.0
		var gap: float=row.pos.y-gy
		if gap< -0.32: return _fail("Buried in terrain • choose flatter ground")
		row.grounded=absf(gap)<(0.33 if field else 0.01)
		clean.append(row)
	var staged:=scratch.stage(clean)
	if not staged.ok: return _fail(staged.error)
	var error:=_clearance(staged.pieces,staged.ids)
	if not error.is_empty(): return _fail(error)
	var cost: Dictionary={}
	for id in staged.ids:
		var r: Dictionary=staged.pieces[id]
		if move_id:
			for k in EstateData.SAVED:
				if k not in ["pos","rot","legacy_anchor"] and moved.has(k): r[k]=moved[k]
			continue
		var bill:=BlueprintEngine.available_bill(r,cost)
		for k in bill: WorkshopJobs.add(cost,k,bill[k])
		r.paid=bill
		if field: world._apply_engineering_hp_bonus(r)
	var check:=GameState.plan_material_consumption(cost)
	if not check.ok:
		var denied:=_fail("Missing "+UiTheme.format_mats(check.missing))
		denied.total_cost=cost
		denied.missing_mats=check.missing
		return denied
	staged.total_cost=cost
	staged.missing_mats={}
	staged.reason=""
	staged.can_place=true
	staged.grid=_network(staged.pieces,0,transit)
	return staged

func place(entries: Array,move_id:=0) -> String:
	var staged:=propose(entries,move_id)
	if not staged.ok: return staged.error
	var error:=_commit(staged.pieces,staged.next_id,staged.total_cost)
	if error!="": return error
	if not move_id:
		if field:
			GameState.raid_builds_placed+=staged.ids.size()
			GameState.add_xp(22*staged.ids.size(),"Engineering")
			GameState.record_contract_event("builds",staged.ids.size(),world._run_id)
		for id in staged.ids:
			var rec: Dictionary=engine.pieces[id]
			EventBus.build_placed.emit(id,rec.type,Vector3i(rec.pos))
	AudioManager.play_sfx("build_snap" if entries.size()==1 else "blueprint_stamp")
	return ""

func _commit(graph: Dictionary,cursor: int,cost: Dictionary,refund := {}) -> String:
	if not _live(): return "No active building site."
	var before := GameState.serialize() if not field else {}
	var prior:=engine.pieces
	var bags := {}
	if field:
		for place_id in ["material_pouch","raid_bag"]: bags[place_id]=GameState.get_compartment_dict(place_id).duplicate()
		for item in refund:
			var remaining:=int(refund[item])
			for dest in ["material_pouch","raid_bag"]:
				if dest=="material_pouch" and not GameState.is_raw_material(item): continue
				var qty:=remaining
				while qty>0:
					WorkshopJobs.add(bags[dest],item,qty)
					if GameState.kit.can_fit(dest,bags[dest]):
						remaining-=qty
						break
					WorkshopJobs.add(bags[dest],item,-qty)
					qty-=1
			if remaining>0: return "Make room for the recovered materials."
	if not GameState.consume_materials(cost,"field_build" if field else "home_build",false): return "Materials changed • review cost"
	if field and not refund.is_empty():
		GameState.material_pouch=bags.material_pouch
		GameState.raid_bag=bags.raid_bag
	if not field:
		for k in refund: WorkshopJobs.add(GameState.stash,k,refund[k])
		for id in prior:
			if not graph.has(id) and world._station_keys.has(id): GameState.workshop.remove_piece(world._station_keys[id])
		PowerGridEngine.solve_grid(graph)
		for r in graph.values(): GameState.workshop.sync_piece(r)
		GameState.citadel_builds=EstateData.serialize_pieces(graph)
		GameState.estate.next_id=cursor
		if graph.size()<prior.size() and not GameState.kit.can_fit("stash",GameState.kit.stock("stash")):
			GameState.hydrate(before)
			EstateRooms.apply(prior,rooms,false)
			return "Clear stash space before recovering these materials."
		if not SaveManager.save_game():
			GameState.hydrate(before)
			EstateRooms.apply(prior,rooms,false)
			return "Save failed • previous layout and inventory restored."
	engine.pieces=graph
	engine._next_id=cursor
	_rebuild(prior)
	EventBus.inventory_changed.emit()
	return ""

func configure(pid: int,property: String,value: Variant) -> String:
	if not _live() or not engine.pieces.has(pid): return "Piece is unavailable."
	var graph:=engine.pieces.duplicate(true)
	var r: Dictionary=graph[pid]
	match property:
		"label": value=str(value).strip_edges().left(32)
		"priority": value=clampi(int(value),0,3)
		"enabled","manual_open": value=bool(value)
		"group":
			if not value in EstateData.GROUPS: return "Unknown category."
		"wire_to":
			if value not in [-1,-2]:
				if not graph.has(value) or pid==value: return "Select another power source."
				var parent: Dictionary=graph[value]
				var spec: Dictionary=Registry.BUILD_PIECES[parent.type]
				if not (spec.has("power_gen") or spec.has("is_relay") or spec.has("capacity")): return "Connect to a source, battery or distribution device."
				var radius := Registry.RELAY_LINK_RADIUS if spec.has("is_relay") else Registry.GENERATOR_LINK_RADIUS
				if parent.pos.distance_to(r.pos)>radius: return "Beyond %.0f m • add a relay" % radius
				var cursor:=int(value)
				var seen:={pid:true}
				while graph.has(cursor):
					if seen.has(cursor): return "This link would form a loop."
					seen[cursor]=true
					cursor=int(graph[cursor].get("wire_to",-1))
		"display":
			if field or not EstateData.DISPLAY.has(r.type): return "Displays require the estate."
			if value!="" and not value in EstateData.display_choices(r.type): return "Store that copy first."
			for p in graph.values():
				if p.get("display")==value: p.erase("display")
		_: return "Unsupported change."
	if property=="display" and value=="": r.erase(property)
	else: r[property]=value
	return _commit(graph,engine._next_id,{})

func expand() -> String:
	if field or not _live() or GameState.estate.level>=5: return "No further expansion available."
	var spec: Dictionary=EstateData.LEVELS[GameState.estate.level]
	if GameState.raids_completed<spec.raids: return "Complete %d successful raids first." % spec.raids
	if GameState.credits<spec.cost: return "Need %d credits." % spec.cost
	var before:=GameState.serialize()
	if not GameState.consume_materials(spec.mats,"home_upgrade",false): return "Missing estate materials."
	GameState.credits-=spec.cost
	GameState.estate.level+=1
	if not SaveManager.save_game():
		GameState.hydrate(before)
		EstateRooms.apply(engine.pieces,rooms,false)
		return "Expansion rolled back • could not save."
	visuals.build_wings()
	EventBus.inventory_changed.emit()
	return ""

func upgrade(id: int) -> String:
	if not engine.pieces.has(id): return "Select a piece first."
	var scratch:=BuildingEngine.new()
	scratch.pieces=engine.pieces.duplicate(true)
	var r: Dictionary=scratch.pieces[id]
	var bill: Dictionary={}
	if r.hp<r.max_hp-0.5:
		if field: bill={"Iron":1}
		r.hp=r.max_hp
	else:
		if Registry.BUILD_PIECES[r.type].cat not in ["Structure","Access"]: return "Upgrade equipment at its station."
		var next:=Registry.get_next_build_theme(r.theme)
		if next.is_empty(): return "Already at maximum tier."
		bill=next.mats
		scratch.upgrade_piece(id)
		if not r.has("paid"): r.paid={}
		for k in bill: WorkshopJobs.add(r.paid,k,bill[k])
		if field: world._apply_engineering_hp_bonus(r)
	var error:=_commit(scratch.pieces,engine._next_id,bill)
	if error=="":
		AudioManager.play_sfx("build_upgrade")
		EventBus.build_upgraded.emit(id,r.theme)
	return error

func demolition(id: int) -> Dictionary:
	if not engine.pieces.has(id): return _fail("Select a piece first.")
	var scratch:=BuildingEngine.new()
	scratch.pieces=engine.pieces.duplicate(true)
	var affected:=scratch.dismantle_piece(id)
	affected.push_front(id)
	var recovered:={}
	var labels:=[]
	for pid in affected:
		var r: Dictionary=engine.pieces[pid]
		labels.append(Registry.BUILD_PIECES[r.type].name)
		if world._station_keys.has(pid) and GameState.workshop.has_contents(world._station_keys[pid]): return _fail("Empty the %s queue and tray before removing its supports." % labels.back())
		var paid:=EstateData.refund(r,field)
		for k in paid: WorkshopJobs.add(recovered,k,paid[k])
	var grid:=_network(scratch.pieces,0,transit)
	var offline:=0
	for pid in scratch.pieces:
		if engine.pieces[pid].get("powered",false) and not scratch.pieces[pid].get("powered",false): offline+=1
	return {"ok":true,"pieces":scratch.pieces,"affected":affected,"refund":recovered,"error":"",
		"summary":"Remove %d: %s. %d lose power. Recover %s%s" % [affected.size(),", ".join(labels.slice(0,4)),offline,UiTheme.format_mats(recovered)," • transit offline" if not grid.transit else ""]}

func dismantle(id: int,confirm := false) -> String:
	var result:=demolition(id)
	if not result.ok: return result.error
	if not confirm or _pending.get("id")!=id or _pending.get("affected")!=result.affected or _pending.get("refund")!=result.refund:
		_pending=result
		_pending.id=id
		visuals.overlay(result.affected)
		return result.summary+" • confirm again"
	_pending={}
	var error:=_commit(result.pieces,engine._next_id,{},result.refund)
	if error=="": AudioManager.play_sfx("build_dismantle")
	return error

func inspect(pid:=0) -> void:
	if not _live(): return
	if pid==0: pid=aim().id
	EventBus.station_opened.emit("estate@%d" % pid)

func interactive(p: Dictionary) -> bool:
	if p.type in ["blast_door","manual_door"]: return not p.get("powered",false)
	return p.type in EstateData.DISPLAY or p.type in ["desk","cabinet","shelf","holo_sign","planter"] or Registry.BUILD_PIECES[p.type].cat=="Power" or p.type in ["rift_generator","solar_panel","power_relay"]

func toggle_door(target: Dictionary) -> bool:
	var id:=int(target.get("piece_id",0))
	var p: Dictionary=engine.pieces.get(id,{})
	if p.get("type") not in ["manual_door","blast_door"]: return false
	p.manual_open=not p.get("manual_open",false)
	return true

func input(event: InputEvent) -> bool:
	var player=world.player
	if event.is_action_pressed("build_mode"):
		cancel()
		player.build_mode=not player.build_mode
		player.is_ads=false
		if player.build_mode: EventBus.station_opened.emit("construction")
		else: set_overlay("Off")
		return true
	if not player.build_mode and not world._ghost_active: return false
	if event.is_action_pressed("ads") or event.is_action_pressed("ui_cancel"):
		if not world._ghost_active and not moving and player.build_tool=="place":
			player.build_mode=false
			set_overlay("Off")
		cancel()
		return true
	if event.is_action_pressed("reload"):
		if world._ghost_active: world._ghost_rot_deg=(world._ghost_rot_deg+90)%360
		else: player.build_rot_deg=(player.build_rot_deg+90)%360
		index=0
		return true
	if event.is_action_pressed("fire"):
		player._placement_input_held=true
		action(player.build_tool,point(),player.build_rot_deg)
		return true
	if event.is_action_pressed("weapon_next") or event.is_action_pressed("weapon_prev"):
		index+=1 if event.is_action_pressed("weapon_next") else -1
		return true
	if event.is_action_pressed("interact"):
		inspect()
		return true
	if event.is_action_pressed("ability_ultimate"):
		cancel()
		EventBus.station_opened.emit("construction")
		return true
	if event.is_action_pressed("build_upgrade") or event is InputEventKey and event.pressed and event.keycode==KEY_X:
		cancel()
		player.build_mode=true
		player.build_tool="upgrade" if event.is_action_pressed("build_upgrade") else "dismantle"
		return true
	for i in 9:
		if event.is_action_pressed("hotbar_%d" % (i+1)):
			if i<6:
				cancel()
				player.build_mode=true
				player.selected_build_piece=GameState.estate.slots[i]
			return true
	return event.is_action_pressed("ability_move") or event.is_action_pressed("ability_tactical") or event.is_action_pressed("ability_utility") or event.is_action_pressed("quick_heal")

func capture(mode: String) -> Dictionary:
	var a:=aim()
	var id:=int(a.id)
	if not engine.pieces.has(id): id=world._find_nearest_build(a.pos)
	if not engine.pieces.has(id) and mode!="area": return {}
	var subset: Dictionary={}
	var anchor: Vector3=world.player.global_position
	if engine.pieces.has(id): anchor=engine.pieces[id].pos
	match mode:
		"single": subset[id]=engine.pieces[id]
		"room":
			for part in rooms.members.get(id,{}).get("ids",[]): subset[part]=engine.pieces[part]
		"area":
			for p in engine.pieces.values():
				var diff: Vector3=(p.pos-anchor).abs()
				if maxf(diff.x,diff.z)<=8: subset[p.id]=p
		_: subset=engine.pieces
	if subset.is_empty(): return {}
	return BlueprintEngine.capture_cluster(subset,anchor,"%s • %d" % [mode.capitalize(),GameState.custom_blueprints.size()+1],mode!="cluster")

func set_overlay(mode: String) -> void:
	overlay=mode
	world.conduit_container.visible=mode=="Power"
	visuals.overlay()

func aim() -> Dictionary:
	var player=world.player
	var ray: Dictionary=player.get_aim_ray(18.0)
	var query:=PhysicsRayQueryParameters3D.create(ray.origin,ray.origin+ray.dir*18)
	query.exclude=[player.get_rid()]
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(query) as Dictionary
	var pos: Vector3=hit.get("position",ray.origin+ray.dir*7.5)
	var id := 0
	if not hit.is_empty() and hit.collider.has_meta("piece_id"): id=int(hit.collider.get_meta("piece_id"))
	return {"id":id,"pos":pos}

func point() -> Vector3:
	var a:=aim()
	var player=world.player
	var p: Vector3=a.pos
	var kind: String=engine.pieces[moving].type if engine.pieces.has(moving) else player.selected_build_piece
	var rotation: int=player.build_rot_deg
	var single: bool=world._ghost_active and world._ghost_bp.get("pieces",[]).size()==1
	if single:
		var entry: Dictionary=world._ghost_bp.pieces[0]
		kind=entry.type
		rotation=posmod(int(entry.get("rot",0))+world._ghost_rot_deg,360)
	var free:=Input.is_key_pressed(KEY_SHIFT)
	if (not world._ghost_active or single) and engine.pieces.has(a.id) and a.id!=moving and not free:
		var options:=BuildingEngine.sockets(kind,engine.pieces[a.id],p,rotation)
		if not options.is_empty(): return options[posmod(index,options.size())]
	var spacing:=0.25 if free else (4.0 if world._ghost_active or kind in ["foundation","triangle_foundation","floor"] else 0.5)
	p.x=snappedf(p.x,spacing)
	p.z=snappedf(p.z,spacing)
	if free and engine.pieces.has(a.id) and a.id!=moving:
		var rec: Dictionary=engine.pieces[a.id]
		p.y=rec.pos.y+Registry.BUILD_PIECES[rec.type].size.y
	else: p.y=BiomeKits.get_terrain_height(p.x,p.z) if field else 0.0
	return p

func entries(at: Vector3,rot: int) -> Array:
	if world._ghost_active:
		var stamp:=BlueprintEngine.compute_rotated_stamp(world._ghost_bp,at,world._ghost_rot_deg)
		if stamp.size()==1: stamp[0].pos=at
		return stamp
	var kind: String=engine.pieces[moving].type if moving and engine.pieces.has(moving) else world.player.selected_build_piece
	return [{"type":kind,"rot":rot,"theme":world.player.build_theme,"pos":at}]

func cancel() -> void:
	world._ghost_active=false
	world._ghost_bp={}
	world._ghost_last_val={}
	moving=0
	index=0
	_pending={}
	_last_key=""
	world.player._placement_input_held=true
	world.player.build_tool="place"
	visuals.hide_preview()
	visuals.overlay()
	preview_info=""

func begin_move(id: int) -> String:
	if field or not engine.pieces.has(id): return "Only Citadel structures can move."
	cancel()
	moving=id
	world.player.build_tool="move"
	world.player.build_mode=true
	world.player.build_rot_deg=engine.pieces[id].rot
	return ""

func action(tool: String,at: Vector3,rot: int) -> void:
	if not _live(): return
	var error:=""
	if world._ghost_active or tool=="place" or tool=="move" and moving!=0:
		var requested:=entries(at,rot)
		error=place(requested,moving)
		if error=="":
			if world._ghost_active:
				_message("Built %d pieces" % requested.size())
				cancel()
			elif moving: cancel()
			index=0
	else:
		var id:=int(aim().id)
		if id==0 and not world.player.build_mode: id=world._find_nearest_build(at)
		match tool:
			"upgrade": error=upgrade(id)
			"move": error=begin_move(id)
			"dismantle": error=dismantle(id,true)
			"capture":
				var plan:=capture("cluster")
				if plan.is_empty(): error="Aim at the building to capture."
				else:
					GameState.custom_blueprints.append(plan)
					if not SaveManager.save_game():
						GameState.custom_blueprints.pop_back()
						error="Could not save design."
					else: _message("Design saved • open [P]")
	if error!="": _message(error,true)

func update_preview(delta: float) -> void:
	if not _live(): return
	var player=world.player
	var active: bool=world._ghost_active or player.build_mode
	if not active or get_tree().current_scene.get("active_modal")!=null:
		if not _suspended:
			visuals.hide_preview()
			_last_key=""
			_suspended=true
		return
	_suspended=false
	_last_time-=delta
	if _last_time>0: return
	_last_time=0.05
	if moving and player.build_tool!="move": cancel()
	var a:=aim()
	var at:=point()
	var rot:int=world._ghost_rot_deg if world._ghost_active else player.build_rot_deg
	var key:=str([a.id,at,rot,player.build_tool,player.selected_build_piece,player.build_theme,moving,world._ghost_active,index,player.global_position.snapped(Vector3.ONE*0.25)])
	if key==_last_key: return
	_last_key=key
	world.inspect_target_info={}
	if _pending.get("id",0)!=a.id or player.build_tool!="dismantle":
		if not _pending.is_empty(): visuals.overlay()
		_pending={}
	if not world._ghost_active and not moving and player.build_tool!="place":
		visuals.hide_preview()
		preview_info="Aim at a placed piece • [E] Manage"
		if not engine.pieces.has(a.id): return
		var rec: Dictionary=engine.pieces[a.id]
		var label: String=Registry.BUILD_PIECES[rec.type].name
		var detail: String=rec.get("reason","")
		if player.build_tool=="dismantle":
			var removal:=demolition(a.id)
			detail=removal.get("summary",removal.error)
			if not _pending.is_empty(): detail="CONFIRM • "+detail
		elif player.build_tool=="upgrade":
			var next:=Registry.get_next_build_theme(rec.theme)
			if rec.hp<rec.max_hp-0.5: detail="Repair • 1 Iron" if field else "Repair • free"
			elif Registry.BUILD_PIECES[rec.type].cat not in ["Structure","Access"]: detail="Manage this device with E"
			elif not next.is_empty(): detail=next.id+" • "+UiTheme.format_mats(next.mats)
			else: detail="Maximum tier"
		preview_info="%s  •  %d%% stable  •  %d/%d HP  •  %s" % [label,rec.stability,rec.hp,rec.max_hp,detail]
		visuals.highlight(rec)
		return
	var stamp:=entries(at,rot)
	var quote:=propose(stamp,moving)
	world._ghost_last_val=quote
	var tone:=Color("fb7185")
	preview_info=quote.error
	if quote.ok:
		var first: Dictionary=quote.pieces[quote.ids.front()]
		var shortfall: float=quote.grid.unserved
		tone=Color("c084fc") if moving or world._ghost_active else (Color("4ade80") if first.get("powered",false) else Color("22d3ee"))
		if shortfall>0: tone=Color("fbbf24")
		var cost:=UiTheme.format_mats(quote.total_cost) if not moving else "Move • identity retained"
		preview_info="%s  •  %d%% stable  •  %s  •  %d W demand / %d W supply%s" % [Registry.BUILD_PIECES[first.type].name,first.stability,cost,quote.grid.requested,quote.grid.total_gen," • %d W offline" % shortfall if shortfall else ""]
	visuals.preview(stamp,tone)
