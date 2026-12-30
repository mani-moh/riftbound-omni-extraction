extends Control
## Responsive mobile TouchControls styled in the sci-fi tactical HUD palette.

var _world: Node3D = null
var _move_touch_id: int = -1
var _move_origin: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_buttons()
	_update_visibility()
	EventBus.settings_changed.connect(_update_visibility)


func set_world(w: Node3D) -> void:
	_world = w


func _update_visibility() -> void:
	visible = DisplayServer.is_touchscreen_available() or bool(GameState.settings.get("show_touch_controls", false))


var _bound_actions: Array[String] = []


func _is_touch_gameplay_blocked() -> bool:
	if GameState.session.is_settling() or GameState.session.is_debrief() or GameState.session.is_committing():
		return true
	var main_node: Node = get_tree().current_scene
	if is_instance_valid(main_node):
		var am: Variant = main_node.get("active_modal")
		if is_instance_valid(am) and (am as Control).visible:
			return true
		var pm: Variant = main_node.get("post_raid_modal")
		if is_instance_valid(pm) and (pm as Control).visible:
			return true
		var lm: Variant = main_node.get("loot_container_modal")
		if is_instance_valid(lm) and (lm as Control).visible:
			return true
		var dm: Variant = main_node.get("diagnostics_overlay")
		if is_instance_valid(dm) and (dm as Control).visible:
			return true
	return false


func release_all_actions() -> void:
	for act: String in _bound_actions:
		if Input.is_action_pressed(act):
			Input.action_release(act)
	_move_touch_id = -1
	_look_touch_id = -1
	if is_instance_valid(_world):
		var p_var: Variant = _world.get("player")
		if is_instance_valid(p_var) and p_var.has_method("set_touch_move"):
			p_var.call("set_touch_move", Vector2.ZERO)


func _build_buttons() -> void:
	var right_grid: GridContainer = GridContainer.new()
	right_grid.columns = 3
	right_grid.add_theme_constant_override("h_separation", 6)
	right_grid.add_theme_constant_override("v_separation", 6)
	right_grid.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	right_grid.offset_left = -296
	right_grid.offset_top = -280
	right_grid.offset_right = -14
	right_grid.offset_bottom = -14
	add_child(right_grid)

	var defs: Array[Array] = [
		["FIRE", "fire", UiTheme.ACCENT_RED],
		["ADS", "ads", UiTheme.BORDER_CYAN],
		["JUMP", "jump", UiTheme.ACCENT_GREEN],
		["SLIDE", "crouch", UiTheme.TEXT_SECONDARY],
		["RELOAD", "reload", UiTheme.ACCENT_AMBER],
		["USE [E]", "interact", UiTheme.ACCENT_AMBER],
		["HEAL", "quick_heal", UiTheme.ACCENT_GREEN],
		["BUILD", "build_mode", UiTheme.ACCENT_TEAL],
		["Z-MOV", "ability_move", UiTheme.ACCENT_PURPLE],
		["Q-TAC", "ability_tactical", UiTheme.BORDER_CYAN],
		["F-UTL", "ability_utility", UiTheme.ACCENT_TEAL],
		["G-ULT", "ability_ultimate", UiTheme.ACCENT_ORANGE],
	]
	for d: Array in defs:
		var b: Button = Button.new()
		b.text = str(d[0])
		b.custom_minimum_size = Vector2(88, 60)
		b.focus_mode = Control.FOCUS_NONE
		UiTheme.style_button_accent(b, d[2], false)
		var act: String = str(d[1])
		_bound_actions.append(act)
		b.button_down.connect(func() -> void:
			if _is_touch_gameplay_blocked():
				return
			if is_instance_valid(_world) and (act=="build_mode" or _world.player.build_mode or _world._ghost_active):
				var press:=InputEventAction.new()
				press.action=act
				press.pressed=true
				if _world.construction.input(press): return
			Input.action_press(act)
		)
		b.button_up.connect(func() -> void: Input.action_release(act))
		right_grid.add_child(b)


func _input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(_world):
		return
	if _is_touch_gameplay_blocked():
		release_all_actions()
		return
	var p_var: Variant = _world.get("player")
	if not is_instance_valid(p_var):
		return
	var p: Node3D = p_var
	var vp_w: float = get_viewport_rect().size.x
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < vp_w * 0.45 and _move_touch_id == -1:
				_move_touch_id = event.index
				_move_origin = event.position
			elif event.position.x >= vp_w * 0.45 and _look_touch_id == -1:
				_look_touch_id = event.index
		else:
			if event.index == _move_touch_id:
				_move_touch_id = -1
				p.set_touch_move(Vector2.ZERO)
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _move_touch_id:
			var delta_v: Vector2 = (event.position - _move_origin) / 70.0
			p.set_touch_move(delta_v.limit_length(1.0))
		elif event.index == _look_touch_id:
			p.add_look_delta(event.relative * 1.4)
