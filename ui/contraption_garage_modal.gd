extends Control
## Contraption Garage Modal: Pass 30 Active Fleet Management (Repair, Repaint, Recall, Save Blueprint)
## + Quick-Deploy Hangar (7 Starter Vehicles + Custom Saved Vehicle Blueprints).

signal close_requested()
signal stamp_blueprint_requested(bp: Dictionary)

var _body: VBoxContainer
var _world: Node3D = null
var _active_tab: String = "fleet"


func _size_action(button: Button) -> void:
	var scale_y := maxf(0.1, get_viewport().get_final_transform().get_scale().y)
	button.custom_minimum_size.y = ceilf(44.0 / scale_y)
	button.add_theme_font_size_override("font_size", clampi(ceili(12.0 / scale_y), 14, 44))
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"CONTRAPTION GARAGE — ACTIVE FLEET & HANGAR",
		func() -> void: close_requested.emit(),
		"MANAGE LIVE DEPLOYED VEHICLES (REPAIR, REPAINT, RECALL, SAVE) OR DEPLOY MODULAR RIGS",
		UiTheme.ACCENT_AMBER
	)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	refresh_ui()


func _get_live_fleet() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(_world):
		return out
	var list_var: Variant = _world.get("contraptions")
	if list_var is Array:
		for v: Variant in list_var:
			if v is Node3D and is_instance_valid(v) and not (v as Node).is_queued_for_deletion():
				out.append(v as Node3D)
	return out


func _get_vehicle_blueprints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bp: Dictionary in Registry.STARTER_BLUEPRINTS:
		if bool(bp.get("is_vehicle", false)):
			out.append(bp)
	for cbp: Variant in GameState.custom_blueprints:
		if cbp is Dictionary and bool(cbp.get("is_vehicle", false)):
			out.append(cbp as Dictionary)
	return out


func refresh_ui() -> void:
	if not is_instance_valid(_body):
		return
	for c: Node in _body.get_children():
		c.queue_free()

	var fleet: Array[Node3D] = _get_live_fleet()
	var vehicle_bps: Array[Dictionary] = _get_vehicle_blueprints()

	# Two clear top tabs: ACTIVE FLEET | QUICK-DEPLOY HANGAR
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	_body.add_child(tab_row)

	var fleet_tab: Button = Button.new()
	fleet_tab.text = "ACTIVE FLEET (%d)" % fleet.size()
	UiTheme.style_button_accent(fleet_tab, UiTheme.BORDER_CYAN, _active_tab == "fleet")
	fleet_tab.pressed.connect(func() -> void:
		_active_tab = "fleet"
		AudioManager.play_sfx("ui_click")
		refresh_ui()
	)
	_size_action(fleet_tab)
	tab_row.add_child(fleet_tab)

	var hangar_tab: Button = Button.new()
	hangar_tab.text = "QUICK-DEPLOY HANGAR (%d)" % vehicle_bps.size()
	UiTheme.style_button_accent(hangar_tab, UiTheme.ACCENT_AMBER, _active_tab == "hangar")
	hangar_tab.pressed.connect(func() -> void:
		_active_tab = "hangar"
		AudioManager.play_sfx("ui_click")
		refresh_ui()
	)
	_size_action(hangar_tab)
	tab_row.add_child(hangar_tab)

	if _active_tab == "fleet":
		_build_active_fleet_tab(fleet)
	else:
		_build_hangar_tab(vehicle_bps)


