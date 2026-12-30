extends Control
## Compact right-side tactical Live Loot Drawer (non-blocking; world stays LIVE).
## Progressive 0.35s search reveal, rarity chimes, TAKE -> BAG, STASH -> SAFE POCKET, TAKE ALL.
## Closes instantly on [Esc] or [E].

signal close_requested()

const REVEAL_INTERVAL: float = 0.35

var _world: Node3D = null
var _container: Dictionary = {}
var _drawer: PanelContainer
var _title_lbl: Label
var _tier_badge: PanelContainer
var _tier_lbl: Label
var _bag_lbl: Label
var _safe_lbl: Label
var _haul_lbl: Label
var _items_box: VBoxContainer
var _take_all_btn: Button
var _search_status_lbl: Label

var _reveal_timer: float = 0.0
var _open_grace: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_drawer()
	visible = false


func _build_drawer() -> void:
	_drawer = PanelContainer.new()
	_drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer.anchor_left = 1.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = 0.5
	_drawer.anchor_bottom = 0.5
	_drawer.offset_left = -426
	_drawer.offset_right = -16
	_drawer.offset_top = -245
	_drawer.offset_bottom = 235
	_drawer.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color(0.035, 0.058, 0.105, 0.94), UiTheme.ACCENT_AMBER, 1, 6, 14, 12, 4))
	add_child(_drawer)

	var root_v: VBoxContainer = VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	_drawer.add_child(root_v)

	# Header Row
	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(hdr)

	var title_v: VBoxContainer = VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 2)
	hdr.add_child(title_v)

	_title_lbl = Label.new()
	_title_lbl.text = "SUPPLY CRATE"
	_title_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	title_v.add_child(_title_lbl)

	var sub_row: HBoxContainer = HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 6)
	title_v.add_child(sub_row)

	_tier_badge = UiTheme.make_badge("TIER 1 · GREEN", UiTheme.ACCENT_GREEN, 10)
	_tier_lbl = _tier_badge.get_child(0) as Label
	sub_row.add_child(_tier_badge)

	_search_status_lbl = Label.new()
	_search_status_lbl.text = "LIVE WORLD — [E / ESC] CLOSE"
	_search_status_lbl.add_theme_font_size_override("font_size", 10)
	_search_status_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	sub_row.add_child(_search_status_lbl)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(32, 32)
	UiTheme.style_button_accent(close_btn, UiTheme.ACCENT_RED, false)
	close_btn.pressed.connect(func() -> void: close_drawer())
	hdr.add_child(close_btn)

	# Telemetry Pills Row (Raid Bag, Safe Pocket, Weight/Encumbrance, Haul $)
	var stats_row: HFlowContainer = HFlowContainer.new()
	stats_row.add_theme_constant_override("h_separation", 6)
	stats_row.add_theme_constant_override("v_separation", 4)
	root_v.add_child(stats_row)

	var p_bag: PanelContainer = UiTheme.make_card(UiTheme.BORDER_CYAN, UiTheme.BG_CARD, 8, 4, 2)
	_bag_lbl = Label.new()
	_bag_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_bag_lbl.add_theme_font_size_override("font_size", 10)
	_bag_lbl.add_theme_color_override("font_color", UiTheme.BORDER_CYAN)
	p_bag.add_child(_bag_lbl)
	stats_row.add_child(p_bag)

	var p_safe: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_GREEN, UiTheme.BG_CARD, 8, 4, 2)
	_safe_lbl = Label.new()
	_safe_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_safe_lbl.add_theme_font_size_override("font_size", 10)
	_safe_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN)
	p_safe.add_child(_safe_lbl)
	stats_row.add_child(p_safe)

	var p_haul: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_AMBER, UiTheme.BG_CARD, 8, 4, 2)
	_haul_lbl = Label.new()
	_haul_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_haul_lbl.add_theme_font_size_override("font_size", 10)
	_haul_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
	p_haul.add_child(_haul_lbl)
	stats_row.add_child(p_haul)

	root_v.add_child(HSeparator.new())

	# Scrollable Item List
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	_items_box = VBoxContainer.new()
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_items_box)

	# Bottom Actions
	var bot: HBoxContainer = HBoxContainer.new()
	bot.add_theme_constant_override("separation", 8)
	root_v.add_child(bot)

	_take_all_btn = Button.new()
	_take_all_btn.text = "TAKE ALL REVEALED"
	_take_all_btn.focus_mode = Control.FOCUS_NONE
	_take_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button_accent(_take_all_btn, UiTheme.ACCENT_GREEN, true)
	_take_all_btn.pressed.connect(_on_take_all)
	bot.add_child(_take_all_btn)

	var done_btn: Button = Button.new()
	done_btn.text = "CLOSE [E]"
	done_btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button_accent(done_btn, UiTheme.BORDER_CYAN, false)
	done_btn.pressed.connect(func() -> void: close_drawer())
	bot.add_child(done_btn)


