extends Control
## Shared console for physical facilities, hand crafting and the read-only Codex.

signal close_requested()
signal open_other_modal(modal_id: String)
signal deploy_drone_requested(drone_id: String)

const QueuePanel = preload("res://ui/workshop_queue.gd")
const DIM := Color("a0b6ca")
const GOLD := UiTheme.ACCENT_AMBER
const OK := UiTheme.ACCENT_GREEN
const WARN := UiTheme.ACCENT_RED
const INK := Color("0a1525")
const PALETTE := {"workbench":"54baff","blast_furnace":"ff9357","anvil_reforger":"f6b947","brewing_lab":"86e880","arcane_table":"c59bff","electronics_bench":"51e3f3","loom_tailor":"ff779f","campfire":"f7c568","field_craft":"59edbe","codex":"b49aff"}
const ALIASES := {"CraftingGridModal":"workbench","CraftingCodexModal":"codex","FurnaceModal":"blast_furnace","AnvilModal":"anvil_reforger","EnchantingModal":"arcane_table","LoomModal":"loom_tailor","BrewingModal":"brewing_lab","ElectronicsModal":"electronics_bench","CookingModal":"campfire"}
var accent: Color
var confirm_code := ""
var meters := {}
var key := ""
var kind := ""
var tab := "Recipes"
var selected := ""
var qty := 1
var _category := "All"
var _filter := ""
var _only := false
var _lookup := ""
var _grid := []
var _cell := -1
var _root: VBoxContainer
var _list: VBoxContainer
var _scrolls := []
var _offsets := [0,0,0]
var _notice := ""
var _tone := OK
var _refresh := false
var _timer := 0.0
var _signature := ""
var _compact := false
var _page := 0
var _rows := []
var _list_offset := 0
const ROWS_PER_PAGE := 40
var _w: Workshop:
	get: return GameState.workshop

func _ready() -> void:
	visible = false
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = Color("030b16ef")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	_root = VBoxContainer.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_root.offset_left = 18
	_root.offset_right = -18
	_root.offset_top = 15
	_root.offset_bottom = -13
	_root.add_theme_constant_override("separation",10)
	EventBus.inventory_changed.connect(func() -> void: _refresh = visible)
	resized.connect(func() -> void: _refresh = visible)

func open_with_context(ctx: String,_world: Node3D) -> void:
	_list_offset = 0
	key = ALIASES.get(ctx,ctx)
	kind = key.get_slice("@",0)
	accent = Color(PALETTE.get(kind,"54baff"))
	_lookup = key.get_slice("@",1) if key.begins_with("codex@") else ""
	tab = "Service" if kind == "anvil_reforger" or kind == "arcane_table" and GameState.session.is_home() else "Recipes"
	selected = ""
	_filter = ""
	_only = false
	qty = 1
	_category = "All"
	confirm_code = ""
	_notice = ""
	_scrolls.clear()
	_offsets.fill(0)
	_grid.clear()
	_cell = -1
	_page = 0
	refresh_ui()

func line(parent: Control, text: String, color := UiTheme.TEXT_PRIMARY, px := 14) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_color_override("font_color",color)
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_font_override("font",UiTheme.get_bold_font() if px >= 16 else UiTheme.get_body_font())
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	if parent is VBoxContainer: node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	return node

