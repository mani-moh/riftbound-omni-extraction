extends Control
## Tarkov 4-Compartment Inventory Modal [Tab]:
## HOME: Explicit Pack 1 / Pack All & Unpack 1 / Unpack All across Stash + Potions/Meals/Gadgets/Drones.
## ACTIVE: Explicit field transfers between Rig/Bag/Safe Pocket/Pouch + explicit Unpack Ammo Crates.

signal close_requested()
var _body: VBoxContainer
var _world: Node3D = null
var _sel_comp: String = ""
var _sel_item: String = ""


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"TACTICAL INVENTORY — 4 COMPARTMENTS & PACKING [Tab]",
		func() -> void: close_requested.emit(),
		"RIG (MEDS/AMMO)  •  BACKPACK (LOOT)  •  SAFE POCKET  •  MATERIAL POUCH  •  CITADEL STORES"
	)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	refresh_ui()


func _validate_selection() -> void:
	if _sel_comp.is_empty() or _sel_item.is_empty():
		return
	var d: Dictionary = GameState.get_compartment_dict(_sel_comp)
	if int(d.get(_sel_item, 0)) <= 0:
		_sel_comp = ""
		_sel_item = ""


func _commit_home_edit(prev_snapshot: Dictionary) -> bool:
	if not SaveManager.save_game():
		GameState.hydrate(prev_snapshot)
		EventBus.notification_pushed.emit("Save failed (%s) — inventory edit rolled back." % SaveManager.last_error, "#fb7185")
		return false
	return true


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	_validate_selection()
	var is_active: bool = GameState.session.is_active()
	var is_home: bool = GameState.session.can_edit_home()

	var cw: Dictionary = GameState.get_carry_weight_info()
	var w_kg: float = float(cw["weight_kg"])
	var max_kg: float = float(cw["max_kg"])
	var enc_state: String = str(cw["state"])
	var enc_col: Color = UiTheme.ACCENT_RED if enc_state == "OVERWEIGHT" else (UiTheme.ACCENT_AMBER if enc_state == "HEAVY" else UiTheme.ACCENT_GREEN)

	var stats: HFlowContainer = HFlowContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("h_separation", 8)
	stats.add_theme_constant_override("v_separation", 6)
	_body.add_child(stats)

	stats.add_child(UiTheme.make_stat_pill("Weight", "%.1f / %.1f kg (%s)" % [w_kg, max_kg, enc_state], enc_col))
	stats.add_child(UiTheme.make_stat_pill("Equipped", "%.1f kg" % float(cw.equipped_kg), UiTheme.TEXT_SECONDARY))
	stats.add_child(UiTheme.make_stat_pill("Tactical Rig", "%d / %d" % [GameState.tactical_rig.size(), GameState.get_tactical_rig_capacity()], UiTheme.ACCENT_TEAL))
	stats.add_child(UiTheme.make_stat_pill("Backpack", "%d / %d ($%d)" % [GameState.raid_bag.size(), GameState.get_backpack_capacity(), InventoryEngine.compute_bag_value(GameState.raid_bag)], UiTheme.BORDER_CYAN))
	stats.add_child(UiTheme.make_stat_pill("Safe Pocket", "%d / %d" % [GameState.safe_pocket.size(), GameState.get_safe_pocket_capacity()], UiTheme.ACCENT_GREEN))
	stats.add_child(UiTheme.make_stat_pill("Material Pouch", "%d / %d" % [GameState.material_pouch.size(), GameState.get_material_pouch_capacity()], UiTheme.ACCENT_AMBER))
	if is_home:
		stats.add_child(UiTheme.make_stat_pill("Citadel Stash", "%d / %d" % [GameState.stash.size(), GameState.get_stash_capacity()], UiTheme.TEXT_SECONDARY))

	# Selected Stack Action Panel (explicit actions — never implicit click-cycling!)
	_render_selected_panel(is_home, is_active, w_kg, max_kg)

	# 4 Field Compartments
	_render_bag("1. Tactical Rig (Quick Meds, Potions, Gadgets & Ammo)" + (" — Prepared Kit" if is_home else " — Carried"), "tactical_rig", GameState.tactical_rig, UiTheme.ACCENT_TEAL)
	_render_bag("2. Tactical Backpack (Contraband, Drones, Gear & Overflow)", "raid_bag", GameState.raid_bag, UiTheme.BORDER_CYAN)
	_render_bag("3. Secure Container / Safe Pocket (Survives KIA, FiR Stripped on Loss)", "safe_pocket", GameState.safe_pocket, UiTheme.ACCENT_GREEN)
	_render_bag("4. Material Pouch (Ores & Building Materials)", "material_pouch", GameState.material_pouch, UiTheme.ACCENT_AMBER)

	# Citadel Stores (HOME ONLY)
	if is_home:
		_render_bag("Citadel Stash (Select stack to Pack 1 / Pack All)", "stash", GameState.stash, UiTheme.TEXT_SECONDARY)
		_render_bag("Citadel Potions & Tonics (Select to Pack or Drink)", "potions_owned", GameState.potions_owned, UiTheme.ACCENT_PURPLE)
		_render_bag("Citadel Meals (Select to Pack for Raid)", "meals_owned", GameState.meals_owned, UiTheme.ACCENT_ORANGE)
		_render_bag("Citadel Tech Gadgets (Select to Pack for Raid)", "gadgets_owned", GameState.gadgets_owned, UiTheme.ACCENT_AMBER)
		_render_bag("Citadel Collector Drones (Select to Pack into Backpack)", "drones_owned", GameState.drones_owned, UiTheme.ACCENT_TEAL)

	# Quick Use: Potions (Field carried in ACTIVE, Citadel store in HOME)
	var avail_pots: Dictionary = GameState.get_available_potions()
	_body.add_child(UiTheme.make_section_header("Use Potions & Tonics (%s)" % ("Carried Rig/Bag" if is_active else "Citadel Store"), UiTheme.ACCENT_PURPLE))
	var prow: HFlowContainer = HFlowContainer.new()
	prow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_theme_constant_override("h_separation", 8)
	prow.add_theme_constant_override("v_separation", 6)
	_body.add_child(prow)
	if avail_pots.is_empty():
		var emp_p: Label = Label.new()
		emp_p.text = "No carried potions." if is_active else "No potions in Citadel. Brew tonics at the Brewing Lab."
		emp_p.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		prow.add_child(emp_p)
	else:
		for pname: String in avail_pots.keys():
			var qty: int = int(avail_pots[pname])
			var src_tag: String = "Rig" if (is_active and int(GameState.tactical_rig.get(pname, 0)) > 0) else ("Bag" if is_active else "Citadel")
			var btn: Button = Button.new()
			btn.text = "DRINK %s x%d [%s]" % [pname, qty, src_tag]
			UiTheme.style_button_accent(btn, UiTheme.ACCENT_PURPLE, false)
			var pn: String = pname
			btn.pressed.connect(func() -> void:
				var p_var: Variant = _world.get("player") if is_instance_valid(_world) else null
				if is_instance_valid(p_var) and p_var.has_method("drink_potion"):
					p_var.call("drink_potion", pn)
				refresh_ui()
			)
			prow.add_child(btn)

	# Tech Gadgets Quick Use (ACTIVE uses carried Rig/Bag only!)
	_body.add_child(UiTheme.make_section_header("Tech Gadgets (%s)" % ("Carried Rig/Bag" if is_active else "Citadel Store"), UiTheme.ACCENT_AMBER))
	var grow: HFlowContainer = HFlowContainer.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.add_theme_constant_override("h_separation", 8)
	grow.add_theme_constant_override("v_separation", 6)
	_body.add_child(grow)
	for g: Dictionary in Registry.TECH_GADGETS:
		var gid: String = str(g["id"])
		var gqty: int = GameState.get_gadget_count(gid)
		var gb: Button = Button.new()
		var action_lbl: String = ""
		if gid == "vault_bypass_keycard":
			action_lbl = "Use at Vault"
			gb.disabled = true
		elif gid == "tactical_signal_flare":
			action_lbl = "FIRE FLARE" if is_active else "Raid Only"
			gb.disabled = (not is_active) or gqty <= 0
		elif gid == "portable_emp_mine":
			action_lbl = "DEPLOY MINE" if is_active else "Raid Only"
			gb.disabled = (not is_active) or gqty <= 0
		gb.text = "%s x%d [%s]" % [str(g["name"]), gqty, action_lbl]
		UiTheme.style_button_accent(gb, UiTheme.ACCENT_AMBER, not gb.disabled)
		var g_id: String = gid
		gb.pressed.connect(func() -> void:
			if not GameState.session.can_use_field_items():
				return
			if is_instance_valid(_world):
				if g_id == "tactical_signal_flare" and _world.has_method("use_signal_flare"):
					_world.call("use_signal_flare")
					close_requested.emit()
				elif g_id == "portable_emp_mine" and _world.has_method("deploy_emp_mine"):
					_world.call("deploy_emp_mine")
					close_requested.emit()
		)
		grow.add_child(gb)


