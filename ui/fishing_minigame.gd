extends Control
## Interactive Fishing Minigame with moving bobber, tension bar with 40-65% sweet spot overlay, and all 5 weighted catches.

signal close_requested()

var _body: VBoxContainer
var _bar: ProgressBar
var _status: Label
var _cursor: float = 50.0
var _dir: float = 1.0
var _active: bool = false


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
	btn.text = "REEL IN!"
	btn.custom_minimum_size = Vector2(0, 44)
	UiTheme.style_button_accent(btn, UiTheme.ACCENT_AMBER, true)
	btn.pressed.connect(_on_reel)
	vb.add_child(btn)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	_active = true
	_cursor = 20.0
	_dir = 1.0
	_status.text = "Bobber active! Click REEL IN inside the golden 40-65% sweet spot for bonus rarity!"


func _process(delta: float) -> void:
	if not visible or not _active:
		return
	_cursor += _dir * 75.0 * delta
	if _cursor >= 100.0:
		_cursor = 100.0
		_dir = -1.0
	elif _cursor <= 0.0:
		_cursor = 0.0
		_dir = 1.0
	_bar.value = _cursor


func _on_reel() -> void:
	var sweet: bool = _cursor >= 40.0 and _cursor <= 65.0
	var roll: int = randi_range(1, 100)
	if sweet:
		roll = mini(100, roll + 18)
	var acc: int = 0
	var caught: Dictionary = Registry.FISH_CATCHES[0]
	for c: Dictionary in Registry.FISH_CATCHES:
		acc += int(c["weight"])
		if roll <= acc:
			caught = c
			break
	GameState.credits += int(caught["value"])
	GameState.add_item_to_active_storage(str(caught["mat"]), 2)
	if GameState.add_item_to_active_storage("River Fillet", 1):
		EventBus.notification_pushed.emit("River Fillet • Cook at the kitchen", "#4ade80")
	var trophy: String = str(caught.get("trophy", ""))
	if not trophy.is_empty() and not GameState.earned_trophies.has(trophy):
		GameState.earned_trophies.append(trophy)
	AudioManager.play_sfx("pickup_chime")
	EventBus.fishing_completed.emit(caught)
	SaveManager.save_game()
	_status.text = "CAUGHT: %s (+%d cr, +2 %s)%s!" % [str(caught["name"]), int(caught["value"]), str(caught["mat"]), (" + " + trophy) if not trophy.is_empty() else ""]
