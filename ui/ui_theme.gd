class_name UiTheme
extends RefCounted
## Centralized sci-fi tactical Theme, typography hierarchy, badge/card builders,
## and responsive modal shell factory for Riftbound: Omni-Extraction.

# Core Tactical Palette
const BG_DEEP := Color(0.039, 0.063, 0.114, 0.88)        # #0a101d @ ~88%
const BG_HUD := Color(0.039, 0.063, 0.114, 0.84)         # #0a101d @ ~84%
const BG_CARD := Color(0.058, 0.092, 0.160, 0.90)
const BG_CARD_ALT := Color(0.072, 0.114, 0.195, 0.92)
const BG_CARD_ACTIVE := Color(0.090, 0.185, 0.285, 0.95)
const BG_BTN := Color(0.082, 0.128, 0.215, 0.94)
const BG_BTN_HOVER := Color(0.125, 0.215, 0.340, 0.98)
const BG_BTN_PRESSED := Color(0.165, 0.340, 0.490, 1.0)
const BG_BTN_DISABLED := Color(0.055, 0.075, 0.120, 0.65)
const BG_TRACK := Color(0.045, 0.068, 0.115, 0.94)

const BORDER_CYAN := Color("#38bdf8")
const BORDER_SLATE := Color("#1e293b")
const BORDER_MUTED := Color(0.22, 0.74, 0.97, 0.38)
const ACCENT_AMBER := Color("#fbbf24")
const ACCENT_GREEN := Color("#4ade80")
const ACCENT_RED := Color("#fb7185")
const ACCENT_ORANGE := Color("#f97316")
const ACCENT_PURPLE := Color("#c084fc")
const ACCENT_TEAL := Color("#22d3ee")

const TEXT_PRIMARY := Color("#f1f5f9")
const TEXT_SECONDARY := Color("#94a3b8")
const TEXT_MUTED := Color("#64748b")

static var _cached_theme: Theme = null
static var _body_font: Font = null
static var _bold_font: Font = null
static var _accessibility_text_scale: float=1.0


static func get_body_font() -> Font:
	if _body_font == null:
		_body_font = _make_font("res://assets/fonts/ChakraPetch-Regular.ttf")
	return _body_font


static func get_bold_font() -> Font:
	if _bold_font == null:
		_bold_font = _make_font("res://assets/fonts/ChakraPetch-Bold.ttf")
		if _bold_font == null:
			_bold_font = get_body_font()
	return _bold_font


static func is_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


static func safe_rect_to_local(full_size: Vector2, safe_screen_rect: Rect2, local_to_screen: Transform2D) -> Rect2:
	var full_rect: Rect2 = Rect2(Vector2.ZERO, full_size)
	if full_size.x <= 0.0 or full_size.y <= 0.0 or safe_screen_rect.size.x <= 0.0 or safe_screen_rect.size.y <= 0.0:
		return full_rect
	var screen_to_local: Transform2D = local_to_screen.affine_inverse()
	var corner_a: Vector2 = screen_to_local * safe_screen_rect.position
	var corner_b: Vector2 = screen_to_local * safe_screen_rect.end
	var mapped: Rect2 = Rect2(corner_a, corner_b - corner_a).abs()
	return full_rect.intersection(mapped)


