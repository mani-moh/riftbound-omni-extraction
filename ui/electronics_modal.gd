extends Control
## Electronics Bench Modal: Craft & Deploy MK-I/II/III Collector Drones + Craft 3 Tech Gadgets.

signal close_requested()
signal deploy_drone_requested(drone_id: String)

var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"ELECTRONICS BENCH — COLLECTOR DRONES & TECH GADGETS",
		func() -> void: close_requested.emit(),
		"ASSEMBLE AUTONOMOUS HARVEST DRONES & TACTICAL FIELD ELECTRONICS",
		UiTheme.ACCENT_TEAL
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var top_p: HFlowContainer = HFlowContainer.new()
	top_p.add_theme_constant_override("h_separation", 8)
	_body.add_child(top_p)
	top_p.add_child(UiTheme.make_stat_pill("Credits", "%d cr" % GameState.credits, UiTheme.ACCENT_AMBER))

	var is_field: bool = GameState.session.is_active()
	_body.add_child(UiTheme.make_section_header("Autonomous 3D Collector Drones", UiTheme.ACCENT_TEAL))
	for did: String in Registry.COLLECTOR_DRONES.keys():
		var d: Dictionary = Registry.COLLECTOR_DRONES[did]
		var dname: String = str(d["name"])
		var owned: int = GameState.get_available_drone_count(did)
		var card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_TEAL)
		_body.add_child(card)
		var row: HFlowContainer = HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		card.add_child(row)

		var info_v: VBoxContainer = VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_v)
		var lbl: Label = Label.new()
		lbl.text = "%s  [%s: %d]" % [dname, "Carried (Bag)" if is_field else "Citadel", owned]
		lbl.add_theme_font_override("font", UiTheme.get_bold_font())
		info_v.add_child(lbl)
		var sub: Label = Label.new()
		sub.text = "%.0fs battery • %.0fm scan radius • T1-T%d • Mats: %s" % [float(d["battery"]), float(d["radius"]), int(d["max_tier"]), UiTheme.format_mats(d["mats"])]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		info_v.add_child(sub)

		var d_id: String = did
		var cbtn: Button = Button.new()
		cbtn.text = "CRAFT (%d cr)" % int(d["cost"])
		UiTheme.style_button_accent(cbtn, UiTheme.BORDER_CYAN, false)
		cbtn.pressed.connect(func() -> void:
			if GameState.session.is_active():
				if GameState.predict_field_route(dname).is_empty():
					EventBus.notification_pushed.emit("Backpack full — cannot store crafted drone!", "#fb7185")
					return
				if GameState.credits >= int(d["cost"]) and GameState.consume_materials(d["mats"]):
					GameState.credits -= int(d["cost"])
					GameState.add_item_to_active_storage(dname, 1, false, false)
					AudioManager.play_sfx("garage_action")
					refresh_ui()
			elif GameState.credits >= int(d["cost"]) and GameState.consume_materials(d["mats"]):
				GameState.credits -= int(d["cost"])
				GameState.drones_owned[d_id] = int(GameState.drones_owned.get(d_id, 0)) + 1
				AudioManager.play_sfx("garage_action")
				SaveManager.save_game()
				refresh_ui()
		)
		row.add_child(cbtn)

		var dbtn: Button = Button.new()
		dbtn.text = "DEPLOY" if is_field else "RAID ONLY"
		dbtn.disabled = (not is_field) or owned <= 0
		UiTheme.style_button_accent(dbtn, UiTheme.ACCENT_GREEN, is_field and owned > 0)
		dbtn.pressed.connect(func() -> void: deploy_drone_requested.emit(d_id))
		row.add_child(dbtn)

	_body.add_child(UiTheme.make_section_header("Tech Gadgets (3)", UiTheme.ACCENT_AMBER))
	for g: Dictionary in Registry.TECH_GADGETS:
		var gid: String = str(g["id"])
		var gname: String = str(g["name"])
		var owned_g: int = GameState.get_gadget_count(gid)
		var gb: Button = Button.new()
		gb.text = "CRAFT %s  [%s: %d] — %d cr + %s\n%s" % [gname.to_upper(), "Carried" if is_field else "Citadel", owned_g, int(g["cost"]), UiTheme.format_mats(g["mats"]), str(g["desc"])]
		UiTheme.style_button_accent(gb, UiTheme.ACCENT_AMBER, false)
		var g_ref: Dictionary = g
		gb.pressed.connect(func() -> void:
			if GameState.session.is_active():
				if GameState.predict_field_route(gname).is_empty():
					EventBus.notification_pushed.emit("Carried compartments full!", "#fb7185")
					return
				if GameState.credits >= int(g_ref["cost"]) and GameState.consume_materials(g_ref["mats"]):
					GameState.credits -= int(g_ref["cost"])
					GameState.add_item_to_active_storage(gname, 1, false, false)
					AudioManager.play_sfx("garage_action")
					refresh_ui()
			elif GameState.credits >= int(g_ref["cost"]) and GameState.consume_materials(g_ref["mats"]):
				GameState.credits -= int(g_ref["cost"])
				GameState.gadgets_owned[gid] = int(GameState.gadgets_owned.get(gid, 0)) + 1
				AudioManager.play_sfx("garage_action")
				SaveManager.save_game()
				refresh_ui()
		)
		_body.add_child(gb)