func open_container(container_data: Dictionary, world: Node3D) -> void:
	_world = world
	_container = container_data
	_reveal_timer = 0.22
	_open_grace = 0.14
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_update_header()
	_rebuild_item_list()


func close_drawer() -> void:
	if not visible:
		return
	visible = false
	_container = {}
	close_requested.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _open_grace > 0.0:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact"):
		close_drawer()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	if _open_grace > 0.0:
		_open_grace = maxf(0.0, _open_grace - delta)

	# Auto-close if player moved far away from container in live world
	if is_instance_valid(_world) and _container.has("pos"):
		var p_var: Variant = _world.get("player")
		if is_instance_valid(p_var):
			var ppos: Vector3 = (p_var as Node3D).global_position
			var cpos: Vector3 = _container.get("pos", Vector3.ZERO)
			if ppos.distance_to(cpos) > 8.0:
				close_drawer()
				return

	# Progressive Search Reveal (every 0.35s)
	var items: Variant = _container.get("loot_items", [])
	if items is Array:
		var has_unrevealed: bool = false
		for it: Variant in items:
			if it is Dictionary and not bool((it as Dictionary).get("revealed", false)):
				has_unrevealed = true
				break
		if has_unrevealed:
			_reveal_timer -= delta
			if _reveal_timer <= 0.0:
				_reveal_timer = REVEAL_INTERVAL
				_reveal_next_item()

	_update_telemetry_pills()


func _reveal_next_item() -> void:
	var items: Variant = _container.get("loot_items", [])
	if not (items is Array):
		return
	for i: int in range((items as Array).size()):
		var it: Variant = (items as Array)[i]
		if it is Dictionary and not bool((it as Dictionary).get("revealed", false)):
			(it as Dictionary)["revealed"] = true
			var rar: String = str((it as Dictionary).get("rarity", "Common"))
			var rk: int = LootEngine.get_rarity_rank(rar)
			if rk >= 4:
				AudioManager.play_sfx("arcane_chime")
			elif rk >= 3:
				AudioManager.play_sfx("pickup_chime")
			else:
				AudioManager.play_sfx("reload_click")
			_rebuild_item_list()
			return


func _update_header() -> void:
	var ckind: String = str(_container.get("container_kind", "supply_crate"))
	var cname: String = str(_container.get("title", LootEngine.get_container_title(ckind)))
	_title_lbl.text = cname.to_upper()
	var tier: int = clampi(int(_container.get("threat_tier", 1)), 1, 3)
	var tier_text: String = "TIER 1 · GREEN" if tier == 1 else ("TIER 2 · AMBER" if tier == 2 else "TIER 3 · RED CORE")
	var tier_col: Color = UiTheme.ACCENT_GREEN if tier == 1 else (UiTheme.ACCENT_AMBER if tier == 2 else UiTheme.ACCENT_RED)
	_tier_lbl.text = tier_text
	_tier_lbl.add_theme_color_override("font_color", tier_col)
	_tier_badge.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color(tier_col.r * 0.16, tier_col.g * 0.16, tier_col.b * 0.16, 0.92), Color(tier_col.r, tier_col.g, tier_col.b, 0.72), 1, 3, 6, 2))
	_update_telemetry_pills()


