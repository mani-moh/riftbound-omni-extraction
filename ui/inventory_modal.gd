extends Control
## A common equipment bench for home, carried supplies and live searches.

signal close_requested()
signal open_other_modal(modal_id: String)

const CYAN := UiTheme.BORDER_CYAN
const TEAL := UiTheme.ACCENT_TEAL
const AMBER := UiTheme.ACCENT_AMBER
const GREEN := UiTheme.ACCENT_GREEN
const RED := UiTheme.ACCENT_RED
const TEXT := UiTheme.TEXT_PRIMARY
const DIM := UiTheme.TEXT_SECONDARY
const TITLES := {"tactical_rig":"Tactical rig", "raid_bag":"Backpack", "safe_pocket":"Secure case", "material_pouch":"Material pouch", "stash":"Stash", "equipment":"Equipment", "loot":"Search"}

var _world: Node3D
var _container := {}
var revision := 0
var selection := {}
var rotated := false
var boards := {}
var _surface: Control
var _footer: Control
var _storage: Panel
var _actions: HFlowContainer
var _feedback: Label
var _search: LineEdit
var _category := "All"
var _query := ""
var _menu: PopupMenu
var _commands: Array[Callable] = []
var _qty := 1
var _split := false
var _offsets := {}
var _scrolls := {}
var _pending := false
var _confirm := ""

func _ready() -> void:
	visible = false
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var curtain := ColorRect.new()
	curtain.color = Color(0.01,0.023,0.055,0.78)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(curtain)
	_menu = PopupMenu.new()
	add_child(_menu)
	_menu.id_pressed.connect(func(i: int) -> void:
		if i >= 0 and i < _commands.size(): _commands[i].call())
	visibility_changed.connect(func() -> void:
		if not visible: _menu.hide())
	resized.connect(_scale_surface)
	EventBus.inventory_changed.connect(_queue_refresh)

func _queue_refresh() -> void:
	if visible and not _pending:
		_pending = true
		call_deferred("_flush_refresh")

func _flush_refresh() -> void:
	if visible and _pending: refresh_ui()

func _scale_surface() -> void:
	if not is_instance_valid(_surface): return
	var ratio := minf(size.x/1280.0, size.y/720.0)
	_surface.scale = Vector2.ONE*ratio
	_surface.position = (size - _surface.size*ratio)*0.5

func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	selection.clear()
	_offsets.clear()
	_scrolls.clear()
	_query = ""
	_category = _ctx.get_slice("@",1) if _ctx.begins_with("inventory@") else "All"
	_confirm = ""
	_split = false
	refresh_ui()

func _close() -> void:
	close_requested.emit()

func _panel(parent: Control, rect: Rect2, color: Color, fill := Color("0b1424")) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(fill,color,1,5,0,0))
	parent.add_child(panel)
	return panel

func _label(parent: Control, pos: Vector2, text: String, color := TEXT, px := 13, width := 0.0) -> Label:
	var label := Label.new()
	label.position = pos
	label.text = text
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_override("font", UiTheme.get_bold_font() if px >= 14 else UiTheme.get_body_font())
	label.add_theme_font_size_override("font_size",px)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0:
		label.size.x = width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, cb: Callable, color := CYAN, active := false, pos := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.position = pos
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",12)
	UiTheme.style_button_accent(b,color,active)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _scroll(parent: Control, id: String, box: Rect2) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.position = box.position
	scroll.size = box.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	_scrolls[id] = scroll
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",7)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	scroll.set_deferred("scroll_vertical",int(_offsets.get(id,0)))
	return col

func _board(parent: Control, place: String, rows: Array, cols: int, cap: int, cell: int) -> PackBoard:
	var b := PackBoard.new()
	b.owner_ui = self
	b.place = place
	b.rows = rows
	b.cols = cols
	b.cap = cap
	b.cell = cell
	b.custom_minimum_size = Vector2(cols*cell,ceili(float(cap)/cols)*cell)
	b.size = b.custom_minimum_size
	boards[place] = b
	parent.add_child(b)
	return b