static func get_display_safe_rect(item: CanvasItem, full_size: Vector2) -> Rect2:
	var full_rect: Rect2 = Rect2(Vector2.ZERO, full_size)
	if not DisplayServer.is_touchscreen_available() or not is_instance_valid(item) or item.get_viewport() == null:
		return full_rect
	var screen_safe: Rect2 = DisplayServer.get_display_safe_area()
	var local_to_screen: Transform2D = item.get_viewport().get_screen_transform() * item.get_global_transform_with_canvas()
	return safe_rect_to_local(full_size, screen_safe, local_to_screen)


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var t: Theme = Theme.new()
	var body_f: Font = get_body_font()
	var bold_f: Font = get_bold_font()
	if body_f != null:
		t.default_font = body_f
	t.default_font_size = 15

	# RichTextLabel typography
	if body_f != null:
		t.set_font("normal_font", "RichTextLabel", body_f)
	if bold_f != null:
		t.set_font("bold_font", "RichTextLabel", bold_f)
		t.set_font("font", "Button", bold_f)
	t.set_color("default_color", "RichTextLabel", TEXT_PRIMARY)
	t.set_color("font_color", "Label", TEXT_PRIMARY)

	# PanelContainer
	var panel_sb: StyleBoxFlat = make_panel_style(BG_DEEP, BORDER_MUTED, 1, 5, 12, 10)
	panel_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	panel_sb.shadow_size = 6
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Button states
	var btn_norm: StyleBoxFlat = make_panel_style(BG_BTN, Color(0.22, 0.74, 0.97, 0.45), 1, 4, 12, 7)
	var btn_hov: StyleBoxFlat = make_panel_style(BG_BTN_HOVER, BORDER_CYAN, 1, 4, 12, 7)
	btn_hov.border_width_left = 3
	var btn_prs: StyleBoxFlat = make_panel_style(BG_BTN_PRESSED, Color("#7dd3fc"), 1, 4, 12, 7)
	btn_prs.border_width_left = 3
	var btn_dis: StyleBoxFlat = make_panel_style(BG_BTN_DISABLED, BORDER_SLATE, 1, 4, 12, 7)
	var btn_foc: StyleBoxFlat = make_panel_style(Color(0, 0, 0, 0), Color(0.22, 0.74, 0.97, 0.55), 1, 4, 12, 7)

	t.set_stylebox("normal", "Button", btn_norm)
	t.set_stylebox("hover", "Button", btn_hov)
	t.set_stylebox("pressed", "Button", btn_prs)
	t.set_stylebox("disabled", "Button", btn_dis)
	t.set_stylebox("focus", "Button", btn_foc)
	t.set_color("font_color", "Button", TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)
	t.set_font_size("font_size", "Button", 14)

	# ProgressBar
	var bar_bg: StyleBoxFlat = make_panel_style(BG_TRACK, BORDER_SLATE, 1, 3, 0, 0)
	var bar_fill: StyleBoxFlat = make_panel_style(BORDER_CYAN, Color(0, 0, 0, 0), 0, 2, 0, 0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	# LineEdit & TextEdit
	var input_sb: StyleBoxFlat = make_panel_style(Color(0.03, 0.05, 0.09, 0.96), Color(0.22, 0.74, 0.97, 0.40), 1, 4, 10, 6)
	var input_foc: StyleBoxFlat = make_panel_style(Color(0.04, 0.07, 0.12, 0.98), BORDER_CYAN, 1, 4, 10, 6)
	t.set_stylebox("normal", "LineEdit", input_sb)
	t.set_stylebox("focus", "LineEdit", input_foc)
	t.set_color("font_color", "LineEdit", TEXT_PRIMARY)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	t.set_stylebox("normal", "TextEdit", input_sb)
	t.set_stylebox("focus", "TextEdit", input_foc)
	t.set_color("font_color", "TextEdit", TEXT_PRIMARY)

	# HSeparator
	var sep_sb: StyleBoxLine = StyleBoxLine.new()
	sep_sb.color = Color(0.22, 0.74, 0.97, 0.25)
	sep_sb.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep_sb)

	# Scrollbar styling
	var sb_track: StyleBoxFlat = make_panel_style(Color(0.03, 0.05, 0.09, 0.7), Color(0, 0, 0, 0), 0, 3, 2, 2)
	var sb_grab: StyleBoxFlat = make_panel_style(Color(0.22, 0.74, 0.97, 0.45), Color(0, 0, 0, 0), 0, 3, 0, 0)
	var sb_grab_h: StyleBoxFlat = make_panel_style(Color(0.22, 0.74, 0.97, 0.80), Color(0, 0, 0, 0), 0, 3, 0, 0)
	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_h)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_h)

	# HSlider
	var sl_track: StyleBoxFlat = make_panel_style(BG_TRACK, BORDER_SLATE, 1, 3, 0, 4)
	var sl_fill: StyleBoxFlat = make_panel_style(BORDER_CYAN, Color(0, 0, 0, 0), 0, 3, 0, 4)
	t.set_stylebox("slider", "HSlider", sl_track)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)

	# TooltipPanel
	var tip_sb: StyleBoxFlat = make_panel_style(Color(0.03, 0.05, 0.10, 0.96), BORDER_CYAN, 1, 4, 10, 6)
	t.set_stylebox("panel", "TooltipPanel", tip_sb)
	t.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)

	_cached_theme = t
	return t