func _update_telemetry_pills() -> void:
	var bag_used: int = GameState.raid_bag.size()
	var bag_max: int = GameState.get_backpack_capacity()
	var rig_used: int = GameState.tactical_rig.size()
	var rig_max: int = GameState.get_tactical_rig_capacity()
	var mat_used: int = GameState.material_pouch.size()
	var mat_max: int = GameState.get_material_pouch_capacity()
	var safe_used: int = GameState.safe_pocket.size()
	var safe_max: int = GameState.get_safe_pocket_capacity()
	var cw: Dictionary = GameState.get_carry_weight_info()
	var enc_s: String = str(cw["state"])
	if is_instance_valid(_bag_lbl):
		_bag_lbl.text = "BAG %d/%d · RIG %d/%d · MAT %d/%d" % [bag_used, bag_max, rig_used, rig_max, mat_used, mat_max]
	if is_instance_valid(_safe_lbl):
		_safe_lbl.text = "SAFE %d/%d" % [safe_used, safe_max]
	if is_instance_valid(_haul_lbl):
		_haul_lbl.text = "%.1f/%.0fkg (%s)" % [float(cw["weight_kg"]), float(cw["max_kg"]), enc_s]
		_haul_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED if enc_s == "OVERWEIGHT" else (UiTheme.ACCENT_AMBER if enc_s == "HEAVY" else UiTheme.ACCENT_GREEN))


