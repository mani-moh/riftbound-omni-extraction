extends Control
## Anvil Reforger Modal: Durability Repair, Repair All, Tempering +0..+5 Masterwork, and Station Weapons.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"ANVIL REFORGER — DURABILITY & TEMPERING (+0 -> +5)",
		func() -> void: close_requested.emit(),
		"RESTORE WEAPON CONDITION  •  TEMPER MASTERWORK TIERS  •  FORGE PRECISION ARMS",
		UiTheme.ACCENT_AMBER
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var top: HFlowContainer = HFlowContainer.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	_body.add_child(top)
	top.add_child(UiTheme.make_stat_pill("Credits", "%d cr" % GameState.credits, UiTheme.ACCENT_AMBER))

	var is_field: bool = GameState.session.is_active()
	var target_weapons: Array[String] = []
	if is_field:
		for hw: String in GameState.hotbar_weapons:
			if not hw.is_empty() and not target_weapons.has(hw):
				target_weapons.append(hw)
	else:
		target_weapons = GameState.unlocked_weapons.duplicate()

	var rep_all: Button = Button.new()
	rep_all.text = "REPAIR CARRIED WEAPONS" if is_field else "REPAIR ALL WEAPONS"
	UiTheme.style_button_accent(rep_all, UiTheme.ACCENT_GREEN, false)
	rep_all.pressed.connect(func() -> void:
		for wid: String in target_weapons:
			var tl: int = int(GameState.weapon_temper.get(wid, 0))
			var md: float = DurabilityEngine.get_max_durability(wid, tl)
			var cd: float = float(GameState.weapon_durability.get(wid, md))
			var cost: int = DurabilityEngine.get_repair_cost(cd, md)
			if cost > 0 and GameState.credits >= cost:
				GameState.credits -= cost
				GameState.weapon_durability[wid] = md
		AudioManager.play_sfx("anvil_strike")
		if GameState.session.is_home():
			SaveManager.save_game()
		refresh_ui()
	)
	top.add_child(rep_all)

	var arm_avg: float = GameState.get_average_armor_durability()
	var arm_cost: int = GameState.get_armor_repair_cost()
	var rep_arm: Button = Button.new()
	rep_arm.text = "REPAIR ALL ARMOR (%.0f%% -> %d cr)" % [arm_avg, arm_cost] if arm_cost > 0 else "ARMOR PRISTINE (100%%)"
	rep_arm.disabled = arm_cost <= 0 or GameState.credits < arm_cost
	UiTheme.style_button_accent(rep_arm, UiTheme.ACCENT_TEAL, not rep_arm.disabled)
	rep_arm.pressed.connect(func() -> void:
		var paid: int = GameState.repair_all_armor()
		if paid > 0:
			AudioManager.play_sfx("anvil_strike")
			EventBus.notification_pushed.emit("All Armor Repaired to 100%% (-%d cr)" % paid, "#4ade80")
			if GameState.session.is_home():
				SaveManager.save_game()
			refresh_ui()
	)
	top.add_child(rep_arm)

	top.add_child(UiTheme.make_stat_pill(
		"Armor Plates",
		"H:%.0f%% C:%.0f%% B:%.0f%%" % [
			float(GameState.armor_durability.get("Helm", 100.0)),
			float(GameState.armor_durability.get("Chest", 100.0)),
			float(GameState.armor_durability.get("Boots", 100.0)),
		],
		UiTheme.ACCENT_GREEN if arm_avg >= 70.0 else (UiTheme.ACCENT_AMBER if arm_avg >= 35.0 else UiTheme.ACCENT_RED)
	))

	_body.add_child(UiTheme.make_section_header("Carried Weapons Maintenance" if is_field else "Unlocked Weapons Maintenance", UiTheme.BORDER_CYAN))
	for wid: String in target_weapons:
		var w: Dictionary = Registry.get_weapon(wid)
		var tl: int = int(GameState.weapon_temper.get(wid, 0))
		var md: float = DurabilityEngine.get_max_durability(wid, tl)
		var cd: float = float(GameState.weapon_durability.get(wid, md))
		var cond: String = DurabilityEngine.get_condition(cd, md)
		var rcost: int = DurabilityEngine.get_repair_cost(cd, md)
		var rcol: Color = UiTheme.get_rarity_color(str(w.get("rarity", "Common")))

		var card: PanelContainer = UiTheme.make_card(rcol)
		_body.add_child(card)
		var row: HFlowContainer = HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		card.add_child(row)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s +%d  [%s] — Dur: %.0f / %.0f" % [str(w["name"]), tl, cond, cd, md]
		lbl.add_theme_font_override("font", UiTheme.get_bold_font())
		row.add_child(lbl)

		var rbtn: Button = Button.new()
		rbtn.text = "REPAIR (%d cr)" % rcost
		rbtn.disabled = rcost <= 0 or GameState.credits < rcost
		UiTheme.style_button_accent(rbtn, UiTheme.ACCENT_GREEN, not rbtn.disabled)
		var w_id: String = wid
		rbtn.pressed.connect(func() -> void:
			GameState.credits -= rcost
			GameState.weapon_durability[w_id] = md
			AudioManager.play_sfx("anvil_strike")
			if GameState.session.is_home():
				SaveManager.save_game()
			refresh_ui()
		)
		row.add_child(rbtn)

		var nxt: Dictionary = DurabilityEngine.get_next_temper_spec(tl)
		if not nxt.is_empty():
			var tbtn: Button = Button.new()
			tbtn.text = "TEMPER +%d (%d cr)" % [int(nxt["to"]), int(nxt["cost"])]
			UiTheme.style_button_accent(tbtn, UiTheme.ACCENT_AMBER, false)
			tbtn.pressed.connect(func() -> void:
				var cost_t: int = int(nxt["cost"])
				if GameState.credits < cost_t:
					return
				var paid: bool = GameState.consume_materials(nxt["primary"])
				if not paid:
					paid = GameState.consume_materials(nxt["fallback"])
				if paid:
					GameState.credits -= cost_t
					GameState.weapon_temper[w_id] = int(nxt["to"])
					GameState.weapon_durability[w_id] = DurabilityEngine.get_max_durability(w_id, int(nxt["to"]))
					AudioManager.play_sfx("anvil_strike")
					if GameState.session.is_home():
						SaveManager.save_game()
					refresh_ui()
			)
			row.add_child(tbtn)
		else:
			row.add_child(UiTheme.make_badge("MASTERWORK +5", UiTheme.ACCENT_AMBER, 11))

	if GameState.session.can_edit_home():
		_body.add_child(UiTheme.make_section_header("Anvil Station Forged Weapons", UiTheme.ACCENT_AMBER))
		for wr: Dictionary in Registry.STATION_WEAPON_RECIPES:
			if str(wr["station"]) == "anvil_reforger":
				var wid2: String = str(wr["weapon_id"])
				var w2: Dictionary = Registry.get_weapon(wid2)
				var owned2: bool = GameState.unlocked_weapons.has(wid2)
				var wb: Button = Button.new()
				wb.text = "FORGE %s — %s" % [str(w2["name"]).to_upper(), "OWNED" if owned2 else ("%d cr + %s" % [int(wr["cost"]), UiTheme.format_mats(wr["mats"])])]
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
