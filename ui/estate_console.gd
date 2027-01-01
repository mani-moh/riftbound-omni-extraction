extends Control
## Shared map and device console. All operations go through Construction.
signal close_requested()
signal open_other_modal(modal_id: String)

const UI = preload("res://ui/construction_catalog.gd")
const CYAN := Color("54d7fc")
const GOLD := Color("ffcd67")
const DIM := Color("a6bed1")
const GREEN := Color("56ebaa")
const RED := Color("ff8291")
var body: VBoxContainer
var ctl: Construction
var pid := 0
var section := "Map"
var filter := ""
var note := ""
var map: Control
var meters: Label
var right: VBoxContainer
var list: VBoxContainer
var next_tick:=0.0
var dots:=[]
var map_scale:=1.0
var map_origin:=Vector2.ZERO
var confirm := ""
var compact:=false

func _ready() -> void:
	body=UiTheme.build_modal_shell(self,"ESTATE   /   OPERATIONS",func() -> void: close_requested.emit(),"Select a marker or device. Manage circuits, inspect supports and set a waypoint.")
	resized.connect(func() -> void:
		if visible and is_instance_valid(ctl): refresh_ui.call_deferred())

func open_with_context(ctx: String,world: Node3D) -> void:
	ctl=world.construction
	pid=int(ctx.get_slice("@",1)) if ctx.contains("@") else 0
	section="Estate" if ctx=="hydroponics" else ("Grid" if ctl.field else "Map")
	filter=""
	note=""
	confirm=""
	refresh_ui()

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(ctl): return
	next_tick-=delta
	if next_tick>0: return
	next_tick=0.4
	if is_instance_valid(map): map.queue_redraw()
	if is_instance_valid(meters): meters.text=_summary()
	if pid and not ctl.engine.pieces.has(pid): _choose(0)

func _summary() -> String:
	var g: Dictionary=ctl.world.power_grid_state
	return "%d %s     /     %.0f W generated     /     %.0f of %.0f W delivered     /     %.0f W unmet     /     %.0f of %.0f J stored" % [g.networks.size(),"circuit" if g.networks.size()==1 else "circuits",g.total_gen,g.total_draw,g.requested,g.unserved,g.charge,g.capacity]

func _btn(parent: Control,text: String,cb: Callable,color:=DIM,active:=false) -> Button:
	var b:=UI.button(text,cb,color,active)
	parent.add_child(b)
	if parent is VBoxContainer:
		b.clip_text=true
		b.tooltip_text=text
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	return b

func _line(parent: Control,text: String,tone:=DIM,px:=14) -> void:
	parent.add_child(UI.label(text,px,tone,px>=16))

func _pane(parent: Control,tone: Color,width: int) -> VBoxContainer:
	var card:=UiTheme.make_card(tone,Color("0b1729"),12,12,2)
	card.custom_minimum_size=Vector2(0 if compact else width,445)
	parent.add_child(card)
	var scroll:=ScrollContainer.new()
	card.add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",8)
	col.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(col)
	return col

func refresh_ui() -> void:
	if not is_instance_valid(ctl): return
	compact=UI.adapt(self).x<1020
	UI.clear(body)
	var nav:=UI.flow(body)
	for tab in ["Map","Grid","Rooms","Projects","Estate"]:
		if ctl.field and tab in ["Rooms","Estate"]: continue
		_btn(nav,tab,_select.bind(tab),CYAN if section==tab else DIM,section==tab)
	_btn(nav,"Build [B]",func() -> void: open_other_modal.emit("construction"),GREEN)
	_btn(nav,"Blueprints [P]",func() -> void: open_other_modal.emit("blueprint_library"),GOLD)
	for layer in ["Power","Stability","Off"]:
		_btn(nav,"Overlay: "+layer,_layer.bind(layer),CYAN,ctl.overlay==layer)
	meters=UI.label(_summary(),14,GOLD,true)
	body.add_child(meters)
	if note!="": _line(body,note,GOLD)
	var columns:=BoxContainer.new()
	columns.vertical=compact
	columns.add_theme_constant_override("separation",12)
	body.add_child(columns)
	var left:=_pane(columns,Color("365675"),225)
	var query:=LineEdit.new()
	query.placeholder_text="Find a device…"
	query.clear_button_enabled=true
	query.text=filter
	query.text_changed.connect(func(s: String) -> void: filter=s; _populate())
	left.add_child(query)
	list=VBoxContainer.new()
	left.add_child(list)
	var center:=_pane(columns,CYAN,350)
	center.get_parent().get_parent().size_flags_stretch_ratio=1.7
	var title: String="RAID OUTPOST" if ctl.field else EstateData.LEVELS[GameState.estate.level-1].name.to_upper()+"  /  LV %d" % GameState.estate.level
	_line(center,title,CYAN,16)
	map=Control.new()
	map.custom_minimum_size.y=345
	map.draw.connect(_draw_map)
	map.gui_input.connect(_click)
	center.add_child(map)
	_line(center,"▲ You    •    Cyan  facilities    •    Gold  selection    •    Red  offline",DIM,12)
	right=_pane(columns,Color("365675"),308)
	if compact:
		columns.move_child(center.get_parent().get_parent(),0)
		left.get_parent().get_parent().custom_minimum_size.y=210
	right.get_parent().get_parent().size_flags_stretch_ratio=1.2
	_populate()
	_details()