func _rebuild_item_list() -> void:
	for c: Node in _items_box.get_children():
		c.queue_free()

	var items: Variant = _container.get("loot_items", [])
	if not (items is Array) or (items as Array).is_empty():
		var emp: Label = Label.new()
		emp.text = "Container Empty."
		emp.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		_items_box.add_child(emp)
		_take_all_btn.disabled = true
		return

	var revealed_count: int = 0
	var arr: Array = items as Array
	for idx: int in range(arr.size()):
		var it: Variant = arr[idx]
		if not (it is Dictionary):
			continue
		var d: Dictionary = it as Dictionary
		if not bool(d.get("revealed", false)):
			var skel: PanelContainer = UiTheme.make_card(UiTheme.BORDER_SLATE, Color(0.05, 0.08, 0.14, 0.85), 10, 8, 3)
			var slbl: Label = Label.new()
			slbl.text = "[ SEARCHING... ]"
			slbl.add_theme_font_override("font", UiTheme.get_bold_font())
			slbl.add_theme_font_size_override("font_size", 12)
			slbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
			skel.add_child(slbl)
			_items_box.add_child(skel)
			continue

		revealed_count += 1
		var rar: String = str(d.get("rarity", "Common"))
		var rcol: Color = Registry.get_rarity_color(rar)
		var cat: String = str(d.get("category", "material")).to_upper()
		var cat_col: Color = Color.html(str(LootEngine.CATEGORY_COLORS.get(str(d.get("category", "material")), "#94a3b8")))
		var iname: String = str(d.get("name", "Item"))
		var qty: int = int(d.get("qty", 1))
		var val: int = int(d.get("total_value", Registry.get_item_value(iname) * qty))
		var wt: float = InventoryEngine.get_item_weight(iname) * float(qty)

		var card: PanelContainer = UiTheme.make_card(rcol, UiTheme.BG_CARD_ALT, 10, 7, 4)
		_items_box.add_child(card)

		var row_v: VBoxContainer = VBoxContainer.new()
		row_v.add_theme_constant_override("separation", 4)
		card.add_child(row_v)

		var top_r: HBoxContainer = HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		row_v.add_child(top_r)

		top_r.add_child(UiTheme.make_badge(cat, cat_col, 9))
		top_r.add_child(UiTheme.make_badge("★FiR", UiTheme.ACCENT_AMBER, 9))

		var name_lbl: Label = Label.new()
		name_lbl.text = "%s%s" % [iname, (" x%d" % qty) if qty > 1 else ""]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", rcol.lightened(0.22))
		top_r.add_child(name_lbl)

		var val_lbl: Label = Label.new()
		val_lbl.text = "$%d · %.1fkg" % [val, wt]
		val_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
		val_lbl.add_theme_font_size_override("font_size", 11)
		val_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
		top_r.add_child(val_lbl)

		var act_r: HBoxContainer = HBoxContainer.new()
		act_r.add_theme_constant_override("separation", 6)
		row_v.add_child(act_r)

		var routed_comp: String = GameState.predict_field_route(iname)
		var dest_lbl: String = "TAKE -> FULL"
		match routed_comp:
			"material_pouch": dest_lbl = "TAKE -> MAT POUCH"
			"tactical_rig": dest_lbl = "TAKE -> TAC RIG"
			"raid_bag": dest_lbl = "TAKE -> BAG (FALLBACK)" if GameState.is_rig_consumable(iname) else "TAKE -> BAG"
		var cap_idx: int = idx
		var bag_btn: Button = Button.new()
		bag_btn.text = dest_lbl
		bag_btn.focus_mode = Control.FOCUS_NONE
		bag_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bag_btn.add_theme_font_size_override("font_size", 11)
		UiTheme.style_button_accent(bag_btn, UiTheme.ACCENT_AMBER if routed_comp == "material_pouch" else (UiTheme.ACCENT_TEAL if routed_comp == "tactical_rig" else UiTheme.BORDER_CYAN), false)
		bag_btn.pressed.connect(func() -> void:
			if Input.is_key_pressed(KEY_SHIFT):
				_take_item(cap_idx, true)
			else:
				_take_item(cap_idx, false)
		)
		act_r.add_child(bag_btn)

		var safe_error := GameState.compartment_error("safe_pocket", iname, qty)
		var safe_btn: Button = Button.new()
		safe_btn.text = "SECURE" if safe_error.is_empty() else "SAFE UNAVAILABLE"
		safe_btn.tooltip_text = safe_error
		safe_btn.focus_mode = Control.FOCUS_NONE
		safe_btn.disabled = not safe_error.is_empty()
		safe_btn.add_theme_font_size_override("font_size", 10)
		UiTheme.style_button_accent(safe_btn, UiTheme.ACCENT_GREEN, false)
		safe_btn.pressed.connect(func() -> void: _take_item(cap_idx, true))
		act_r.add_child(safe_btn)

	_take_all_btn.disabled = revealed_count == 0


func _can_take() -> bool:
	if not visible or not GameState.session.can_use_field_items() or not is_instance_valid(_world):
		return false
	var player: Node3D = _world.get("player")
	return is_instance_valid(player) and not _container.get("used", false) and player.global_position.distance_to(_container.get("pos", player.global_position)) <= 8.0


