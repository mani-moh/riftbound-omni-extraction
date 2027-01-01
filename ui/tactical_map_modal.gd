extends Control
## Raid-local view. Route state and authority stay with the live world.
signal close_requested()

var _world: Node3D
var _radar := Radar.new()
var _info := Label.new()
var _title := Label.new()
var _frame := VBoxContainer.new()
var _split := BoxContainer.new()
var _rail := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _buttons := {}
var _selected := "Perimeter"
var _elapsed := 0.0
var _filter := "All"
var _confirm := false
var track: Button
var start: Button
var token: Button
var cancel: Button
var breaker: Button
var _filter_button: Button
var _touch := {}
var _dragged := false
var _mouse := false
var _scale_factor := 1.0

class Radar extends Control:
	var player_pos := Vector3.ZERO
	var center := Vector2.ZERO
	var half := 152.0
	var radius := 760.0
	var points := {}
	var selected := ""
	var tracked := ""
	var objective := ""
	var hits := {}

	func ratio() -> float:
		return minf(size.x,size.y)*0.46/half

	func project(at: Vector3) -> Vector2:
		return size*0.5+(Vector2(at.x,at.z)-center)*ratio()

	func pan(by: Vector2) -> void:
		center = (center+by).clampf(-Registry.MAP_HALF,Registry.MAP_HALF)
		queue_redraw()

	func zoom(factor: float) -> void:
		half = clampf(half*factor,24,Registry.MAP_HALF)
		queue_redraw()

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO,size)
		draw_rect(area,Color("071423"))
		var font := UiTheme.get_bold_font()
		var origin := project(Vector3.ZERO)
		var grid := (100.0 if half>260 else (25.0 if half>80 else 10.0))*ratio()
		if grid < 1: return
		for i in range(0,ceili(size.x/grid)+1):
			var x := fposmod(origin.x,grid)+i*grid
			draw_line(Vector2(x,0),Vector2(x,size.y),Color("133247"))
		for i in range(0,ceili(size.y/grid)+1):
			var y := fposmod(origin.y,grid)+i*grid
			draw_line(Vector2(0,y),Vector2(size.x,y),Color("133247"))
		for ring in [42,96]: draw_arc(origin,ring*ratio(),0,TAU,100,Color("30506a"),1.5,true)
		draw_arc(origin,radius*ratio(),0,TAU,144,UiTheme.ACCENT_RED,2.5,true)
		var player := project(player_pos)
		if points.has(tracked): draw_dashed_line(player,project(points[tracked].pos),UiTheme.ACCENT_AMBER,1.8,7.0)
		hits.clear()
		var groups := {}
		for id in points:
			var item: Dictionary = points[id]
			var pt := project(item.pos)
			if not area.has_point(pt): continue
			if item.kind in ["resource","lore"] and item.kind != objective and id not in [selected,tracked]:
				var cell := (pt/27.0).floor()
				if groups.has(cell):
					groups[cell].count += 1
					continue
				groups[cell] = {"count":1,"at":pt}
			if id == "Rift" and selected != "Rift" and tracked != "Rift": continue
			if id == "Loud" and (selected == "Rift" or tracked == "Rift"): continue
			hits[id] = pt
			if item.kind == objective:
				draw_rect(Rect2(pt-Vector2(11,11),Vector2(22,22)),UiTheme.ACCENT_TEAL,false,2)
			var col := Color(item.get("color_hex","fbbf24"))
			if item.kind == "boss": col = UiTheme.ACCENT_RED
			if id == selected or id == tracked:
				draw_arc(pt,15,0,TAU,32,Color.WHITE if id==selected else UiTheme.ACCENT_AMBER,2,true)
			if item.kind == "extract":
				draw_colored_polygon(PackedVector2Array([pt+Vector2(0,-9),pt+Vector2(8,6),pt+Vector2(-8,6)]),col)
				var label: String = "SIEGE" if id in ["Rift","Loud"] else str(id).to_upper()
				var left := clampf(pt.x-52,0,maxf(0,size.x-104))
				draw_string(font,Vector2(left,pt.y+27),label,HORIZONTAL_ALIGNMENT_CENTER,104,UiTheme.font_size(12),col)
			else:
				if id==tracked or id==selected:
					draw_rect(Rect2(pt-Vector2(7,7),Vector2(14,14)),col)
				else:
					draw_circle(pt,5,col)
				if item.kind not in ["resource","lore"]: draw_string(font,pt+Vector2(8,-5),str(item.kind).to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,UiTheme.font_size(11),col)
		for g in groups.values():
			if g.count>1: draw_string(font,g.at+Vector2(6,-4),"×%d"%g.count,HORIZONTAL_ALIGNMENT_LEFT,-1,UiTheme.font_size(11),Color.WHITE)
		draw_circle(player,7,UiTheme.BORDER_CYAN)
		draw_circle(player,3,Color.WHITE)
		draw_string(font,Vector2(12,21),"N ↑    •    %.0f m across" % (size.x/ratio()),HORIZONTAL_ALIGNMENT_LEFT,-1,UiTheme.font_size(13),UiTheme.TEXT_SECONDARY)
		draw_rect(area,UiTheme.BORDER_MUTED,false,2)