static func font_size(base_px: int) -> int:
	return maxi(8,roundi(float(base_px)*_accessibility_text_scale))


static func set_accessibility_text_scale(value: float) -> void:
	_accessibility_text_scale=clampf(value,0.85,1.5)


static func _make_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	var fv: FontVariation = FontVariation.new()
	fv.base_font = load(path)
	var fbs: Array[Font] = []
	if ResourceLoader.exists("res://assets/fonts/NotoSansSymbols2-Regular.ttf"):
		fbs.append(load("res://assets/fonts/NotoSansSymbols2-Regular.ttf"))
	if ResourceLoader.exists("res://assets/fonts/NotoEmoji-Regular.ttf"):
		fbs.append(load("res://assets/fonts/NotoEmoji-Regular.ttf"))
	fv.fallbacks = fbs
	return fv


static func make_panel_style(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius: int = 4,
	pad_h: int = 10,
	pad_v: int = 8,
	left_accent_w: int = -1,
	top_accent_w: int = -1
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	if left_accent_w >= 0:
		sb.border_width_left = left_accent_w
	if top_accent_w >= 0:
		sb.border_width_top = top_accent_w
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_hud_pill(border_col: Color = BORDER_MUTED, pad_h: int = 12, pad_v: int = 7, left_accent_w: int = 3) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_panel_style(BG_HUD, border_col, 1, 4, pad_h, pad_v, left_accent_w)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 4
	return sb


static func make_card(accent_col: Color = BORDER_MUTED, bg_col: Color = BG_CARD, pad_h: int = 12, pad_v: int = 10, left_w: int = 3) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", make_panel_style(bg_col, accent_col, 1, 4, pad_h, pad_v, left_w))
	return p


static func style_button_accent(btn: Button, accent: Color, active: bool = false) -> void:
	btn.focus_mode = Control.FOCUS_ALL
	var bg_n: Color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.94) if active else Color(accent.r * 0.12, accent.g * 0.12, accent.b * 0.12, 0.92)
	var bg_h: Color = Color(accent.r * 0.30, accent.g * 0.30, accent.b * 0.30, 0.98)
	var bg_p: Color = Color(accent.r * 0.42, accent.g * 0.42, accent.b * 0.42, 1.0)
	var b_col: Color = accent if active else Color(accent.r, accent.g, accent.b, 0.65)
	btn.add_theme_stylebox_override("normal", make_panel_style(bg_n, b_col, 1, 4, 12, 7, 3 if active else 2))
	btn.add_theme_stylebox_override("hover", make_panel_style(bg_h, accent, 1, 4, 12, 7, 3))
	btn.add_theme_stylebox_override("pressed", make_panel_style(bg_p, accent.lightened(0.25), 1, 4, 12, 7, 3))
	btn.add_theme_stylebox_override("focus", make_panel_style(Color(0.03, 0.08, 0.14, 0.96), Color.WHITE, 2, 4, 12, 7, 4))
	btn.add_theme_color_override("font_color", Color.WHITE if active else TEXT_PRIMARY)


static func make_badge(txt: String, accent: Color, font_size: int = 11) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Color = Color(accent.r * 0.18, accent.g * 0.18, accent.b * 0.18, 0.92)
	p.add_theme_stylebox_override("panel", make_panel_style(bg, Color(accent.r, accent.g, accent.b, 0.72), 1, 3, 6, 2))
	var l: Label = Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = txt
	l.add_theme_font_override("font", get_bold_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", accent.lightened(0.18))
	p.add_child(l)
	return p


static func make_section_header(title_txt: String, accent: Color = BORDER_CYAN) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bar: ColorRect = ColorRect.new()
	bar.custom_minimum_size = Vector2(4, 18)
	bar.color = accent
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)

	var lbl: Label = Label.new()
	lbl.text = title_txt.to_upper()
	lbl.add_theme_font_override("font", get_bold_font())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", accent)
	row.add_child(lbl)

	var line: HSeparator = HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


