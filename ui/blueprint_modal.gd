extends Control
## Blueprint Library Modal [P]: Starter & Custom Captured Blueprints with Footprint, Piece Count,
## Material Cost affordability badges, Inline Rename/Delete, Stamp Ghost, and Share Codes.

signal close_requested()
signal stamp_blueprint_requested(bp: Dictionary)

var _body: VBoxContainer
var _world: Node3D = null
var _share_box: LineEdit
var _renaming_id: String = ""


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"BLUEPRINT LIBRARY & SHARE CODES [P]",
		func() -> void: close_requested.emit(),
		"BFS CLUSTER CAPTURE  •  3D ROTATABLE GHOST STAMP  •  EXPORT / IMPORT SHARE CODES",
		UiTheme.BORDER_CYAN
	)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	_renaming_id = ""
	refresh_ui()


func refresh_ui() -> void:
	if not is_instance_valid(_body):
		return
	for c: Node in _body.get_children():
		c.queue_free()

	var top_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_CYAN)
	_body.add_child(top_card)
	var top: HFlowContainer = HFlowContainer.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	top_card.add_child(top)

	var cap_btn: Button = Button.new()
	cap_btn.text = "CAPTURE NEARBY CLUSTER"
	UiTheme.style_button_accent(cap_btn, UiTheme.ACCENT_AMBER, false)
	cap_btn.pressed.connect(_capture_nearby)
	top.add_child(cap_btn)

	_share_box = LineEdit.new()
	_share_box.placeholder_text = "Paste RB-BP1:... Share Code here"
	_share_box.custom_minimum_size = Vector2(240, 34)
	_share_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_share_box)

	var imp_btn: Button = Button.new()
	imp_btn.text = "IMPORT CODE"
	UiTheme.style_button_accent(imp_btn, UiTheme.ACCENT_GREEN, false)
	imp_btn.pressed.connect(func() -> void:
		var dec: Dictionary = BlueprintEngine.decode_share_code(_share_box.text)
		if not dec.is_empty():
			if not dec.has("id") or str(dec["id"]).is_empty():
				dec["id"] = "custom_%d" % Time.get_ticks_msec()
			GameState.custom_blueprints.append(dec)
			SaveManager.save_game()
			EventBus.notification_pushed.emit("Imported Blueprint: %s" % str(dec["name"]), "#4ade80")
			refresh_ui()
	)
	top.add_child(imp_btn)

	var total_bps: int = Registry.STARTER_BLUEPRINTS.size() + GameState.custom_blueprints.size()
	_body.add_child(UiTheme.make_section_header("Available Blueprints (%d)" % total_bps, UiTheme.BORDER_CYAN))

	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)

	for bp: Dictionary in Registry.STARTER_BLUEPRINTS:
		_add_blueprint_card(grid, bp, -1)
	for ci: int in range(GameState.custom_blueprints.size()):
		var cbp: Variant = GameState.custom_blueprints[ci]
		if cbp is Dictionary:
			_add_blueprint_card(grid, cbp as Dictionary, ci)