func refresh_ui() -> void:
	_pending = false
	revision += 1
	for key: String in _scrolls:
		_offsets[key] = _scrolls[key].scroll_vertical
	_scrolls.clear()
	boards.clear()
	if is_instance_valid(_surface):
		remove_child(_surface)
		_surface.queue_free()
	_surface = Control.new()
	_surface.size = Vector2(1280,720)
	add_child(_surface)
	_scale_surface()
	var home := GameState.session.can_edit_home()
	var bar := _panel(_surface,Rect2(18,14,1244,59),UiTheme.BORDER_MUTED,Color("0b1729"))
	_label(bar,Vector2(16,7),"INVENTORY",CYAN,23)
	_label(bar,Vector2(17,35),"HOME CITADEL   /   PREPARATION" if home else "LIVE RAID   /   TIME CONTINUES",DIM if home else AMBER,11)
	var w := GameState.get_carry_weight_info()
	var color := GREEN if w.state == "LIGHT" else (AMBER if w.state == "HEAVY" else RED)
	_label(bar,Vector2(265,9),"%.1f / %.0f kg    %s" % [w.weight_kg,w.max_kg,w.state],color,15)
	var line := ColorRect.new()
	line.color = Color("263952")
	line.position = Vector2(266,36)
	line.size = Vector2(192,5)
	bar.add_child(line)
	var fill := ColorRect.new()
	fill.color = color
	fill.size = Vector2(192*minf(1.0,w.ratio),5)
	line.add_child(fill)
	_label(bar,Vector2(491,9),"%d cr" % GameState.credits,AMBER,16)
	_label(bar,Vector2(491,32),"BALANCE",DIM,10)
	var risk := GameState.compute_risked_loadout()
	_label(bar,Vector2(643,9),"INSURED" if GameState.is_gear_insured() else "%d cr" % risk.eligible_value, GREEN if GameState.is_gear_insured() else TEXT,16)
	_label(bar,Vector2(643,32),"LOADOUT COVER" if GameState.is_gear_insured() else "GEAR AT RISK",DIM,10)
	if home:
		_button(bar,"ARMORY",func() -> void: open_other_modal.emit("armory"),TEAL,false,Vector2(812,12))
		_button(bar,"DEPLOYMENT",func() -> void: open_other_modal.emit("deploy"),CYAN,true,Vector2(922,12))
	else:
		_label(bar,Vector2(831,18),"STASH OFFLINE",DIM,14)
	_button(bar,"CLOSE  [Esc]",_close,RED,false,Vector2(1115,12))
	_build_equipment()
	_build_kit()
	_build_storage(home)
	_footer = _panel(_surface,Rect2(18,595,1244,110),UiTheme.BORDER_MUTED)
	if not selection.is_empty():
		var b: PackBoard = boards.get(selection.place)
		if b == null or selection.index >= b.rows.size() or b.rows[selection.index].key != selection.row.key: selection.clear()
		else: selection.row = b.rows[selection.index]
	_draw_actions()

func _build_equipment() -> void:
	var panel := _panel(_surface, Rect2(18,83,308,502),UiTheme.BORDER_MUTED)
	_label(panel,Vector2(15,11),"EQUIPMENT",CYAN,16)
	_label(panel,Vector2(221,15),"%.1f kg" % GameState.get_carry_weight_info().equipped_kg,DIM,12)
	var rows := []
	for i in 3:
		var uid: String = GameState.hotbar_weapons[i]
		var ratio := 0.0
		var info := ""
		var status := ""
		if uid != "":
			var max_d := DurabilityEngine.get_max_durability(uid,int(GameState.weapon_temper.get(uid,0)))
			ratio = float(GameState.weapon_durability.get(uid,max_d))/max_d
			var family := GameState.get_ammo_class_for_weapon(uid)
			info = "%s    %d / %d" % [family,GameState.kit.remaining(uid),GameState.kit.mag_capacity(uid)] if family != "" else "Melee"
			status = "PROTECTED" if GameState.is_weapon_protected(uid) else ("INSURED" if GameState.insurance_record.get("weapons",[]).has(uid) else "AT RISK")
		rows.append({"key":"gun:"+uid if uid != "" else "", "qty":1,"rect":Rect2(0,100+i*81,280,75), "condition":ratio,"title":["1   ON SLING","2   ON BACK","3   MULTITOOL"][i],"info":info,"status":status})
	var index := 0
	for slot: String in ["Helm","Chest","Boots"]:
		rows.append({"key":"armor:"+GameState.kit.armor_uid(slot),"qty":1,"rect":Rect2(index*95,0,90,92),"condition":float(GameState.armor_durability[slot])/100.0,"title":slot.to_upper()})
		index += 1
	var gear := _board(panel,"equipment",rows,1,1,1)
	gear.equipment = true
	gear.position = Vector2(14,44)
	gear.size = Vector2(280,344)
	_label(panel,Vector2(15,397),"AMMUNITION",TEAL,14)
	index = 0
	for family: String in PackGrid.ROUNDS:
		var x := 15 + (index%2)*140
		var y := 428 + (index/2)*28
		_label(panel,Vector2(x,y),family,DIM,13)
		_label(panel,Vector2(x+83,y),str(GameState.kit.spare(family)),TEXT,14)
		index += 1

