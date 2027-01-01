extends Control
## Overhauled AAA Sci-Fi Tactical HUD:
## - Top-Left: Status Pill (Sector, Level, Credits, Essence, Trophies, Drone telemetry)
## - Top-Center: Live Tactical Compass, Raid Timer / Storm Collapse / Heat / Extraction bar, Boss Health Bar with phase markers
## - Top-Right: Compact Quick Menu action pills + NextGoalWidget
## - Center: Contextual [E] Interact Pill + fading Kill/Loot Toast Feed + ReticleOverlay
## - Bottom-Left: Segmented Health / Shield / Stamina Vitals Card + active Buff Pills
## - Bottom-Center: 4 Ability Cards (Z/Q/F/G) with cooldown sweeps + Crisp Hotbar (1-9) with rarity bars
## - Bottom-Right: Weapon & Ammo Card (Element pill, large Mag readout, Reload bar, Durability) + Vehicle Telemetry

const NEXT_GOAL_SCENE: PackedScene = preload("res://ui/NextGoalWidget.tscn")
const RETICLE_SCRIPT: Script = preload("res://ui/reticle_overlay.gd")
const Catalog: Script = preload("res://ui/construction_catalog.gd")

var _world: Node3D = null
var _reticle: Control
var _margin: MarginContainer

# Top-Left Status Pill
var _sector_lbl: Label
var _level_lbl: Label
var _diff_badge: PanelContainer
var _diff_lbl: Label
var _cr_lbl: Label
var _ess_lbl: Label
var _tr_lbl: Label
var _drone_pill: PanelContainer
var _drone_lbl: Label
var _companion_pill: PanelContainer
var _companion_lbl: Label
var _threat_pill: PanelContainer
var _threat_lbl: Label
var _haul_lbl: Label
var _last_threat_tier: int = -1
var _event_ticker_pill: PanelContainer
var _event_ticker_lbl: Label
var _contract_ticker_lbl: Label

# Top-Center Compass, Raid Telemetry & Boss Bar
var _compass_panel: PanelContainer
var _compass_strip: Control
var _raid_panel: PanelContainer
var _radio_banner: PanelContainer
var _radio_title_lbl: Label
var _radio_body_lbl: Label
var _radio_timer: float = 0.0
var _raid_timer_lbl: Label
var _storm_bar: ProgressBar
var _storm_lbl: Label
var _heat_lbl: Label
var _extract_bar_box: VBoxContainer
var _extract_bar: ProgressBar
var _extract_lbl: Label
var _boss_panel: PanelContainer
var _boss_name_lbl: Label
var _boss_phase_lbl: Label
var _boss_hp_lbl: Label
var _boss_bar: ProgressBar

# Top-Right
var _quick_bar: HFlowContainer
var _next_goal: Control

# Center Prompt & Toast Feed
var _prompt_pill: PanelContainer
var _prompt_lbl: Label
var _feed_box: VBoxContainer
var _feed_entries: Array[Dictionary] = []

# Bottom-Left Vitals & Buffs
var _vitals_panel: PanelContainer
var _buff_flow: HFlowContainer
var _armor_status: Control
var _armor_scale := 1.0
var _armor_flash := 0.0
var _hit_slot := ""
var _sh_bar: ProgressBar
var _hp_bar: ProgressBar
var _st_bar: ProgressBar
var _sh_val_lbl: Label
var _hp_val_lbl: Label
var _st_val_lbl: Label
var _hp_fill_sb: StyleBoxFlat
var _last_buff_sig: String = ""
var _hud_refresh_elapsed: float = 0.0

# Bottom-Center Abilities & Hotbar
var _ability_cards: Dictionary = {} # slot -> {panel, name_lbl, cd_bar, cd_lbl, key_badge}
var _ability_row: HBoxContainer
var _ability_energy_lbl: Label
var _hotbar_box: HFlowContainer

# Bottom-Right Weapon & Vehicle
var _weapon_panel: PanelContainer
var _right_stack: VBoxContainer
var _weapon_name_lbl: Label
var _weapon_elem_badge: PanelContainer
var _weapon_elem_lbl: Label
var _ammo_big_lbl: Label
var _ammo_sub_lbl: Label
var _reload_bar: ProgressBar
var _dur_lbl: Label
var _vehicle_panel: PanelContainer
var _vehicle_lbl: Label
var _vehicle_bat_bar: ProgressBar
var _vehicle_cargo_btn: Button

# Raid Gadgets & Quick Potions HUD strip
var _gadget_bar: HBoxContainer
var _build_bar: PanelContainer
var _build_slots: GridContainer
var _build_preview: Label
var _build_signature: String = ""
var _overlay_btn: Button
var _build_prefab_btns: Dictionary = {} # prefab_id -> {btn: Button, cost: Dictionary, name: String}
var _build_piece_btns: Dictionary = {} # piece_id -> Button
var _build_subtool_btns: Dictionary = {} # tool_id -> Button
var _power_pill: PanelContainer
var _power_lbl: Label
var _inspect_card: PanelContainer
var _inspect_title_lbl: Label
var _inspect_theme_lbl: Label
var _inspect_hp_bar: ProgressBar
var _inspect_hp_lbl: Label
var _inspect_power_lbl: Label
var _inspect_cost_lbl: Label
var _ghost_banner: PanelContainer
var _ghost_lbl: Label

# Chrono-Hack Vault Minigame Overlay
var _hack_panel: PanelContainer
var _hack_bar: Control
var _hack_status_lbl: Label
var _hack_bypass_btn: Button
var _hack_active: bool = false
var _hack_vault: Dictionary = {}
var _hack_locks_done: int = 0
var _hack_cursor: float = 0.0
var _hack_dir: float = 1.0
var _hack_zone_start: float = 0.38
var _hack_zone_width: float = 0.22
var _hack_flash_t: float = 0.0
var _hack_flash_col: Color = Color.TRANSPARENT

# Tarkov Core HUD Elements: Trauma Pills, Bleed Vignette, Timed Medical Channel, Weight & EXFILS [O] Panel
var _bleed_vignette: ColorRect
var _bleed_pulse_t: float = 0.0
var _trauma_flow: HFlowContainer
var _bleed_pill: PanelContainer
var _fracture_pill: PanelContainer
var _med_panel: PanelContainer
var _med_lbl: Label
var _med_bar: ProgressBar
var _navigation: Label
var _weight_lbl: Label


class ChronoHackBar extends Control:
	var cursor: float = 0.0
	var zone_start: float = 0.38
	var zone_width: float = 0.22
	var locks_done: int = 0
	var flash_col: Color = Color.TRANSPARENT
	var flash_t: float = 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 20.0 or h < 10.0:
			return
		# Track background
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.07, 0.13, 0.96))
		# Sweet-spot zone
		var zx: float = zone_start * w
		var zw: float = zone_width * w
		draw_rect(Rect2(Vector2(zx, 2.0), Vector2(zw, h - 4.0)), Color(0.98, 0.75, 0.14, 0.42))
		draw_rect(Rect2(Vector2(zx, 2.0), Vector2(zw, h - 4.0)), UiTheme.ACCENT_AMBER, false, 2.0)
		# Moving cursor bar
		var cx: float = clampf(cursor * w, 3.0, w - 3.0)
		draw_rect(Rect2(Vector2(cx - 3.0, 0.0), Vector2(6.0, h)), UiTheme.BORDER_CYAN)
		draw_rect(Rect2(Vector2(cx - 1.0, 0.0), Vector2(2.0, h)), Color.WHITE)
		# Miss/Hit feedback flash
		if flash_t > 0.0:
			var fc: Color = flash_col
			fc.a = clampf(flash_t * 2.5, 0.0, 0.55)
			draw_rect(Rect2(Vector2.ZERO, size), fc)
		draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BORDER_CYAN, false, 1.5)


class CompassStrip extends Control:
	var yaw_deg: float = 0.0
	var markers: Array[Dictionary] = [] # {deg: float, color: Color, tag: String}

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 40.0:
			return
		var cx: float = w * 0.5
		var fov_span: float = 130.0
		var px_per_deg: float = w / fov_span
		var font: Font = UiTheme.get_bold_font()
		var cardinals: Dictionary = {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

		# Subtle baseline
		draw_line(Vector2(6.0, h - 4.0), Vector2(w - 6.0, h - 4.0), Color(0.22, 0.74, 0.97, 0.25), 1.0)

		var start_deg: int = int(floor((yaw_deg - fov_span * 0.5) / 15.0)) * 15
		var end_deg: int = int(ceil((yaw_deg + fov_span * 0.5) / 15.0)) * 15
		for d: int in range(start_deg, end_deg + 1, 15):
			var diff: float = float(d) - yaw_deg
			var x: float = cx + diff * px_per_deg
			if x < 10.0 or x > w - 10.0:
				continue
			var edge_fade: float = clampf(1.0 - absf(x - cx) / (w * 0.5), 0.15, 1.0)
			var norm_d: int = ((d % 360) + 360) % 360
			if cardinals.has(norm_d):
				var label_s: String = str(cardinals[norm_d])
				var is_main: bool = (norm_d % 90 == 0)
				var col: Color = UiTheme.BORDER_CYAN if norm_d == 0 else (UiTheme.TEXT_PRIMARY if is_main else UiTheme.TEXT_SECONDARY)
				col.a = edge_fade
				draw_line(Vector2(x, h - 9.0), Vector2(x, h - 3.0), col, 1.8 if is_main else 1.2)
				if font != null:
					var fsz: int = UiTheme.font_size(12 if is_main else 10)
					var tw: float = font.get_string_size(label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
					draw_string(font, Vector2(x - tw * 0.5, 13.0), label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, col)
			else:
				draw_line(Vector2(x, h - 7.0), Vector2(x, h - 3.0), Color(0.58, 0.64, 0.72, 0.55 * edge_fade), 1.0)

		# POI / Boss / Extraction Markers
		for m: Dictionary in markers:
			var mdeg: float = float(m.get("deg", 0.0))
			var diff: float = wrapf(mdeg - yaw_deg, -180.0, 180.0)
			var x: float = clampf(cx + diff * px_per_deg, 10.0, w - 10.0)
			var mcol: Color = m.get("color", UiTheme.ACCENT_AMBER)
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(x, h - 13.0), Vector2(x + 4.0, h - 9.0),
				Vector2(x, h - 5.0), Vector2(x - 4.0, h - 9.0),
			])
			draw_colored_polygon(pts, mcol)

		# Center heading caret & numeric degree readout
		var caret: PackedVector2Array = PackedVector2Array([
			Vector2(cx, h - 2.0), Vector2(cx - 4.5, h + 3.0), Vector2(cx + 4.5, h + 3.0),
		])
		draw_colored_polygon(caret, UiTheme.BORDER_CYAN)


class BarTicksOverlay extends Control:
	var segments: int = 5
	var phase_markers: bool = false

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 2.0:
			return
		if phase_markers:
			for frac: float in [0.333, 0.666]:
				var x: float = size.x * frac
				draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.03, 0.05, 0.09, 0.92), 2.5)
				draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.98, 0.75, 0.14, 0.85), 1.0)
		else:
			for i: int in range(1, segments):
				var x: float = size.x * (float(i) / float(segments))
				draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.03, 0.05, 0.09, 0.55), 1.5)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_hud()
	_refresh_hotbar()
	_apply_responsive_layout()
	resized.connect(_apply_responsive_layout)
	EventBus.notification_pushed.connect(_push_feed)
	EventBus.raid_event_triggered.connect(_on_raid_event_triggered)
	EventBus.active_weapon_changed.connect(func(_s: int, _w: String) -> void: _refresh_hotbar())
	EventBus.inventory_changed.connect(_refresh_hotbar)


func set_world(w: Node3D) -> void:
	if is_instance_valid(_world) and _world.has_signal("vault_hack_requested"):
		if _world.is_connected("vault_hack_requested", start_vault_hack):
			_world.disconnect("vault_hack_requested", start_vault_hack)
	_world = w
	_close_vault_hack(false)
	if is_instance_valid(_world) and _world.has_signal("vault_hack_requested"):
		_world.connect("vault_hack_requested", start_vault_hack)
	_refresh_hotbar()


