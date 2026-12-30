extends Control
## Brewing Lab Modal: All 8 Potions, Optional Quartz / Aether Shard Catalyst, and Queued Brewing.

signal close_requested()
var _body: VBoxContainer
var _catalyst: String = ""


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"BREWING LAB — POTIONS & CATALYSTS",
		func() -> void: close_requested.emit(),
		"SYNTHESIZE COMBAT TONICS  •  ADD QUARTZ OR AETHER CATALYSTS FOR +40% DURATION",
		UiTheme.ACCENT_GREEN
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var is_field: bool = GameState.session.is_active()
	var q_arr: Array[Dictionary] = GameState.session.field_brewing_queue if is_field else GameState.brewing_queue

	var top: HFlowContainer = HFlowContainer.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	_body.add_child(top)
	top.add_child(UiTheme.make_stat_pill("Scope", "FIELD JOBS (LOST ON EXIT)" if is_field else "CITADEL LAB", UiTheme.ACCENT_AMBER if is_field else UiTheme.ACCENT_GREEN))
	top.add_child(UiTheme.make_stat_pill("Catalyst", _catalyst if not _catalyst.is_empty() else "None", UiTheme.ACCENT_PURPLE))
	top.add_child(UiTheme.make_stat_pill("Brew Queue", "%d active" % q_arr.size(), UiTheme.ACCENT_GREEN))

	if is_field and not GameState.session.field_brewing_ready.is_empty():
		var col_btn: Button = Button.new()
		col_btn.text = "COLLECT %d READY FIELD TONIC(S)" % GameState.session.field_brewing_ready.size()
		UiTheme.style_button_accent(col_btn, UiTheme.ACCENT_GREEN, true)
		col_btn.pressed.connect(func() -> void:
			var remain: Array[Dictionary] = []
			for rd: Dictionary in GameState.session.field_brewing_ready:
				if not GameState.add_item_to_active_storage(str(rd["name"]), int(rd["qty"]), false, false):
					remain.append(rd)
			GameState.session.field_brewing_ready = remain
			refresh_ui()
		)
		_body.add_child(col_btn)

	for cname: String in ["", "Quartz", "Aether Shard"]:
		var cb: Button = Button.new()
		cb.text = "NO CATALYST" if cname.is_empty() else ("CATALYST: " + cname.to_upper())
		UiTheme.style_button_accent(cb, UiTheme.ACCENT_PURPLE, _catalyst == cname)
		var cn: String = cname
		cb.pressed.connect(func() -> void: _catalyst = cn; refresh_ui())
		top.add_child(cb)

	_body.add_child(UiTheme.make_section_header("Tonic Formulas (8)", UiTheme.ACCENT_GREEN))
	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_body.add_child(grid)
	for p: Dictionary in Registry.POTIONS:
		var pb: Button = Button.new()
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.text = "%s  (%.0fs dur • %.0fs brew)\n%s\nMats: %s" % [str(p["name"]), float(p["duration"]), float(p["brew_time"]), str(p["desc"]), UiTheme.format_mats(p["mats"])]
		UiTheme.style_button_accent(pb, UiTheme.ACCENT_GREEN, false)
		var p_ref: Dictionary = p
		pb.pressed.connect(func() -> void:
			var cost_mats: Dictionary = p_ref["mats"].duplicate(true)
			if not _catalyst.is_empty():
				cost_mats[_catalyst] = int(cost_mats.get(_catalyst, 0)) + 1
			if GameState.consume_materials(cost_mats):
				if GameState.session.is_active():
					BrewingEngine.enqueue_potion(GameState.session.field_brewing_queue, str(p_ref["id"]), _catalyst)
				else:
					BrewingEngine.enqueue_potion(GameState.brewing_queue, str(p_ref["id"]), _catalyst)
					SaveManager.save_game()
				AudioManager.play_sfx("brewing_clink")
				refresh_ui()
		)
		grid.add_child(pb)
