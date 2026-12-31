extends Control
## Interactive Fishing Minigame with moving bobber, tension bar with 40-65% sweet spot overlay, and all 5 weighted catches.

signal close_requested()

var _body: VBoxContainer
var _bar: ProgressBar
var _status: Label
var _cursor: float = 50.0
var _dir: float = 1.0
var _active: bool = false
var _pending := {}
var _cast_world: Node3D
var _run_id := -1
var _ready_at := 0
var _reel: Button


class SweetSpotOverlay extends Control:
	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 2.0:
			return
		var x0: float = size.x * 0.40
		var x1: float = size.x * 0.65
		draw_rect(Rect2(x0, 0.0, x1 - x0, size.y), Color(0.98, 0.75, 0.14, 0.28))
		draw_line(Vector2(x0, 0.0), Vector2(x0, size.y), UiTheme.ACCENT_AMBER, 2.0)
		draw_line(Vector2(x1, 0.0), Vector2(x1, size.y), UiTheme.ACCENT_AMBER, 2.0)


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"RIFT FISHING BASIN — INTERACTIVE CAST",
		func() -> void:
			_active = false
			close_requested.emit(),
		"TIME YOUR REEL INSIDE THE GOLDEN 40-65% SWEET SPOT FOR BONUS RARITY",
		UiTheme.BORDER_CYAN
	)

	var card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_CYAN)
	_body.add_child(card)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Press REEL IN when the tension bar is inside the golden 40-65% sweet spot!"
	_status.add_theme_font_override("font", UiTheme.get_bold_font())
	vb.add_child(_status)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.value = 50.0
	_bar.custom_minimum_size = Vector2(0, 32)
	vb.add_child(_bar)

	var sweet_ov: SweetSpotOverlay = SweetSpotOverlay.new()
	sweet_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sweet_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar.add_child(sweet_ov)

	var btn: Button = Button.new()
	_reel = btn
	btn.text = "REEL IN!"
	btn.custom_minimum_size = Vector2(0, 44)
	UiTheme.style_button_accent(btn, UiTheme.ACCENT_AMBER, true)
	btn.pressed.connect(_on_reel)
	vb.add_child(btn)


func open_with_context(_ctx: String, world: Node3D) -> void:
	if not is_instance_valid(_cast_world) or _cast_world != world or _run_id != GameState.session.active_run_id:
		_pending.clear()
		_ready_at = 0
	_cast_world = world
	_run_id = GameState.session.active_run_id
	_begin_cast()

func _begin_cast() -> void:
	_active = Time.get_ticks_msec() >= _ready_at
	_reel.text = "REEL IN" if _pending.is_empty() else "COLLECT HELD CATCH"
	_cursor = 20.0
	_bar.value = _cursor
	_dir = 1.0
	_status.text = "Reel in at 40–65% tension for a better catch."
	if not _pending.is_empty(): _status.text = "Catch held: " + _pending.name
	if not _active: _reel.text = "Casting again…"

func _process(delta: float) -> void:
	if not visible: return
	if not _active:
		if Time.get_ticks_msec() >= _ready_at: _begin_cast()
		return
	if not _pending.is_empty(): return
	_cursor += _dir * 75.0 * delta
	if _cursor >= 100.0 or _cursor <= 0.0:
		_cursor = clampf(_cursor,0.0,100.0)
		_dir *= -1.0
	_bar.value = _cursor

func _on_reel() -> void:
	if not visible or not _active or not is_instance_valid(_cast_world) or _cast_world.is_queued_for_deletion() or _run_id != GameState.session.active_run_id: return
	var at_home := GameState.session.can_edit_home()
	if not at_home and not GameState.session.can_use_field_items(): return
	if _pending.is_empty():
		var sweet := _cursor >= 40.0 and _cursor <= 65.0
		var stats := GameplayHooks.compute_effective_stats({"actor":"player","action":"loot"})
		_pending = FishingEngine.resolve_catch(randi(),sweet,stats.loot_luck)
	var caught := _pending
	_active = false
	var error := FishingEngine.collect(caught,at_home)
	if error != "":
		_active = true
		_reel.text = "RETRY SAME CATCH"
		_status.text = "CATCH HELD: %s • %s" % [caught.name,error]
		return
	_pending = {}
	_ready_at = Time.get_ticks_msec()+2000
	_reel.text = "Casting again…"
	_status.text = "CAUGHT: %s • +%d cr • +2 %s • River Fillet ×1 %s" % [caught.name,caught.credits,caught.material,caught.trophy]
	AudioManager.play_sfx("pickup_chime")
	EventBus.fishing_completed.emit(caught)