func _build_kit() -> void:
	var panel := _panel(_surface,Rect2(336,83,358,502),UiTheme.BORDER_MUTED)
	_label(panel,Vector2(14,11),"CARRIED",TEAL,16)
	_button(panel,"SORT",func() -> void: _sort(PackGrid.FIELD),TEAL,false,Vector2(276,6))
	var col := _scroll(panel,"kit",Rect2(14,43,338,367))
	col.add_theme_constant_override("separation",4)
	for place: String in PackGrid.FIELD:
		var rows := GameState.kit.grid(place)
		var cap := GameState.get_compartment_capacity(place)
		var cols := PackGrid.columns(place,cap)
		var label := TITLES[place].to_upper() as String
		var tone := TEAL
		if place == "safe_pocket":
			label += "   ·   KEPT ON LOSS"
			tone = GREEN
		elif place == "material_pouch": tone = AMBER
		elif place == "raid_bag": tone = CYAN
		var header := _label(col,Vector2.ZERO,"%s      %d / %d" % [label, _area(rows), cap],tone,12)
		header.custom_minimum_size.y = 15
		var cell := 38 if place == "raid_bag" and cap <= 15 else 44
		_add_grid(col,place,rows,cols,cap,mini(cell, int(320.0/cols)))
	_label(panel,Vector2(14,416),"QUICK USE   /   Select a supply, then a key", DIM,12)
	for i in 6:
		var key := str(i+4)
		var item := str(GameState.kit.shortcuts.get(key,""))
		var qty := int(GameState.tactical_rig.get(item,0)) + int(GameState.raid_bag.get(item,0))
		var short := str({"Field Medkit":"Med", "Nano-Shield Cell":"Cell", "Bandage Roll":"Wrap"}.get(item,item.left(4)))
		var b := _button(panel, key + "  " + (short if not item.is_empty() else "—"),_bind.bind(key),TEAL,qty>0,Vector2(12+i*56,441))
		b.tooltip_text = item if item != "" else "Assign a carried item"
		b.add_theme_font_size_override("font_size",10)
		b.size = Vector2(53,42)
		b.clip_text = true

func _area(rows: Array) -> int:
	var n := 0
	for row: Dictionary in rows:
		if row.pos >= 0: n += int(row.w)*int(row.h)
	return n

func _add_grid(col: VBoxContainer, place: String, rows: Array, cols: int, cap: int, cell: int) -> void:
	var board := _board(col,place,rows,cols,cap,cell)
	var fir: Dictionary = GameState.stash_fir_items if place == "stash" else GameState.raid_fir_items
	for i in rows.size():
		var row: Dictionary = rows[i]
		if place != "loot": row.fir = int(fir.get(row.key,0)) > 0
		if row.pos < 0:
			_button(col,"OVERFLOW   ·   %s ×%d" % [PackGrid.label(row.key),row.qty],select_stack.bind(board,i,false,false),AMBER)

func _build_storage(home: bool) -> void:
	var panel := _panel(_surface,Rect2(704,83,558,502),UiTheme.BORDER_MUTED)
	_storage = panel
	if not _container.is_empty():
		_build_loot(panel)
		return
	if not home:
		_label(panel,Vector2(16,14),"FIELD INSPECTION",CYAN,16)
		_label(panel,Vector2(16,46),"Home storage is offline. Search a container with [E] to transfer loot.\nSelect a carried item to inspect it, use it or leave it on the ground.",DIM,14,510)
		_field_details(panel)
		return
	var rows := GameState.kit.grid("stash")
	var cap := GameState.get_stash_capacity()
	_label(panel,Vector2(14,11),"CITADEL STASH",CYAN,16)
	_label(panel,Vector2(172,15),"%d / %d CELLS" % [_area(rows),cap],AMBER if PackGrid.overflow(rows) else DIM,12)
	_search = LineEdit.new()
	_search.placeholder_text = "Find item…"
	_search.position = Vector2(292,7)
	_search.size = Vector2(175,32)
	_search.text = _query
	_search.text_changed.connect(func(value: String) -> void:
		_query = value
		_filter())
	panel.add_child(_search)
	_button(panel,"SORT",func() -> void: _sort(["stash"]),CYAN,false,Vector2(478,6))
	var filters := HBoxContainer.new()
	filters.position = Vector2(15,46)
	panel.add_child(filters)
	for group: String in ["All","Gear","Ammo","Supplies","Materials","Intel"]:
		_button(filters,group,func() -> void:
			_category = group
			refresh_ui(),CYAN,_category == group)
	var col := _scroll(panel,"stash",Rect2(15,88,538,406))
	_add_grid(col,"stash",rows,10,cap,50)
	_filter()

func _field_details(panel: Panel) -> void:
	if selection.is_empty(): return
	var key: String = selection.row.key
	var art := _board(panel,"preview",[{"key":key,"pos":0,"qty":selection.row.qty,"w":4,"h":2}],4,8,90)
	art.position = Vector2(96,107)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(panel,Vector2(24,316),PackGrid.label(key),CYAN,19)
	_label(panel,Vector2(24,352),_detail(key),TEXT,14,505)