func _layer(mode: String) -> void:
	ctl.set_overlay(mode)
	close_requested.emit()

func _select(name_s: String) -> void:
	section=name_s
	pid=0
	filter=""
	note=""
	confirm=""
	refresh_ui()

func _choose(id: int) -> void:
	pid=id
	note=""
	confirm=""
	_populate()
	_details()
	map.queue_redraw()
	if compact: body.get_parent().call_deferred("ensure_control_visible",right.get_parent().get_parent())

func _name(r: Dictionary) -> String:
	return r.label if r.get("label","")!="" else Registry.BUILD_PIECES[r.type].name

func _populate() -> void:
	UI.clear(list)
	var pieces:=ctl.engine.pieces
	_btn(list,"Overview",_choose.bind(0),CYAN,pid==0)
	for id in pieces:
		var r: Dictionary=pieces[id]
		if section=="Grid" and not ctl.visuals.electric(Registry.BUILD_PIECES[r.type]): continue
		if filter!="" and not _name(r).to_lower().contains(filter.to_lower()): continue
		var tone:=GREEN if r.get("powered",false) else (RED if Registry.BUILD_PIECES[r.type].has("power_draw") else DIM)
		_btn(list,"%02d   %s" % [id,_name(r)],_choose.bind(id),GOLD if id==pid else tone,id==pid)
	if not ctl.field and section=="Map":
		_line(list,"CORE FACILITIES",CYAN,14)
		for it in ctl.world.interactables:
			if it.kind not in ["npc","station","portal"]: continue
			var title:=str(it.label).replace("[E] ","")
			if filter!="" and not title.to_lower().contains(filter.to_lower()): continue
			_btn(list,title,_guide.bind(it.pos,title),CYAN)
		for i in GameState.estate.level-1:
			_btn(list,EstateData.WING_NAMES[i],_guide.bind(EstateData.WINGS[i],EstateData.WING_NAMES[i]),GOLD)

func _guide(at: Vector3,title: String) -> void:
	ctl.waypoint={"pos":at,"name":title}
	close_requested.emit()

func _screen(p: Vector3) -> Vector2:
	return map.size*0.5+(Vector2(p.x,p.z)-map_origin)*map_scale