func _build_hud() -> void:
	# Pulsing crimson screen-edge bleeding indicator
	_bleed_vignette = ColorRect.new()
	_bleed_vignette.name = "BleedVignette"
	_bleed_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bleed_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bleed_vignette.color = Color(0.88, 0.08, 0.16, 0.0)
	_bleed_vignette.visible = false
	add_child(_bleed_vignette)

	# Exact screen-centered Reticle & Scope Overlay
	_reticle = Control.new()
	_reticle.name = "ReticleOverlay"
	_reticle.set_script(RETICLE_SCRIPT)
	add_child(_reticle)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 16)
	_margin.add_theme_constant_override("margin_right", 16)
	_margin.add_theme_constant_override("margin_top", 12)
	_margin.add_theme_constant_override("margin_bottom", 14)
	add_child(_margin)

	var root_v: VBoxContainer = VBoxContainer.new()
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_theme_constant_override("separation", 6)
	_margin.add_child(root_v)

	# ==================== TOP ROW ====================
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	root_v.add_child(top_row)

	# --- TOP-LEFT: Status Pill + Drone Telemetry ---
	var left_top: VBoxContainer = VBoxContainer.new()
	left_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top.add_theme_constant_override("separation", 5)
	top_row.add_child(left_top)

	var status_pill: PanelContainer = PanelContainer.new()
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	status_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_MUTED, 12, 7, 3))
	left_top.add_child(status_pill)

	var sp_v: VBoxContainer = VBoxContainer.new()
	sp_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_v.add_theme_constant_override("separation", 3)
	status_pill.add_child(sp_v)

	var sp_r1: HBoxContainer = HBoxContainer.new()
	sp_r1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_r1.add_theme_constant_override("separation", 6)
	sp_v.add_child(sp_r1)

	_sector_lbl = _hud_label("HOME CITADEL", 14, UiTheme.TEXT_PRIMARY, true)
	sp_r1.add_child(_sector_lbl)

	var lv_badge: PanelContainer = UiTheme.make_badge("LV.1", UiTheme.BORDER_CYAN, 11)
	_level_lbl = lv_badge.get_child(0) as Label
	sp_r1.add_child(lv_badge)

	_diff_badge = UiTheme.make_badge("STANDARD", UiTheme.ACCENT_GREEN, 10)
	_diff_lbl = _diff_badge.get_child(0) as Label
	_diff_badge.visible = false
	sp_r1.add_child(_diff_badge)

	var sp_r2: HBoxContainer = HBoxContainer.new()
	sp_r2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_r2.add_theme_constant_override("separation", 10)
	sp_v.add_child(sp_r2)

	_cr_lbl = _hud_label("CR 650", 12, UiTheme.ACCENT_AMBER, true)
	_ess_lbl = _hud_label("ESS 120", 12, UiTheme.ACCENT_PURPLE, true)
	_tr_lbl = _hud_label("TROPHIES 0/12", 12, UiTheme.ACCENT_GREEN, true)
	sp_r2.add_child(_cr_lbl)
	sp_r2.add_child(_ess_lbl)
	sp_r2.add_child(_tr_lbl)

	_drone_pill = PanelContainer.new()
	_drone_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drone_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_drone_pill.visible = false
	_drone_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(Color(0.13, 0.83, 0.93, 0.6), 10, 4, 3))
	_drone_lbl = _hud_label("", 11, UiTheme.ACCENT_TEAL, true)
	_drone_pill.add_child(_drone_lbl)
	left_top.add_child(_drone_pill)

	_companion_pill = PanelContainer.new()
	_companion_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_companion_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_companion_pill.visible = false
	_companion_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_PURPLE, 10, 4, 3))
	_companion_lbl = _hud_label("", 11, UiTheme.ACCENT_PURPLE, true)
	_companion_pill.add_child(_companion_lbl)
	left_top.add_child(_companion_pill)

	_threat_pill = PanelContainer.new()
	_threat_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threat_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_threat_pill.visible = false
	_threat_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_GREEN, 10, 5, 3))
	var th_hb: HBoxContainer = HBoxContainer.new()
	th_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th_hb.add_theme_constant_override("separation", 10)
	_threat_pill.add_child(th_hb)
	_threat_lbl = _hud_label("GREEN ZONE · LOW RISK", 11, UiTheme.ACCENT_GREEN, true)
	_haul_lbl = _hud_label("HAUL $0", 12, UiTheme.ACCENT_AMBER, true)
	_weight_lbl = _hud_label("0.0/32kg LIGHT", 11, UiTheme.ACCENT_GREEN, true)
	th_hb.add_child(_threat_lbl)
	th_hb.add_child(_haul_lbl)
	th_hb.add_child(_weight_lbl)
	left_top.add_child(_threat_pill)

	# Compact Active Event / Objective Ticker (top-left below Threat Zone badge)
	_event_ticker_pill = PanelContainer.new()
	_event_ticker_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_ticker_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_event_ticker_pill.visible = false
	_event_ticker_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER, 10, 5, 3))
	var ev_vb: VBoxContainer = VBoxContainer.new()
	ev_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ev_vb.add_theme_constant_override("separation", 2)
	_event_ticker_pill.add_child(ev_vb)
	_event_ticker_lbl = _hud_label("", 11, UiTheme.ACCENT_AMBER, true)
	_contract_ticker_lbl = _hud_label("", 10, UiTheme.TEXT_SECONDARY, false)
	ev_vb.add_child(_event_ticker_lbl)
	ev_vb.add_child(_contract_ticker_lbl)
	left_top.add_child(_event_ticker_pill)

	# --- TOP-CENTER: Compass, Raid Telemetry & Boss Health Bar ---
	var center_top: VBoxContainer = VBoxContainer.new()
	center_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_top.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_top.add_theme_constant_override("separation", 5)
	top_row.add_child(center_top)

	_compass_panel = PanelContainer.new()
	_compass_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_panel.custom_minimum_size = Vector2(280, 30)
	_compass_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_MUTED, 8, 3, 1))
	center_top.add_child(_compass_panel)

	_compass_strip = CompassStrip.new()
	_compass_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_strip.custom_minimum_size = Vector2(260, 22)
	_compass_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compass_panel.add_child(_compass_strip)

	# Raid Telemetry Bar (Storm Collapse + Timer + Heat + Extraction)
	_raid_panel = PanelContainer.new()
	_raid_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid_panel.visible = false
	_raid_panel.custom_minimum_size = Vector2(280, 0)
	_raid_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(Color(0.22, 0.74, 0.97, 0.50), 10, 6, 1))
	center_top.add_child(_raid_panel)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_theme_constant_override("separation", 4)
	_raid_panel.add_child(rv)

	var rt_row: HBoxContainer = HBoxContainer.new()
	rt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt_row.add_theme_constant_override("separation", 8)
	rv.add_child(rt_row)

	_raid_timer_lbl = _hud_label("00:00", 12, UiTheme.TEXT_PRIMARY, true)
	_storm_lbl = _hud_label("STORM 760m", 11, UiTheme.BORDER_CYAN, true)
	_storm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_storm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heat_lbl = _hud_label("HEAT 0%", 11, UiTheme.ACCENT_AMBER, true)
	rt_row.add_child(_raid_timer_lbl)
	rt_row.add_child(_storm_lbl)
	rt_row.add_child(_heat_lbl)

	_storm_bar = _make_segmented_bar(UiTheme.BORDER_CYAN, 7, 6, false)
	rv.add_child(_storm_bar)
	_navigation = _hud_label("",12,UiTheme.ACCENT_AMBER,true)
	_navigation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_navigation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_navigation)

	_extract_bar_box = VBoxContainer.new()
	_extract_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_bar_box.visible = false
	_extract_bar_box.add_theme_constant_override("separation", 2)
	rv.add_child(_extract_bar_box)

	_extract_lbl = _hud_label("EXTRACTING 0.0 / 12s", 11, UiTheme.ACCENT_GREEN, true)
	_extract_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_extract_bar_box.add_child(_extract_lbl)
	_extract_bar = _make_segmented_bar(UiTheme.ACCENT_GREEN, 8, 4, false)
	_extract_bar_box.add_child(_extract_bar)

	# Radio Callout Banner for RaidDirector dynamic mid-raid events
	_radio_banner = PanelContainer.new()
	_radio_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio_banner.visible = false
	_radio_banner.custom_minimum_size = Vector2(340, 0)
	_radio_banner.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER, 12, 7, 3))
	center_top.add_child(_radio_banner)
	var rad_vb: VBoxContainer = VBoxContainer.new()
	rad_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rad_vb.add_theme_constant_override("separation", 2)
	_radio_banner.add_child(rad_vb)
	_radio_title_lbl = _hud_label("RADIO CALLOUT", 12, UiTheme.ACCENT_AMBER, true)
	_radio_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_body_lbl = _hud_label("", 11, UiTheme.TEXT_PRIMARY, false)
	_radio_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rad_vb.add_child(_radio_title_lbl)
	rad_vb.add_child(_radio_body_lbl)

	# Boss Health Bar
	_boss_panel = PanelContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.visible = false
	_boss_panel.custom_minimum_size = Vector2(320, 0)
	_boss_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(Color(0.98, 0.44, 0.52, 0.72), 12, 7, 1))
	center_top.add_child(_boss_panel)

	var bv: VBoxContainer = VBoxContainer.new()
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(bv)

	var bh: HBoxContainer = HBoxContainer.new()
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh.add_theme_constant_override("separation", 6)
	bv.add_child(bh)

	_boss_name_lbl = _hud_label("APEX BOSS", 13, UiTheme.ACCENT_AMBER, true)
	_boss_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(_boss_name_lbl)

	var ph_badge: PanelContainer = UiTheme.make_badge("PHASE 1", UiTheme.ACCENT_RED, 10)
	_boss_phase_lbl = ph_badge.get_child(0) as Label
	bh.add_child(ph_badge)

	_boss_hp_lbl = _hud_label("1800 / 1800", 11, UiTheme.TEXT_PRIMARY, true)
	bh.add_child(_boss_hp_lbl)

	_boss_bar = _make_segmented_bar(UiTheme.ACCENT_RED, 12, 3, true)
	bv.add_child(_boss_bar)

	# --- TOP-RIGHT: Quick Menu Pills & NextGoalWidget ---
	var right_top: VBoxContainer = VBoxContainer.new()
	right_top.mouse_filter = Control.MOUSE_FILTER_PASS
	right_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top.add_theme_constant_override("separation", 6)
	top_row.add_child(right_top)

	_quick_bar = HFlowContainer.new()
	_quick_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_quick_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_bar.alignment = FlowContainer.ALIGNMENT_END
	_quick_bar.add_theme_constant_override("h_separation", 5)
	_quick_bar.add_theme_constant_override("v_separation", 4)
	right_top.add_child(_quick_bar)

	var quick_defs: Array[Array] = [
		["Hub [K]", "hub_command", UiTheme.BORDER_CYAN],
		["Build [B]", "construction", UiTheme.ACCENT_TEAL],
		["Bag [Tab]", "inventory", UiTheme.ACCENT_AMBER],
		["Map [M]", "tactical_map", UiTheme.ACCENT_TEAL],
		["Exfils [O]", "_toggle_exfils", UiTheme.ACCENT_GREEN],
		["Craft", "workbench", UiTheme.ACCENT_GREEN],
		["Diag [F9]", "", UiTheme.TEXT_SECONDARY],
	]
	for qd: Array in quick_defs:
		var btn: Button = Button.new()
		btn.text = str(qd[0])
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		if UiTheme.is_touch():
			btn.custom_minimum_size.y = 42
		var qcol: Color = qd[2]
		btn.add_theme_stylebox_override("normal", UiTheme.make_panel_style(UiTheme.BG_HUD, Color(qcol.r, qcol.g, qcol.b, 0.55), 1, 4, 9, 5))
		btn.add_theme_stylebox_override("hover", UiTheme.make_panel_style(UiTheme.BG_BTN_HOVER, qcol, 1, 4, 9, 5))
		btn.add_theme_stylebox_override("pressed", UiTheme.make_panel_style(UiTheme.BG_BTN_PRESSED, qcol.lightened(0.2), 1, 4, 9, 5))
		var target_id: String = str(qd[1])
		btn.pressed.connect(func() -> void:
			if target_id.is_empty():
				var diag: Control = get_parent().get_node_or_null("DiagnosticsOverlay") as Control
				if diag != null:
					diag.visible = not diag.visible
					if diag.visible:
						Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
					elif not DisplayServer.is_touchscreen_available() and not GameState.session.is_debrief() and not GameState.session.is_settling():
						Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				return
			if GameState.session.is_settling() or GameState.session.is_debrief():
				return
			if target_id == "_toggle_exfils":
				toggle_exfils_panel()
			elif target_id == "workbench" and GameState.session.is_active():
				EventBus.station_opened.emit("field_craft")
			else:
				EventBus.station_opened.emit(target_id)
		)
		_quick_bar.add_child(btn)

	_next_goal = NEXT_GOAL_SCENE.instantiate()
	_next_goal.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_top.add_child(_next_goal)

	# ==================== MIDDLE: Toast Feed & Contextual [E] Prompt ====================
	var mid_box: Control = Control.new()
	mid_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(mid_box)

	_feed_box = VBoxContainer.new()
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_feed_box.offset_top = -90
	_feed_box.offset_right = 340
	_feed_box.add_theme_constant_override("separation", 4)
	mid_box.add_child(_feed_box)

	# Center-Screen Timed Medical Channel Progress Bar
	_med_panel = PanelContainer.new()
	_med_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_med_panel.visible = false
	_med_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_med_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_med_panel.offset_top = 46
	_med_panel.offset_bottom = 98
	_med_panel.custom_minimum_size = Vector2(310, 0)
	_med_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_GREEN, 12, 7, 3))
	mid_box.add_child(_med_panel)

	var med_v: VBoxContainer = VBoxContainer.new()
	med_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_v.add_theme_constant_override("separation", 4)
	_med_panel.add_child(med_v)
	_med_lbl = _hud_label("APPLYING FIELD MEDKIT... 2.5s", 12, UiTheme.ACCENT_GREEN, true)
	_med_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	med_v.add_child(_med_lbl)
	_med_bar = _make_segmented_bar(UiTheme.ACCENT_GREEN, 9, 5, false)
	med_v.add_child(_med_bar)
	var med_hint: Label = _hud_label("[LMB / SHIFT] CANCEL SAFELY", 9, UiTheme.TEXT_SECONDARY, true)
	med_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	med_v.add_child(med_hint)

	_prompt_pill = PanelContainer.new()
	_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.visible = false
	_prompt_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_pill.offset_top = -54
	_prompt_pill.offset_bottom = -16
	_prompt_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER, 14, 7, 3))
	mid_box.add_child(_prompt_pill)

	var pr_hb: HBoxContainer = HBoxContainer.new()
	pr_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pr_hb.add_theme_constant_override("separation", 8)
	_prompt_pill.add_child(pr_hb)
	pr_hb.add_child(UiTheme.make_badge("E", UiTheme.ACCENT_AMBER, 12))
	_prompt_lbl = _hud_label("", 14, UiTheme.TEXT_PRIMARY, true)
	pr_hb.add_child(_prompt_lbl)

	# Compact Chrono-Hack Vault Timing Bar Overlay (3 sweet-spot locks + Keycard Bypass)
	_hack_panel = PanelContainer.new()
	_hack_panel.visible = false
	_hack_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hack_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hack_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hack_panel.custom_minimum_size = Vector2(380, 0)
	_hack_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER, 16, 12, 3))
	mid_box.add_child(_hack_panel)

	var hv: VBoxContainer = VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	_hack_panel.add_child(hv)

	var htitle: Label = _hud_label("CHRONO-HACK VAULT TERMINAL", 15, UiTheme.ACCENT_AMBER, true)
	htitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(htitle)

	_hack_status_lbl = _hud_label("LOCK 1 / 3  •  HIT [SPACE] OR [LOCK] IN GOLD ZONE", 11, UiTheme.TEXT_PRIMARY, true)
	_hack_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(_hack_status_lbl)

	_hack_bar = ChronoHackBar.new()
	_hack_bar.custom_minimum_size = Vector2(340, 28)
	_hack_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_hack_bar)

	var hbtns: HBoxContainer = HBoxContainer.new()
	hbtns.alignment = BoxContainer.ALIGNMENT_CENTER
	hbtns.add_theme_constant_override("separation", 8)
	hv.add_child(hbtns)

	var lock_btn: Button = Button.new()
	lock_btn.text = "LOCK [SPACE]"
	lock_btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button_accent(lock_btn, UiTheme.BORDER_CYAN, true)
	lock_btn.pressed.connect(_attempt_vault_lock)
	hbtns.add_child(lock_btn)

	_hack_bypass_btn = Button.new()
	_hack_bypass_btn.text = "KEYCARD BYPASS"
	_hack_bypass_btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button_accent(_hack_bypass_btn, UiTheme.ACCENT_AMBER, true)
	_hack_bypass_btn.pressed.connect(_bypass_vault_keycard)
	hbtns.add_child(_hack_bypass_btn)

	var abort_btn: Button = Button.new()
	abort_btn.text = "ABORT [ESC]"
	abort_btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button_accent(abort_btn, UiTheme.ACCENT_RED, false)
	abort_btn.pressed.connect(func() -> void: _close_vault_hack(true))
	hbtns.add_child(abort_btn)

	# ==================== BOTTOM ROW ====================
	var bot_row: HBoxContainer = HBoxContainer.new()
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_row.add_theme_constant_override("separation", 12)
	root_v.add_child(bot_row)

	# --- BOTTOM-LEFT: Trauma Pills (BLEEDING / FRACTURE) + Buff Pills + Vitals Cluster ---
	var left_bot: VBoxContainer = VBoxContainer.new()
	left_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_bot.size_flags_vertical = Control.SIZE_SHRINK_END
	left_bot.add_theme_constant_override("separation", 5)
	bot_row.add_child(left_bot)

	_trauma_flow = HFlowContainer.new()
	_trauma_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trauma_flow.add_theme_constant_override("h_separation", 5)
	_trauma_flow.add_theme_constant_override("v_separation", 4)
	left_bot.add_child(_trauma_flow)

	_bleed_pill = UiTheme.make_badge("BLEEDING -2.5 HP/s", UiTheme.ACCENT_RED, 10)
	_bleed_pill.visible = false
	_trauma_flow.add_child(_bleed_pill)

	_fracture_pill = UiTheme.make_badge("FRACTURE -22% MOVE", UiTheme.ACCENT_AMBER, 10)
	_fracture_pill.visible = false
	_trauma_flow.add_child(_fracture_pill)

	_buff_flow = HFlowContainer.new()
	_buff_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_flow.add_theme_constant_override("h_separation", 4)
	_buff_flow.add_theme_constant_override("v_separation", 4)
	left_bot.add_child(_buff_flow)

	_vitals_panel = PanelContainer.new()
	_vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_panel.custom_minimum_size = Vector2(236, 0)
	_vitals_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_MUTED, 12, 9, 3))
	left_bot.add_child(_vitals_panel)

	var vit_v: VBoxContainer = VBoxContainer.new()
	vit_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vit_v.add_theme_constant_override("separation", 5)
	_vitals_panel.add_child(vit_v)

	_armor_status = Control.new()
	_armor_status.name = "ArmorStatus"
	_armor_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_armor_status.custom_minimum_size = Vector2(124,29)
	vit_v.add_child(_armor_status)
	_armor_status.owner = self
	_armor_status.unique_name_in_owner = true
	_armor_status.draw.connect(_draw_protection)
	EventBus.inventory_changed.connect(_armor_status.queue_redraw)
	EventBus.armor_hit.connect(_on_armor_hit)

	# Shield row
	var sh_row: HBoxContainer = _make_vital_header("SHIELD", "110/110", UiTheme.BORDER_CYAN)
	_sh_val_lbl = sh_row.get_child(1) as Label
	vit_v.add_child(sh_row)
	_sh_bar = _make_segmented_bar(UiTheme.BORDER_CYAN, 10, 5, false)
	vit_v.add_child(_sh_bar)

	# Health row
	var hp_row: HBoxContainer = _make_vital_header("HEALTH", "160/160", UiTheme.ACCENT_GREEN)
	_hp_val_lbl = hp_row.get_child(1) as Label
	vit_v.add_child(hp_row)
	_hp_bar = _make_segmented_bar(UiTheme.ACCENT_GREEN, 12, 5, false)
	_hp_fill_sb = _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	vit_v.add_child(_hp_bar)

	# Stamina row
	var st_row: HBoxContainer = _make_vital_header("STAMINA", "100%", UiTheme.ACCENT_AMBER)
	_st_val_lbl = st_row.get_child(1) as Label
	vit_v.add_child(st_row)
	_st_bar = _make_segmented_bar(Color("#facc15"), 6, 4, false)
	vit_v.add_child(_st_bar)

	# --- BOTTOM-CENTER: 4 Ability Cards + Raid Gadgets/Potions + Hotbar 1-9 ---
	var center_bot: VBoxContainer = VBoxContainer.new()
	center_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_bot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_bot.size_flags_vertical = Control.SIZE_SHRINK_END
	center_bot.add_theme_constant_override("separation", 6)
	bot_row.add_child(center_bot)

	var ab_row: HBoxContainer = HBoxContainer.new()
	_ability_row = ab_row
	ab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ab_row.add_theme_constant_override("separation", 6)
	center_bot.add_child(ab_row)
	_ability_energy_lbl = _hud_label("ABILITY ENERGY 100/100", 11, UiTheme.ACCENT_PURPLE, true)
	_ability_energy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_bot.add_child(_ability_energy_lbl)

	for slot_info: Array in [["Movement", "Z"], ["Tactical", "Q"], ["Utility", "F"], ["Ultimate", "G"]]:
		var slot_key: String = str(slot_info[0])
		var bind_key: String = str(slot_info[1])
		var card: Dictionary = _build_ability_card(slot_key, bind_key)
		_ability_cards[slot_key] = card
		ab_row.add_child(card["panel"] as Control)

	_ghost_banner = PanelContainer.new()
	_ghost_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost_banner.visible = false
	_ghost_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ghost_banner.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_CYAN, 12, 6, 3))
	center_bot.add_child(_ghost_banner)
	_ghost_lbl = _hud_label("GHOST STAMP | [LMB] Place  [R] Rotate 90°  [RMB/ESC] Cancel", 12, UiTheme.BORDER_CYAN, true)
	_ghost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ghost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ghost_banner.add_child(_ghost_lbl)

	# Pass 23/24: Compact Target Inspect Card (visible in Build Mode Upgrade/Dismantle/Capture sub-modes)
	_inspect_card = PanelContainer.new()
	_inspect_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspect_card.visible = false
	_inspect_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_inspect_card.custom_minimum_size = Vector2(320, 0)
	_inspect_card.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_CYAN, 12, 7, 3))
	center_bot.add_child(_inspect_card)

	var ic_v: VBoxContainer = VBoxContainer.new()
	ic_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic_v.add_theme_constant_override("separation", 3)
	_inspect_card.add_child(ic_v)

	var ic_top: HBoxContainer = HBoxContainer.new()
	ic_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic_top.add_theme_constant_override("separation", 8)
	ic_v.add_child(ic_top)
	_inspect_title_lbl = _hud_label("FOUNDATION", 13, UiTheme.TEXT_PRIMARY, true)
	_inspect_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ic_top.add_child(_inspect_title_lbl)
	_inspect_theme_lbl = _hud_label("T1 TIMBER", 11, UiTheme.ACCENT_AMBER, true)
	ic_top.add_child(_inspect_theme_lbl)

	var ic_hp_row: HBoxContainer = HBoxContainer.new()
	ic_hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic_hp_row.add_theme_constant_override("separation", 6)
	ic_v.add_child(ic_hp_row)
	_inspect_hp_bar = _make_segmented_bar(UiTheme.ACCENT_GREEN, 7, 4, false)
	ic_hp_row.add_child(_inspect_hp_bar)
	_inspect_hp_lbl = _hud_label("240/240", 10, UiTheme.TEXT_PRIMARY, true)
	ic_hp_row.add_child(_inspect_hp_lbl)

	var ic_meta: HBoxContainer = HBoxContainer.new()
	ic_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic_meta.add_theme_constant_override("separation", 10)
	ic_v.add_child(ic_meta)
	_inspect_power_lbl = _hud_label("STRUCTURAL", 10, UiTheme.BORDER_CYAN, true)
	_inspect_power_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ic_meta.add_child(_inspect_power_lbl)
	_inspect_cost_lbl = _hud_label("", 10, UiTheme.ACCENT_AMBER, true)
	ic_meta.add_child(_inspect_cost_lbl)

	_build_bar = PanelContainer.new()
	_build_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_build_bar.visible = false
	_build_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_bar.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_CYAN, 10, 6, 3))
	center_bot.add_child(_build_bar)

	var bb_v: VBoxContainer = VBoxContainer.new()
	bb_v.mouse_filter = Control.MOUSE_FILTER_PASS
	bb_v.add_theme_constant_override("separation", 4)
	_build_bar.add_child(bb_v)

	_build_preview = _hud_label("", 14, UiTheme.TEXT_PRIMARY, true)
	_build_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bb_v.add_child(_build_preview)
	var subtool_row: HFlowContainer = HFlowContainer.new()
	subtool_row.mouse_filter = Control.MOUSE_FILTER_PASS
	subtool_row.alignment = FlowContainer.ALIGNMENT_CENTER
	subtool_row.add_theme_constant_override("h_separation", 5)
	bb_v.add_child(subtool_row)
	var browse: Button = _build_button("Catalogue [G]", UiTheme.ACCENT_TEAL)
	browse.pressed.connect(func() -> void: EventBus.station_opened.emit("construction"))
	subtool_row.add_child(browse)

	var subtool_defs: Array[Array] = [
		["place", "Place", UiTheme.BORDER_CYAN],
		["move", "Move", UiTheme.BORDER_CYAN],
		["upgrade", "Repair / upgrade [U]", UiTheme.ACCENT_GREEN],
		["dismantle", "Dismantle [X]", UiTheme.ACCENT_RED],
		["capture", "Capture", UiTheme.ACCENT_AMBER],
	]
	for st_def: Array in subtool_defs:
		var st_id: String = str(st_def[0])
		var st_label: String = str(st_def[1])
		var st_col: Color = st_def[2]
		var stb: Button = _build_button(st_label, st_col)
		var cap_st: String = st_id
		stb.pressed.connect(func() -> void:
			if is_instance_valid(_world):
				var p_ref: Variant = _world.get("player")
				if is_instance_valid(p_ref):
					p_ref.build_tool = cap_st
					AudioManager.play_sfx("ui_click")
		)
		subtool_row.add_child(stb)
		_build_subtool_btns[st_id] = stb
	_overlay_btn = _build_button("Overlay: Off", UiTheme.ACCENT_TEAL)
	_overlay_btn.pressed.connect(_cycle_overlay)
	subtool_row.add_child(_overlay_btn)
	var manage: Button = _build_button("Manage", UiTheme.ACCENT_AMBER)
	manage.pressed.connect(func() -> void: _world.construction.inspect())
	subtool_row.add_child(manage)

	_power_pill = PanelContainer.new()
	_power_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.TEXT_SECONDARY, 8, 3, 2))
	_power_lbl = _hud_label("GRID OFFLINE", 12, UiTheme.TEXT_SECONDARY, true)
	_power_pill.add_child(_power_lbl)

	var pref_row := HFlowContainer.new()
	pref_row.mouse_filter = Control.MOUSE_FILTER_PASS
	pref_row.alignment = FlowContainer.ALIGNMENT_CENTER
	pref_row.add_theme_constant_override("h_separation", 6)
	bb_v.add_child(pref_row)
	pref_row.add_child(_power_pill)

	var prefab_defs: Array[Array] = [
		["prefab_bunker", "tactical_bunker", "Tactical Bunker"],
		["prefab_turret_nest", "defense_nest", "Defense Nest"],
		["prefab_sky_pad", "extractor_pad", "Extractor Pad"],
	]
	for pdef: Array in prefab_defs:
		var pid_key: String = str(pdef[0])
		var reg_id: String = str(pdef[1])
		var pname: String = str(pdef[2])
		var prefab: Dictionary = {}
		for op: Dictionary in Registry.OUTPOST_PREFABS:
			if str(op.get("id", "")) == reg_id:
				prefab = op
				break
		var pcost: Dictionary = BlueprintEngine.compute_blueprint_meta(prefab).total_cost
		var pb: Button = _build_button(pname, UiTheme.ACCENT_AMBER)
		pb.tooltip_text = UiTheme.format_mats(pcost)
		pb.pressed.connect(func() -> void:
			if is_instance_valid(_world) and _world.has_method("stamp_blueprint"):
				_world.call("stamp_blueprint", prefab)
		)
		pref_row.add_child(pb)
		_build_prefab_btns[pid_key] = {"btn": pb, "cost": pcost, "name": pname,"bp":prefab}

	_build_slots = GridContainer.new()
	_build_slots.columns = 6
	_build_slots.mouse_filter = Control.MOUSE_FILTER_PASS
	_build_slots.add_theme_constant_override("h_separation", 5)
	bb_v.add_child(_build_slots)
	for qid: String in Registry.BUILD_PIECES:
		var spec: Dictionary = Registry.BUILD_PIECES[qid]
		if spec.cat == "Vehicle":
			continue
		var qb: Button = _build_button(str(spec.name), UiTheme.BORDER_CYAN)
		qb.visible = false
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.clip_text = true
		qb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var cap_qid: String = qid
		qb.pressed.connect(func() -> void:
			if is_instance_valid(_world):
				var p_ref: Variant = _world.get("player")
				if is_instance_valid(p_ref):
					p_ref.selected_build_piece = cap_qid
					p_ref.build_tool = "place"
		)
		_build_slots.add_child(qb)
		_build_piece_btns[qid] = qb

	_gadget_bar = HBoxContainer.new()
	_gadget_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_gadget_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_gadget_bar.add_theme_constant_override("separation", 6)
	center_bot.add_child(_gadget_bar)

	_hotbar_box = HFlowContainer.new()
	_hotbar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotbar_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_hotbar_box.add_theme_constant_override("h_separation", 5)
	center_bot.add_child(_hotbar_box)

	# --- BOTTOM-RIGHT: Vehicle Telemetry + Weapon & Ammo Card ---
	var right_bot: VBoxContainer = VBoxContainer.new()
	_right_stack = right_bot
	right_bot.mouse_filter = Control.MOUSE_FILTER_PASS
	right_bot.size_flags_vertical = Control.SIZE_SHRINK_END
	right_bot.add_theme_constant_override("separation", 5)
	bot_row.add_child(right_bot)

	_vehicle_panel = PanelContainer.new()
	_vehicle_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_vehicle_panel.visible = false
	_vehicle_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER, 10, 6, 3))
	right_bot.add_child(_vehicle_panel)

	var vv: VBoxContainer = VBoxContainer.new()
	vv.mouse_filter = Control.MOUSE_FILTER_PASS
	vv.add_theme_constant_override("separation", 3)
	_vehicle_panel.add_child(vv)
	_vehicle_lbl = _hud_label("RIG | 0.0 m/s", 11, UiTheme.ACCENT_AMBER, true)
	vv.add_child(_vehicle_lbl)
	_vehicle_bat_bar = _make_segmented_bar(UiTheme.ACCENT_AMBER, 6, 4, false)
	vv.add_child(_vehicle_bat_bar)

	_vehicle_cargo_btn = Button.new()
	_vehicle_cargo_btn.text = "STASH TO CARGO (0/4)"
	_vehicle_cargo_btn.focus_mode = Control.FOCUS_NONE
	_vehicle_cargo_btn.visible = false
	_vehicle_cargo_btn.add_theme_font_size_override("font_size", 10)
	UiTheme.style_button_accent(_vehicle_cargo_btn, UiTheme.BORDER_CYAN, false)
	_vehicle_cargo_btn.pressed.connect(func() -> void:
		if not is_instance_valid(_world):
			return
		var p_ref: Variant = _world.get("player")
		if not is_instance_valid(p_ref):
			return
		var mv: Variant = p_ref.get("mounted_contraption")
		if is_instance_valid(mv) and mv.has_method("toggle_cargo_transfer"):
			var res: Dictionary = mv.call("toggle_cargo_transfer")
			var act: String = str(res.get("action", "empty"))
			var cnt: int = int(res.get("count", 0))
			if act == "stashed":
				AudioManager.play_sfx("pickup_chime")
				EventBus.notification_pushed.emit("Stashed %d item stack(s) into Vehicle Cargo Pod!" % cnt, "#38bdf8")
			elif act == "withdrawn":
				AudioManager.play_sfx("pickup_chime")
				EventBus.notification_pushed.emit("Withdrew %d item stack(s) from Vehicle Cargo Pod!" % cnt, "#4ade80")
			else:
				EventBus.notification_pushed.emit("No items to transfer with Cargo Pod.", "#fbbf24")
	)
	vv.add_child(_vehicle_cargo_btn)

	_weapon_panel = PanelContainer.new()
	_weapon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_panel.custom_minimum_size = Vector2(246, 0)
	_weapon_panel.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_CYAN, 12, 9, 3))
	right_bot.add_child(_weapon_panel)

	var wv: VBoxContainer = VBoxContainer.new()
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_theme_constant_override("separation", 3)
	_weapon_panel.add_child(wv)

	var w_top: HBoxContainer = HBoxContainer.new()
	w_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w_top.add_theme_constant_override("separation", 6)
	wv.add_child(w_top)

	_weapon_name_lbl = _hud_label("Vanguard Pulse AR", 13, UiTheme.TEXT_PRIMARY, true)
	_weapon_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_top.add_child(_weapon_name_lbl)

	_weapon_elem_badge = UiTheme.make_badge("KINETIC", UiTheme.TEXT_PRIMARY, 10)
	_weapon_elem_lbl = _weapon_elem_badge.get_child(0) as Label
	w_top.add_child(_weapon_elem_badge)

	var w_mid: HBoxContainer = HBoxContainer.new()
	w_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w_mid.alignment = BoxContainer.ALIGNMENT_END
	w_mid.add_theme_constant_override("separation", 6)
	wv.add_child(w_mid)

	_ammo_big_lbl = _hud_label("36", 26, UiTheme.TEXT_PRIMARY, true)
	_ammo_sub_lbl = _hud_label("/ 36", 14, UiTheme.TEXT_SECONDARY, true)
	_ammo_sub_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	w_mid.add_child(_ammo_big_lbl)
	w_mid.add_child(_ammo_sub_lbl)

	_reload_bar = _make_segmented_bar(UiTheme.BORDER_CYAN, 5, 1, false)
	_reload_bar.visible = false
	wv.add_child(_reload_bar)

	_dur_lbl = _hud_label("PRISTINE 100%", 11, UiTheme.TEXT_SECONDARY, false)
	_dur_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wv.add_child(_dur_lbl)