func group_for(key: String) -> String:
	if key.ends_with(" rounds") or RaidSession.AMMO_CRATE_GRANTS.has(key): return "Ammo"
	if Registry.MATERIALS.has(key) or (GameState.workshop.uses(key).size()>0 and not _usable(key)): return "Materials"
	var meta := LootEngine.get_item_meta(key)
	if meta.has("weapon_id") or meta.has("armor_slot") or meta.has("attachment_id"): return "Gear"
	if meta.get("category") in ["intel","contraband"]: return "Intel"
	return "Supplies"

func _filter() -> void:
	if not boards.has("stash"): return
	boards.stash.filter = _query
	boards.stash.category = _category
	boards.stash.queue_redraw()

func _sort(places: Array) -> void:
	for place: String in places: GameState.kit.grid(place,true)
	_done("")

func _build_loot(_panel_node: Panel) -> void:
	pass

func _detail(key: String) -> String:
	var meta := LootEngine.get_item_meta(key)
	if meta.has("weapon_id"):
		var uid := key.trim_prefix("gun:") if key.begins_with("gun:") else str(meta.weapon_id)
		var own := key.begins_with("gun:")
		var stats := _stats(uid,own)
		var comparison := _stats(GameState.get_active_weapon_id(),true)
		var delta := float(stats.dmg)*int(stats.pellets)-float(comparison.dmg)*int(comparison.pellets)
		var first := "%.1f × %d dmg (%+.1f vs held)   ·   %.0f m   ·   %.1f/s" % [stats.dmg,stats.pellets,delta,stats.range,stats.rof]
		if own:
			var parts: Array[String] = []
			for aid: String in GameState.weapon_attachments.get(uid,{}).values(): parts.append(Registry.ATTACHMENTS[aid].name)
			var inf: Dictionary = GameState.weapon_infusions.get(uid,{})
			var condition := float(GameState.weapon_durability.get(uid,0)) / DurabilityEngine.get_max_durability(uid,int(GameState.weapon_temper.get(uid,0)))
			first += "\n%s  +%d   ·   %s   ·   %d fitted   ·   %d%%" % [GameState.kit.origins.get(uid,"Legacy"),GameState.weapon_temper.get(uid,0),inf.get("name","No infusion"),parts.size(),roundi(100*condition)]
			if not stats.is_melee: first += "\n%d / %d   ·   %s" % [GameState.kit.remaining(uid),stats.mag,GameState.get_ammo_class_for_weapon(uid)]
		else:
			first += "\n%s   ·   %d / %d loaded   ·   72%% condition" % [GameState.get_ammo_class_for_weapon(uid),ceili(stats.mag*0.5),stats.mag]
		return first
	if meta.has("armor_slot"):
		if key.begins_with("armor:"):
			var info := GameState.kit.compare_armor(key.trim_prefix("armor:"))
			return info.get("summary","Unknown armor")
		return "Recovered at 72%% • %s" % Registry.armor_catalog.families[meta.armor_set].set_desc
	if key.ends_with(" rounds"): return "Compatible with %s weapons. Pack in your rig or backpack to reload." % key.trim_suffix(" rounds")
	if key == "Field Splint": return "Field treatment • 1.8s application • clears Fracture • no health restoration"
	if RaidSession.AMMO_CRATE_GRANTS.has(key): return "Sealed ammunition. Open in a raid to replenish all four reserves."
	if GameState.is_potion_item(key): return GameState.workshop.recipes[GameState.workshop.producer(key)].desc
	if Registry.MATERIALS.has(key): return "Tier %d   ·   Raw material   ·   %d per stack" % [Registry.MATERIALS[key].tier,PackGrid.limit(key)]
	if meta.has("attachment_id"): return "%s   ·   Fit to a compatible weapon at home." % Registry.ATTACHMENTS[meta.attachment_id].slot
	return "%s   ·   %s   ·   %d per stack" % [Registry.get_item_rarity(key),group_for(key),PackGrid.limit(key)]

func _stats(uid: String, owned: bool) -> Dictionary:
	if not owned: return CombatPipeline.compute_weapon_stats(uid)
	var level := int(GameState.weapon_temper.get(uid,0))
	var max_d := DurabilityEngine.get_max_durability(uid,level)
	return CombatPipeline.compute_weapon_stats(uid,GameState.weapon_attachments.get(uid,{}),level,float(GameState.weapon_durability.get(uid,max_d))/max_d)

func _action(text: String, cb: Callable, color := CYAN) -> void:
	_menu.add_item(text,_commands.size())
	_commands.append(cb)
	_button(_actions,text,cb,color)