func _build_active_fleet_tab(fleet: Array[Node3D]) -> void:
	_body.add_child(UiTheme.make_section_header("Deployed Contraptions in Sector (%d)" % fleet.size(), UiTheme.BORDER_CYAN))

	if fleet.is_empty():
		var empty_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
		_body.add_child(empty_card)
		var ev: VBoxContainer = VBoxContainer.new()
		ev.add_theme_constant_override("separation", 8)
		empty_card.add_child(ev)
		var elbl: Label = Label.new()
		elbl.text = "No vehicles currently deployed in this world. Open the Quick-Deploy Hangar to spawn a Ground or Aerial rig."
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		ev.add_child(elbl)
		var go_btn: Button = Button.new()
		go_btn.text = "OPEN QUICK-DEPLOY HANGAR"
		UiTheme.style_button_accent(go_btn, UiTheme.ACCENT_AMBER, true)
		go_btn.pressed.connect(func() -> void:
			_active_tab = "hangar"
			refresh_ui()
		)
		ev.add_child(go_btn)
		return

	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)

	var theme_names: Array[String] = []
	for th: Dictionary in Registry.BUILD_THEMES:
		theme_names.append(str(th["id"]))

	for v: Node3D in fleet:
		if not is_instance_valid(v):
			continue
		var specs: Dictionary = v.get("specs") if v.get("specs") is Dictionary else {}
		var is_air: bool = bool(specs.get("is_aerial", false))
		var acc: Color = UiTheme.BORDER_CYAN if is_air else UiTheme.ACCENT_AMBER

		var card: PanelContainer = UiTheme.make_card(acc)
		grid.add_child(card)
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top: HBoxContainer = HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		vb.add_child(top)
		var name_l: Label = Label.new()
		name_l.text = "%s #%d" % [str(v.get("blueprint_name")).to_upper(), int(v.get("contraption_id"))]
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_override("font", UiTheme.get_bold_font())
		top.add_child(name_l)
		top.add_child(UiTheme.make_badge("AERIAL" if is_air else "GROUND", acc, 10))

		# Live HP bar
		var cur_hp: float = float(v.get("hp"))
		var m_hp: float = maxf(1.0, float(v.get("max_hp")))
		var hp_ratio: float = clampf(cur_hp / m_hp, 0.0, 1.0)
		var hp_col: Color = UiTheme.ACCENT_RED if hp_ratio < 0.40 else (UiTheme.ACCENT_AMBER if hp_ratio < 0.70 else UiTheme.ACCENT_GREEN)
		var hp_row: HBoxContainer = HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 6)
		vb.add_child(hp_row)
		var hp_lbl: Label = Label.new()
		hp_lbl.text = "HULL %.0f / %.0f (%.0f%%)" % [cur_hp, m_hp, hp_ratio * 100.0]
		hp_lbl.add_theme_font_size_override("font_size", 11)
		hp_lbl.add_theme_color_override("font_color", hp_col)
		hp_row.add_child(hp_lbl)

		var hp_bar: ProgressBar = ProgressBar.new()
		hp_bar.custom_minimum_size = Vector2(0, 10)
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.show_percentage = false
		hp_bar.max_value = m_hp
		hp_bar.value = cur_hp
		hp_bar.add_theme_stylebox_override("fill", UiTheme.make_panel_style(hp_col, Color(0, 0, 0, 0), 0, 2, 0, 0))
		vb.add_child(hp_bar)

		# Theme, Battery %, Cargo info
		var st: Dictionary = v.get("state") if v.get("state") is Dictionary else {}
		var bat_cap: float = maxf(1.0, float(specs.get("battery_cap", 100.0)))
		var bat_pct: float = clampf(100.0 * float(st.get("battery", bat_cap)) / bat_cap, 0.0, 100.0)
		var cur_theme: String = str(v.get("chassis_theme"))
		var cargo_bonus: int = int(specs.get("cargo_slot_bonus", 0))
		var cargo_txt: String = ("  •  Cargo: +%d slots" % cargo_bonus) if cargo_bonus > 0 else ""

		var meta_l: Label = Label.new()
		meta_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_l.text = "Theme: %s  •  Battery: %.0f%%%s" % [cur_theme, bat_pct, cargo_txt]
		meta_l.add_theme_font_size_override("font_size", 12)
		meta_l.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		vb.add_child(meta_l)

		# 4 Action Buttons: REPAIR, REPAINT, RECALL, SAVE BLUEPRINT
		var btn_flow: HFlowContainer = HFlowContainer.new()
		btn_flow.add_theme_constant_override("h_separation", 6)
		btn_flow.add_theme_constant_override("v_separation", 6)
		vb.add_child(btn_flow)

		var v_ref: Node3D = v

		# 1. REPAIR
		var field_repair_iron: int=GameState.get_field_vehicle_repair_iron_cost()
		var repair_cost: Dictionary = {"Iron": field_repair_iron} if GameState.in_raid else {}
		var needs_repair: bool = cur_hp < m_hp - 0.5 or bat_pct < 99.0
		var rep_btn: Button = Button.new()
		rep_btn.text = "REPAIR (FREE)" if not GameState.in_raid else "REPAIR (%d Iron)" % field_repair_iron
		rep_btn.disabled = not needs_repair or (GameState.in_raid and not GameState.has_materials(repair_cost))
		UiTheme.style_button_accent(rep_btn, UiTheme.ACCENT_GREEN, needs_repair)
		_size_action(rep_btn)
		rep_btn.pressed.connect(func() -> void:
			if not is_instance_valid(v_ref) or not fleet.has(v_ref) or GameState.session.is_settling() or GameState.session.is_debrief():
				refresh_ui()
				return
			var live_hp := float(v_ref.get("hp"))
			var live_bat := float((v_ref.get("state") as Dictionary).get("battery", 0.0))
			var live_cap := float((v_ref.get("specs") as Dictionary).get("battery_cap", 0.0))
			if live_hp >= float(v_ref.get("max_hp")) - 0.5 and live_bat >= live_cap - 0.5:
				refresh_ui()
				return
			if GameState.in_raid and not GameState.consume_materials(repair_cost):
				EventBus.notification_pushed.emit("Need %d Iron to repair in Raid!" % field_repair_iron, "#fb7185")
				return
			v_ref.call("repair_full")
			AudioManager.play_sfx("garage_action")
			EventBus.notification_pushed.emit("%s repaired to 100%% hull!" % str(v_ref.get("blueprint_name")), "#4ade80")
			refresh_ui()
		)
		btn_flow.add_child(rep_btn)

		# 2. REPAINT (cycles all 7 Build Themes)
		var cur_idx: int = theme_names.find(cur_theme)
		var next_theme: String = theme_names[(cur_idx + 1) % theme_names.size()] if not theme_names.is_empty() else "Neon"
		var paint_btn: Button = Button.new()
		paint_btn.text = "REPAINT -> %s" % next_theme.to_upper()
		UiTheme.style_button_accent(paint_btn, Color.html(str(Registry.get_build_theme(next_theme).get("color", "#38bdf8"))), false)
		_size_action(paint_btn)
		paint_btn.pressed.connect(func() -> void:
			if not is_instance_valid(v_ref):
				refresh_ui()
				return
			v_ref.call("repaint_theme", next_theme)
			AudioManager.play_sfx("garage_action")
			EventBus.notification_pushed.emit("Repainted %s -> %s!" % [str(v_ref.get("blueprint_name")), next_theme], "#38bdf8")
			refresh_ui()
		)
		btn_flow.add_child(paint_btn)

		# 3. RECALL
		var recall_btn: Button = Button.new()
		recall_btn.text = "RECALL (+50% MATS)" if GameState.in_raid else "RECALL"
		UiTheme.style_button_accent(recall_btn, UiTheme.ACCENT_RED, false)
		_size_action(recall_btn)
		recall_btn.pressed.connect(func() -> void:
			_recall_vehicle(v_ref)
			refresh_ui()
		)
		btn_flow.add_child(recall_btn)

		# 4. SAVE BLUEPRINT
		var save_btn: Button = Button.new()
		save_btn.text = "SAVE BLUEPRINT"
		UiTheme.style_button_accent(save_btn, UiTheme.ACCENT_PURPLE, false)
		_size_action(save_btn)
		save_btn.pressed.connect(func() -> void:
			if not is_instance_valid(v_ref):
				refresh_ui()
				return
			var v_parts: Array = v_ref.get("parts").duplicate(true) if v_ref.get("parts") is Array else []
			for part: Variant in v_parts:
				if part is Dictionary:
					var normalized = BlueprintEngine.normalize_offset(part.get("offset", Vector3.ZERO))
					if normalized != null: part.offset = normalized
			var v_theme: String = str(v_ref.get("chassis_theme"))
			var v_name: String = "%s (%s)" % [str(v_ref.get("blueprint_name")), v_theme]
			var new_bp: Dictionary = {
				"id": "custom_veh_%d" % Time.get_ticks_msec(),
				"name": v_name,
				"category": "Vehicle",
				"is_vehicle": true,
				"theme": v_theme,
				"pieces": v_parts,
			}
			GameState.custom_blueprints.append(new_bp)
			if not SaveManager.save_game():
				GameState.custom_blueprints.erase(new_bp)
				EventBus.notification_pushed.emit("Blueprint save failed. Library unchanged.", "#fb7185")
				refresh_ui()
				return
			AudioManager.play_sfx("blueprint_capture")
			EventBus.notification_pushed.emit("Saved Vehicle Blueprint: %s" % v_name, "#c084fc")
			refresh_ui()
		)
		btn_flow.add_child(save_btn)