func _build_button(text: String, color: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", 12)
	btn.custom_minimum_size.y = 42 if UiTheme.is_touch() else 30
	_style_build_button(btn, color, false)
	btn.set_meta("accent", color)
	return btn


func _style_build_button(btn: Button, color: Color, active: bool) -> void:
	UiTheme.style_button_accent(btn, color, active)
	for state: String in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = btn.get_theme_stylebox(state) as StyleBoxFlat
		style.content_margin_left = 8
		style.content_margin_right = 8


func _cycle_overlay() -> void:
	var modes: Array[String] = ["Off", "Power", "Stability"]
	var next: int = (modes.find(str(_world.construction.overlay)) + 1) % modes.size()
	_world.construction.set_overlay(modes[next])


func _update_grid_pill(grid: Dictionary) -> void:
	var produced: float = float(grid.get("total_gen", 0))
	var load: float = float(grid.get("requested", 0))
	var shortfall: float = float(grid.get("unserved", 0))
	var capacity: float = float(grid.get("capacity", 0))
	var text: String = "GRID    %.0f W gen  /  %.0f W load" % [produced, load]
	var tone: Color = UiTheme.ACCENT_GREEN if produced > 0 or load > 0 else UiTheme.TEXT_SECONDARY
	if capacity > 0:
		text += "  /  %.0f%% battery" % (100.0 * float(grid.get("charge", 0)) / capacity)
	if shortfall > 0:
		tone = UiTheme.ACCENT_AMBER
		text += "  /  %.0f W short" % shortfall
	if _power_lbl.text != text:
		_power_lbl.text = text
		_power_lbl.add_theme_color_override("font_color", tone)
		_power_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(tone, 8, 3, 2))