func _draw_actions() -> void:
	for child: Node in _footer.get_children(): child.queue_free()
	_menu.clear()
	_commands.clear()
	_feedback = _label(_footer,Vector2(16,87),"Drag to move   ·   R rotate   ·   Shift-click quick transfer   ·   Right-click actions   ·   Select a stack to split",DIM,12)
	if selection.is_empty():
		_label(_footer,Vector2(16,12),"Select an item",TEXT,17)
		_label(_footer,Vector2(16,42),"Drag equipment into a slot or select it to compare stats. Secure case contents survive a loss without their Found-in-Raid bonus.",DIM,14)
		return
	var key: String = selection.row.key
	var src: String = selection.place
	var home := GameState.session.can_edit_home()
	var quantity := int(selection.row.qty)
	_qty = clampi(_qty,1,quantity)
	_label(_footer,Vector2(16,5),"%s   ×%d" % [PackGrid.label(key),quantity],CYAN,16)
	var detail := _label(_footer,Vector2(16,26),_detail(key),TEXT,12,423)
	detail.add_theme_constant_override("line_spacing",0)
	var shape := PackGrid.footprint(key,rotated)
	_feedback.text = "%.2f kg   ·   %d cr reference   ·   %d × %d cells   ·   Shift-click quick transfer   ·   R rotate" % [InventoryEngine.get_item_weight(key)*quantity,Registry.get_item_value(key)*quantity,shape.x,shape.y]
	var hint := GameState.workshop.hint(key)
	if hint != "": _feedback.text = hint+"   ·   "+_feedback.text
	_actions = HFlowContainer.new()
	_actions.position = Vector2(446,6)
	_actions.size = Vector2(790,74)
	_actions.add_theme_constant_override("h_separation",5)
	_actions.add_theme_constant_override("v_separation",4)
	_footer.add_child(_actions)
	if quantity > 1 and src != "loot":
		var spin := SpinBox.new()
		spin.min_value = 1
		spin.max_value = quantity
		spin.value = _qty
		spin.custom_minimum_size = Vector2(82,34)
		spin.value_changed.connect(func(value: float) -> void: _qty = int(value))
		_actions.add_child(spin)
		_action("Split",_begin_split)
	if src == "loot":
		_action("Take",_move.bind(""),GREEN)
		if GameState.compartment_error("safe_pocket",key,quantity).is_empty(): _action("Secure",_move.bind("safe_pocket"),TEAL)
		if LootEngine.get_item_meta(key).has("weapon_id"):
			for i in 2: _action("Equip %d" % (i+1),_equip.bind(i),CYAN)
		return
	if not GameState.workshop.uses(key).is_empty() or GameState.workshop.producer(key) != "":
		_action("Show uses",func() -> void: open_other_modal.emit("codex@"+key),TEAL)
	if key.begins_with("gun:"):
		var uid := key.trim_prefix("gun:")
		if uid != "tool_chrono":
			if src != "equipment" or home:
				for i in 2:
					if GameState.hotbar_weapons[i] != uid: _action("Equip %d" % (i+1),_equip.bind(i),GREEN)
			if src == "equipment" and home: _action("Store",_move.bind("stash"))
			if GameState.get_ammo_class_for_weapon(uid) != "":
				if home: _action("Load",_mag.bind(uid,true))
				_action("Unload %d" % GameState.kit.remaining(uid),_mag.bind(uid,false))
			if src == "equipment" or not home:
				for aid: String in GameState.weapon_attachments.get(uid,{}).values():
					var callback := _part.bind(aid,selection.index) if home else _field_part.bind(uid,aid,true)
					_action("Remove " + str(Registry.ATTACHMENTS[aid].name),callback)
			if src == "stash" and not GameState.is_weapon_protected(uid):
				_action("Confirm scrap" if _confirm == uid else "Dismantle",_scrap.bind(uid),RED)
				_action("Confirm sale" if _confirm == key else "Sell %d cr" % _price(uid),_scrap.bind(uid,true),AMBER)
	elif key.begins_with("armor:"):
		var info := GameState.kit.compare_armor(key.trim_prefix("armor:"))
		_feedback.text = info.bonus+" • "+("Specialist %d cr" % info.price if home else "Field patch: 2 Iron + 1 Wood, cap 75%")
		if src in ["stash","raid_bag"] and info.error=="": _action("Equip",_equip.bind(-1),GREEN)
		if home and src == "equipment":
			var slot: String = LootEngine.get_item_meta(key).armor_slot
			if GameState.equipped_armor[slot] != "scavenger": _action("Store · wear starter",_wear_starter.bind(slot))
			_action("Armor loom",func() -> void: open_other_modal.emit("loom_tailor"))
	elif key.begins_with("part:"):
		for i in 2:
			var aid := key.trim_prefix("part:")
			if CombatPipeline.accepts_attachment(GameState.hotbar_weapons[i],aid): _action("Fit to %d" % (i+1),_part.bind(aid,i),TEAL)
	else:
		if src == "raid_bag" and not home and LootEngine.get_item_meta(key).has("attachment_id"):
			var aid: String = LootEngine.get_item_meta(key).attachment_id
			for slot in 2:
				var uid: String = GameState.hotbar_weapons[slot]
				if CombatPipeline.accepts_attachment(uid,aid): _action("Fit to %d" % (slot+1),_field_part.bind(uid,aid,false),TEAL)
		if home and src != "stash": _action("Unpack",_move.bind("stash"),AMBER)
		for dest: String in PackGrid.FIELD:
			if dest == src: continue
			if dest == "tactical_rig" and not GameState.is_rig_consumable(key): continue
			if dest == "material_pouch" and not Registry.MATERIALS.has(key): continue
			_action(TITLES[dest],_move.bind(dest),GREEN if dest == "safe_pocket" else CYAN)
		if src in ["tactical_rig","raid_bag"] and _usable(key):
			if not home: _action("Use",_use,TEAL)
			_feedback.text = "Select a quick-use key 4–9 to bind this supply."
	if src == "stash" and LootEngine.get_item_meta(key).get("category") in ["contraband","intel"]:
		_action("Sell selected",_sell,AMBER)
	if src != "equipment" and (shape.x > 1 or shape.y > 1): _action("Rotate",_rotate)
	if not home and src in PackGrid.FIELD and not key.begins_with("armor:scavenger_") and not (key.begins_with("gun:") and GameState.is_weapon_protected(key.trim_prefix("gun:"))):
		_action("Drop",_discard,RED)

