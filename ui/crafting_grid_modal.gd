extends Control
## Field Craft 2x2 & Tactical Workbench 3x3 Modal with Autofill, Mirror Matching, and Station Weapons.

signal close_requested()
signal open_other_modal(modal_id: String)

var _body: VBoxContainer
var _grid_dim: int = 3
var _allow_3x3: bool = true
var _cells: Array[String] = []
var _status: Label


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"TACTICAL WORKBENCH & FIELD CRAFTING",
		func() -> void: close_requested.emit(),
		"SHAPED 2x2 & 3x3 FABRICATION  •  1-CLICK AUTOFILL  •  STATION WEAPONS",
		UiTheme.ACCENT_GREEN
	)
	_reset_cells()


func open_with_context(ctx: String, _world: Node3D) -> void:
	var is_field_only: bool = GameState.session.is_active() and ctx != "workbench"
	_allow_3x3 = not is_field_only
	_grid_dim = 2 if (ctx == "field_craft" or not _allow_3x3) else 3
	_reset_cells()
	refresh_ui()


func _reset_cells() -> void:
	_cells.clear()
	_cells.resize(_grid_dim * _grid_dim)
	for i: int in range(_cells.size()):
		_cells[i] = ""


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	if not _allow_3x3 and _grid_dim != 2:
		_grid_dim = 2
		_reset_cells()

	var top: HFlowContainer = HFlowContainer.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	_body.add_child(top)

	var b2: Button = Button.new()
	b2.text = "2x2 FIELD CRAFT"
	UiTheme.style_button_accent(b2, UiTheme.BORDER_CYAN, _grid_dim == 2)
	b2.pressed.connect(func() -> void: _grid_dim = 2; _reset_cells(); refresh_ui())
	top.add_child(b2)

	var b3: Button = Button.new()
	b3.text = "3x3 WORKBENCH" if _allow_3x3 else "3x3 WORKBENCH (REQUIRES BENCH)"
	b3.disabled = not _allow_3x3
	UiTheme.style_button_accent(b3, UiTheme.BORDER_CYAN, _grid_dim == 3)
	b3.pressed.connect(func() -> void:
		if not _allow_3x3:
			return
		_grid_dim = 3
		_reset_cells()
		refresh_ui()
	)
	top.add_child(b3)

	var codex_btn: Button = Button.new()
	codex_btn.text = "OPEN CRAFTING CODEX"
	UiTheme.style_button_accent(codex_btn, UiTheme.ACCENT_PURPLE, false)
	codex_btn.pressed.connect(func() -> void: open_other_modal.emit("CraftingCodexModal"))
	top.add_child(codex_btn)

	# Crafting Grid Card
	var grid_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_GREEN)
	_body.add_child(grid_card)
	var gv: VBoxContainer = VBoxContainer.new()
	gv.add_theme_constant_override("separation", 8)
	grid_card.add_child(gv)

	var grid_ui: GridContainer = GridContainer.new()
	grid_ui.columns = _grid_dim
	grid_ui.add_theme_constant_override("h_separation", 6)
	grid_ui.add_theme_constant_override("v_separation", 6)
	gv.add_child(grid_ui)
	for i: int in range(_cells.size()):
		var cb: Button = Button.new()
		cb.custom_minimum_size = Vector2(105, 42)
		var occupied: bool = not _cells[i].is_empty()
		cb.text = _cells[i] if occupied else "[Empty]"
		UiTheme.style_button_accent(cb, UiTheme.BORDER_CYAN if occupied else UiTheme.TEXT_MUTED, occupied)
		var idx: int = i
		cb.pressed.connect(func() -> void:
			_cells[idx] = ""
			refresh_ui()
		)
		grid_ui.add_child(cb)

	var matched: Dictionary = ShapedCrafting.match_grid(_cells, _grid_dim)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not matched.is_empty():
		var max_c: int = ShapedCrafting.get_max_craftable(matched, func(m: String) -> int: return GameState.get_total_item_count(m))
		var out_item: String = str(matched["output"])
		var can_fit: bool = (not GameState.session.is_active()) or (not GameState.predict_field_route(out_item).is_empty())
		_status.text = "MATCHED: %s x%d  (Craftable: %d%s)" % [out_item, int(matched["qty"]), max_c, "" if can_fit else " — CARRIED FULL"]
		_status.add_theme_font_override("font", UiTheme.get_bold_font())
		_status.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN if (max_c > 0 and can_fit) else UiTheme.ACCENT_AMBER)
		gv.add_child(_status)
		var craft_btn: Button = Button.new()
		craft_btn.text = "FABRICATE %s x%d" % [out_item.to_upper(), int(matched["qty"])]
		craft_btn.disabled = max_c <= 0 or not can_fit
		UiTheme.style_button_accent(craft_btn, UiTheme.ACCENT_GREEN, max_c > 0 and can_fit)
		craft_btn.pressed.connect(func() -> void:
			if GameState.session.is_settling() or GameState.session.is_debrief():
				return
			if GameState.session.is_active() and GameState.predict_field_route(out_item).is_empty():
				EventBus.notification_pushed.emit("Carried compartments full — free space first!", "#fb7185")
				return
			var ing: Dictionary = ShapedCrafting.get_recipe_ingredients(matched)
			if GameState.consume_materials(ing):
				GameState.add_item_to_active_storage(out_item, int(matched["qty"]), false, false)
				GameState.add_xp(25, "Crafting")
				AudioManager.play_sfx("anvil_strike")
				if GameState.session.is_home():
					SaveManager.save_game()
				refresh_ui()
		)
		gv.add_child(craft_btn)
	else:
		_status.text = "Select a schematic below to 1-Click Autofill the %dx%d grid:" % [_grid_dim, _grid_dim]
		_status.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		gv.add_child(_status)

	_body.add_child(UiTheme.make_section_header("%dx%d Schematics (Click to Autofill)" % [_grid_dim, _grid_dim], UiTheme.BORDER_CYAN))
	var rec_list: Array[Dictionary] = Registry.SHAPED_RECIPES_2X2 if _grid_dim == 2 else Registry.SHAPED_RECIPES_3X3
	var rgrid: GridContainer = GridContainer.new()
	rgrid.columns = UiTheme.responsive_columns(self, 3, 2, 1)
	rgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rgrid.add_theme_constant_override("h_separation", 6)
	rgrid.add_theme_constant_override("v_separation", 6)
	_body.add_child(rgrid)
	for rec: Dictionary in rec_list:
		var rb: Button = Button.new()
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var max_c: int = ShapedCrafting.get_max_craftable(rec, func(m: String) -> int: return GameState.get_total_item_count(m))
		rb.text = "%s  [Can craft: %d]\n%s" % [str(rec["name"]), max_c, UiTheme.format_mats(ShapedCrafting.get_recipe_ingredients(rec))]
		UiTheme.style_button_accent(rb, UiTheme.ACCENT_GREEN if max_c > 0 else UiTheme.TEXT_SECONDARY, false)
		var r_ref: Dictionary = rec
		rb.pressed.connect(func() -> void:
			_cells = ShapedCrafting.autofill_grid(r_ref)
			refresh_ui()
		)
		rgrid.add_child(rb)

	# Workbench Special Weapons (only when at a physical workbench in HOME)
	if _allow_3x3 and GameState.session.can_edit_home():
		_body.add_child(UiTheme.make_section_header("Workbench Special Weapons", UiTheme.ACCENT_AMBER))
		for wr: Dictionary in Registry.STATION_WEAPON_RECIPES:
			if str(wr["station"]) == "workbench":
				var wid: String = str(wr["weapon_id"])
				var w: Dictionary = Registry.get_weapon(wid)
				var owned: bool = GameState.unlocked_weapons.has(wid)
				var wb: Button = Button.new()
				wb.text = "%s — %s" % [str(w["name"]), "OWNED" if owned else ("%d cr + %s" % [int(wr["cost"]), UiTheme.format_mats(wr["mats"])])]
				wb.disabled = owned
				UiTheme.style_button_accent(wb, UiTheme.ACCENT_AMBER, not owned)
				wb.pressed.connect(func() -> void:
					if not GameState.session.can_edit_home():
						return
					if not GameState.unlocked_weapons.has(wid) and GameState.credits >= int(wr["cost"]) and GameState.consume_materials(wr["mats"]):
						GameState.credits -= int(wr["cost"])
						GameState.unlocked_weapons.append(wid)
						GameState.equip_newly_acquired_weapon(wid)
						SaveManager.save_game()
						EventBus.notification_pushed.emit("Crafted %s!" % str(w["name"]), "#fbbf24")
						refresh_ui()
				)
				_body.add_child(wb)
