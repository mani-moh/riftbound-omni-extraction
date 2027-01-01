extends Control
## Phone-first controls with a dynamic movement pad, a compact primary cluster,
## and a secondary action drawer. Touch gestures remain independent per finger.

const PRIMARY_ACTIONS: Array[Array] = [
	["FIRE", "fire", UiTheme.ACCENT_RED],
	["JUMP", "jump", UiTheme.ACCENT_GREEN, 1.0],
	["USE", "interact", UiTheme.ACCENT_AMBER, 1.0],
	["RELOAD", "reload", UiTheme.ACCENT_AMBER, 1.0],
	["ADS", "ads", UiTheme.BORDER_CYAN, 1.0],
]
const SECONDARY_ACTIONS: Array[Array] = [
	["SPRINT", "sprint", UiTheme.ACCENT_AMBER],
	["SLIDE", "crouch", UiTheme.TEXT_SECONDARY],
	["HEAL", "quick_heal", UiTheme.ACCENT_GREEN],
	["BUILD", "build_mode", UiTheme.ACCENT_TEAL],
	["Z · MOVE", "ability_move", UiTheme.ACCENT_PURPLE],
	["Q · TAC", "ability_tactical", UiTheme.BORDER_CYAN],
	["F · UTIL", "ability_utility", UiTheme.ACCENT_TEAL],
	["G · ULT", "ability_ultimate", UiTheme.ACCENT_ORANGE],
	["SUPPORT", "companion_command", UiTheme.ACCENT_PURPLE],
]
const MENU_ACTIONS: Array[Array] = [
	["HELP", "@guide", UiTheme.ACCENT_PURPLE],
	["GOAL", "@objective", UiTheme.ACCENT_AMBER],
	["BAG", "@inventory", UiTheme.ACCENT_AMBER],
	["MAP", "@tactical_map", UiTheme.ACCENT_TEAL],
	["CRAFT", "@workbench", UiTheme.ACCENT_GREEN],
	["HUB", "@hub_command", UiTheme.BORDER_CYAN],
	["EXFILS", "@exfils", UiTheme.ACCENT_GREEN],
	["DIAG", "@diagnostics", UiTheme.TEXT_SECONDARY],
]

var _world: Node3D = null
var _pressed_buttons := {}
var _move_touch_id: int = -1
var _move_origin: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1
var _stick_base: Vector2 = Vector2.ZERO
var _stick_vector: Vector2 = Vector2.ZERO
var _stick_visible: bool = false
var _secondary_open: bool = false
var _held_actions := {}
var _primary_grid: GridContainer
var _secondary_grid: GridContainer
var _secondary_panel: PanelContainer
var _actions_tab: Button
var _menu_tab: Button
var _more_button: Button
var _button_size: float = 62.0
var _move_radius: float = 58.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_buttons()
	_update_visibility()
	resized.connect(_layout_controls)
	EventBus.settings_changed.connect(_update_visibility)
	_layout_controls()


func set_world(w: Node3D) -> void:
	_world = w


func _update_visibility() -> void:
	visible = DisplayServer.is_touchscreen_available() or bool(GameState.settings.get("show_touch_controls", false))


func _is_touch_gameplay_blocked() -> bool:
	if GameState.session.is_settling() or GameState.session.is_debrief() or GameState.session.is_committing():
		return true
	var main_node: Node = get_tree().current_scene
	if is_instance_valid(main_node):
		if main_node.has_method("gameplay_blocked"): return main_node.gameplay_blocked()
		for property: String in ["active_modal", "post_raid_modal", "loot_container_modal", "diagnostics_overlay"]:
			var item: Variant = main_node.get(property)
			if is_instance_valid(item) and item is Control and (item as Control).visible:
				return true
	return false


func release_all_actions() -> void:
	_pressed_buttons.clear()
	for action: String in _held_actions:
		if Input.is_action_pressed(action):
			Input.action_release(action)
	_held_actions.clear()
	_move_touch_id = -1
	_look_touch_id = -1
	_stick_visible = false
	_stick_vector = Vector2.ZERO
	_secondary_open = false
	if is_instance_valid(_secondary_panel):
		_secondary_panel.visible = false
	if is_instance_valid(_more_button):
		_more_button.text = "MORE  +"
	queue_redraw()
	if is_instance_valid(_world):
		var player: Variant = _world.get("player")
		if is_instance_valid(player) and player.has_method("set_touch_move"):
			player.call("set_touch_move", Vector2.ZERO)