func _draw_map() -> void:
	dots.clear()
	var pos: Vector3=ctl.world.player.global_position
	map_origin=Vector2(pos.x,pos.z) if ctl.field else Vector2.ZERO
	var extent:=48.0 if ctl.field or GameState.estate.level==1 else 76.0
	map_scale=minf(map.size.x,map.size.y)/(2.0*extent)
	var center:=map.size*0.5
	map.draw_rect(Rect2(Vector2.ZERO,map.size),Color("07111e"))
	for i in range(-9,10):
		var at:=center+Vector2.ONE*float(i)*8.0*map_scale
		if at.x>=0 and at.x<=map.size.x: map.draw_line(Vector2(at.x,0),Vector2(at.x,map.size.y),Color("162840"))
		if at.y>=0 and at.y<=map.size.y: map.draw_line(Vector2(0,at.y),Vector2(map.size.x,at.y),Color("162840"))
	if not ctl.field:
		map.draw_circle(center,44.5*map_scale,Color("142942b0"))
		for radius in [10.0,23.0,44.5]: map.draw_arc(center,radius*map_scale,0,TAU,64,Color("2e6486"),1.5,true)
		for i in GameState.estate.level-1:
			map.draw_rect(Rect2(_screen(EstateData.WINGS[i])-Vector2.ONE*12*map_scale,Vector2.ONE*24*map_scale),Color("23526e"))
		for it in ctl.world.interactables:
			if it.kind in ["station","portal","npc"]:
				var at:=_screen(it.pos)
				map.draw_circle(at,3,CYAN if it.kind=="station" else UiTheme.ACCENT_PURPLE)
				dots.append({"point":at,"target":it})
	for link in ctl.world.power_grid_state.links:
		map.draw_line(_screen(link.from),_screen(link.to),Color("43dabb"),1.5,true)
	for id in ctl.engine.pieces:
		var r: Dictionary=ctl.engine.pieces[id]
		var at:=_screen(r.pos)
		var spec: Dictionary=Registry.BUILD_PIECES[r.type]
		var dims:=Vector2(spec.size.x,spec.size.z)*map_scale
		if int(r.rot)%180: dims=Vector2(dims.y,dims.x)
		dims=dims.max(Vector2(4,4))
		var tone:=GREEN if r.get("powered",false) else (RED if spec.has("power_draw") else DIM)
		map.draw_rect(Rect2(at-dims*0.5,dims),tone)
		dots.append({"point":at,"id":id})
	if ctl.engine.pieces.has(pid): map.draw_arc(_screen(ctl.engine.pieces[pid].pos),11,0,TAU,24,GOLD,2,true)
	var you:=_screen(pos)
	var heading: float=-ctl.world.player.rotation.y
	map.draw_colored_polygon(PackedVector2Array([you+Vector2(0,-10).rotated(heading),you+Vector2(-6,6).rotated(heading),you+Vector2(6,6).rotated(heading)]),Color.WHITE)
	map.draw_string(UiTheme.get_bold_font(),Vector2(9,19),"N   /   8 m",HORIZONTAL_ALIGNMENT_LEFT,-1,UiTheme.font_size(12),DIM)

