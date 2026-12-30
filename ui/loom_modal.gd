extends Control
## Loom & Rig Tailor Modal: 3-Slot Exo-Armor (Helm, Chest, Boots) across all 5 Sets with live 3pc Set Bonuses.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"LOOM & RIG TAILOR — 3-SLOT EXO-ARMOR",
		func() -> void: close_requested.emit(),
		"CRAFT & EQUIP EXO-RIG SETS  •  MATCH 3 PIECES TO ACTIVATE SET BONUSES",
		Color("#ec4899")
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var stats: Dictionary = ArmorEngine.compute_armor_stats(GameState.equipped_armor)
	var pills: HFlowContainer = HFlowContainer.new()
	pills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pills.add_theme_constant_override("h_separation", 8)
	pills.add_theme_constant_override("v_separation", 6)
	_body.add_child(pills)
	pills.add_child(UiTheme.make_stat_pill("Set Bonus", str(stats["active_set_name"]) if not str(stats["active_set_name"]).is_empty() else "None", Color("#ec4899")))
	pills.add_child(UiTheme.make_stat_pill("Armor HP", "+%.0f" % float(stats["hp"]), UiTheme.ACCENT_GREEN))
	pills.add_child(UiTheme.make_stat_pill("Armor SHD", "+%.0f" % float(stats["shield"]), UiTheme.BORDER_CYAN))
	pills.add_child(UiTheme.make_stat_pill("Bag Slots", "+%d" % int(stats["bag_slots"]), UiTheme.ACCENT_AMBER))

	var can_edit: bool = GameState.session.can_edit_home()
	if not can_edit:
		var warn: Label = Label.new()
		warn.text = "FIELD MODE: Remote Citadel armor switching & fabrication unavailable during an active raid."
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
		_body.add_child(warn)

	for set_id: String in Registry.ARMOR_SETS.keys():
		var s: Dictionary = Registry.ARMOR_SETS[set_id]
		var rcol: Color = UiTheme.get_rarity_color(str(s["rarity"]))
		var card: PanelContainer = UiTheme.make_card(rcol)
		_body.add_child(card)
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var hdr_row: HFlowContainer = HFlowContainer.new()
		hdr_row.add_theme_constant_override("h_separation", 8)
		vb.add_child(hdr_row)
		var hdr: Label = Label.new()
		hdr.text = "%s  —  3pc: %s (%s)" % [str(s["name"]).to_upper(), str(s["set_name"]), str(s["set_desc"])]
		hdr.add_theme_font_override("font", UiTheme.get_bold_font())
		hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hdr_row.add_child(hdr)
		hdr_row.add_child(UiTheme.make_badge(str(s["rarity"]).to_upper(), rcol, 10))

		var mat_lbl: Label = Label.new()
		mat_lbl.text = "Piece Craft Cost: %d cr + %s" % [int(s["piece_cost"]), UiTheme.format_mats(s["piece_mats"])]
		mat_lbl.add_theme_font_size_override("font_size", 12)
		mat_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		vb.add_child(mat_lbl)

		var row: HFlowContainer = HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		vb.add_child(row)
		for slot: String in ["Helm", "Chest", "Boots"]:
			var key: String = "%s_%s" % [set_id, slot]
			var owned: bool = bool(GameState.unlocked_armor.get(key, false))
			var lost_before: bool = (not owned) and bool(GameState.discovered_armor.get(key, false))
			var eq: bool = str(GameState.equipped_armor.get(slot, "")) == set_id
			var btn: Button = Button.new()
			var status_s: String = "EQUIPPED" if eq else ("EQUIP" if owned else (("REPLACE %d cr" if lost_before else "CRAFT %d cr") % int(s["piece_cost"])))
			btn.text = "%s: %s" % [slot.to_upper(), status_s]
			btn.disabled = not can_edit
			UiTheme.style_button_accent(btn, rcol, eq)
			var sid: String = set_id
			var sl: String = slot
			var ky: String = key
			btn.pressed.connect(func() -> void:
				if not GameState.session.can_edit_home():
					return
				if GameState.is_gear_insured() and str(GameState.equipped_armor.get(sl, "")) != sid:
					EventBus.notification_pushed.emit("Cancel active insurance before changing equipped armor!", "#fbbf24")
					return
				if not bool(GameState.unlocked_armor.get(ky, false)):
					if GameState.credits < int(s["piece_cost"]) or not GameState.consume_materials(s["piece_mats"]):
						EventBus.notification_pushed.emit("Insufficient credits or Citadel stash materials!", "#fb7185")
						return
					GameState.credits -= int(s["piece_cost"])
					GameState.unlocked_armor[ky] = true
					GameState.discovered_armor[ky] = true
				GameState.equipped_armor[sl] = sid
				AudioManager.play_sfx("loom_weave")
				EventBus.inventory_changed.emit()
				SaveManager.save_game()
				refresh_ui()
			)
			row.add_child(btn)