func _button(parent: Control, text: String, action: Callable, color := UiTheme.BORDER_CYAN) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(42,44)
	btn.size_flags_horizontal = SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size",13)
	UiTheme.style_button_accent(btn,color)
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

func _ready() -> void:
	theme = UiTheme.get_theme()
	var shade := ColorRect.new()
	shade.color = Color(0.012,0.036,0.071,0.94)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(_frame)
	var header := HBoxContainer.new()
	_frame.add_child(header)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.add_theme_color_override("font_color",UiTheme.BORDER_CYAN)
	_title.add_theme_font_override("font",UiTheme.get_bold_font())
	header.add_child(_title)
	var close := _button(header,"CLOSE",func(): close_requested.emit(),UiTheme.ACCENT_RED)
	close.size_flags_horizontal = SIZE_SHRINK_END
	_frame.add_child(_split)
	_split.size_flags_vertical = SIZE_EXPAND_FILL
	_split.add_theme_constant_override("separation",10)
	var chart := VBoxContainer.new()
	chart.size_flags_horizontal = SIZE_EXPAND_FILL
	chart.size_flags_vertical = SIZE_EXPAND_FILL
	_split.add_child(chart)
	_radar.size_flags_vertical = SIZE_EXPAND_FILL
	_radar.clip_contents = true
	chart.add_child(_radar)
	var tools := HFlowContainer.new()
	chart.add_child(tools)
	_button(tools,"−",_radar.zoom.bind(1.45))
	_button(tools,"+",_radar.zoom.bind(0.69))
	_button(tools,"Center",_recenter)
	_button(tools,"Fit",_fit)
	_button(tools,"Pin",_pin_center,UiTheme.ACCENT_AMBER)
	_filter_button = _button(tools,"All",_cycle)
	_split.add_child(_rail)
	_rail.size_flags_vertical = SIZE_EXPAND_FILL
	_rail.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	var detail := UiTheme.make_card(UiTheme.ACCENT_AMBER,UiTheme.BG_CARD_ALT,9,7)
	_rail.add_child(detail)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size",14)
	detail.add_child(_info)
	var actions := HFlowContainer.new()
	_rail.add_child(actions)
	track = _button(actions,"Track",_track,UiTheme.ACCENT_AMBER)
	breaker = _button(actions,"Track breaker",_track_breaker)
	start = _button(actions,"Start",_start.bind(false),UiTheme.ACCENT_GREEN)
	token = _button(actions,"Use 1 token",_start.bind(true),UiTheme.ACCENT_GREEN)
	cancel = _button(actions,"Cancel extraction",_cancel,UiTheme.ACCENT_RED)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	var safe := UiTheme.get_display_safe_rect(self,size).grow(-10)
	_scale_factor = clampf(1.0/get_viewport().get_final_transform().get_scale().x,1.0,minf(size.x/350.0,size.y/370.0))
	_frame.scale = Vector2.ONE*_scale_factor
	_frame.position = safe.position
	var extent := safe.size/_scale_factor
	_split.vertical = extent.x < 690 or extent.y>extent.x
	_rail.custom_minimum_size.x = 0 if _split.vertical else clampf(extent.x*0.36,308,470)
	_frame.size = extent

func open_with_context(ctx: String, world: Node3D) -> void:
	if not is_instance_valid(_world) or _world != world:
		_selected = "Perimeter"
		_filter = "All"
		_radar.center = Vector2.ZERO
		_radar.half = 152
	_world = world
	_confirm = false
	_mouse = false
	_touch.clear()
	if ctx.contains("@"):
		_selected = ctx.get_slice("@",1)
		_filter = "Exits"
	refresh_ui()
	_layout()
	_layout.call_deferred()