func _build_buttons() -> void:
	_primary_grid = GridContainer.new()
	_primary_grid.name = "PrimaryActions"
	_primary_grid.columns = 2
	_primary_grid.add_theme_constant_override("h_separation", 7)
	_primary_grid.add_theme_constant_override("v_separation", 7)
	_primary_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_primary_grid)
	for definition: Array in PRIMARY_ACTIONS:
		_add_action_button(_primary_grid, definition, true)
	_more_button = Button.new()
	_more_button.name = "MoreActions"
	_more_button.text = "MORE  +"
	_more_button.focus_mode = Control.FOCUS_NONE
	_more_button.custom_minimum_size = Vector2(62, 58)
	_more_button.add_theme_font_size_override("font_size", 12)
	UiTheme.style_button_accent(_more_button, UiTheme.BORDER_CYAN, false)
	_more_button.pressed.connect(_toggle_secondary)
	_primary_grid.add_child(_more_button)

	_secondary_panel = PanelContainer.new()
	_secondary_panel.name = "MoreActionsPanel"
	_secondary_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_secondary_panel.visible = false
	_secondary_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_MUTED, 10, 7, 2))
	add_child(_secondary_panel)
	var panel_content: VBoxContainer = VBoxContainer.new()
	panel_content.name = "Content"
	panel_content.add_theme_constant_override("separation", 6)
	_secondary_panel.add_child(panel_content)
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 5)
	panel_content.add_child(tabs)
	_actions_tab = _make_tab("ACTIONS")
	_menu_tab = _make_tab("MENU")
	tabs.add_child(_actions_tab)
	tabs.add_child(_menu_tab)
	_actions_tab.pressed.connect(func() -> void: _show_secondary_page(false))
	_menu_tab.pressed.connect(func() -> void: _show_secondary_page(true))
	_secondary_grid = GridContainer.new()
	_secondary_grid.name = "SecondaryActions"
	_secondary_grid.columns = 2
	_secondary_grid.add_theme_constant_override("h_separation", 6)
	_secondary_grid.add_theme_constant_override("v_separation", 6)
	_secondary_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	panel_content.add_child(_secondary_grid)
	for definition: Array in SECONDARY_ACTIONS:
		_add_action_button(_secondary_grid, definition, false)
	for definition: Array in MENU_ACTIONS:
		_add_action_button(_secondary_grid, definition, false)
		(_secondary_grid.get_child(_secondary_grid.get_child_count() - 1) as Control).visible = false
	_show_secondary_page(false)


func _make_tab(label: String) -> Button:
	var tab: Button = Button.new()
	tab.name = "MenuTab" if label == "MENU" else "ActionsTab"
	tab.text = label
	tab.focus_mode = Control.FOCUS_NONE
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.custom_minimum_size.y = 36.0
	UiTheme.style_button_accent(tab, UiTheme.BORDER_CYAN, false)
	return tab


func _show_secondary_page(menu_page: bool) -> void:
	for i: int in range(_secondary_grid.get_child_count()):
		var is_menu_action: bool = i >= SECONDARY_ACTIONS.size()
		(_secondary_grid.get_child(i) as Control).visible = is_menu_action == menu_page
	_menu_tab.button_pressed = menu_page
	_actions_tab.button_pressed = not menu_page
	_secondary_grid.columns = 2
	_secondary_grid.add_theme_constant_override("h_separation", 6)
	_secondary_grid.add_theme_constant_override("v_separation", 6)