func _take_item(idx: int, to_safe_pocket: bool) -> void:
	if not _can_take():
		return
	var items: Variant = _container.get("loot_items", [])
	if not (items is Array) or idx < 0 or idx >= (items as Array).size():
		return
	var arr: Array = items as Array
	var d: Dictionary = arr[idx] as Dictionary
	if not d.get("revealed", false):
		return
	var iname: String = str(d.get("name", ""))
	var qty: int = int(d.get("qty", 1))
	var rar: String = str(d.get("rarity", "Common"))

	var ok: bool = false
	var dest_tag: String = "Raid Bag"
	if to_safe_pocket:
		var safe_error := GameState.compartment_error("safe_pocket", iname, qty)
		if safe_error.is_empty():
			GameState.safe_pocket[iname] = int(GameState.safe_pocket.get(iname, 0)) + qty
			GameState.mark_item_fir(iname, qty)
			GameState.session.record_world_acquisition(iname, qty)
			EventBus.inventory_changed.emit()
			ok = true
			dest_tag = "Safe Pocket"
		else:
			EventBus.notification_pushed.emit(safe_error, "#fb7185")
			return
	else:
		var routed: String = GameState.predict_field_route(iname)
		match routed:
			"material_pouch": dest_tag = "Material Pouch"
			"tactical_rig": dest_tag = "Tactical Rig"
			"raid_bag": dest_tag = "Raid Bag"
			_: dest_tag = "Compartments"
		ok = GameState.add_item_to_active_storage(iname, qty, true, true)
		if not ok:
			EventBus.notification_pushed.emit("%s full! Stash to Safe Pocket or free space." % dest_tag, "#fb7185")
			return

	# Enemy satchels grant one-time loose reserve rounds on first successful item transfer
	if str(_container.get("container_kind", "")) == "enemy_satchel" and not bool(_container.get("ammo_scavenged", false)):
		_container["ammo_scavenged"] = true
		GameState.replenish_raid_ammo(18, 12, 4, 2)
		EventBus.notification_pushed.emit("Satchel Loose Rounds: +18 Kinetic, +12 Energy, +4 Shells, +2 Heavy", "#fbbf24")

	arr.remove_at(idx)
	var uval: int = int(d.get("unit_value", Registry.get_item_value(iname)))
	EventBus.item_looted.emit(iname, qty, rar)
	AudioManager.play_sfx("pickup_chime")

	EventBus.notification_pushed.emit("+%d %s [FiR] -> %s (ref $%d)" % [qty, iname, dest_tag, uval * qty], str(d.get("color", "#38bdf8")))

	if arr.is_empty():
		_mark_container_emptied()
		close_drawer()
	else:
		_rebuild_item_list()
		_update_telemetry_pills()


func _on_take_all() -> void:
	if not _can_take():
		return
	var items: Variant = _container.get("loot_items", [])
	if not (items is Array):
		return
	var arr: Array = items as Array
	var taken_any: bool = false
	var i: int = arr.size() - 1
	while i >= 0:
		var d: Dictionary = arr[i] as Dictionary
		if bool(d.get("revealed", false)):
			var iname: String = str(d.get("name", ""))
			var qty: int = int(d.get("qty", 1))
			if GameState.add_item_to_active_storage(iname, qty, true, true):
				EventBus.item_looted.emit(iname, qty, str(d.get("rarity", "Common")))
				arr.remove_at(i)
				taken_any = true
		i -= 1

	if taken_any and str(_container.get("container_kind", "")) == "enemy_satchel" and not bool(_container.get("ammo_scavenged", false)):
		_container["ammo_scavenged"] = true
		GameState.replenish_raid_ammo(18, 12, 4, 2)
		EventBus.notification_pushed.emit("Satchel Loose Rounds: +18 Kinetic, +12 Energy, +4 Shells, +2 Heavy", "#fbbf24")

	if taken_any:
		AudioManager.play_sfx("pickup_chime")
	else:
		EventBus.notification_pushed.emit("Compartments full — couldn't take remaining items!", "#fb7185")

	if arr.is_empty():
		_mark_container_emptied()
		close_drawer()
	else:
		_rebuild_item_list()
		_update_telemetry_pills()


func _mark_container_emptied() -> void:
	_container["used"] = true
	var cnode: Variant = _container.get("node")
	if bool(_container.get("remove_node_on_empty", false)) and cnode is Node and is_instance_valid(cnode):
		(cnode as Node).queue_free()
	var beam: Variant = _container.get("beacon_node")
	if beam is Node and is_instance_valid(beam):
		(beam as Node).queue_free()