func _add_blueprint_card(grid: GridContainer, bp: Dictionary, custom_idx: int) -> void:
	var is_veh: bool = bool(bp.get("is_vehicle", false))
	var is_custom: bool = custom_idx >= 0
	var bp_id: String = str(bp.get("id", "bp_%d" % custom_idx))
	var acc: Color = UiTheme.ACCENT_PURPLE if is_custom else (UiTheme.ACCENT_AMBER if is_veh else UiTheme.BORDER_CYAN)
	var meta: Dictionary = BlueprintEngine.compute_blueprint_meta(bp)
	var total_cost: Dictionary = meta.get("total_cost", {})

	var card: PanelContainer = UiTheme.make_card(acc)
	grid.add_child(card)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	vb.add_child(header)

	if is_custom and _renaming_id == bp_id:
		var ren_edit: LineEdit = LineEdit.new()
		ren_edit.text = str(bp.get("name", "Custom Blueprint"))
		ren_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(ren_edit)
		var save_ren: Button = Button.new()
		save_ren.text = "SAVE"
		UiTheme.style_button_accent(save_ren, UiTheme.ACCENT_GREEN, true)
		save_ren.pressed.connect(func() -> void:
			var new_name: String = ren_edit.text.strip_edges()
			if not new_name.is_empty() and custom_idx >= 0 and custom_idx < GameState.custom_blueprints.size():
				GameState.custom_blueprints[custom_idx]["name"] = new_name
				SaveManager.save_game()
				EventBus.notification_pushed.emit("Renamed blueprint to '%s'" % new_name, "#4ade80")
			_renaming_id = ""
			refresh_ui()
		)
		header.add_child(save_ren)
	else:
		var name_l: Label = Label.new()
		name_l.text = str(bp.get("name", "Blueprint"))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_override("font", UiTheme.get_bold_font())
		header.add_child(name_l)
		header.add_child(UiTheme.make_badge("VEHICLE" if is_veh else "STRUCTURE", acc, 10))
		if is_custom:
			header.add_child(UiTheme.make_badge("CUSTOM", UiTheme.ACCENT_PURPLE, 10))

	var sub_l: Label = Label.new()
	sub_l.text = "%.0fm × %.0fm  •  %d pieces" % [
		float(meta.get("footprint_w", 0.0)),
		float(meta.get("footprint_d", 0.0)),
		int(meta.get("piece_count", 0)),
	]
	sub_l.add_theme_font_size_override("font_size", 12)
	sub_l.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	vb.add_child(sub_l)

	# Material Cost Badges (Green = affordable, Rose = missing)
	if not total_cost.is_empty():
		var cost_flow: HFlowContainer = HFlowContainer.new()
		cost_flow.add_theme_constant_override("h_separation", 4)
		cost_flow.add_theme_constant_override("v_separation", 4)
		vb.add_child(cost_flow)
		for mk: String in total_cost.keys():
			var need: int = int(total_cost[mk])
			var have: int = GameState.get_total_item_count(mk)
			var ok: bool = have >= need
			var bcol: Color = UiTheme.ACCENT_GREEN if ok else UiTheme.ACCENT_RED
			cost_flow.add_child(UiTheme.make_badge("%s %d/%d" % [mk, have, need], bcol, 10))

	# Action buttons row
	var actions: HFlowContainer = HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 4)
	vb.add_child(actions)

	var bp_ref: Dictionary = bp
	var sbtn: Button = Button.new()
	sbtn.text = ("DEPLOY" if GameState.in_raid else "TEST DRIVE") if is_veh else "STAMP"
	sbtn.disabled = is_veh and GameState.in_raid and not GameState.has_materials(total_cost)
	UiTheme.style_button_accent(sbtn, acc, true)
	sbtn.pressed.connect(func() -> void: stamp_blueprint_requested.emit(bp_ref))
	actions.add_child(sbtn)

	var cbtn: Button = Button.new()
	cbtn.text = "CODE"
	UiTheme.style_button_accent(cbtn, UiTheme.TEXT_SECONDARY, false)
	cbtn.pressed.connect(func() -> void:
		_share_box.text = BlueprintEngine.encode_share_code(bp_ref)
		EventBus.notification_pushed.emit("Share Code generated in input box!", "#38bdf8")
	)
	actions.add_child(cbtn)

	if is_custom:
		var rbtn: Button = Button.new()
		rbtn.text = "RENAME"
		UiTheme.style_button_accent(rbtn, UiTheme.ACCENT_AMBER, false)
		rbtn.pressed.connect(func() -> void:
			_renaming_id = bp_id
			refresh_ui()
		)
		actions.add_child(rbtn)

		var dbtn: Button = Button.new()
		dbtn.text = "DELETE"
		UiTheme.style_button_accent(dbtn, UiTheme.ACCENT_RED, false)
		dbtn.pressed.connect(func() -> void:
			if custom_idx >= 0 and custom_idx < GameState.custom_blueprints.size():
				var dname: String = str(GameState.custom_blueprints[custom_idx].get("name", "Blueprint"))
				GameState.custom_blueprints.remove_at(custom_idx)
				SaveManager.save_game()
				AudioManager.play_sfx("build_dismantle")
				EventBus.notification_pushed.emit("Deleted Blueprint: %s" % dname, "#fb7185")
				refresh_ui()
		)
		actions.add_child(dbtn)


func _capture_nearby() -> void:
	if not is_instance_valid(_world):
		return
	var be: BuildingEngine = _world.get("build_engine")
	var p_var: Variant = _world.get("player")
	if be == null or not is_instance_valid(p_var):
		return
	var p: Node3D = p_var
	var cap: Dictionary = BlueprintEngine.capture_cluster(be.pieces, p.global_position, "Custom Cluster #%d" % (GameState.custom_blueprints.size() + 1))
	if not (cap["pieces"] as Array).is_empty():
		GameState.custom_blueprints.append(cap)
		AudioManager.play_sfx("blueprint_capture")
		SaveManager.save_game()
		EventBus.notification_pushed.emit("Captured BFS cluster (%d pieces)!" % (cap["pieces"] as Array).size(), "#4ade80")
		refresh_ui()
	else:
		EventBus.notification_pushed.emit("No placed structures nearby to capture!", "#fbbf24")