func _click(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT: return
	var best:=13.0
	var picked:={}
	for dot in dots:
		var d: float=dot.point.distance_to(event.position)
		if d<=best:
			best=d
			picked=dot
	if picked.has("target"): _guide(picked.target.pos,picked.target.label)
	else: _choose(picked.get("id",0))

func _details() -> void:
	UI.clear(right)
	if not ctl.engine.pieces.has(pid):
		_overview()
		return
	var r: Dictionary=ctl.engine.pieces[pid]
	var spec: Dictionary=Registry.BUILD_PIECES[r.type]
	_line(right,"%02d   /   %s" % [pid,_name(r)],CYAN,18)
	_line(right,"%s   •   %d / %d HP   •   %d%% support" % [r.theme,r.hp,r.max_hp,r.stability])
	if ctl.rooms.members.has(pid): _line(right,ctl.rooms.members[pid].name,GREEN)
	var actions:=UI.flow(right)
	_btn(actions,"Guide",_guide.bind(r.pos,_name(r)),CYAN)
	if not ctl.field: _btn(actions,"Move",_move,GOLD)
	if ctl.world._station_keys.has(pid):
		var k: String=ctl.world._station_keys[pid]
		_line(right,GameState.workshop.status(k),GREEN)
		if not ctl.field: _btn(actions,"Operate",_open.bind(k),GREEN)
	if ctl.visuals.electric(spec): _grid_controls(r,spec)
	if not ctl.field:
		var edit:=LineEdit.new()
		edit.placeholder_text="Name this fixture"
		edit.text=r.get("label","")
		edit.max_length=32
		right.add_child(edit)
		_btn(right,"Save name",func() -> void: _change("label",edit.text))
		if r.type in ["loot_crate_storage","cabinet","shelf"]:
			var group: String=r.get("group","All")
			_line(right,"Shared stash • +10 cells per locker, up to six lockers.")
			var choices:=UI.flow(right)
			for g in EstateData.GROUPS: _btn(choices,g,_change.bind("group",g),CYAN,g==group)
			_btn(right,"Open stash • "+group,_open.bind("inventory@"+group),GREEN)
			_btn(right,"Deposit packed "+group,_deposit.bind(group),GOLD)
		if r.type in EstateData.DISPLAY:
			_line(right,"DISPLAY  /  Stored items stay in the stash. Equipping or selling clears the mount.",DIM)
			if r.has("display"): _btn(right,"Clear mount",_change.bind("display",""),GOLD)
			for k in EstateData.display_choices(r.type): _btn(right,EstateData.display_label(k),_change.bind("display",k),CYAN,r.get("display")==k)
		if r.type=="planter": _line(right,"One Sun Cap per successful extraction when powered. Up to four planters.",GREEN)
	if spec.cat in ["Structure","Access"] or r.hp<r.max_hp-0.5:
		var next:=Registry.get_next_build_theme(r.theme)
		if r.hp<r.max_hp-0.5: _btn(right,"Repair • 1 Iron" if ctl.field else "Repair • free",_upgrade,GREEN)
		elif not next.is_empty():
			UI.materials(right,next.mats)
			_btn(right,"Upgrade to "+str(next.id),_upgrade,GREEN)
	var result:=ctl.demolition(pid)
	_line(right,result.get("summary",result.error),GOLD)
	if result.ok: _btn(right,"Confirm dismantle" if confirm=="remove" else "Review dismantle",_remove,RED)

func _overview() -> void:
	match section:
		"Estate":
			var level: int=GameState.estate.level
			_line(right,"ESTATE  /  %s" % EstateData.LEVELS[level-1].name,GOLD,18)
			_line(right,"%d pieces • %d stash cells • %d active planters" % [ctl.engine.pieces.size(),GameState.get_stash_capacity(),mini(4,ctl.rooms.planters)])
			if level<5:
				var next: Dictionary=EstateData.LEVELS[level]
				_line(right,"Next: %s • open the %s wing (24 × 24 m)" % [next.name,EstateData.WING_NAMES[level-1]],CYAN,16)
				_line(right,"Successful raids %d / %d  •  %d / %d cr" % [GameState.raids_completed,next.raids,GameState.credits,next.cost])
				UI.materials(right,next.mats)
				_btn(right,"Confirm expansion" if confirm=="expand" else "Expand estate",_expand,GREEN)
			else: _line(right,"All four wings are open.",GREEN)
			_line(right,"HYDROPONICS  /  Lv %d" % GameState.hydroponics_level,CYAN,16)
			_line(right,"Core pods yield %d Wood on extraction. Build powered planters for kitchen supplies." % Registry.HYDROPONICS_TIERS[GameState.hydroponics_level-1].yield_per_raid)
			_btn(right,"Open Hub upgrades",_open.bind("upgrades"))
		"Rooms":
			_line(right,"SPECIALIST ROOMS",CYAN,17)
			_line(right,"Enclose a foundation or floor with walls, a doorway and a roof. Matching equipment activates a room bonus once.")
			for s in ["Industrial • workbench, furnace, storage locker","Armory • weapon rack, armor mannequin, anvil","Power • battery bank, monitor, relay"]: _line(right,s,GOLD)
			for room in ctl.rooms.rooms:
				_btn(right,"%s   /   %d bays" % [room.name,room.bays],_choose.bind(room.ids[0]),GREEN if room.enclosed else DIM)
				_line(right,room.effect)
		"Projects":
			_line(right,"CONSTRUCTION PROJECTS",CYAN,17)
			if GameState.estate.plans.is_empty(): _line(right,"Pin a design in Blueprints [P] to see raw materials and manufacturing steps here.")
			for k in GameState.estate.plans:
				var plan: Dictionary=GameState.estate.plans[k]
				_line(right,plan.name,GOLD,16)
				UI.materials(right,plan.mats)
				_line(right,GameState.workshop.tracker("build:"+k))
				var offer:=GameState.workshop.parts("build:"+k,false)
				if offer.ok:
					_line(right,offer.summary)
					_btn(right,"Queue these parts",_parts.bind(k,offer.summary),GREEN)
				_btn(right,"Unpin",_unpin.bind(k))
		"Grid":
			_line(right,"POWER NETWORKS",CYAN,17)
			_line(right,"Select a device to change its priority or source. Banks charge from surplus power. Reserve cells supply critical loads.")
			for net in ctl.world.power_grid_state.networks:
				_line(right,"Circuit %d • %d devices" % [net.id,net.members.size()],GOLD if net.unserved else GREEN,16)
				_line(right,"%.0f W supply   /   %.0f W demand\n%.0f W offline   •   %.0f / %.0f J   •   %+.1f W" % [net.total_gen,net.requested,net.unserved,net.charge,net.capacity,net.flow])
		_:
			_line(right,"CITADEL DIRECTORY" if not ctl.field else "FIELD MAP",CYAN,17)
			_line(right,"Select a marker to inspect it. Choose Guide to show its position in the world. Open Grid to set device priorities.")
			if not ctl.field:
				_btn(right,"Estate • expand platforms",_select.bind("Estate"),GOLD)
				_btn(right,"Rooms • view bonuses",_select.bind("Rooms"),GREEN)
				for key in GameState.workshop.home:
					var s: Dictionary=GameState.workshop.home[key]
					if not s.queue.is_empty() or not s.tray.is_empty(): _btn(right,Registry.BUILD_PIECES[key.get_slice("@",0)].name+" • "+GameState.workshop.status(key),_open.bind(key),GREEN)
			_btn(right,"Construction projects",_select.bind("Projects"),CYAN)
			if not ctl.waypoint.is_empty(): _btn(right,"Clear waypoint",func() -> void: ctl.waypoint={}; _details())

func _grid_controls(r: Dictionary,spec: Dictionary) -> void:
	_line(right,"CIRCUIT %d   /   %s" % [r.get("network",0),r.get("reason","")],GREEN if r.get("powered",false) else GOLD,15)
	if spec.has("capacity"): _line(right,"%.1f of %d J   /   %d W max" % [r.get("charge",0),spec.capacity,spec.max_rate])
	if spec.has("power_draw"): _line(right,"Requests %d W" % spec.power_draw)
	if spec.has("power_gen"): _line(right,"Generates %d W" % spec.power_gen)
	_btn(right,"Switch off" if r.get("enabled",true) else "Switch on",_change.bind("enabled",not r.get("enabled",true)),GOLD)
	if spec.has("power_draw"):
		var levels:=UI.flow(right)
		for i in 4: _btn(levels,["Critical","High","Normal","Low"][i],_change.bind("priority",i),CYAN,r.get("priority",PowerGridEngine.default_priority(r.type))==i)
	_line(right,"WIRING   /   Feed from",DIM,14)
	var targets:=UI.flow(right)
	var wire:=int(r.get("wire_to",-1))
	_btn(targets,"Automatic",_change.bind("wire_to",-1),CYAN,wire== -1)
	_btn(targets,"Isolate",_change.bind("wire_to",-2),RED,wire== -2)
	for other in ctl.engine.pieces.values():
		if pid==other.id: continue
		var src: Dictionary=Registry.BUILD_PIECES[other.type]
		if not (src.has("is_relay") or src.has("power_gen") or src.has("capacity")): continue
		_btn(right,"#%d  %s   /  %.1f m" % [other.id,_name(other),r.pos.distance_to(other.pos)],_change.bind("wire_to",other.id),CYAN,wire==other.id)

func _result(error: String) -> void:
	confirm=""
	note=error if error!="" else "Changes applied."
	refresh_ui()

func _change(prop: String,value: Variant) -> void:
	_result(ctl.configure(pid,prop,value))

func _upgrade() -> void:
	_result(ctl.upgrade(pid))

func _move() -> void:
	var error:=ctl.begin_move(pid)
	if error=="": close_requested.emit()
	else: _result(error)

func _remove() -> void:
	var err:=ctl.dismantle(pid,confirm=="remove")
	if err.ends_with("confirm again"):
		confirm="remove"
		note=err
		refresh_ui()
		return
	if err=="": pid=0
	_result(err)

func _expand() -> void:
	if confirm!="expand":
		confirm="expand"
		_details()
	else: _result(ctl.expand())

func _unpin(k: String) -> void:
	var old:=GameState.estate.duplicate(true)
	GameState.estate.plans.erase(k)
	_result("" if GameState.save_estate_preferences(old) else "Save failed")

func _parts(k: String,summary: String) -> void:
	if GameState.workshop.parts("build:"+k,false).summary!=summary: _result("Bill changed • review again")
	else: _result(GameState.workshop.parts("build:"+k,true).error)

func _open(ctx: String) -> void:
	open_other_modal.emit(ctx)

func _deposit(group: String) -> void:
	if not GameState.session.can_edit_home(): return
	var before:=GameState.serialize()
	var inv=get_tree().current_scene.modals.InventoryModal
	var count:=0
	for src in ["material_pouch","raid_bag","tactical_rig"]:
		var stock:=GameState.kit.stock(src)
		for k in stock:
			if group!="All" and inv.group_for(k)!=group: continue
			if GameState.kit.move_stack(src,"stash",k,stock[k])=="": count+=1
	if count and not SaveManager.save_game():
		GameState.hydrate(before)
		_result("Could not save • transfer reversed.")
		return
	note="Deposited %d stacks that fit. Secure case untouched." % count
	refresh_ui()