func _add_action_button(parent: GridContainer, definition: Array, primary: bool) -> void:
	var button: Button = Button.new()
	button.text = str(definition[0])
	button.name = "Action_%s" % str(definition[1])
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12 if primary else 11)
	UiTheme.style_button_accent(button, definition[2], false)
	var action: String = str(definition[1])
	if action.begins_with("@"):
		button.pressed.connect(func() -> void:
			if action == "@diagnostics":
				var current: Node = get_tree().current_scene
				var diagnostic: Variant = current.get("diagnostics_overlay") if is_instance_valid(current) else null
				if is_instance_valid(diagnostic):
					(diagnostic as Control).visible = not (diagnostic as Control).visible
				_secondary_open = false
				_secondary_panel.visible = false
				_more_button.text = "MORE  +"
				return
			if _is_touch_gameplay_blocked():
				return
			if action=="@guide":
				var main: Node=get_tree().current_scene
				if is_instance_valid(main):
					main.call("open_modal","hub_command")
					var modal: Variant=main.get("active_modal")
					if is_instance_valid(modal) and modal.has_method("select_tab"): modal.call("select_tab","Controls & Guide")
				_secondary_open=false
				_secondary_panel.visible=false
				_more_button.text="MORE  +"
				return
			if action=="@objective":
				var main: Node=get_tree().current_scene
				var hud: Variant=main.get("hud") if is_instance_valid(main) else null
				var goal: Variant=hud.get("_next_goal") if is_instance_valid(hud) else null
				if is_instance_valid(goal): goal.visible=true
				_secondary_open=false
				_secondary_panel.visible=false
				_more_button.text="MORE  +"
				return
			var station: String = action.trim_prefix("@")
			if station == "exfils":
				var main: Node = get_tree().current_scene
				var hud: Variant = main.get("hud") if is_instance_valid(main) else null
				if is_instance_valid(hud) and hud.has_method("toggle_exfils_panel"):
					hud.call("toggle_exfils_panel")
			else:
				EventBus.station_opened.emit("field_craft" if station == "workbench" and GameState.session.is_active() else station)
			_secondary_open = false
			_secondary_panel.visible = false
			_more_button.text = "MORE  +"
		)
		parent.add_child(button)
		return
	button.button_down.connect(func() -> void:
		if _is_touch_gameplay_blocked():
			return
		if is_instance_valid(_world) and (action == "build_mode" or _world.player.build_mode or _world._ghost_active):
			var event: InputEventAction = InputEventAction.new()
			event.action = action
			event.pressed = true
			if _world.construction.input(event):
				return
		if action == "companion_command" and is_instance_valid(_world) and _world.has_method("cycle_companion_command"):
			_world.cycle_companion_command()
			return
		if action in ["interact","reload","quick_heal","companion_command"] or action.begins_with("ability_"):
			var press := InputEventAction.new()
			press.action = action
			press.pressed = true
			_world.player._unhandled_input(press)
		else:
			_held_actions[action] = true
			Input.action_press(action)
	)
	button.button_up.connect(func() -> void:
		if _held_actions.erase(action): Input.action_release(action)
	)
	parent.add_child(button)


func _toggle_secondary() -> void:
	_secondary_open = not _secondary_open
	_secondary_panel.visible = _secondary_open
	_more_button.text = "CLOSE  −" if _secondary_open else "MORE  +"
	_layout_controls()


func _layout_controls() -> void:
	if not is_instance_valid(_primary_grid) or not is_instance_valid(_secondary_grid):
		return
	var viewport_size: Vector2 = size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		viewport_size = get_viewport_rect().size
	var safe_rect: Rect2 = UiTheme.get_display_safe_rect(self, viewport_size)
	if safe_rect.size.x < 1.0 or safe_rect.size.y < 1.0:
		safe_rect = Rect2(Vector2.ZERO, viewport_size)
	var short_side: float = minf(safe_rect.size.x, safe_rect.size.y)
	var custom_scale: float=clampf(float(GameState.accessibility.get("touch_scale",1.0)),0.85,1.4)
	var hand: String=str(GameState.accessibility.get("touch_handedness","right"))
	_button_size = clampf(short_side * 0.16 * custom_scale, 54.0, 96.0)
	_move_radius = clampf(short_side * 0.145 * custom_scale, 48.0, 88.0)
	var alpha: float=clampf(float(GameState.accessibility.get("touch_opacity",0.82)),0.35,1.0)
	_primary_grid.modulate.a=alpha
	_secondary_panel.modulate.a=alpha
	var gap: float = 7.0
	var cell: float = _button_size
	for button: Node in _primary_grid.get_children():
		if button is Control:
			(button as Control).custom_minimum_size = Vector2(cell, cell)
	var cluster_width: float = cell * 2.0 + gap
	var cluster_height: float = cell * 3.0 + gap * 2.0
	var right_pad: float = maxf(12.0, safe_rect.size.x * 0.025)
	var bottom_pad: float = maxf(128.0, minf(safe_rect.size.y * 0.16, safe_rect.size.x * 0.18))
	var action_x: float=safe_rect.end.x-cluster_width-right_pad if hand=="right" else safe_rect.position.x+right_pad
	_primary_grid.position = Vector2(action_x, safe_rect.end.y - cluster_height - bottom_pad)
	_primary_grid.size = Vector2(cluster_width, cluster_height)
	var secondary_cell: float = maxf(50.0, cell * 0.88)
	for button: Node in _secondary_grid.get_children():
		if button is Control:
			(button as Control).custom_minimum_size = Vector2(secondary_cell * 1.38, secondary_cell)
	var secondary_width: float = secondary_cell * 2.76 + 6.0
	var secondary_height: float = secondary_cell * 4.0 + 66.0
	var secondary_x: float=safe_rect.end.x-secondary_width-18.0-right_pad if hand=="right" else safe_rect.position.x+right_pad
	_secondary_panel.position = Vector2(secondary_x, maxf(safe_rect.position.y + 12.0, _primary_grid.position.y - secondary_height - 8.0))
	_secondary_panel.size = Vector2(secondary_width + 18.0, secondary_height)
	queue_redraw()


func _control_contains_point(control: Control, point: Vector2) -> bool:
	if not control.visible:
		return false
	if control.get_global_rect().has_point(point):
		return true
	for child: Node in control.get_children():
		if child is Control and _control_contains_point(child as Control, point):
			return true
	return false