func _fit() -> void:
	_radar.half = Registry.MAP_HALF
	_radar.center = Vector2.ZERO
	_radar.queue_redraw()

func _recenter() -> void:
	_radar.center = Vector2(_radar.player_pos.x,_radar.player_pos.z)
	_radar.queue_redraw()

func _pin_center() -> void:
	_pin(_radar.center)

func _pin(at: Vector2) -> void:
	at = at.clampf(-Registry.MAP_HALF,Registry.MAP_HALF)
	_world.personal_pin = {"kind":"pin","id":"pin","name":"Personal marker","pos":Vector3(at.x,BiomeKits.get_terrain_height(at.x,at.y),at.y)}
	_world.track_target("pin")
	_filter = "All"
	select_point("pin")

func _cycle() -> void:
	_filter = {"All":"Exits","Exits":"Intel","Intel":"All"}[_filter]
	refresh_ui()

func _track() -> void:
	_world.track_target("" if _selected == _world.waypoint_id else _selected)
	refresh_ui()

func _track_breaker() -> void:
	_world.track_target("breaker_powered_transit")
	select_point("breaker_powered_transit")

func _start(use_token: bool) -> void:
	var payment := ("token" if use_token else "credits") if _selected=="Skiff" else ""
	var result: Dictionary = _world.start_route(_selected,payment)
	if result.ok: close_requested.emit()
	else:
		refresh_ui()
		_info.text += "\n"+str(result.reason)

func _cancel() -> void:
	if _confirm: _world.cancel_extraction()
	_confirm = not _confirm
	refresh_ui()

func back_local() -> bool:
	if not _confirm: return false
	_confirm = false
	refresh_ui()
	return true

func focus_selection() -> void:
	if visible and _buttons.has(_selected): _buttons[_selected].grab_focus()

func select_point(id: String) -> void:
	_selected = id
	_confirm = false
	refresh_ui()
	focus_selection()

func refresh_ui() -> void:
	if not is_instance_valid(_world) or not GameState.session.is_active(): return
	_radar.player_pos = _world.player.global_position
	_radar.radius = _world.raid_loop.storm_radius
	_radar.tracked = _world.waypoint_id
	_title.text = "LIVE   /   %s   •   STORM %.0fm   •   %s   •   %s" % [_world.biome.name,_radar.radius,GameState.get_active_raid_mode_spec().name,GameState.current_weather]
	_filter_button.text = _filter
	var points := {}
	for pt in _world.navigation_points():
		var exit: bool = pt.kind in ["extract","breaker"]
		if (_filter=="Intel" and exit) or (_filter=="Exits" and not exit): continue
		points[pt.id] = pt
	if points.is_empty():
		_filter = "All"
		refresh_ui()
		return
	if not points.has(_selected): _selected = points.keys()[0]
	for id in _buttons.keys():
		if not points.has(id):
			_buttons[id].queue_free()
			_buttons.erase(id)
	var objective := ContractBoard.marker_kind()
	_radar.objective = objective
	for id in points:
		var point: Dictionary = points[id]
		if not _buttons.has(id):
			var row := _button(_list,"",select_point.bind(id),Color(point.get("color_hex","94b6cf")))
			row.clip_text = true
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_buttons[id] = row
		var dist: float = point.get("dist",point.pos.distance_to(_radar.player_pos))
		_buttons[id].text = "%s%s%s   %.0fm   %s" % ["> " if id==_selected else "","JOB • " if point.kind == objective else "",point.name,dist,point.get("status","")]
	_radar.points = points
	_radar.selected = _selected
	_radar.queue_redraw()
	var p: Dictionary = points[_selected]
	var line := "%s  /  %s" % [p.name,p.get("status",str(p.kind).to_upper())]
	if p.kind == "extract":
		line += "\n%.2fs • %s • fee now %d cr\n%s" % [p.hold,p.mult_text,p.fee,p.req_text]
		line += "\nTravel ~%.0fs • ring in %.0fs • margin ~%+.0fs" % [p.travel,p.arrival,p.margin]
		if GameState.settings.get("disable_storm_damage",false): line += "\nRing damage OFF • visual boundary only"
		if p.status in ["PAUSED","ACTIVE"]: line += "\n%.2fs remaining • assumes immediate recovery" % (p.hold-_world.raid_loop.extract_progress)
	elif p.kind == "landmark": line += "\n%s • survey nearby supplies" % LootEngine.get_container_title(p.cache)
	elif p.kind=="breaker": line += "\nUse at switch • alarm draws hostiles"
	else: line += "\nSector coordinates  %.0f / %.0f" % [p.pos.x,p.pos.z]
	if p.kind == objective: line += "\n"+ContractBoard.ticker()
	_info.text = line
	track.text = "Clear" if _world.waypoint_id==_selected else "Track"
	breaker.visible = _selected=="Powered" and (p.status=="OFFLINE" or _world.raid_loop.power_lost)
	start.visible = p.kind=="extract" and p.status=="READY" and p.pos.distance_to(_radar.player_pos)<=_world.route_site(_selected).range
	start.text = "Pay 150 cr" if _selected=="Skiff" else "Start "+_selected
	start.disabled = _selected=="Skiff" and GameState.credits<150
	token.visible = start.visible and _selected=="Skiff"
	token.disabled = GameState.get_accessible_item_count(_world.TOKEN,"field_skiff_token")==0
	cancel.visible = _world.raid_loop.extracting
	cancel.text = "Confirm cancel • no refund" if _confirm else "Cancel extraction"

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(_world): return
	if _frame.size.y*_scale_factor>size.y: _layout()
	_elapsed -= delta
	if _elapsed <= 0:
		_elapsed = 0.2
		refresh_ui()
	var stick := Input.get_vector("move_left","move_right","move_forward","move_back")
	if not stick.is_zero_approx(): _radar.pan(stick*delta*_radar.half)
	var axis := 0.0
	for device in Input.get_connected_joypads():
		axis += Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT)-Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT)
	if absf(axis)>0.1 and not _mouse: _radar.zoom(exp(axis*delta*1.6))

