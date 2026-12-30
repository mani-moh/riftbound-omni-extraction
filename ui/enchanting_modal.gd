extends Control
## Arcane Infusion Table Modal: 11 Infusions, Tiered Offer Rolling, Reroll, Lv I->II->III Upgrade, Disenchant & Aether Arc Cannon.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"ARCANE INFUSION TABLE (11 INFUSIONS)",
		func() -> void: close_requested.emit(),
		"ATTUNE WEAPONS WITH RIFT INFUSIONS  •  UPGRADE TO LV.III  •  DISENCHANT FOR ESSENCE",
		UiTheme.ACCENT_PURPLE
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	if GameState.enchanting_offers.is_empty():
		GameState.enchanting_offers = EnchantingEngine.roll_offers()
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var wid: String = GameState.get_active_weapon_id()
	var w: Dictionary = Registry.get_weapon(wid)
	var cur_inf: Dictionary = GameState.weapon_infusions.get(wid, {})

	var stats: HFlowContainer = HFlowContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("h_separation", 8)
	stats.add_theme_constant_override("v_separation", 6)
	_body.add_child(stats)
	stats.add_child(UiTheme.make_stat_pill("Active Weapon", str(w["name"]), UiTheme.BORDER_CYAN))
	stats.add_child(UiTheme.make_stat_pill("Essence", "%d" % GameState.essence, UiTheme.ACCENT_PURPLE))
	stats.add_child(UiTheme.make_stat_pill("Infusion", ("%s Lv.%d" % [str(cur_inf["name"]), int(cur_inf["level"])]) if not cur_inf.is_empty() else "None", UiTheme.ACCENT_AMBER))

	var act_row: HFlowContainer = HFlowContainer.new()
	act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_theme_constant_override("h_separation", 8)
	act_row.add_theme_constant_override("v_separation", 6)
	_body.add_child(act_row)

	var reroll_btn: Button = Button.new()
	reroll_btn.text = "REROLL OFFERS (%d ESSENCE)" % EnchantingEngine.REROLL_ESSENCE_COST
	UiTheme.style_button_accent(reroll_btn, UiTheme.BORDER_CYAN, false)
	reroll_btn.pressed.connect(func() -> void:
		if GameState.essence >= EnchantingEngine.REROLL_ESSENCE_COST:
			GameState.essence -= EnchantingEngine.REROLL_ESSENCE_COST
			GameState.enchanting_offers = EnchantingEngine.roll_offers()
			AudioManager.play_sfx("arcane_chime")
			refresh_ui()
	)
	act_row.add_child(reroll_btn)

	if not cur_inf.is_empty():
		var lv: int = int(cur_inf["level"])
		if lv < 3:
			var up_cost: int = EnchantingEngine.get_upgrade_cost(lv)
			var up_btn: Button = Button.new()
			up_btn.text = "UPGRADE TO LV.%d (%d ESSENCE)" % [lv + 1, up_cost]
			UiTheme.style_button_accent(up_btn, UiTheme.ACCENT_PURPLE, GameState.essence >= up_cost)
			up_btn.pressed.connect(func() -> void:
				if GameState.essence >= up_cost:
					GameState.essence -= up_cost
					cur_inf["level"] = lv + 1
					GameState.weapon_infusions[wid] = cur_inf
					AudioManager.play_sfx("arcane_chime")
					SaveManager.save_game()
					refresh_ui()
			)
			act_row.add_child(up_btn)
		var dis_btn: Button = Button.new()
		var refund: int = EnchantingEngine.get_disenchant_refund(lv)
		dis_btn.text = "DISENCHANT (+%d ESSENCE)" % refund
		UiTheme.style_button_accent(dis_btn, UiTheme.ACCENT_RED, false)
		dis_btn.pressed.connect(func() -> void:
			GameState.essence += refund
			GameState.weapon_infusions.erase(wid)
			SaveManager.save_game()
			refresh_ui()
		)
		act_row.add_child(dis_btn)

	_body.add_child(UiTheme.make_section_header("Available Infusion Offers", UiTheme.ACCENT_PURPLE))
	for offer: Dictionary in GameState.enchanting_offers:
		var ob: Button = Button.new()
		var ec: int = int(offer["essence_cost"])
		ob.text = "INFUSE: %s Lv.%d  (%d Essence)\n%s" % [str(offer["name"]), int(offer["level"]), ec, str(offer["desc"])]
		UiTheme.style_button_accent(ob, UiTheme.ACCENT_PURPLE, GameState.essence >= ec)
		var o_ref: Dictionary = offer
		ob.pressed.connect(func() -> void:
			var cost_e: int = int(o_ref["essence_cost"])
			if GameState.essence >= cost_e:
				GameState.essence -= cost_e
				GameState.weapon_infusions[wid] = {"name": str(o_ref["name"]), "level": int(o_ref["level"])}
				GameState.enchanting_offers = EnchantingEngine.roll_offers()
				AudioManager.play_sfx("arcane_chime")
				SaveManager.save_game()
				refresh_ui()
		)
		_body.add_child(ob)

	if GameState.session.can_edit_home():
		_body.add_child(UiTheme.make_section_header("Arcane Attuned Weapons", UiTheme.ACCENT_AMBER))
		for wr: Dictionary in Registry.STATION_WEAPON_RECIPES:
			if str(wr["station"]) == "arcane_table":
				var wid2: String = str(wr["weapon_id"])
				var w2: Dictionary = Registry.get_weapon(wid2)
				var owned2: bool = GameState.unlocked_weapons.has(wid2)
				var wb: Button = Button.new()
				wb.text = "ATTUNE %s — %s" % [str(w2["name"]).to_upper(), "OWNED" if owned2 else ("%d cr + %s" % [int(wr["cost"]), UiTheme.format_mats(wr["mats"])])]
				wb.disabled = owned2
				UiTheme.style_button_accent(wb, UiTheme.ACCENT_AMBER, not owned2)
				wb.pressed.connect(func() -> void:
					if not GameState.session.can_edit_home():
						return
					if not GameState.unlocked_weapons.has(wid2) and GameState.credits >= int(wr["cost"]) and GameState.consume_materials(wr["mats"]):
						GameState.credits -= int(wr["cost"])
						GameState.unlocked_weapons.append(wid2)
						GameState.equip_newly_acquired_weapon(wid2)
						SaveManager.save_game()
						refresh_ui()
				)
				_body.add_child(wb)
