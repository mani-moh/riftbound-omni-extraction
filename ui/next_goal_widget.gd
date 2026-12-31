extends PanelContainer
## Live HUD Next-Goal progression tracker widget styled in the sci-fi tactical HUD theme.

var _progress_badge: PanelContainer
var _progress_lbl: Label
var _title: Label
var _detail: Label
var _compact: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	custom_minimum_size = Vector2(240, 0)
	add_theme_stylebox_override("panel", UiTheme.make_hud_pill(Color(0.98, 0.75, 0.14, 0.55), 11, 7, 3))

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	add_child(vb)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	vb.add_child(top)

	var tag: Label = Label.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.text = "NEXT OBJECTIVE"
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.add_theme_font_override("font", UiTheme.get_bold_font())
	tag.add_theme_font_size_override("font_size", 10)
	tag.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
	top.add_child(tag)

	_progress_badge = UiTheme.make_badge("0/1", UiTheme.BORDER_CYAN, 10)
	_progress_lbl = _progress_badge.get_child(0) as Label
	top.add_child(_progress_badge)

	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_override("font", UiTheme.get_bold_font())
	_title.add_theme_font_size_override("font_size", 13)
	_title.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_title)

	_detail = Label.new()
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_theme_font_size_override("font_size", 11)
	_detail.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_detail)

	refresh_goal()
	EventBus.inventory_changed.connect(refresh_goal)
	EventBus.raid_extracted.connect(func(_s: Dictionary) -> void: refresh_goal())


func refresh_goal() -> void:
	var w := GameState.workshop
	if not GameState.estate.plans.is_empty():
		var id: String = GameState.estate.plans.keys()[0]
		_progress_lbl.text="BUILD"
		_title.text=GameState.estate.plans[id].name
		_detail.text=w.tracker("build:"+id)
		return
	if not w.pins.is_empty():
		var id: String = w.pins.front()
		_progress_lbl.text = "PROJECT"
		_title.text = w.recipes[id].name
		_detail.text = w.tracker(id)
		return
	var g: Dictionary = ProgressionEngine.get_next_goal(GameState)
	if is_instance_valid(_progress_lbl):
		_progress_lbl.text = str(g.get("progress", ""))
	if is_instance_valid(_title):
		_title.text = str(g.get("title", "Explore Sector"))
	if is_instance_valid(_detail):
		_detail.text = str(g.get("detail", ""))


func set_compact_mode(compact: bool) -> void:
	if _compact == compact:
		return
	_compact = compact
	custom_minimum_size.x = 160.0 if compact else 240.0
	if is_instance_valid(_title):
		_title.add_theme_font_size_override("font_size", 11 if compact else 13)
	if is_instance_valid(_detail):
		_detail.add_theme_font_size_override("font_size", 9 if compact else 11)