func _sync_build_controls(player: Variant) -> void:
	var active: String = str(player.selected_build_piece)
	var tool: String = str(player.build_tool)
	var slots: Array = GameState.estate.slots
	var kit: bool = GameState.get_total_item_count("Tactical Turret Kit") > 0
	var signature: String = str([slots, active, tool, player.build_theme, kit, GameState.in_raid])
	if signature == _build_signature:
		return
	_build_signature = signature
	for key: String in _build_subtool_btns:
		var btn: Button = _build_subtool_btns[key]
		_style_build_button(btn, btn.get_meta("accent"), tool == key)
	for btn: Button in _build_piece_btns.values():
		btn.hide()
	for index: int in range(slots.size()):
		var key: String = str(slots[index])
		var btn: Button = _build_piece_btns.get(key)
		if btn == null:
			continue
		_build_slots.move_child(btn, index)
		btn.show()
		var name_text: String = str(Registry.BUILD_PIECES[key].name)
		var use_kit: bool = key == "turret" and kit
		btn.text = "%d   %s" % [index + 1, "Turret • kit" if use_kit else name_text]
		var cost: String = "Tactical Turret Kit" if use_kit else UiTheme.format_mats(BuildingEngine.bill(key, str(player.build_theme)))
		btn.disabled = GameState.in_raid and Catalog.restricted(key)
		btn.tooltip_text = name_text + "   /   " + ("Citadel only" if btn.disabled else cost)
		var selected: bool = active == key and tool == "place"
		_style_build_button(btn, UiTheme.ACCENT_GREEN if selected else UiTheme.BORDER_CYAN, selected)