func _render_selected_panel(is_home: bool, is_active: bool, w_kg: float, max_kg: float) -> void:
	var card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_CYAN if not _sel_item.is_empty() else UiTheme.BORDER_MUTED, UiTheme.BG_CARD_ALT, 12, 8, 3)
	_body.add_child(card)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	if _sel_item.is_empty() or _sel_comp.is_empty():
		var hint: Label = Label.new()
		hint.text = "Select any stack below for explicit Pack / Unpack actions." if is_home else "Select any carried stack below to transfer compartments or unpack sealed Ammo Crates."
		hint.add_theme_font_size_override("font_size", 12)
		hint.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		vb.add_child(hint)
		return

	var src_d: Dictionary = GameState.get_compartment_dict(_sel_comp)
	var qty: int = int(src_d.get(_sel_item, 0))
	var display_name: String = _get_display_name_for_store(_sel_comp, _sel_item)
	var unit_wt: float = InventoryEngine.get_item_weight(display_name)
	var hdr: Label = Label.new()
	hdr.text = "SELECTED: %s x%d  (in %s · %.2f kg/u)" % [display_name, qty, _pretty_comp(_sel_comp), unit_wt]
	hdr.add_theme_font_override("font", UiTheme.get_bold_font())
	hdr.add_theme_color_override("font_color", UiTheme.BORDER_CYAN)
	vb.add_child(hdr)

	var act_row: HFlowContainer = HFlowContainer.new()
	act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_theme_constant_override("h_separation", 8)
	act_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(act_row)

	var comp_cap: String = _sel_comp
	var item_cap: String = _sel_item

	if is_home:
		var is_home_store: bool = comp_cap in ["stash", "potions_owned", "meals_owned", "gadgets_owned", "drones_owned"]
		if is_home_store:
			var smeta: Dictionary = GameState.resolve_supply_meta(item_cap, comp_cap)
			var carried_k: String = str(smeta["carried_key"])
			var pred_dest: String = GameState.predict_field_route(carried_k)
			var info_lbl: Label = Label.new()
			if pred_dest.is_empty():
				info_lbl.text = "Destination full — free space in %s before packing." % _pretty_comp(str(smeta["preferred_comp"]))
				info_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED)
			else:
				var next_wt_1: float = w_kg + unit_wt
				var next_wt_all: float = w_kg + unit_wt * float(qty)
				info_lbl.text = "Routes -> %s  |  Weight: %.1f -> %.1f kg (+1) / %.1f kg (All) [Max %.1f kg]" % [_pretty_comp(pred_dest), w_kg, next_wt_1, next_wt_all, max_kg]
				info_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
			info_lbl.add_theme_font_size_override("font_size", 11)
			vb.add_child(info_lbl)

			var p1: Button = Button.new()
			p1.text = "PACK 1 -> %s" % (_pretty_comp(pred_dest).to_upper() if not pred_dest.is_empty() else "FULL")
			p1.disabled = pred_dest.is_empty()
			UiTheme.style_button_accent(p1, UiTheme.ACCENT_GREEN, not p1.disabled)
			p1.pressed.connect(func() -> void:
				var prev: Dictionary = GameState.serialize()
				var res: Dictionary = GameState.pack_item_from_home(comp_cap, item_cap, 1)
				if bool(res.get("ok", false)):
					_commit_home_edit(prev)
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Pack failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(p1)

			var pall: Button = Button.new()
			pall.text = "PACK ALL (%d)" % qty
			pall.disabled = pred_dest.is_empty()
			UiTheme.style_button_accent(pall, UiTheme.BORDER_CYAN, false)
			pall.pressed.connect(func() -> void:
				var cur_q: int = int(GameState.get_compartment_dict(comp_cap).get(item_cap, 0))
				if cur_q <= 0:
					refresh_ui()
					return
				var prev: Dictionary = GameState.serialize()
				var res: Dictionary = GameState.pack_item_from_home(comp_cap, item_cap, cur_q)
				if bool(res.get("ok", false)):
					_commit_home_edit(prev)
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Pack failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(pall)

			# Also allow packing directly into Safe Pocket at HOME
			var safe_error := GameState.compartment_error("safe_pocket", carried_k, 1)
			var can_sp := safe_error.is_empty()
			var psp: Button = Button.new()
			psp.text = "PACK 1 -> SAFE POCKET" if can_sp else "SAFE UNAVAILABLE"
			psp.tooltip_text = safe_error
			psp.disabled = not can_sp
			UiTheme.style_button_accent(psp, UiTheme.ACCENT_GREEN, false)
			psp.pressed.connect(func() -> void:
				var prev: Dictionary = GameState.serialize()
				var res: Dictionary = GameState.pack_item_from_home(comp_cap, item_cap, 1, "safe_pocket")
				if bool(res.get("ok", false)):
					_commit_home_edit(prev)
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Pack failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(psp)
		else:
			# Packed field compartment at HOME -> explicit Unpack 1 / Unpack All
			var u1: Button = Button.new()
			u1.text = "UNPACK 1 -> CITADEL"
			UiTheme.style_button_accent(u1, UiTheme.ACCENT_AMBER, true)
			u1.pressed.connect(func() -> void:
				var prev: Dictionary = GameState.serialize()
				var res: Dictionary = GameState.unpack_item_to_home(comp_cap, item_cap, 1)
				if bool(res.get("ok", false)):
					_commit_home_edit(prev)
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Unpack failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(u1)

			var uall: Button = Button.new()
			uall.text = "UNPACK ALL (%d)" % qty
			UiTheme.style_button_accent(uall, UiTheme.ACCENT_AMBER, false)
			uall.pressed.connect(func() -> void:
				var cur_q: int = int(GameState.get_compartment_dict(comp_cap).get(item_cap, 0))
				if cur_q <= 0:
					refresh_ui()
					return
				var prev: Dictionary = GameState.serialize()
				var res: Dictionary = GameState.unpack_item_to_home(comp_cap, item_cap, cur_q)
				if bool(res.get("ok", false)):
					_commit_home_edit(prev)
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Unpack failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(uall)
	elif is_active:
		# ACTIVE raid: explicit Unpack Ammo Crate (only in Rig or Bag) + explicit compartment transfers
		if comp_cap in ["tactical_rig", "raid_bag"] and RaidSession.AMMO_CRATE_GRANTS.has(item_cap):
			var grant: Dictionary = RaidSession.AMMO_CRATE_GRANTS[item_cap]
			var uab: Button = Button.new()
			uab.text = "UNPACK AMMO (+%d Kin, +%d En, +%d Sh, +%d Hvy)" % [int(grant["Kinetic"]), int(grant["Energy"]), int(grant["Shells"]), int(grant["Heavy"])]
			UiTheme.style_button_accent(uab, UiTheme.ACCENT_GREEN, true)
			uab.pressed.connect(func() -> void:
				var res: Dictionary = GameState.unpack_ammo_crate(comp_cap, item_cap)
				if bool(res.get("ok", false)):
					AudioManager.play_sfx("reload_lock")
					var g2: Dictionary = res["grant"] as Dictionary
					EventBus.notification_pushed.emit("Unpacked %s: +%d Kinetic, +%d Energy, +%d Shells, +%d Heavy!" % [item_cap, int(g2["Kinetic"]), int(g2["Energy"]), int(g2["Shells"]), int(g2["Heavy"])], "#4ade80")
				else:
					EventBus.notification_pushed.emit(str(res.get("error", "Cannot unpack ammo")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(uab)

		for target_c: String in ["tactical_rig", "raid_bag", "safe_pocket", "material_pouch"]:
			if target_c == comp_cap:
				continue
			if target_c == "material_pouch" and not GameState.is_raw_material(item_cap):
				continue
			if target_c == "tactical_rig" and not GameState.is_rig_consumable(item_cap):
				continue
			var move_error := GameState.compartment_error(target_c, item_cap, 1)
			var can_mv := move_error.is_empty()
			var mv_btn: Button = Button.new()
			mv_btn.tooltip_text = move_error
			mv_btn.text = "MOVE 1 -> %s" % _pretty_comp(target_c).to_upper()
			mv_btn.disabled = not can_mv
			UiTheme.style_button_accent(mv_btn, UiTheme.BORDER_CYAN, false)
			var tc: String = target_c
			mv_btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.transfer_raid_item(comp_cap, tc, item_cap, 1)
				if not bool(res.get("ok", false)):
					EventBus.notification_pushed.emit(str(res.get("error", "Transfer failed")), "#fb7185")
				refresh_ui()
			)
			act_row.add_child(mv_btn)


func _get_display_name_for_store(store: String, key: String) -> String:
	if store == "gadgets_owned":
		return GameState.get_gadget_display_name(key)
	if store == "drones_owned":
		return GameState.get_drone_display_name(key)
	return key


func _pretty_comp(c: String) -> String:
	match c:
		"tactical_rig": return "Tactical Rig"
		"raid_bag": return "Backpack"
		"safe_pocket": return "Safe Pocket"
		"material_pouch": return "Material Pouch"
		"stash": return "Citadel Stash"
		"potions_owned": return "Citadel Potions"
		"meals_owned": return "Citadel Meals"
		"gadgets_owned": return "Citadel Gadgets"
		"drones_owned": return "Citadel Drones"
		_: return c


func _render_bag(title: String, comp_id: String, bag: Dictionary, accent: Color) -> void:
	_body.add_child(UiTheme.make_section_header(title, accent))
	var grid: GridContainer = GridContainer.new()
	grid.columns = UiTheme.responsive_columns(self, 4, 2, 1)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_body.add_child(grid)
	var shown: int = 0
	var keys: Array = bag.keys()
	keys.sort()
	for k_v: Variant in keys:
		var k: String = str(k_v)
		var qty: int = int(bag[k])
		if qty <= 0:
			continue
		shown += 1
		var dname: String = _get_display_name_for_store(comp_id, k)
		var is_fir: bool = (GameState.session.is_active() and GameState.is_item_fir(k)) or (comp_id == "stash" and int(GameState.stash_fir_items.get(k, 0)) > 0)
		var wt: float = InventoryEngine.get_item_weight(dname) * float(qty)
		var fir_tag: String = "  ★FiR" if is_fir else ""
		var is_sel: bool = (_sel_comp == comp_id and _sel_item == k)
		var b: Button = Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var packed_note: String = ""
		if comp_id == "stash":
			var pq: int = GameState.get_packed_item_count(k)
			if pq > 0:
				packed_note = " · %d packed" % pq
		b.text = "%s x%d%s%s\n$%d cr · %.1f kg" % [dname, qty, fir_tag, packed_note, Registry.get_item_value(dname) * qty, wt]
		UiTheme.style_button_accent(b, UiTheme.ACCENT_AMBER if is_fir else accent, is_sel)
		var c_id: String = comp_id
		var item_k: String = k
		b.pressed.connect(func() -> void:
			_sel_comp = c_id
			_sel_item = item_k
			refresh_ui()
		)
		grid.add_child(b)
	if shown == 0:
		var emp: Label = Label.new()
		emp.text = "(Empty)"
		emp.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		grid.add_child(emp)