static func make_stat_pill(caption: String, value_txt: String, accent: Color = BORDER_CYAN) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", make_panel_style(BG_CARD, Color(accent.r, accent.g, accent.b, 0.45), 1, 4, 10, 5, 3))
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	p.add_child(hb)
	var cap: Label = Label.new()
	cap.text = caption.to_upper()
	cap.add_theme_font_size_override("font_size", 11)
	cap.add_theme_color_override("font_color", TEXT_SECONDARY)
	hb.add_child(cap)
	var val: Label = Label.new()
	val.text = value_txt
	val.add_theme_font_override("font", get_bold_font())
	val.add_theme_font_size_override("font_size", 13)
	val.add_theme_color_override("font_color", accent.lightened(0.1))
	hb.add_child(val)
	return p


static func get_rarity_color(rarity_name: String) -> Color:
	if Registry.RARITIES.has(rarity_name):
		return Color(str(Registry.RARITIES[rarity_name]["color"]))
	return TEXT_SECONDARY


static func get_element_color(element_name: String) -> Color:
	if Registry.ELEMENTS.has(element_name):
		return Color(str(Registry.ELEMENTS[element_name]["color"]))
	return TEXT_PRIMARY


static func format_mats(mats: Dictionary) -> String:
	if mats.is_empty():
		return "None"
	var parts: Array[String] = []
	for k: String in mats.keys():
		parts.append("%dx %s" % [int(mats[k]), k])
	return ", ".join(parts)


static func responsive_columns(ctrl: Control, desktop: int, compact: int, phone: int) -> int:
	var w: float = ctrl.get_viewport_rect().size.x if ctrl.is_inside_tree() else 1280.0
	if w < 560.0:
		return phone
	if w < 960.0:
		return compact
	return desktop


static func build_modal_shell(
	root: Control,
	title_text: String,
	on_close: Callable,
	subtitle_text: String = "",
	accent_col: Color = BORDER_CYAN
) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.025, 0.055, 0.78)
	root.add_child(dim)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "ModalMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	root.add_child(margin)

	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame_sb: StyleBoxFlat = make_panel_style(BG_DEEP, Color(accent_col.r, accent_col.g, accent_col.b, 0.65), 1, 5, 16, 14, -1, 3)
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	frame_sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", frame_sb)
	margin.add_child(panel)

	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	# Tactical Header Bar
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)

	var accent_bar: ColorRect = ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(5, 28)
	accent_bar.color = accent_col
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent_bar)

	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	header.add_child(title_box)

	var title: Label = Label.new()
	title.text = title_text
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", get_bold_font())
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", accent_col.lightened(0.1))
	title_box.add_child(title)

	if not subtitle_text.is_empty():
		var sub: Label = Label.new()
		sub.text = subtitle_text
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", TEXT_SECONDARY)
		title_box.add_child(sub)

	var close_btn: Button = Button.new()
	close_btn.text = "CLOSE [Esc]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	style_button_accent(close_btn, ACCENT_RED, false)
	close_btn.pressed.connect(on_close)
	header.add_child(close_btn)

	var sep: HSeparator = HSeparator.new()
	outer.add_child(sep)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# Keep modal margins tight on phone viewports
	var update_margins: Callable = func() -> void:
		if not is_instance_valid(root) or not root.is_inside_tree():
			return
		var sz: Vector2 = root.get_viewport_rect().size
		var pad_x: int = 8 if sz.x < 560.0 else (16 if sz.x < 960.0 else 28)
		var pad_y: int = 8 if sz.y < 500.0 else (14 if sz.y < 660.0 else 22)
		margin.add_theme_constant_override("margin_left", pad_x)
		margin.add_theme_constant_override("margin_right", pad_x)
		margin.add_theme_constant_override("margin_top", pad_y)
		margin.add_theme_constant_override("margin_bottom", pad_y)
		title.add_theme_font_size_override("font_size", 16 if sz.x < 560.0 else 20)
	root.resized.connect(update_margins)
	update_margins.call()

	return body