func _recall_vehicle(v: Node3D) -> void:
	if not is_instance_valid(v):
		return
	var vname: String = str(v.get("blueprint_name"))
	if is_instance_valid(_world) and _world.has_method("recall_contraption"):
		_world.call("recall_contraption", v)
		return
	EventBus.notification_pushed.emit("Cannot recall %s here." % vname, "#fbbf24")


func _build_hangar_tab(vehicle_bps: Array[Dictionary]) -> void:
	_body.add_child(UiTheme.make_section_header("Quick-Deploy Hangar (%d Blueprints)" % vehicle_bps.size(), UiTheme.ACCENT_AMBER))

	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)

	for bp: Dictionary in vehicle_bps:
		var specs: Dictionary = ContraptionEngine.compute_rig_specs(bp.get("pieces", []))
		var is_air: bool = bool(specs["is_aerial"])
		var is_custom: bool = str(bp.get("id", "")).begins_with("custom_")
		var acc: Color = UiTheme.ACCENT_PURPLE if is_custom else (UiTheme.BORDER_CYAN if is_air else UiTheme.ACCENT_AMBER)

		var card: PanelContainer = UiTheme.make_card(acc)
		grid.add_child(card)
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top: HBoxContainer = HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		vb.add_child(top)
		var name_l: Label = Label.new()
		name_l.text = str(bp["name"]).to_upper()
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_override("font", UiTheme.get_bold_font())
		top.add_child(name_l)
		if is_custom:
			top.add_child(UiTheme.make_badge("CUSTOM", UiTheme.ACCENT_PURPLE, 10))
		top.add_child(UiTheme.make_badge("AERIAL" if is_air else "GROUND", acc, 10))

		var cargo_s: String = ("  •  Cargo: +%d slots" % int(specs["cargo_slot_bonus"])) if int(specs["cargo_slot_bonus"]) > 0 else ""
		var spec_l: Label = Label.new()
		spec_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		spec_l.text = "Mass: %.0fkg  •  HP: %.0f  •  Max Speed: %.0f m/s\nLift: %.0fN  •  Turrets: %d  •  Drills: %d%s" % [
			float(specs["mass"]), float(specs["max_hp"]), float(specs["max_speed"]),
			float(specs["vertical_lift"]), int(specs["turret_count"]), int(specs["drill_count"]), cargo_s,
		]
		spec_l.add_theme_font_size_override("font_size", 12)
		spec_l.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		vb.add_child(spec_l)

		var bp_ref: Dictionary = bp
		var btn: Button = Button.new()
		if GameState.in_raid:
			var bill: Dictionary = BlueprintEngine.compute_blueprint_meta(bp).total_cost
			var missing: Dictionary = GameState.plan_material_consumption(bill).missing
			btn.disabled = not missing.is_empty()
			spec_l.text += "\nCost: " + UiTheme.format_mats(bill)
			if btn.disabled:
				spec_l.text += "\nMissing: " + UiTheme.format_mats(missing)
		btn.text = "NEED PARTS" if btn.disabled else ("DEPLOY" if GameState.in_raid else "TEST DRIVE")
		UiTheme.style_button_accent(btn, acc, true)
		_size_action(btn)
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("garage_action")
			stamp_blueprint_requested.emit(bp_ref)
		)
		vb.add_child(btn)