func button(parent: Control,text: String,callback: Callable,color := UiTheme.BORDER_CYAN,active := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size",14)
	b.custom_minimum_size.y = 36
	UiTheme.style_button_accent(b,color,active)
	b.focus_mode = Control.FOCUS_ALL
	if parent is VBoxContainer:
		b.clip_text = true
		b.tooltip_text = text
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func row(parent: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation",6)
	flow.add_theme_constant_override("v_separation",5)
	parent.add_child(flow)
	return flow

func confirmed(code: String) -> bool:
	if confirm_code == code:
		confirm_code = ""
		return true
	confirm_code = code
	_notice = "Review the cost and press again to confirm."
	_tone = GOLD
	refresh_ui()
	return false

func feedback(error: String, success := "Workshop updated.") -> void:
	confirm_code = ""
	_notice = success if error.is_empty() else error
	_tone = OK if error.is_empty() else WARN
	refresh_ui()

func _process(delta: float) -> void:
	if not visible: return
	_timer -= delta
	if _timer <= 0:
		_timer = 0.2
		if _signature != _queue_signature(): _refresh = true
		elif not meters.is_empty(): QueuePanel.update(self,key)
	if _refresh:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit and is_ancestor_of(focus): return
		refresh_ui()

func _queue_signature() -> String:
	if kind == "codex" or kind == "field_craft": return ""
	var s := _w.state(key)
	return str([_w.access(key),s.queue.size(),s.fuels.size(),s.tray,s.powered])

func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _column(parent: Control,index: int,width: int) -> VBoxContainer:
	var card := UiTheme.make_card(accent if index==1 else Color("30516a"),INK,13,12,1)
	parent.add_child(card)
	card.visible = not _compact or index == _page
	if not _compact and width > 0:
		card.size_flags_horizontal = SIZE_FILL
		card.custom_minimum_size.x = width
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	card.add_child(scroll)
	_scrolls.append(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",9)
	scroll.add_child(col)
	scroll.set_deferred("scroll_vertical",_offsets[index])
	return col

func _switch(to: String, item := "") -> void:
	tab = to
	_list_offset = 0
	_filter = ""
	_category = "All"
	_lookup = item
	_only = false
	selected = ""
	_page = 0
	_choose("")

func _choose(id: String) -> void:
	selected = id
	confirm_code = ""
	_notice = ""
	_grid.clear()
	_cell = -1
	qty = 1
	if id != "": _page = 1
	for i in _scrolls.size():
		if i == 1 or id == "": _scrolls[i].scroll_vertical = 0
	refresh_ui()

func _name(station: String) -> String:
	if station == "field_craft": return "Hand crafting"
	if station == "codex": return "Manufacturing Codex"
	return Registry.BUILD_PIECES[station].name

func refresh_ui() -> void:
	if not visible or kind.is_empty(): return
	_refresh = false
	var ratio := get_viewport().get_final_transform().get_scale().x
	var factor := clampf(1.0 / maxf(0.1,ratio),1.0,2.7)
	if size.x > size.y: factor = minf(factor,1.35)
	_root.set_anchors_preset(PRESET_FULL_RECT)
	_root.scale = Vector2.ONE * factor
	_root.offset_left = 16*factor
	_root.offset_top = 12*factor
	_root.offset_right = size.x/factor-size.x+16*factor-32
	_root.offset_bottom = size.y/factor-size.y+12*factor-24
	_compact = size.x/factor < 1090 or size.y > size.x
	for i in _scrolls.size(): _offsets[i] = _scrolls[i].scroll_vertical
	_scrolls.clear()
	meters.clear()
	_clear(_root)
	_signature = _queue_signature()
	var header := HBoxContainer.new()
	_root.add_child(header)
	var title := line(header,_name(kind).to_upper(),accent,24)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not _compact:
		if kind not in ["codex","field_craft"]: header.add_child(UiTheme.make_badge("MK %d" % _w.state(key).tier,accent,14))
		header.add_child(UiTheme.make_badge("LIVE RAID" if GameState.session.is_active() else "CITADEL",WARN if GameState.session.is_active() else DIM,13))
		header.add_child(UiTheme.make_badge("%d cr" % GameState.credits,GOLD,14))
		header.add_child(UiTheme.make_badge("%d Essence" % GameState.essence,UiTheme.ACCENT_PURPLE,14))
	button(header,"Close  [Esc]",func() -> void: close_requested.emit(),DIM)
	var nav := row(_root)
	if _compact: nav.add_theme_constant_override("h_separation",4)
	var tabs := ["Recipes","Favorites","Projects"]
	if kind in ["anvil_reforger","loom_tailor"] or GameState.session.is_home() and kind in ["workbench","arcane_table"]: tabs.insert(1,"Service")
	if kind == "codex": tabs.append("Lore")
	for label: String in tabs:
		button(nav,label,_switch.bind(label),accent if label==tab else DIM,label==tab)
	if kind != "codex": button(nav,"Codex  [J]",func() -> void: open_other_modal.emit("codex"),UiTheme.ACCENT_PURPLE)
	if _compact:
		var pages := row(_root)
		for i in 3: button(pages,["Browse","Details","Station"][i],_show_page.bind(i),accent,i==_page)
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation",12)
	_root.add_child(workspace)
	var left := _column(workspace,0,312)
	var center := _column(workspace,1,0)
	var right := _column(workspace,2,366)
	if tab == "Lore":
		line(left,"DECODED RIFT LORE",accent,16)
		line(center,"%d / 12 records recovered" % GameState.unlocked_lore.size(),accent,20)
		for record in GameState.unlocked_lore: line(center,record)
	else:
		_build_list(left)
		if tab == "Service": _service(center)
		elif _w.recipes.has(selected): _recipe(center,_w.recipes[selected])
		elif _lookup != "": line(center,_w.source(_lookup),accent,17)
		else: line(center,"Select a schematic. Pin it to track missing materials in your next raid.",DIM,16)
	if kind in ["field_craft","codex"]: _reference(right)
	elif _w.access(key): QueuePanel.draw(self,right,key)
	else: line(right,"Station unavailable. Close the console and interact with a nearby machine.",WARN,16)
	var footer := line(_root,_notice if _notice != "" else ("Field production • carried supplies only. Collect your tray before extraction." if GameState.session.is_active() else "Stash inputs only   /   Select an ingredient to trace its source.   /   Pin a project to track it on your HUD."),_tone if _notice!="" else DIM,14)
	footer.max_lines_visible = 2

func _show_page(i: int) -> void:
	_page = i
	refresh_ui()

func _build_list(left: VBoxContainer) -> void:
	if _lookup != "":
		line(left,"USES  /  "+_lookup,accent,16)
		if kind != "codex": line(left,_w.source(_lookup),DIM,13)
		if _w.producer(_lookup) != "": button(left,"View recipe",_choose.bind(_w.producer(_lookup)),accent)
		button(left,"Clear lookup",_switch.bind("Recipes"),DIM)
	_rows.clear()
	var categories := ["All"]
	var entries: Array = WorkshopGear.options(key) if tab=="Service" else _w.recipes.values()
	for r: Dictionary in entries:
		var group: String = r.group if tab=="Service" else r.category
		var ready := false
		if tab == "Service": ready = r.error.is_empty()
		else:
			if tab == "Favorites" and r.id not in _w.favorites: continue
			if tab == "Projects" and r.id not in _w.pins: continue
			if _lookup != "":
				if not r.mats.has(_lookup) and r.name != _lookup: continue
			elif tab == "Recipes" and kind != "codex" and not _matches(r): continue
			ready = _w.preview(key,r.id).ok
		if group not in categories: categories.append(group)
		if _category != "All" and group != _category or _only and not ready: continue
		_rows.append({"data":r,"group":group,"ready":ready})
	var search := LineEdit.new()
	search.placeholder_text = "Search "+tab.to_lower()+"…"
	search.clear_button_enabled = true
	search.text = _filter
	left.add_child(search)
	search.text_changed.connect(_search)
	var filters := HBoxContainer.new()
	left.add_child(filters)
	var drop := OptionButton.new()
	drop.size_flags_horizontal = SIZE_EXPAND_FILL
	drop.fit_to_longest_item = false
	for cat in categories: drop.add_item(str(cat).capitalize())
	drop.select(maxi(0,categories.find(_category)))
	drop.item_selected.connect(func(i: int) -> void:
		_category = categories[i]
		_choose(""))
	filters.add_child(drop)
	if kind != "codex": button(filters,"Ready",_ready_filter,OK,_only)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation",5)
	left.add_child(_list)
	_search(_filter,true)

func _matches(r: Dictionary) -> bool:
	return r.station == kind or kind == "workbench" and r.station == "field_craft"

func _ready_filter() -> void:
	_only = not _only
	_choose("")

func _change_page(offset: int) -> void:
	_list_offset = maxi(0,offset)
	_search(_filter)
	_scrolls[0].scroll_vertical=0

func _search(query: String,first := false) -> void:
	if _filter!=query or _list_offset>=_rows.size(): _list_offset=0
	_filter = query
	_clear(_list)
	var count := 0
	if _list_offset>0: button(_list,"Previous page",_change_page.bind(_list_offset-ROWS_PER_PAGE),DIM)
	for entry in _rows:
		var r: Dictionary = entry.data
		var text := "%s %s %s" % [r.name,entry.group,UiTheme.format_mats(r.mats)]
		if not query.is_empty() and not text.to_lower().contains(query.to_lower()): continue
		count += 1
		if count<=_list_offset: continue
		if tab=="Service" and count>_list_offset+ROWS_PER_PAGE:
			button(_list,"Next page",_change_page.bind(_list_offset+ROWS_PER_PAGE),accent)
			break
		if first and selected.is_empty(): selected = r.id
		var active: bool = selected == r.id
		var tone := accent if active else (OK if entry.ready else Color("3d5874"))
		var b := button(_list,"",_choose.bind(r.id),tone,active)
		b.accessibility_name = r.name
		b.custom_minimum_size.y = 56
		var info: String = str(entry.group).capitalize()
		if tab != "Service":
			if kind == "codex" or not _matches(r): info = _name(r.station)
			info += "   /   T%d" % r.tier
			if r.id in _w.pins: info += "   /   PINNED"
			elif r.id in _w.favorites: info += "   /   FAVORITE"
		if tab=="Service" and r.get("essence",0)>0: info += "   /   %d Essence" % r.essence
		if entry.ready: info += "   /   READY"
		b.tooltip_text = r.name+" • "+r.desc
		var label := line(b,r.name,Color.WHITE,14)
		label.position = Vector2(13,7)
		label.size.x = 239
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = MOUSE_FILTER_IGNORE
		var subtitle := line(b,info,accent if active else DIM,12)
		subtitle.size.x = 239
		subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		subtitle.position = Vector2(13,30)
		subtitle.mouse_filter = MOUSE_FILTER_IGNORE
	if count == 0:
		line(_list,"No matching records." if query!="" or _only else "Select a recipe to pin or favorite it.",DIM)

func _service(body: VBoxContainer) -> void:
	for entry in _rows:
		var act: Dictionary = entry.data
		if act.id != selected: continue
		line(body,act.group.replace("_"," ").to_upper(),accent,14)
		line(body,act.name,Color.WHITE,22)
		var target: String = act.id.get_slice(":",2) if act.group in ["inspection","repair","specialist"] else act.id.get_slice(":",1)
		if target!="" and target!="reroll":
			var art := Control.new()
			art.custom_minimum_size = Vector2(164,112)
			art.size_flags_horizontal=SIZE_SHRINK_CENTER
			var prefix := "gun:" if Registry.WEAPONS.has(target.get_slice("~",0)) else "armor:"
			art.draw.connect(_illustrate.bind(art,{"name":prefix+target}))
			body.add_child(art)
		line(body,act.desc,Color("c7dced"),16)
		if act.group=="inspection":
			if act.id.begins_with("inspect:armor:"):
				var info := GameState.kit.compare_armor(target)
				line(body,info.summary+"\n"+info.bonus,DIM,15)
			return
		if act.essence>0: line(body,"%d Essence   /   %d available" % [act.essence,GameState.essence],UiTheme.ACCENT_PURPLE)
		if not act.mats.is_empty(): _materials(body,act.mats,1)
		if act.cost > 0: line(body,"%d credits   /   %d available" % [act.cost,GameState.credits],GOLD)
		if act.error != "": line(body,act.error,WARN)
		var b := button(body,"Confirm  •  "+act.name if confirm_code == act.id else act.name,_apply.bind(act),GOLD if act.confirm else accent,true)
		b.disabled = act.error != ""
		return
	line(body,"Select a service or inspect the equipment you own.",DIM,16)

func _apply(act: Dictionary) -> void:
	if act.confirm and not confirmed(act.id): return
	var result := _w.service(key,act.id,act)
	if result == "": selected = ""
	feedback(result,"Completed • "+act.name)

func _recipe(body: VBoxContainer,r: Dictionary) -> void:
	var preview := _w.preview(key,r.id,qty)
	var local := _matches(r) and kind != "codex"
	line(body,"%s   /   %s   /   TIER %d" % [_name(r.station).to_upper(),r.category.to_upper(),r.tier],accent,13)
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation",14)
	body.add_child(hero)
	var art := Control.new()
	art.custom_minimum_size = Vector2(106,98)
	art.draw.connect(_illustrate.bind(art,r))
	hero.add_child(art)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	hero.add_child(info)
	line(info,r.name,Color.WHITE,22)
	line(info,r.desc,DIM,14)
	var tags := row(body)
	for t in ["×%d output" % (qty*r.qty),"%.1fs base" % (qty*r.time) if r.time else "Instant","%d cr" % (r.cost*qty) if r.cost else "Materials only"]:
		tags.add_child(UiTheme.make_badge(t,accent,13))
	if r.kind != "upgrade": tags.add_child(UiTheme.make_badge("%.2f kg" % (qty*r.qty*InventoryEngine.get_item_weight(r.name)),DIM,13))
	var shortcuts := row(body)
	button(shortcuts,"Unpin" if selected in _w.pins else "Pin project",_toggle.bind(true),GOLD,selected in _w.pins)
	button(shortcuts,"Favorited" if selected in _w.favorites else "Favorite",_toggle.bind(false),accent,selected in _w.favorites)
	if r.pattern.size() and local: button(shortcuts,"Hide grid" if _grid.size() else "Edit pattern",_toggle_pattern,accent)
	if not _grid.is_empty(): _pattern(body)
	if local and tab != "Projects":
		var controls := row(body)
		if r.kind != "upgrade":
			button(controls,"−",_quantity.bind(qty-1),DIM).disabled = qty<=1
			controls.add_child(UiTheme.make_badge("%d" % qty,Color.WHITE,15))
			button(controls,"+",_quantity.bind(qty+1),DIM).disabled = qty>=99
			button(controls,"Max",_max_quantity,accent)
		var action := button(controls,"Queue ×%d" % qty if r.time else "Fabricate ×%d" % qty,_fabricate,OK,true)
		action.disabled = not preview.ok or (not _grid.is_empty() and not _valid_grid())
		if not _grid.is_empty() and not _valid_grid(): line(body,"Pattern differs from this schematic. Edit or autofill to continue.",GOLD)
		elif not preview.ok: line(body,preview.error,GOLD)
		else:
			var details := "Deliver to  /  "+str(preview.dest).replace("_"," ").capitalize()
			if GameState.session.is_active() and not r.time:
				var loadout := GameState.get_carry_weight_info()
				var forecast: float = float(loadout.weight_kg)+InventoryEngine.get_item_weight(r.name)*qty*r.qty
				for k in r.mats: forecast -= qty*int(r.mats[k])*InventoryEngine.get_item_weight(k)
				details += "   •   %.2f / %.0f kg after" % [forecast,loadout.max_kg]
				if forecast > loadout.max_kg*0.9: details += "   •   Overweight"
			line(body,details,GOLD if details.contains("Overweight") else OK)
	elif GameState.session.can_edit_home():
		button(body,"Open  •  "+_name(r.station),_open_station.bind(r),accent,true)
	else: line(body,"Use a nearby "+_name(r.station) if r.field else "Citadel production only",GOLD)
	if r.kind == "drone" and GameState.session.is_active() and GameState.get_available_drone_count(r.target)>0:
		button(body,"Deploy carried drone",func() -> void: deploy_drone_requested.emit(r.target),OK)
	if tab == "Projects" or not local or selected in _w.pins: _project(body,r)
	_materials(body,r.mats,qty)
	_compare(body,r)
	var uses := _w.uses(r.name)
	if uses.size():
		line(body,"USED IN",accent,14)
		var links := row(body)
		for id in uses: button(links,_w.recipes[id].name,_trace.bind(id),DIM)

func _illustrate(art: Control,r: Dictionary) -> void:
	var rect := Rect2(Vector2.ZERO,art.size)
	art.draw_rect(rect,Color("101f33"))
	for i in 5: art.draw_line(Vector2(0,18*i+10),Vector2(rect.size.x,18*i+10),Color("1b3249"))
	art.draw_rect(rect,accent.darkened(0.52),false,1)
	PackArt.item(art,r.name,rect.grow(-10))

func _open_station(r: Dictionary) -> void:
	open_other_modal.emit(r.station)
	var main = get_tree().current_scene
	if main and main.get("active_modal") and main.active_modal.has_method("_choose"):
		main.active_modal.tab = "Recipes"
		main.active_modal._choose(r.id)

func _fabricate() -> void:
	if not _grid.is_empty() and not _valid_grid(): return
	var r: Dictionary = _w.recipes[selected]
	var result := _w.craft(key,selected,qty)
	feedback(result.error,"%s ×%d  →  %s" % [r.name,r.qty*qty,result.dest])

func _toggle(pin: bool) -> void:
	_w.toggle(selected,pin)
	if tab == "Favorites" and not selected in _w.favorites or tab == "Projects" and not selected in _w.pins: selected = ""
	refresh_ui()

func _quantity(n: int) -> void:
	qty = clampi(n,1,99)
	_notice = ""
	refresh_ui()

func _max_quantity() -> void:
	_quantity(_w.maximum(key,selected))

func _trace(id: String) -> void:
	_switch("Recipes",_w.recipes[id].name)
	_choose(id)

func _materials(body: VBoxContainer,bill: Dictionary,n: int) -> void:
	line(body,"INGREDIENTS   /   AVAILABLE : REQUIRED",accent,13)
	for k: String in bill:
		var count := GameState.get_total_item_count(k)
		var need := n * int(bill[k])
		var b := button(body,"%s     •     %d / %d" % [k,count,need],_switch.bind("Recipes",k),OK if count>=need else GOLD)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = _w.source(k)

func _compare(body: VBoxContainer,r: Dictionary) -> void:
	if r.kind == "weapon":
		var uid := GameState.get_active_weapon_id()
		var held := CombatPipeline.compute_weapon_stats(uid,GameState.weapon_attachments.get(uid,{}),GameState.weapon_temper.get(uid,0))
		var gun := CombatPipeline.compute_weapon_stats(r.target)
		line(body,"Versus held at full condition • %+.1f damage per shot, %+.1f m range" % [gun.dmg*gun.pellets-held.dmg*held.pellets,gun.range-held.range],DIM)
	if r.kind == "armor":
		var info := GameState.kit.compare_armor(r.target,true)
		line(body,"If equipped • "+info.summary+"\n"+info.bonus,DIM)

func _reference(body: VBoxContainer) -> void:
	if _lookup != "":
		line(body,"MATERIAL INTEL",accent,14)
		line(body,_lookup,Color.WHITE,20)
		line(body,_w.source(_lookup),DIM,15)
		line(body,"Stash %d  /  Packed %d" % [GameState.stash.get(_lookup,0),GameState.get_packed_item_count(_lookup)],OK)
	line(body,"TRACKED PROJECTS",GOLD,16)
	if _w.pins.is_empty(): line(body,"Choose Pin project to mark missing ingredients in the world and on revealed loot.",DIM)
	for id in _w.pins:
		button(body,_w.recipes[id].name,_trace.bind(id),GOLD)
		line(body,_w.tracker(id),DIM)
	line(body,"WORKSTATIONS",accent,16)
	for station: String in _w.STATIONS:
		if GameState.session.can_edit_home():
			button(body,_name(station),func() -> void: open_other_modal.emit(station),Color(PALETTE[station]))
			line(body,_w.status(station),DIM,12)
		else: line(body,"%s • %s" % [_name(station),UiTheme.format_mats(Registry.BUILD_PIECES[station].mats)],DIM)

func _project(body: VBoxContainer,r: Dictionary) -> void:
	var p := _w.project(r.id)
	line(body,"ONE BATCH   /   PROJECT   •   %d cr" % p.cost,GOLD,14)
	if not p.pending.is_empty(): line(body,"Reserved output or tray: "+UiTheme.format_mats(p.pending),OK)
	if p.missing.is_empty(): line(body,"Raw materials accounted for.",OK)
	for mat in p.missing:
		line(body,"%s ×%d missing  /  %d carried\n%s" % [mat,p.missing[mat],p.transit.get(mat,0),_w.source(mat)],DIM)
	if p.steps.size():
		for id in p.steps:
			var part: Dictionary = _w.recipes[id]
			button(body,"%s ×%d  /  %s" % [part.name,p.steps[id],_name(part.station)],_trace.bind(id),accent)
		if GameState.session.can_edit_home():
			var offer := _w.parts(r.id,false)
			if offer.ok:
				line(body,offer.summary,DIM)
				button(body,"Confirm smelting" if confirm_code == offer.summary else "Queue available parts",_queue_parts.bind(offer.summary),GOLD)
			else: line(body,offer.error,DIM,13)

func _queue_parts(summary: String) -> void:
	if _w.parts(selected,false).summary != summary:
		feedback("Materials changed. Check the revised plan.")
		return
	if confirmed(summary): feedback(_w.parts(selected,true).error,"Parts queued at the Citadel furnace. Check its fuel.")

func _toggle_pattern() -> void:
	if _grid.is_empty(): _grid = _w.recipes[selected].pattern.duplicate()
	else: _grid.clear()
	_cell = -1
	refresh_ui()

func _valid_grid() -> bool:
	return ShapedCrafting.match_grid(_grid,2 if _grid.size()==4 else 3).get("id","")==selected

func _pattern(body: VBoxContainer) -> void:
	var panel := GridContainer.new()
	panel.columns = 2 if _grid.size()==4 else 3
	body.add_child(panel)
	for i in _grid.size():
		var b := button(panel,_grid[i] if _grid[i]!="" else "·",_select_cell.bind(i),accent,i==_cell)
		b.custom_minimum_size.x = 78
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.clip_text = true
		b.tooltip_text = _grid[i]
	var actions := row(body)
	button(actions,"Autofill",_reset_grid.bind(true),OK)
	button(actions,"Clear",_reset_grid.bind(false),DIM)
	if _cell >= 0:
		for item in _w.recipes[selected].mats: button(actions,item,_set_cell.bind(item),accent)
		button(actions,"Empty",_set_cell.bind(""),DIM)

func _reset_grid(fill: bool) -> void:
	if fill: _grid = _w.recipes[selected].pattern.duplicate()
	else: _grid.fill("")
	_cell = -1
	refresh_ui()

func _select_cell(i: int) -> void:
	_cell=i
	refresh_ui()

func _set_cell(item: String) -> void:
	_grid[_cell] = item
	_cell = -1
	refresh_ui()