func _usable(key: String) -> bool:
	return key in ["Field Splint","Field Medkit","Nano-Shield Cell","Bandage Roll","Portable EMP Mine","Tactical Signal Flare","Combat Stim","Cryo Grenade Pack"] or GameState.is_meal_item(key) or GameState.is_potion_item(key) or RaidSession.AMMO_CRATE_GRANTS.has(key) or not GameState.get_drone_id_for_display_name(key).is_empty()

func _error(text: String) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color",RED)

func _wear_starter(slot: String) -> void:
	var prev := _backup()
	_done("" if GameState.kit.wear("scavenger_"+slot) else "Armor locked. Check insurance.",prev)

var _sale_terms := {}

func _sell() -> void:
	if not GameState.session.can_edit_home(): return
	var key: String = selection.row.key
	var subset := {key:_qty}
	var quote := GameState.quote_stash_sale(subset)
	if quote.total_credits <= 0 or quote.items_count != _qty:
		_error("Stock changed. Select again.")
		return
	var code := "%s:%d:%d" % [key,_qty,quote.total_credits]
	if _confirm != code or _sale_terms != quote:
		_sale_terms = quote
		_confirm = code
		_feedback.text = "Sell %d × %s for %d cr? Press Sell selected again to confirm." % [_qty,key,quote.total_credits]
		return
	var result := GameState.commit_stash_sale(subset,quote.total_credits,true,_sale_terms.entries)
	_done("" if result.ok else result.get("error","Sale changed. Select again."),{},true)

func _done(error: String, previous := {}, saved := false) -> void:
	if error != "":
		_error(error)
		return
	var failed := not saved and GameState.session.can_edit_home() and not SaveManager.save_game()
	if failed and not previous.is_empty():
		GameState.hydrate(previous)
		EventBus.active_weapon_changed.emit(GameState.active_hotbar_slot,GameState.get_active_weapon_id())
	selection.clear()
	_split = false
	_confirm = ""
	rotated = false
	refresh_ui()
	if failed: _error("Save failed. Check available storage.")
	else: AudioManager.play_sfx("ui_click")

func _backup() -> Dictionary:
	return GameState.serialize() if GameState.session.can_edit_home() else {}

func _bind(key: String) -> void:
	if not selection.is_empty() and selection.place in ["raid_bag","tactical_rig"] and _usable(selection.row.key):
		var before := _backup()
		GameState.kit.shortcuts[key] = selection.row.key
		EventBus.inventory_changed.emit()
		_done("",before)
	elif GameState.session.can_use_field_items():
		_world.player.use_bound_item(key)
		_close()
	elif selection.is_empty() and GameState.kit.shortcuts.has(key):
		var before := _backup()
		GameState.kit.shortcuts.erase(key)
		EventBus.inventory_changed.emit()
		_done("",before)
	else: _error("Select a carried treatment, gadget, meal or drone first.")

func _use() -> void:
	_world.player.use_carried_item(selection.place,selection.row.key)
	_close()

func _part(aid: String, slot: int) -> void:
	var uid: String = GameState.hotbar_weapons[slot]
	if selection.place == "stash" and GameState.weapon_attachments.get(uid,{}).values().has(aid):
		_error("That model is already fitted to this weapon.")
		return
	_done(GameState.change_attachment(slot,uid,aid))

func _field_part(uid: String, aid: String, remove: bool) -> void:
	_done(GameState.kit.field_fitting(uid,aid,remove))

func _price(uid: String) -> int:
	return WorkshopGear.resale_price(uid)

