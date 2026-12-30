extends Control
## Campfire & Kitchen Modal: All 6 Buff Meals.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"CAMPFIRE & KITCHEN — BUFF MEALS",
		func() -> void: close_requested.emit(),
		"COOK FIELD RATIONS FOR SUSTAINED COMBAT & EXTRACTION BONUSES",
		UiTheme.ACCENT_ORANGE
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 2, 1, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	var is_field: bool = GameState.session.is_active()
	for m: Dictionary in Registry.MEALS:
		var mname: String = str(m["name"])
		var owned: int = GameState.get_accessible_item_count(mname, "field_consumable") if is_field else int(GameState.meals_owned.get(mname, 0))
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s  [%s: %d]\n%s\nMats: %s" % [mname, "Carried" if is_field else "Citadel", owned, str(m["desc"]), UiTheme.format_mats(m["mats"])]
		UiTheme.style_button_accent(btn, UiTheme.ACCENT_ORANGE, false)
		var m_ref: Dictionary = m
		btn.pressed.connect(func() -> void:
			if GameState.session.is_active():
				if GameState.predict_field_route(mname).is_empty():
					EventBus.notification_pushed.emit("Carried compartments full!", "#fb7185")
					return
				if GameState.consume_materials(m_ref["mats"]):
					GameState.add_item_to_active_storage(mname, 1, false, false)
					AudioManager.play_sfx("brewing_clink")
					refresh_ui()
			else:
				if GameState.consume_materials(m_ref["mats"]):
					GameState.meals_owned[mname] = int(GameState.meals_owned.get(mname, 0)) + 1
					AudioManager.play_sfx("brewing_clink")
					SaveManager.save_game()
					refresh_ui()
		)
		grid.add_child(btn)