func _point_is_on_action_ui(point: Vector2) -> bool:
	return _control_contains_point(_primary_grid, point) or _control_contains_point(_secondary_panel, point)


func _hit_button(parent: Control, at: Vector2) -> Button:
	if not parent.is_visible_in_tree(): return null
	if parent is Button and parent.get_global_rect().has_point(at): return parent
	for child in parent.get_children():
		if child is Control:
			var hit := _hit_button(child,at)
			if hit: return hit
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: release_all_actions()


func _input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(_world):
		return
	if _is_touch_gameplay_blocked():
		release_all_actions()
		return
	var player: Variant = _world.get("player")
	if not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		# Native touch is independent of mouse emulation. Capture each button until that finger lifts.
		var button: Button = _hit_button(self,touch.position) if touch.pressed else _pressed_buttons.get(touch.index)
		if button:
			get_viewport().set_input_as_handled()
			if touch.pressed:
				if button.disabled or button in _pressed_buttons.values(): return
				_pressed_buttons[touch.index] = button
				button.button_down.emit()
			else:
				_pressed_buttons.erase(touch.index)
				button.button_up.emit()
				if not touch.canceled and button.get_global_rect().has_point(touch.position): button.pressed.emit()
			return
		if touch.pressed:
			if _point_is_on_action_ui(touch.position):
				return
			var left_handed: bool=str(GameState.accessibility.get("touch_handedness","right"))=="left"
			var on_movement_side: bool=touch.position.x>size.x*0.52 if left_handed else touch.position.x<size.x*0.48
			if on_movement_side and _move_touch_id == -1:
				_move_touch_id = touch.index
				_move_origin = touch.position
				_stick_base = touch.position
				_stick_vector = Vector2.ZERO
				_stick_visible = true
				queue_redraw()
			elif touch.position.x >= size.x * 0.48 and _look_touch_id == -1:
				_look_touch_id = touch.index
		else:
			if touch.index == _move_touch_id:
				_move_touch_id = -1
				_stick_visible = false
				_stick_vector = Vector2.ZERO
				player.call("set_touch_move", Vector2.ZERO)
				queue_redraw()
			elif touch.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _move_touch_id:
			_stick_vector = ((drag.position - _move_origin) / _move_radius).limit_length(1.0)
			player.call("set_touch_move", _stick_vector)
			queue_redraw()
		elif drag.index == _look_touch_id and not _point_is_on_action_ui(drag.position):
			player.call("add_look_delta", drag.relative * 1.4)


func _draw() -> void:
	var base_color: Color = Color(0.03, 0.08, 0.14, 0.34)
	var edge_color: Color = Color(UiTheme.BORDER_CYAN.r, UiTheme.BORDER_CYAN.g, UiTheme.BORDER_CYAN.b, 0.56)
	var safe_rect: Rect2 = UiTheme.get_display_safe_rect(self, size)
	if safe_rect.size.x < 1.0 or safe_rect.size.y < 1.0:
		safe_rect = Rect2(Vector2.ZERO, size)
	var left_handed: bool=str(GameState.accessibility.get("touch_handedness","right"))=="left"
	var idle_x: float=safe_rect.end.x-maxf(_move_radius+16.0,safe_rect.size.x*0.14) if left_handed else safe_rect.position.x+maxf(_move_radius+16.0,safe_rect.size.x*0.14)
	var base: Vector2 = _stick_base if _stick_visible else Vector2(idle_x, safe_rect.end.y - _move_radius - 170.0)
	var alpha: float = 1.0 if _stick_visible else 0.42
	base_color.a *= alpha
	edge_color.a *= alpha
	draw_circle(base, _move_radius, base_color)
	draw_arc(base, _move_radius, 0.0, TAU, 40, edge_color, 2.0, true)
	draw_arc(base, _move_radius * 0.46, 0.0, TAU, 32, Color(edge_color.r, edge_color.g, edge_color.b, 0.28 * alpha), 1.0, true)
	var knob: Vector2 = base + (_stick_vector * _move_radius * 0.68 if _stick_visible else Vector2.ZERO)
	draw_circle(knob, _move_radius * 0.28, Color(0.04, 0.18, 0.28, 0.64 * alpha))
	draw_arc(knob, _move_radius * 0.28, 0.0, TAU, 28, edge_color, 2.0, true)
	if not _stick_visible:
		var font: Font = UiTheme.get_bold_font()
		if font != null:
			draw_string(font, base + Vector2(-20.0, _move_radius + 16.0), "MOVE", HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiTheme.font_size(10), Color(edge_color.r, edge_color.g, edge_color.b, 0.7))