func _scrap(uid: String, sell := false) -> void:
	if not GameState.session.can_edit_home() or GameState.hotbar_weapons.has(uid) or not GameState.unlocked_weapons.has(uid) or GameState.is_weapon_protected(uid): return
	var code := "gun:"+uid if sell else uid
	var terms := WorkshopGear.sale_preview(uid) if sell else {}
	if sell and terms.error != "":
		_error(terms.error)
		return
	if _confirm != code or (sell and terms != _sale_terms):
		_sale_terms = terms
		_confirm = code
		_draw_actions()
		_feedback.text = "Fittings and rounds return to storage. Sell for %d cr." % _price(uid) if sell else str(WorkshopGear.scrap_preview(uid).desc)
		return
	if not sell:
		var error := GameState.workshop.service("workbench","scrap:"+uid)
		if error != "": _error(error)
		else:
			selection.clear()
			_confirm = ""
			refresh_ui()
		return
	var before := _backup()
	if terms.rounds > 0 and terms.family != "": WorkshopJobs.add(GameState.stash,terms.family+" rounds",terms.rounds)
	for aid: String in GameState.weapon_attachments.get(uid,{}).values(): GameState.unlocked_attachments.append(aid)
	GameState.credits += terms.price
	GameState.unlocked_weapons.erase(uid)
	GameState.clear_lost_weapon_state(uid)
	_done("",before)

func _mag(uid: String, load_it: bool) -> void:
	var before := _backup()
	var ok := GameState.kit.load_mag(uid) > 0 if load_it else GameState.kit.unload(uid)
	_done("" if ok else "Check your magazine and available %s rounds." % GameState.get_ammo_class_for_weapon(uid),before)

func _equip(slot: int) -> void:
	if selection.place == "loot":
		_take_item(selection.row.loot_index,false,"equipment",slot)
		return
	var key: String = selection.row.key
	var before := _backup()
	if key.begins_with("armor:"):
		if GameState.session.is_active(): _done(GameState.kit.swap_armor(key))
		else: _done("" if GameState.kit.wear(key.trim_prefix("armor:")) else "Armor locked. Check insurance.",before)
	elif key.begins_with("part:"): _part(key.trim_prefix("part:"),slot)
	elif GameState.session.is_active(): _done(GameState.kit.exchange_weapon(key,slot))
	else:
		var result := GameState.equip_weapon_to_slot(key.trim_prefix("gun:"),slot)
		_done(str(result.get("error","")),before)

func _move(dest: String, target := -1) -> void:
	if selection.is_empty(): return
	var src: String = selection.place
	var key: String = selection.row.key
	if src == "loot":
		_take_item(selection.row.loot_index,dest == "safe_pocket",dest,target)
		return
	var before := _backup()
	if src == "equipment":
		if dest != "stash" or selection.index >= 2: return
		var result := GameState.equip_weapon_to_slot("",selection.index)
		if not result.ok:
			_error(result.error)
			return
	else:
		var error := GameState.kit.move_stack(src,dest,key,_qty)
		if error != "":
			_error(error)
			return
		var old: Array = GameState.kit.layouts[src].duplicate(true)
		old[selection.index].qty -= _qty
		if old[selection.index].qty <= 0: old.remove_at(selection.index)
		GameState.kit.layouts[src] = old
	if target >= 0: _place_target(dest,key,_qty,target)
	_done("",before)

func _place_target(dest: String, key: String, qty: int, target: int) -> void:
	var rows: Array = GameState.kit.layouts.get(dest,[])
	for r: Dictionary in rows:
		if r.key == key and r.pos == target:
			r.qty += qty
			return
	var cap := GameState.get_compartment_capacity(dest)
	PackGrid.place(rows,key,qty,PackGrid.columns(dest,cap),cap,target,rotated)

func _take_item(_idx: int, _safe: bool, _dest := "", _target := -1) -> void:
	return

func select_stack(board: PackBoard, i: int, quick: bool, menu: bool) -> void:
	if i >= board.rows.size(): return
	var row: Dictionary = board.rows[i]
	if _split and not selection.is_empty() and board.place == selection.place and selection.index != i:
		click_empty(board.place,row.pos)
		return
	selection = {"place":board.place, "index":i, "row":row}
	_qty = mini(row.qty,PackGrid.limit(row.key))
	rotated = row.get("rot",false)
	_split = false
	_confirm = ""
	for b: PackBoard in boards.values(): b.queue_redraw()
	_draw_actions()
	if GameState.session.is_active() and _container.is_empty():
		for old: Node in _storage.get_children().slice(2): old.queue_free()
		_field_details(_storage)
	if quick:
		if board.place == "stash" and row.key.begins_with("gun:"): _equip(1 if GameState.hotbar_weapons[1].is_empty() else 0)
		elif board.place == "stash" and row.key.begins_with("armor:"): _equip(-1)
		elif board.place == "stash" and row.key.begins_with("part:"): _part(row.key.trim_prefix("part:"),GameState.active_hotbar_slot)
		elif board.place in ["stash","loot"]: _move("")
		elif GameState.session.is_home(): _move("stash")
		elif board.place in PackGrid.FIELD: _move("raid_bag" if board.place != "raid_bag" else "safe_pocket")
	elif menu and not _commands.is_empty():
		_menu.position = Vector2i(get_viewport().get_mouse_position())
		_menu.popup()