func _build_ability_card(slot_key: String, bind_key: String) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(106, 0)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_HUD, UiTheme.BORDER_MUTED, 1, 4, 7, 5, -1, 2))

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 5)
	vb.add_child(top)

	var kb: PanelContainer = UiTheme.make_badge(bind_key, UiTheme.BORDER_CYAN, 10)
	top.add_child(kb)

	var cd_lbl: Label = _hud_label("RDY", 10, UiTheme.ACCENT_GREEN, true)
	cd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(cd_lbl)

	var name_lbl: Label = _hud_label(slot_key, 11, UiTheme.TEXT_PRIMARY, true)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(name_lbl)

	var cd_bar: ProgressBar = _make_segmented_bar(UiTheme.BORDER_CYAN, 4, 1, false)
	cd_bar.max_value = 1.0
	cd_bar.value = 1.0
	vb.add_child(cd_bar)

	return {
		"panel": panel,
		"name_lbl": name_lbl,
		"cd_bar": cd_bar,
		"cd_lbl": cd_lbl,
		"key_badge": kb,
		"last_elem": "",
		"last_cd_state": false,
	}


func _make_vital_header(title: String, val: String, col: Color) -> HBoxContainer:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = _hud_label(title, 10, UiTheme.TEXT_SECONDARY, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: Label = _hud_label(val, 12, col.lightened(0.15), true)
	hb.add_child(t)
	hb.add_child(v)
	return hb


func _make_segmented_bar(col: Color, h: int, segs: int, is_boss: bool) -> ProgressBar:
	var b: ProgressBar = ProgressBar.new()
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: StyleBoxFlat = UiTheme.make_panel_style(UiTheme.BG_TRACK, UiTheme.BORDER_SLATE, 1, 2, 0, 0)
	var fill: StyleBoxFlat = UiTheme.make_panel_style(col, Color(0, 0, 0, 0), 0, 2, 0, 0)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	if segs > 1 or is_boss:
		var ticks: BarTicksOverlay = BarTicksOverlay.new()
		ticks.segments = segs
		ticks.phase_markers = is_boss
		ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ticks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(ticks)
	return b


func _hud_label(txt: String, sz: int, col: Color, is_bold: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_bold and UiTheme.get_bold_font() != null:
		l.add_theme_font_override("font", UiTheme.get_bold_font())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	return l


func _refresh_hotbar() -> void:
	if not is_instance_valid(_hotbar_box):
		return
	for c: Node in _hotbar_box.get_children():
		c.queue_free()

	var vp_w: float = get_viewport_rect().size.x if is_inside_tree() else 1280.0
	var compact: bool = vp_w < 920.0

	for i: int in range(GameState.hotbar_weapons.size()):
		var wid: String = GameState.hotbar_weapons[i]
		if wid.is_empty():
			continue
		var w: Dictionary = Registry.get_weapon(wid)
		var is_active: bool = (i == GameState.active_hotbar_slot)
		var rar_col: Color = UiTheme.get_rarity_color(str(w.get("rarity", "Common")))
		var elem_col: Color = UiTheme.get_element_color(str(w.get("element", "Kinetic")))

		var slot_p: PanelContainer = PanelContainer.new()
		slot_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.custom_minimum_size = Vector2(96 if compact else 124, 0)
		var bg_c: Color = UiTheme.BG_CARD_ACTIVE if is_active else UiTheme.BG_HUD
		var b_c: Color = UiTheme.BORDER_CYAN if is_active else Color(rar_col.r, rar_col.g, rar_col.b, 0.55)
		slot_p.add_theme_stylebox_override("panel", UiTheme.make_panel_style(bg_c, b_c, 2 if is_active else 1, 4, 7, 5, -1, 3))

		var sv: VBoxContainer = VBoxContainer.new()
		sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_theme_constant_override("separation", 2)
		slot_p.add_child(sv)

		var top_r: HBoxContainer = HBoxContainer.new()
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_theme_constant_override("separation", 4)
		sv.add_child(top_r)

		var num_lbl: Label = _hud_label("[%d]" % (i + 1), 11, UiTheme.BORDER_CYAN if is_active else UiTheme.TEXT_SECONDARY, true)
		top_r.add_child(num_lbl)

		var tag_txt: String = "MELEE" if bool(w.get("is_melee", false)) else str(w.get("class", "ARM")).to_upper()
		var cls_lbl: Label = _hud_label(tag_txt, 9, elem_col.lightened(0.15), true)
		cls_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		top_r.add_child(cls_lbl)

		var wname: String = PackGrid.label("gun:" + wid)
		var name_lbl: Label = _hud_label(wname, 11 if compact else 12, Color.WHITE if is_active else UiTheme.TEXT_PRIMARY, is_active)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sv.add_child(name_lbl)

		_hotbar_box.add_child(slot_p)
	if GameState.in_raid:
		for i in range(4,10):
			var item: String = GameState.kit.shortcuts.get(str(i),"")
			var count := int(GameState.tactical_rig.get(item,0)) + int(GameState.raid_bag.get(item,0))
			if count <= 0: continue
			var key := str({"Field Medkit":"Med", "Bandage Roll":"Wrap", "Nano-Shield Cell":"Cell"}.get(item,item.left(6)))
			var quick := Button.new()
			quick.text = "[%d]\n%s ×%d" % [i,key,count]
			quick.tooltip_text = item
			quick.focus_mode = Control.FOCUS_NONE
			quick.add_theme_font_size_override("font_size",10)
			quick.pressed.connect(func() -> void:
				if is_instance_valid(_world) and is_instance_valid(_world.player): _world.player.use_bound_item(str(i)))
			_hotbar_box.add_child(quick)
	_refresh_gadget_bar()


func _refresh_gadget_bar() -> void:
	if not is_instance_valid(_gadget_bar):
		return
	for c: Node in _gadget_bar.get_children():
		c.queue_free()

	if GameState.in_raid:
		var flares: int = GameState.get_gadget_count("tactical_signal_flare")
		if flares > 0:
			var fb: Button = Button.new()
			fb.text = "FLARE x%d" % flares
			fb.focus_mode = Control.FOCUS_NONE
			fb.add_theme_font_size_override("font_size", 11)
			UiTheme.style_button_accent(fb, UiTheme.ACCENT_AMBER, false)
			fb.pressed.connect(func() -> void:
				if is_instance_valid(_world) and _world.has_method("use_signal_flare"):
					_world.call("use_signal_flare")
			)
			_gadget_bar.add_child(fb)

		var mines: int = GameState.get_gadget_count("portable_emp_mine")
		if mines > 0:
			var mb: Button = Button.new()
			mb.text = "EMP MINE x%d" % mines
			mb.focus_mode = Control.FOCUS_NONE
			mb.add_theme_font_size_override("font_size", 11)
			UiTheme.style_button_accent(mb, UiTheme.BORDER_CYAN, false)
			mb.pressed.connect(func() -> void:
				if is_instance_valid(_world) and _world.has_method("deploy_emp_mine"):
					_world.call("deploy_emp_mine")
			)
			_gadget_bar.add_child(mb)

	# Quick-drink potions from HUD (carried rig/bag in raid, Citadel store at home)
	var shown_pots: int = 0
	var avail_pots: Dictionary = GameState.get_available_potions()
	for pname: String in avail_pots.keys():
		var qty: int = int(avail_pots[pname])
		if qty <= 0:
			continue
		shown_pots += 1
		if shown_pots > 3:
			break
		var pb: Button = Button.new()
		pb.text = "%s x%d" % [pname.replace("Concentrated ", "C."), qty]
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 11)
		UiTheme.style_button_accent(pb, UiTheme.ACCENT_PURPLE, false)
		var pn: String = pname
		pb.pressed.connect(func() -> void:
			var p_var: Variant = _world.get("player") if is_instance_valid(_world) else null
			if is_instance_valid(p_var) and p_var.has_method("drink_potion"):
				p_var.call("drink_potion", pn)
		)
		_gadget_bar.add_child(pb)

	_gadget_bar.visible = _gadget_bar.get_child_count() > 0


func start_vault_hack(vault_entry: Dictionary) -> void:
	if bool(vault_entry.get("used", false)) or _hack_active:
		return
	_hack_vault = vault_entry
	_hack_locks_done = 0
	_hack_cursor = 0.08
	_hack_dir = 1.0
	_hack_flash_t = 0.0
	_roll_vault_zone()
	_hack_active = true
	if is_instance_valid(_hack_panel):
		_hack_panel.visible = true
	_update_vault_hack_ui()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _roll_vault_zone() -> void:
	_hack_zone_width = maxf(0.14, 0.24 - float(_hack_locks_done) * 0.04)
	_hack_zone_start = randf_range(0.16, 0.84 - _hack_zone_width)


func _update_vault_hack_ui() -> void:
	if is_instance_valid(_hack_status_lbl):
		_hack_status_lbl.text = "LOCK %d / 3  •  HIT [SPACE] OR [LOCK] IN GOLD ZONE" % mini(3, _hack_locks_done + 1)
	var keys: int = GameState.get_gadget_count("vault_bypass_keycard")
	if is_instance_valid(_hack_bypass_btn):
		_hack_bypass_btn.visible = keys > 0
		_hack_bypass_btn.text = "KEYCARD BYPASS (x%d)" % keys


func _attempt_vault_lock() -> void:
	if not _hack_active:
		return
	var in_zone: bool = _hack_cursor >= _hack_zone_start and _hack_cursor <= (_hack_zone_start + _hack_zone_width)
	if in_zone:
		_hack_locks_done += 1
		_hack_flash_t = 0.22
		_hack_flash_col = UiTheme.ACCENT_GREEN
		AudioManager.play_sfx("weakpoint_ping")
		if _hack_locks_done >= 3:
			var vref: Dictionary = _hack_vault
			_close_vault_hack(true)
			if is_instance_valid(_world) and _world.has_method("complete_vault_hack"):
				_world.call("complete_vault_hack", vref, false)
			return
		_roll_vault_zone()
		_update_vault_hack_ui()
	else:
		_hack_flash_t = 0.28
		_hack_flash_col = UiTheme.ACCENT_RED
		if is_instance_valid(_world) and _world.has_method("on_vault_hack_miss"):
			_world.call("on_vault_hack_miss")


func _bypass_vault_keycard() -> void:
	if not _hack_active:
		return
	if not GameState.consume_gadget("vault_bypass_keycard", 1):
		return
	var vref: Dictionary = _hack_vault
	_close_vault_hack(true)
	if is_instance_valid(_world) and _world.has_method("complete_vault_hack"):
		_world.call("complete_vault_hack", vref, true)


func _close_vault_hack(restore_mouse: bool = true) -> void:
	_hack_active = false
	_hack_vault = {}
	if is_instance_valid(_hack_panel):
		_hack_panel.visible = false
	if restore_mouse and not DisplayServer.is_touchscreen_available():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func toggle_exfils_panel() -> void:
	if not GameState.session.is_active(): return
	var main := get_tree().current_scene
	if main.active_modal == main.modals.TacticalMapModal:
		main.close_active_modal()
	elif not main.active_modal and not main.loot_container_modal.visible and not main.diagnostics_overlay.visible:
		var route: String = _world.raid_loop.extract_type if _world.raid_loop.extracting else _world.waypoint_id
		main.open_modal("tactical_map@" + (route if route in _world.ROUTES else "Perimeter"))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O and GameState.in_raid and not _hack_active:
		toggle_exfils_panel()
		get_viewport().set_input_as_handled()
		return
	if not _hack_active:
		return
	if event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		_attempt_vault_lock()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_close_vault_hack(true)
		get_viewport().set_input_as_handled()


func _push_feed(text: String, color_hex: String) -> void:
	if not is_instance_valid(_feed_box):
		return
	var col: Color = Color(color_hex) if Color.html_is_valid(color_hex) else UiTheme.BORDER_CYAN
	var toast: PanelContainer = PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toast.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(Color(col.r, col.g, col.b, 0.72), 10, 4, 3))
	var lbl: Label = _hud_label(text, 12, UiTheme.TEXT_PRIMARY, false)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(220, 0)
	toast.add_child(lbl)
	_feed_box.add_child(toast)
	_feed_entries.append({"node": toast, "ttl": 5.5})
	while _feed_entries.size() > 5:
		var old: Dictionary = _feed_entries.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node).queue_free()


