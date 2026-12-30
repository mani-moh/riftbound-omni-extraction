extends Control
## Blast Furnace Modal: 5 Fuels (incl. High-Temp) + 10 Smelt Recipes + Live Queue.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"BLAST FURNACE — SMELTING & REFINING",
		func() -> void: close_requested.emit(),
		"LOAD INDUSTRIAL FUELS  •  QUEUE ALLOY SMELTING  •  HIGH-TEMP URANIUM REFINING",
		UiTheme.ACCENT_ORANGE
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var is_field: bool = GameState.session.is_active()
	var fuel_rem: float = GameState.session.field_furnace_fuel_remaining if is_field else GameState.furnace_fuel_remaining
	var fuel_spd: float = GameState.session.field_furnace_fuel_speed if is_field else GameState.furnace_fuel_speed
	var hi_temp: bool = GameState.session.field_furnace_high_temp if is_field else GameState.furnace_high_temp
	var q_arr: Array[Dictionary] = GameState.session.field_furnace_queue if is_field else GameState.furnace_queue

	var stats: HFlowContainer = HFlowContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("h_separation", 8)
	stats.add_theme_constant_override("v_separation", 6)
	_body.add_child(stats)
	stats.add_child(UiTheme.make_stat_pill("Scope", "FIELD JOBS (LOST ON EXIT)" if is_field else "CITADEL FURNACE", UiTheme.ACCENT_AMBER if is_field else UiTheme.ACCENT_GREEN))
	stats.add_child(UiTheme.make_stat_pill("Fuel Remaining", "%.1fs (%.2fx)" % [fuel_rem, fuel_spd], UiTheme.ACCENT_ORANGE))
	stats.add_child(UiTheme.make_stat_pill("High-Temp", "ACTIVE" if hi_temp else "OFF", UiTheme.ACCENT_AMBER if hi_temp else UiTheme.TEXT_MUTED))
	stats.add_child(UiTheme.make_stat_pill("Active Queue", "%d jobs" % q_arr.size(), UiTheme.BORDER_CYAN))

	if is_field and not GameState.session.field_furnace_ready.is_empty():
		var col_btn: Button = Button.new()
		col_btn.text = "COLLECT %d READY FIELD OUTPUT(S)" % GameState.session.field_furnace_ready.size()
		UiTheme.style_button_accent(col_btn, UiTheme.ACCENT_GREEN, true)
		col_btn.pressed.connect(func() -> void:
			var remain: Array[Dictionary] = []
			for rd: Dictionary in GameState.session.field_furnace_ready:
				if not GameState.add_item_to_active_storage(str(rd["name"]), int(rd["qty"]), false, false):
					remain.append(rd)
			GameState.session.field_furnace_ready = remain
			refresh_ui()
		)
		_body.add_child(col_btn)

	_body.add_child(UiTheme.make_section_header("Load Fuel (5 Tiers)", UiTheme.ACCENT_ORANGE))
	var fgrid: GridContainer = GridContainer.new()
	fgrid.columns = UiTheme.responsive_columns(self, 5, 3, 2)
	fgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fgrid.add_theme_constant_override("h_separation", 6)
	fgrid.add_theme_constant_override("v_separation", 6)
	_body.add_child(fgrid)
	for fname: String in Registry.FURNACE_FUELS.keys():
		var f: Dictionary = Registry.FURNACE_FUELS[fname]
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ht: bool = bool(f["high_temp"])
		btn.text = "%s%s\n%s • %.0fs (%.2fx)" % [fname, " [HT]" if ht else "", str(f["mat"]), float(f["burn_time"]), float(f["speed"])]
		UiTheme.style_button_accent(btn, UiTheme.ACCENT_AMBER if ht else UiTheme.ACCENT_ORANGE, false)
		var fn: String = fname
		btn.pressed.connect(func() -> void:
			if GameState.consume_materials({str(f["mat"]): 1}):
				if GameState.session.is_active():
					var st: Dictionary = {"fuel_remaining": GameState.session.field_furnace_fuel_remaining, "fuel_speed": GameState.session.field_furnace_fuel_speed, "high_temp": GameState.session.field_furnace_high_temp}
					SmeltingEngine.load_fuel(fn, st)
					GameState.session.field_furnace_fuel_remaining = float(st["fuel_remaining"])
					GameState.session.field_furnace_fuel_speed = float(st["fuel_speed"])
					GameState.session.field_furnace_high_temp = bool(st["high_temp"])
				else:
					var st2: Dictionary = {"fuel_remaining": GameState.furnace_fuel_remaining, "fuel_speed": GameState.furnace_fuel_speed, "high_temp": GameState.furnace_high_temp}
					SmeltingEngine.load_fuel(fn, st2)
					GameState.furnace_fuel_remaining = float(st2["fuel_remaining"])
					GameState.furnace_fuel_speed = float(st2["fuel_speed"])
					GameState.furnace_high_temp = bool(st2["high_temp"])
					SaveManager.save_game()
				AudioManager.play_sfx("anvil_strike")
				refresh_ui()
		)
		fgrid.add_child(btn)

	_body.add_child(UiTheme.make_section_header("Smelt Recipes (10)", UiTheme.ACCENT_AMBER))
	var rgrid: GridContainer = GridContainer.new()
	rgrid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	rgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rgrid.add_theme_constant_override("h_separation", 8)
	rgrid.add_theme_constant_override("v_separation", 6)
	_body.add_child(rgrid)
	for rec: Dictionary in Registry.SMELT_RECIPES:
		var rb: Button = Button.new()
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ht_r: bool = bool(rec["high_temp"])
		rb.text = "%s%s  (%.0fs)\nInputs: %s" % [str(rec["name"]), "  [HIGH-TEMP]" if ht_r else "", float(rec["time"]), UiTheme.format_mats(rec["inputs"])]
		UiTheme.style_button_accent(rb, UiTheme.ACCENT_AMBER if ht_r else UiTheme.BORDER_CYAN, false)
		var r_ref: Dictionary = rec
		rb.pressed.connect(func() -> void:
			if GameState.consume_materials(r_ref["inputs"]):
				var job: Dictionary = {"name": str(r_ref["name"]), "duration": float(r_ref["time"]), "progress": 0.0, "high_temp": bool(r_ref["high_temp"])}
				if GameState.session.is_active():
					GameState.session.field_furnace_queue.append(job)
				else:
					GameState.furnace_queue.append(job)
					SaveManager.save_game()
				AudioManager.play_sfx("anvil_strike")
				refresh_ui()
		)
		rgrid.add_child(rb)