func _begin_split() -> void:
	if _qty >= selection.row.qty: _qty = maxi(1,int(selection.row.qty)/2)
	_split = true
	_draw_actions()
	_feedback.text = "Choose an empty cell or matching stack to move %d. Escape cancels." % _qty

func click_empty(place: String, target: int) -> void:
	if selection.is_empty() or place not in PackGrid.FIELD + ["stash"]: return
	var data := selection.duplicate()
	data.revision = revision
	if can_drop_stack(data,place,target): drop_stack(data,place,target)
	else: _error("Cannot place here. Check item type, free cells and orientation.")

func _rotate() -> void:
	if selection.is_empty() or selection.place not in PackGrid.FIELD + ["stash"]: return
	rotated = not rotated
	var b: PackBoard = boards[selection.place]
	var next := PackGrid.reposition(b.rows,selection.index,_qty,selection.row.pos,rotated,b.cols,b.cap)
	if next.is_empty():
		_feedback.text = "Rotated. Choose an empty position to fit this item."
		return
	var before := _backup()
	GameState.kit.layouts[b.place] = next
	_done("",before)

func can_drop_stack(data: Dictionary, dest: String, pos: int) -> bool:
	if pos < 0 or data.revision != revision or not boards.has(dest) or dest in ["preview","loot"]: return false
	var key: String = data.row.key
	var src: String = data.place
	if dest == "equipment":
		if src == "loot": return pos < 2 and LootEngine.get_item_meta(key).has("weapon_id") and GameState.kit.can_exchange(GameState.hotbar_weapons[pos])
		if key.begins_with("armor:"): return pos >= 3 and LootEngine.get_item_meta(key).armor_slot == ["Helm","Chest","Boots"][pos-3]
		if key.begins_with("part:"): return pos < 2 and CombatPipeline.accepts_attachment(GameState.hotbar_weapons[pos],key.trim_prefix("part:"))
		return pos < 2 and key.begins_with("gun:") and key != "gun:tool_chrono" and (src != "equipment" or GameState.session.is_home())
	if src == "equipment" and (dest != "stash" or data.index >= 2 or GameState.is_gear_insured()): return false
	var b: PackBoard = boards[dest]
	if src == dest: return not PackGrid.reposition(b.rows,data.index,_qty,pos,rotated,b.cols,b.cap).is_empty()
	if key.begins_with("armor:") or key.begins_with("part:") or src == "stash" and key.begins_with("gun:"): return false
	if dest != "stash" and not GameState.compartment_error(dest,key,_qty).is_empty(): return false
	for row: Dictionary in b.rows:
		if row.pos == pos and row.key == key and row.qty + _qty <= PackGrid.limit(key): return true
	return PackGrid.fits(b.rows,pos,PackGrid.footprint(key,rotated),b.cols,b.cap)

func drop_stack(data: Dictionary, dest: String, pos: int) -> void:
	if not can_drop_stack(data,dest,pos): return
	if dest == "equipment":
		_equip(pos)
	elif data.place == dest:
		var b: PackBoard = boards[dest]
		var before := _backup()
		GameState.kit.layouts[dest] = PackGrid.reposition(b.rows,data.index,_qty,pos,rotated,b.cols,b.cap)
		_done("",before)
	else: _move(dest,pos)

func _discard() -> void:
	if not GameState.session.can_use_field_items() or not is_instance_valid(_world): return
	var key: String = selection.row.key
	var bag := GameState.get_compartment_dict(selection.place)
	if GameState.session.reserved(selection.place,key,_qty):
		_error("Cancel treatment before dropping this supply.")
		return
	if int(bag.get(key,0)) < _qty: return
	var dropped := {"name":key,"qty":_qty,"revealed":true,"rarity":Registry.get_item_rarity(key),"returned":true}
	_world.drop_inventory_stack(dropped)
	bag[key] -= _qty
	if bag[key] == 0: bag.erase(key)
	EventBus.inventory_changed.emit()
	_done("")

func _input(event: InputEvent) -> void:
	if not visible or _menu.visible: return
	if is_instance_valid(_search) and _search.has_focus():
		if event.is_action_pressed("ui_cancel"):
			_search.release_focus()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _split:
		_split = false
		_draw_actions()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reload") and not selection.is_empty():
		if get_viewport().gui_is_dragging(): rotated = not rotated
		else: _rotate()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_4 and event.keycode <= KEY_9:
		_bind(str(event.keycode-KEY_0))
		get_viewport().set_input_as_handled()