func _apply_responsive_layout() -> void:
	if not is_inside_tree() or not is_instance_valid(_margin):
		return
	var viewport_size: Vector2 = size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		viewport_size = get_viewport_rect().size
	var safe_rect: Rect2 = UiTheme.get_display_safe_rect(self, viewport_size)
	if safe_rect.size.x < 1.0 or safe_rect.size.y < 1.0:
		safe_rect = Rect2(Vector2.ZERO, viewport_size)
	var sz: Vector2 = safe_rect.size
	var is_phone_portrait: bool = sz.x < 560.0 or sz.y > sz.x * 1.2
	var is_compact: bool = sz.x < 960.0 or is_phone_portrait
	_build_slots.columns = 3 if is_compact else 6

	var mx: int = 8 if is_phone_portrait else (12 if is_compact else 18)
	var my: int = 8 if sz.y < 500.0 else 12
	_margin.add_theme_constant_override("margin_left", mx)
	_margin.add_theme_constant_override("margin_right", mx)
	_margin.add_theme_constant_override("margin_top", my)
	_margin.add_theme_constant_override("margin_bottom", my)
	_margin.offset_left = safe_rect.position.x
	_margin.offset_top = safe_rect.position.y
	_margin.offset_right = safe_rect.end.x - viewport_size.x
	_margin.offset_bottom = safe_rect.end.y - viewport_size.y

	if is_instance_valid(_boss_panel):
		var label_px := clampi(ceili(11.0/get_viewport().get_final_transform().get_scale().x),13,42)
		for label in [_boss_name_lbl,_boss_phase_lbl,_boss_hp_lbl]:
			label.add_theme_font_size_override("font_size",label_px)
		_boss_panel.custom_minimum_size.x = 320 if not is_phone_portrait else 425
	if is_instance_valid(_compass_panel):
		_compass_panel.visible = not is_phone_portrait
		_compass_panel.custom_minimum_size = Vector2(200 if is_compact else 280, 28)
	if is_instance_valid(_next_goal):
		_next_goal.visible = sz.y >= 460.0
		_next_goal.call("set_compact_mode", is_phone_portrait)
		_next_goal.custom_minimum_size = Vector2(160 if is_phone_portrait else (200 if is_compact else 255), 0)
	if is_instance_valid(_quick_bar):
		_quick_bar.visible = not is_phone_portrait
	if is_instance_valid(_armor_status):
		_armor_scale=clampf(1.0/get_viewport().get_final_transform().get_scale().x,1.0,4.0)
		_armor_status.custom_minimum_size=Vector2(124,29)*_armor_scale
		_armor_status.queue_redraw()
	if is_instance_valid(_contract_ticker_lbl):
		var px := clampi(ceili(11.0/get_viewport().get_final_transform().get_scale().x),12,40)
		_contract_ticker_lbl.add_theme_font_size_override("font_size",px)
		_contract_ticker_lbl.custom_minimum_size.x = minf(400.0*_armor_scale,sz.x*0.42)
		_contract_ticker_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_instance_valid(_vitals_panel):
		_vitals_panel.custom_minimum_size = Vector2(150 if is_phone_portrait else (195 if is_compact else 236), 0)
	if is_instance_valid(_weapon_panel):
		_weapon_panel.custom_minimum_size = Vector2(155 if is_phone_portrait else (205 if is_compact else 246), 0)
	for slot_key: String in _ability_cards.keys():
		var card: Dictionary = _ability_cards[slot_key]
		var p: PanelContainer = card["panel"] as PanelContainer
		if is_instance_valid(p):
			p.visible = not is_phone_portrait
			p.custom_minimum_size = Vector2(82 if is_compact else 108, 0)
	_refresh_hotbar()


func _on_armor_hit(slot: String, _condition: float, _absorbed: float) -> void:
	_hit_slot = slot
	_armor_flash = 0.85
	_armor_status.queue_redraw()

func _draw_protection() -> void:
	var c := _armor_status
	c.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*_armor_scale)
	var width := (c.size.x/_armor_scale-22.0)/3.0
	for i in ArmorEngine.SLOTS.size():
		var slot: String = ArmorEngine.SLOTS[i]
		var value := float(GameState.armor_durability.get(slot,100))
		var hit := _hit_slot==slot and _armor_flash>0
		var color := UiTheme.ACCENT_RED if value<=25 else (UiTheme.ACCENT_AMBER if value<=50 or hit else UiTheme.BORDER_CYAN)
		match i:
			0: c.draw_rect(Rect2(7,1,8,7),color)
			1: c.draw_rect(Rect2(3,10,16,9),color)
			2:
				for x in [5,12]: c.draw_rect(Rect2(x,21,5,7),color)
		var x := 22.0+width*i
		var label := ["HD","CH","BT"][i] as String
		if width>=56: label=slot.to_upper()
		c.draw_string(c.get_theme_default_font(),Vector2(x,11),(">" if hit else "")+label,HORIZONTAL_ALIGNMENT_CENTER,width,UiTheme.font_size(10),color)
		c.draw_string(c.get_theme_default_font(),Vector2(x,25),"OUT" if value<=0 else "%d%%" % ceili(value),HORIZONTAL_ALIGNMENT_CENTER,width,UiTheme.font_size(11),Color.WHITE)