func _pick(at: Vector2) -> void:
	var nearest := 19.0
	var id := ""
	for key in _radar.hits:
		var d := at.distance_to(_radar.hits[key])
		if d<nearest: nearest=d; id=key
	if id.is_empty(): _pin(_radar.center+(at-_radar.size*0.5)/_radar.ratio())
	else: select_point(id)

func _input(e: InputEvent) -> void:
	if not visible or not is_instance_valid(_world): return
	if e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_RIGHT_STICK:
		_recenter()
		get_viewport().set_input_as_handled()
	if e is InputEventMouseButton and (_mouse or _radar.get_global_rect().has_point(e.position)):
		if e.button_index==MOUSE_BUTTON_LEFT:
			_mouse = e.pressed
			if e.pressed: _dragged=false
			elif not _dragged: _pick((e.position-_radar.global_position)/_scale_factor)
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: _radar.zoom(0.8 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.25)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and _mouse:
		_dragged = true
		_radar.pan(-e.relative/_radar.ratio()/_scale_factor)
	elif e is InputEventScreenTouch:
		if e.pressed:
			_touch[e.index]=e.position
			_dragged = _touch.size()>1
		elif _touch.has(e.index):
			var from: Vector2 = _touch[e.index]
			_touch.erase(e.index)
			if not _dragged and not e.canceled:
				if _radar.get_global_rect().has_point(from): _pick((from-_radar.global_position)/_scale_factor)
				else:
					for b in _frame.find_children("*","Button",true,false):
						if b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(from):
							if _list.is_ancestor_of(b) and not _scroll.get_global_rect().has_point(from): continue
							b.pressed.emit()
							break
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _touch.has(e.index):
		var old: Vector2 = _touch[e.index]
		if not _dragged and old.distance_to(e.position)<6: return
		_dragged=true
		_touch[e.index]=e.position
		if _touch.size()==2:
			var ids := _touch.keys()
			ids.erase(e.index)
			var other: Vector2 = _touch[ids[0]]
			_radar.zoom(old.distance_to(other)/maxf(1,e.position.distance_to(other)))
		elif _radar.get_global_rect().has_point(old): _radar.pan(-e.relative/_radar.ratio()/_scale_factor)
		elif _scroll.get_global_rect().has_point(old): _scroll.scroll_vertical-=roundi(e.relative.y/_scale_factor)
		get_viewport().set_input_as_handled()