func _process(delta: float) -> void:
	if _armor_flash>0:
		_armor_flash -= delta
		if _armor_flash<=0: _armor_status.queue_redraw()
	# Tick Chrono-Hack timing cursor
	if _hack_active and is_instance_valid(_hack_bar):
		var spd: float = 0.85 + float(_hack_locks_done) * 0.28
		_hack_cursor += _hack_dir * spd * delta
		if _hack_cursor >= 1.0:
			_hack_cursor = 1.0
			_hack_dir = -1.0
		elif _hack_cursor <= 0.0:
			_hack_cursor = 0.0
			_hack_dir = 1.0
		if _hack_flash_t > 0.0:
			_hack_flash_t = maxf(0.0, _hack_flash_t - delta)
		var hb: ChronoHackBar = _hack_bar as ChronoHackBar
		hb.cursor = _hack_cursor
		hb.zone_start = _hack_zone_start
		hb.zone_width = _hack_zone_width
		hb.locks_done = _hack_locks_done
		hb.flash_col = _hack_flash_col
		hb.flash_t = _hack_flash_t
		hb.queue_redraw()

	# Step fading notification toasts
	var i: int = _feed_entries.size() - 1
	while i >= 0:
		var entry: Dictionary = _feed_entries[i]
		entry["ttl"] = float(entry["ttl"]) - delta
		var n: Control = entry["node"] as Control
		if float(entry["ttl"]) <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			_feed_entries.remove_at(i)
		elif float(entry["ttl"]) < 1.0:
			n.modulate.a = clampf(float(entry["ttl"]), 0.0, 1.0)
		i -= 1

	if not is_instance_valid(_world):
		return
	var p_var: Variant = _world.get("player")
	if not is_instance_valid(p_var):
		return
	var p: Node3D = p_var

	# Update crosshair & low-HP vignette
	var hp_ratio: float = clampf(p.health / maxf(1.0, p.max_health), 0.0, 1.0)
	if is_instance_valid(_reticle) and p.has_method("get_crosshair_state"):
		var ch_state: Dictionary = p.call("get_crosshair_state")
		if GameState.in_raid and not _world.waypoint.is_empty() and not p._inventory_open():
			var cam: Camera3D = p.get_active_camera()
			var at: Vector3 = _world.waypoint.pos+Vector3.UP*2.5
			if cam.is_position_behind(at):
				ch_state.pin = Vector2(-size.x if cam.to_local(at).x<0 else size.x*2,size.y*0.5)
			else: ch_state.pin = cam.unproject_position(at)
		_reticle.call("update_state", ch_state, delta, hp_ratio)

	# Health, inventory, status text and target cards are perceptually current at
	# 30 Hz. Keep the reticle and timed overlays on the render cadence above.
	var touch_hud: bool = UiTheme.is_touch() or bool(GameState.settings.get("show_touch_controls", false))
	if touch_hud:
		_hud_refresh_elapsed += delta
		if _hud_refresh_elapsed < (1.0 / 30.0):
			return
		_hud_refresh_elapsed = fmod(_hud_refresh_elapsed, 1.0 / 30.0)
	else:
		_hud_refresh_elapsed = 0.0

	# Update Vitals
	_sh_bar.max_value = maxf(1.0, p.max_shield)
	_sh_bar.value = p.shield
	_hp_bar.max_value = maxf(1.0, p.max_health)
	_hp_bar.value = p.health
	_st_bar.max_value = maxf(1.0, p.max_stamina)
	_st_bar.value = p.stamina
	_sh_val_lbl.text = "%.0f / %.0f" % [p.shield, p.max_shield]
	_hp_val_lbl.text = "%.0f / %.0f" % [p.health, p.max_health]
	_st_val_lbl.text = "EXHAUSTED" if bool(p.get("exhausted")) else "%.0f%%" % (100.0 * p.stamina / maxf(1.0, p.max_stamina))
	_st_val_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if bool(p.get("exhausted")) else UiTheme.TEXT_PRIMARY)
	if is_instance_valid(_hp_fill_sb):
		_hp_fill_sb.bg_color = UiTheme.ACCENT_RED if hp_ratio < 0.28 else (UiTheme.ACCENT_AMBER if hp_ratio < 0.55 else UiTheme.ACCENT_GREEN)

	# Update Compass Yaw & Markers
	if is_instance_valid(_compass_strip) and _compass_panel.visible:
		var fwd: Vector3 = -p.global_transform.basis.z
		var yaw_rad: float = atan2(fwd.x, -fwd.z)
		var cs: CompassStrip = _compass_strip as CompassStrip
		cs.yaw_deg = fposmod(rad_to_deg(yaw_rad), 360.0)
		cs.markers.clear()
		if GameState.in_raid:
			var boss_m: Variant = _world.get("boss")
			if is_instance_valid(boss_m) and boss_m.alive:
				var bv: Vector3 = (boss_m as Node3D).global_position - p.global_position
				cs.markers.append({"deg": fposmod(rad_to_deg(atan2(bv.x, -bv.z)), 360.0), "color": UiTheme.ACCENT_RED, "tag": "B"})
			var inters: Variant = _world.get("interactables")
			if inters is Array:
				for it: Dictionary in inters:
					if bool(it.get("used", false)) or str(it.get("kind", "")) != "extract":
						continue
					var ipos: Vector3 = it.get("pos", Vector3.ZERO)
					var iv: Vector3 = ipos - p.global_position
					cs.markers.append({"deg": fposmod(rad_to_deg(atan2(iv.x, -iv.z)), 360.0), "color": UiTheme.ACCENT_GREEN, "tag": "E"})
			if not _world.waypoint.is_empty():
				var diff: Vector3 = _world.waypoint.pos-p.global_position
				cs.markers.append({"deg":fposmod(rad_to_deg(atan2(diff.x,-diff.z)),360.0),"color":UiTheme.ACCENT_AMBER,"tag":"W"})
		cs.queue_redraw()

	# Top-Left Status Pill & Top-Center Raid Telemetry
	_level_lbl.text = "LV.%d" % GameState.level
	if GameState.in_raid:
		var rl: RaidLoop = _world.get("raid_loop")
		var bname: String = str(Registry.get_biome(GameState.get_active_biome_id())["name"])
		_sector_lbl.text = bname.to_upper()
		_diff_badge.visible = true
		_diff_lbl.text = GameState.get_active_difficulty().to_upper()
		_cr_lbl.text = "CR %d" % GameState.credits
		_ess_lbl.text = "BAG %d/%d" % [PackGrid.cells(GameState.raid_bag), GameState.get_backpack_capacity()]
		_tr_lbl.text = GameState.current_weather.to_upper()

		_raid_panel.visible = true
		if is_instance_valid(_threat_pill):
			_threat_pill.visible = true
			var t_tier: int = WorldDetails.get_threat_tier(p.global_position)
			if t_tier != _last_threat_tier:
				_last_threat_tier = t_tier
				var tinfo: Dictionary = WorldDetails.get_threat_zone_info(t_tier)
				var tcol: Color = Color.html(str(tinfo["color"]))
				_threat_lbl.text = str(tinfo["label"])
				_threat_lbl.add_theme_color_override("font_color", tcol)
				_threat_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(tcol, 10, 5, 3))
			var haul_v: int = (
				InventoryEngine.compute_bag_value(GameState.raid_bag)
				+ InventoryEngine.compute_bag_value(GameState.safe_pocket)
				+ InventoryEngine.compute_bag_value(GameState.material_pouch)
			)
			_haul_lbl.text = "HAUL $%d" % haul_v
			if is_instance_valid(_weight_lbl):
				var cw: Dictionary = GameState.get_carry_weight_info()
				var est: String = str(cw["state"])
				_weight_lbl.text = "%.1f/%.0fkg %s" % [float(cw["weight_kg"]), float(cw["max_kg"]), est]
				_weight_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if est == "OVERWEIGHT" else (UiTheme.ACCENT_AMBER if est == "HEAVY" else UiTheme.ACCENT_GREEN))
		if is_instance_valid(_event_ticker_pill):
			var rd_var: Variant = _world.get("raid_director")
			var prim_ev: Dictionary = {}
			if rd_var != null and rd_var.has_method("get_primary_active_event"):
				prim_ev = rd_var.call("get_primary_active_event",_world.waypoint_id.trim_prefix("event:"))
			var active_contract_txt: String = _get_pinned_contract_text()
			var has_ev: bool = not prim_ev.is_empty()
			_event_ticker_pill.visible = has_ev or not active_contract_txt.is_empty()
			if has_ev:
				var ev_pos: Vector3 = prim_ev.get("pos", p.global_position)
				var ev_dist: float = p.global_position.distance_to(ev_pos)
				var ev_col: Color = Color.html(str(prim_ev.get("color", "#fbbf24")))
				_event_ticker_lbl.visible = true
				_event_ticker_lbl.text = "⚡ %s · %s (%.0fm • %ds)" % [str(prim_ev.get("title", "EVENT")), str(prim_ev.get("status", "ACTIVE")), ev_dist,ceili(prim_ev.get("ttl",120.0))]
				_event_ticker_lbl.add_theme_color_override("font_color", ev_col)
				_event_ticker_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(ev_col, 10, 5, 3))
			else:
				_event_ticker_lbl.visible = false
				_event_ticker_pill.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(UiTheme.BORDER_CYAN, 10, 5, 3))
			_contract_ticker_lbl.visible = not active_contract_txt.is_empty()
			_contract_ticker_lbl.text = active_contract_txt
		var target: Dictionary = _world.waypoint
		_navigation.visible = not target.is_empty()
		if _navigation.visible:
			var offset: Vector3 = target.pos-p.global_position
			var dist := Vector2(offset.x,offset.z).length()
			var hint := str(target.get("status",""))
			if hint in ["LOCKED","BUSY","OFFLINE","UNFUNDED"]: hint = target.req_text
			if hint == "READY": hint = "Use beacon" if dist<5 else "Approach beacon"
			_navigation.text = "%s • %.0fm  %s" % [target.id if target.kind=="extract" else target.name,dist,hint]
		if rl != null:
			var mins: int = int(rl.elapsed) / 60
			var secs: int = int(rl.elapsed) % 60
			_raid_timer_lbl.text = "%02d:%02d" % [mins, secs]
			_storm_lbl.text = ("RING %.0fm • DMG OFF" if GameState.settings.get("disable_storm_damage",false) else "STORM %.0fm") % rl.storm_radius
			_storm_bar.max_value = maxf(1.0, rl.storm_duration)
			_storm_bar.value = clampf(rl.storm_duration - rl.elapsed, 0.0, rl.storm_duration)
			_heat_lbl.text = "HEAT %.0f%%" % rl.heat
			_heat_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if rl.heat >= 65.0 else (UiTheme.ACCENT_AMBER if rl.heat >= 30.0 else UiTheme.TEXT_SECONDARY))
			_extract_bar_box.visible = rl.extracting
			if rl.extracting:
				var paused: String = rl.pause_reason()
				var state := ("PAUSED • "+paused) if paused else (str(rl.extract_type).to_upper()+" • HOLD 12 m")
				_extract_lbl.text = "%s  %.2f / %.2fs" % [state,rl.extract_progress,rl.extract_hold_time]
				_extract_lbl.add_theme_color_override("font_color",UiTheme.ACCENT_RED if paused else UiTheme.ACCENT_GREEN)
				_extract_bar.max_value = maxf(0.1, rl.extract_hold_time)
				_extract_bar.value = rl.extract_progress
	else:
		_sector_lbl.text = "HOME CITADEL"
		_diff_badge.visible = false
		_cr_lbl.text = "CR %d" % GameState.credits
		_ess_lbl.text = "ESS %d" % GameState.essence
		_tr_lbl.text = "TROPHIES %d/12" % GameState.earned_trophies.size()
		_raid_panel.visible = false
		if is_instance_valid(_threat_pill):
			_threat_pill.visible = false
			_last_threat_tier = -1
		if is_instance_valid(_event_ticker_pill):
			_event_ticker_pill.visible = false

	# Fade Radio Callout Banner
	if is_instance_valid(_radio_banner) and _radio_timer > 0.0:
		_radio_timer = maxf(0.0, _radio_timer - delta)
		_radio_banner.visible = _radio_timer > 0.0
		_radio_banner.modulate.a = clampf(_radio_timer / 1.2, 0.0, 1.0) if _radio_timer < 1.2 else 1.0

	# Tarkov Trauma Pills (BLEEDING / FRACTURE), Pulsing Crimson Bleed Vignette & Timed Medical Channel Bar
	var p_bleed: bool = bool(p.get("is_bleeding"))
	var p_frac: bool = bool(p.get("is_fractured"))
	if is_instance_valid(_bleed_pill):
		_bleed_pill.visible = p_bleed
		_bleed_pill.get_child(0).text = "BLEEDING -%.1f HP/s" % Survival.BLEED_RATE
	if is_instance_valid(_fracture_pill):
		_fracture_pill.visible = p_frac
		_fracture_pill.get_child(0).text = "FRACTURE -22% MOVE"
	if is_instance_valid(_bleed_vignette):
		_bleed_vignette.visible = p_bleed
		if p_bleed:
			_bleed_pulse_t += delta * 5.2
			var pulse_a: float = 0.08 + 0.09 * (0.5 + 0.5 * sin(_bleed_pulse_t))
			_bleed_vignette.color = Color(0.88, 0.08, 0.16, pulse_a)

	var med_act: bool = bool(p.get("med_channel_active"))
	if is_instance_valid(_med_panel):
		_med_panel.visible = med_act
		if med_act:
			var m_spec: Variant = p.get("med_channel_spec")
			var m_name: String = str(m_spec.get("id", "MEDKIT")).to_upper() if m_spec is Dictionary else "MEDKIT"
			var m_rem: float = maxf(0.0, float(p.get("med_channel_timer")))
			var m_dur: float = maxf(0.1, float(p.get("med_channel_duration")))
			_med_lbl.text = "APPLYING %s... %.1fs" % [m_name, m_rem]
			_med_bar.max_value = m_dur
			_med_bar.value = clampf(m_dur - m_rem, 0.0, m_dur)

	# Active Buff Pills (rebuild only when keys/seconds change)
	var bsig_parts: Array[String] = []
	for bk: String in GameState.active_buffs.keys():
		bsig_parts.append("%s:%d" % [bk, int(ceil(float(GameState.active_buffs[bk])))])
	var bsig: String = "|".join(bsig_parts)
	if bsig != _last_buff_sig:
		_last_buff_sig = bsig
		for c: Node in _buff_flow.get_children():
			c.queue_free()
		for bk: String in GameState.active_buffs.keys():
			var secs_left: int = int(ceil(float(GameState.active_buffs[bk])))
			_buff_flow.add_child(UiTheme.make_badge("%s %ds" % [bk.to_upper(), secs_left], UiTheme.ACCENT_GREEN, 10))

	# Drone Telemetry
	var dr_var: Variant = _world.get("drone")
	if is_instance_valid(dr_var) and dr_var.visible and not dr_var.runtime_state.is_empty():
		_drone_pill.visible = true
		_drone_lbl.text = "DRONE: %s | %.0fs | +%d LOOT" % [str(dr_var.runtime_state["name"]), float(dr_var.runtime_state["battery"]), int(dr_var.runtime_state["items_collected"])]
	else:
		_drone_pill.visible = false

	# Companion condition and command are run-local support telemetry.
	var comp_var: Variant = _world.get("companion")
	if is_instance_valid(comp_var) and str(comp_var.get("companion_id")) != "none":
		_companion_pill.visible = true
		var comp_name: String = str(Registry.COMPANIONS.get(str(comp_var.get("companion_id")), {}).get("name", "COMPANION"))
		var comp_state: String = "DOWNED" if bool(comp_var.get("downed")) else "%d%%" % roundi(100.0 * float(comp_var.get("health")) / maxf(1.0, float(comp_var.get("max_health"))))
		_companion_lbl.text = "COMPANION: %s | %s | %s" % [comp_name, comp_state, str(comp_var.command_mode).to_upper()]
	else:
		_companion_pill.visible = false

	# Boss Health Bar
	var boss_var: Variant = _world.get("boss")
	if is_instance_valid(boss_var) and boss_var.alive:
		var boss: Node3D = boss_var
		_boss_panel.visible = boss.global_position.distance_to(p.global_position) <= 85.0 or not boss.active_hazards.is_empty()
		var cue: String = str(boss.boss_spec.get("name","APEX")).to_upper()
		for hazard: Dictionary in boss.active_hazards:
			if hazard.telegraph > 0.0:
				cue = "%s %.1fs" % [str(hazard.get("attack","DANGER")).replace("_"," ").to_upper(),hazard.telegraph]
				break
		_boss_name_lbl.text = cue
		_boss_phase_lbl.text = "P%d" % boss.phase
		_boss_hp_lbl.text = "SH %d • HP %d" % [ceili(boss.shield),ceili(boss.hp)]
		_boss_bar.max_value = maxf(1.0, boss.max_hp)
		_boss_bar.value = boss.hp
	else:
		_boss_panel.visible = false

	# Contextual [E] Prompt Pill
	var best_var: Variant = _world.get("best_interactable")
	var best: Dictionary = best_var if best_var is Dictionary else {}
	var ptxt: String = str(best.get("label", ""))
	if ptxt.is_empty():
		_prompt_pill.visible = false
	else:
		_prompt_pill.visible = true
		_prompt_lbl.text = ptxt.replace("[E] ", "").replace("[E]", "").strip_edges()

	# Weapon & Ammo Card
	var wstats: Dictionary = p.get_current_weapon_stats()
	var wid: String = str(wstats["id"])
	var temper: int = int(GameState.weapon_temper.get(wid, 0))
	var t_tag: String = " +%d" % temper if temper > 0 else ""
	_weapon_name_lbl.text = "%s%s%s" % [str(wstats["name"]), PackGrid.serial(wid), t_tag]

	var elem_name: String = str(wstats.get("element", "Kinetic"))
	var elem_col: Color = UiTheme.get_element_color(elem_name)
	_weapon_elem_lbl.text = elem_name.to_upper()
	_weapon_elem_lbl.add_theme_color_override("font_color", elem_col.lightened(0.18))
	_weapon_elem_badge.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color(elem_col.r * 0.18, elem_col.g * 0.18, elem_col.b * 0.18, 0.92), Color(elem_col.r, elem_col.g, elem_col.b, 0.72), 1, 3, 6, 2))

	if is_instance_valid(_ghost_banner):
		var g_act: bool = bool(_world.get("_ghost_active"))
		_ghost_banner.visible = g_act
		if g_act:
			var gbp: Variant = _world.get("_ghost_bp")
			var gname: String = str(gbp.get("name", "Blueprint")) if gbp is Dictionary else "Blueprint"
			var gval: Variant = _world.get("_ghost_last_val")
			var can_p: bool = bool(gval.get("can_place", false)) if gval is Dictionary else false
			var greason: String = str(gval.get("reason", "")) if gval is Dictionary else ""
			var grot: int = int(_world.get("_ghost_rot_deg"))
			var gcol: Color = UiTheme.BORDER_CYAN if can_p else UiTheme.ACCENT_RED
			_ghost_banner.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(gcol, 12, 6, 3))
			_ghost_lbl.add_theme_color_override("font_color", gcol)
			_ghost_lbl.text = "GHOST STAMP: %s (%d°)  •  %s  |  [LMB] Place  [R] Rotate  [RMB/ESC] Cancel" % [
				gname.to_upper(), grot, "READY" if can_p else greason.to_upper()
			]

	if is_instance_valid(_build_bar):
		var constructing: bool = p.build_mode or _ghost_banner.visible
		_build_bar.visible = p.build_mode and not _ghost_banner.visible
		_ability_row.visible = not constructing
		_hotbar_box.visible = not constructing
		_gadget_bar.visible = not constructing and _gadget_bar.get_child_count() > 0
		_weapon_panel.visible = not constructing or (size.x >= 1200 and not UiTheme.is_touch())
		# Keep touch controls clear of both the quick slots and the stamp prompt.
		var touch: bool = UiTheme.is_touch() or bool(GameState.settings.get("show_touch_controls", false))
		_right_stack.custom_minimum_size.x = 298 if constructing and touch and size.x >= 1080 else 0
		if _build_bar.visible:
			_sync_build_controls(p)
			var selected_spec: Dictionary = Registry.BUILD_PIECES.get(p.selected_build_piece, {})
			var tool_name: String = str(p.build_tool).to_upper()
			if p.build_tool == "place":
				tool_name = str(selected_spec.get("name", "Place")).to_upper()
				if selected_spec.get("cat") in ["Structure", "Access"]:
					tool_name += "  /  " + str(p.build_theme)
			var info: String = str(_world.construction.preview_info)
			_build_preview.text = tool_name + ("    •    " + info if not info.is_empty() else "")
			_overlay_btn.text = "Overlay: " + str(_world.construction.overlay)
			_update_grid_pill(_world.power_grid_state)
			for pid_k: String in _build_prefab_btns.keys():
				var entry: Dictionary = _build_prefab_btns[pid_k]
				var pbtn: Button = entry["btn"] as Button
				entry.cost=BlueprintEngine.action_cost(entry.bp)
				var can_afford: bool = GameState.has_materials(entry["cost"])
				if is_instance_valid(pbtn):
					pbtn.tooltip_text=UiTheme.format_mats(entry.cost)
					pbtn.disabled = not can_afford
					pbtn.modulate.a = 1.0 if can_afford else 0.55

	# Pass 23/24: Target Inspect Card
	if is_instance_valid(_inspect_card):
		var it_var: Variant = _world.get("inspect_target_info")
		var it_info: Dictionary = it_var if it_var is Dictionary else {}
		if _build_bar.visible and not it_info.is_empty():
			_inspect_card.visible = true
			var icol: Color = it_info.get("accent", UiTheme.BORDER_CYAN)
			_inspect_card.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(icol, 12, 7, 3))
			_inspect_title_lbl.text = str(it_info.get("name", "PIECE")).to_upper()
			_inspect_theme_lbl.text = "T%d %s" % [int(it_info.get("tier", 1)), str(it_info.get("theme", "Timber")).to_upper()]
			var ihp: float = float(it_info.get("hp", 100.0))
			var imax: float = maxf(1.0, float(it_info.get("max_hp", 100.0)))
			_inspect_hp_bar.max_value = imax
			_inspect_hp_bar.value = ihp
			_inspect_hp_lbl.text = "%.0f / %.0f" % [ihp, imax]
			_inspect_power_lbl.text = str(it_info.get("power_status", "STRUCTURAL"))
			_inspect_cost_lbl.text = str(it_info.get("cost_text", ""))
			_inspect_cost_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN if bool(it_info.get("affordable", true)) else UiTheme.ACCENT_RED)
		else:
			_inspect_card.visible = false

	if p.build_mode:
		_ammo_big_lbl.text = "BUILD"
		var bp_label: String = p.selected_build_piece.to_upper()
		if _build_prefab_btns.has(p.selected_build_piece):
			bp_label = str(_build_prefab_btns[p.selected_build_piece]["name"]).to_upper()
		_ammo_sub_lbl.text = bp_label
		_ammo_sub_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		_reload_bar.visible = false
	elif p.reload_timer > 0.0:
		_ammo_big_lbl.text = "RELOAD"
		_ammo_sub_lbl.text = "%.1fs" % p.reload_timer
		_ammo_sub_lbl.add_theme_color_override("font_color", UiTheme.BORDER_CYAN)
		_reload_bar.visible = true
		_reload_bar.max_value = maxf(0.1, p.reload_duration)
		_reload_bar.value = clampf(p.reload_duration - p.reload_timer, 0.0, p.reload_duration)
	elif bool(wstats.get("is_melee", false)):
		_ammo_big_lbl.text = "MELEE"
		_ammo_sub_lbl.text = "INF"
		_ammo_sub_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		_reload_bar.visible = false
	else:
		var mag_max: int = int(wstats["mag"])
		var cur_ammo: int = p.get_ammo_in_mag(wid, mag_max)
		_ammo_big_lbl.text = "%d MAG" % cur_ammo
		_ammo_big_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if cur_ammo <= maxi(1, mag_max / 5) else UiTheme.TEXT_PRIMARY)
		var ammo_cls: String = GameState.get_ammo_class_for_weapon(wid)
		if GameState.in_raid and not ammo_cls.is_empty():
			var res_cnt: int = GameState.kit.spare(ammo_cls)
			_ammo_sub_lbl.text = "RESERVE %d · %s" % [res_cnt, ammo_cls.to_upper()]
			_ammo_sub_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if res_cnt <= 0 else (UiTheme.ACCENT_AMBER if res_cnt < mag_max else UiTheme.TEXT_SECONDARY))
		else:
			_ammo_sub_lbl.text = "MAG CAPACITY %d" % mag_max
			_ammo_sub_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		_reload_bar.visible = false

	var max_dur: float = DurabilityEngine.get_max_durability(wid, temper)
	var cur_dur: float = float(GameState.weapon_durability.get(wid, max_dur))
	var cond: String = DurabilityEngine.get_condition(cur_dur, max_dur)
	var inf_dict: Dictionary = GameState.weapon_infusions.get(wid, {})
	var inf_tag: String = " | %s Lv.%d" % [str(inf_dict["name"]), int(inf_dict["level"])] if not inf_dict.is_empty() else ""
	_dur_lbl.text = "%s %.0f%%%s" % [cond, 100.0 * cur_dur / maxf(1.0, max_dur), inf_tag]

	# Vehicle Telemetry (with Hull HP & Cargo Pod Stash button)
	var veh_var: Variant = p.get("mounted_contraption")
	if is_instance_valid(veh_var):
		var v: Node3D = veh_var
		_vehicle_panel.visible = true
		var bat: float = float(v.state.get("battery", 0.0))
		var vhp: float = float(v.get("hp"))
		var vmax_hp: float = maxf(1.0, float(v.get("max_hp")))
		_vehicle_lbl.text = "%s | HP %.0f/%.0f | %.1f m/s | ALT %.1fm" % [
			v.blueprint_name.to_upper(), vhp, vmax_hp, float(v.state.get("speed", 0.0)), v.global_position.y
		]
		_vehicle_bat_bar.max_value = maxf(1.0, float(v.specs.get("battery_cap", 100.0)))
		_vehicle_bat_bar.value = bat
		if is_instance_valid(_vehicle_cargo_btn):
			var c_cap: int = v.call("get_cargo_slot_bonus") if v.has_method("get_cargo_slot_bonus") else 0
			_vehicle_cargo_btn.visible = c_cap > 0 and GameState.session.is_active()
			if c_cap > 0:
				var c_used: int = (v.get("cargo_storage") as Dictionary).size() if v.get("cargo_storage") is Dictionary else 0
				_vehicle_cargo_btn.text = "STASH TO CARGO (%d/%d)" % [c_used, c_cap]
	else:
		_vehicle_panel.visible = false

	# Ability Energy and 4 Ability Cards
	if is_instance_valid(_ability_energy_lbl):
		var energy_now: float = float(p.ability_energy)
		_ability_energy_lbl.text = "ABILITY ENERGY %.0f/%.0f" % [energy_now, float(p.max_ability_energy)]
		_ability_energy_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_PURPLE if energy_now > 0.0 else UiTheme.ACCENT_AMBER)
	for pair: Array in [["Movement", "Z"], ["Tactical", "Q"], ["Utility", "F"], ["Ultimate", "G"]]:
		var slot: String = str(pair[0])
		var cd: float = float(p.ability_cooldowns.get(slot, 0.0))
		var ab_id: String = str(GameState.equipped_abilities.get(slot, ""))
		var ab_spec: Dictionary = Registry.ABILITIES.get(ab_id, {"name": slot, "cd": 6.0, "element": "Kinetic"})
		var max_cd: float = maxf(0.1, float(ab_spec.get("cd", 6.0)))
		var elem_s: String = str(ab_spec.get("element", "Kinetic"))
		var ecol: Color = UiTheme.get_element_color(elem_s)
		var card: Dictionary = _ability_cards[slot]
		var name_lbl: Label = card["name_lbl"] as Label
		var cd_lbl: Label = card["cd_lbl"] as Label
		var cd_bar: ProgressBar = card["cd_bar"] as ProgressBar
		var panel: PanelContainer = card["panel"] as PanelContainer
		var on_cd: bool = cd > 0.05

		name_lbl.text = str(ab_spec.get("name", slot))
		if on_cd:
			cd_lbl.text = "%.1fs" % cd
			cd_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
			cd_bar.value = clampf(1.0 - (cd / max_cd), 0.0, 1.0)
		else:
			cd_lbl.text = "RDY"
			cd_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN)
			cd_bar.value = 1.0

		if str(card["last_elem"]) != elem_s or bool(card["last_cd_state"]) != on_cd:
			card["last_elem"] = elem_s
			card["last_cd_state"] = on_cd
			var border_c: Color = Color(ecol.r, ecol.g, ecol.b, 0.35 if on_cd else 0.85)
			var bg_c: Color = Color(0.03, 0.05, 0.09, 0.72) if on_cd else UiTheme.BG_HUD
			panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(bg_c, border_c, 1, 4, 7, 5, -1, 2))
			var fill_sb: StyleBoxFlat = cd_bar.get_theme_stylebox("fill") as StyleBoxFlat
			if fill_sb != null:
				fill_sb.bg_color = UiTheme.TEXT_MUTED if on_cd else ecol


func _on_raid_event_triggered(_event_id: String, title: String, subtitle: String, color_hex: String, _world_pos: Vector3) -> void:
	if not is_instance_valid(_radio_banner):
		return
	var col: Color = Color.html(color_hex) if not color_hex.is_empty() else UiTheme.ACCENT_AMBER
	_radio_title_lbl.text = "◈ RADIO INTERCEPT: %s" % title.to_upper()
	_radio_title_lbl.add_theme_color_override("font_color", col)
	_radio_body_lbl.text = subtitle
	_radio_banner.add_theme_stylebox_override("panel", UiTheme.make_hud_pill(col, 12, 7, 3))
	_radio_banner.modulate.a = 1.0
	_radio_banner.visible = true
	_radio_timer = 6.5


func _get_pinned_contract_text() -> String:
	return ContractBoard.ticker()
