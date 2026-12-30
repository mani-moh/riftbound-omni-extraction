extends Control
## Browse, transform and stage building plans without changing the source schematic.

signal close_requested()
signal stamp_blueprint_requested(bp: Dictionary)

const Catalog: Script = preload("res://ui/construction_catalog.gd")
const CYAN: Color = UiTheme.BORDER_CYAN
const GOLD: Color = UiTheme.ACCENT_AMBER
const MUTED: Color = UiTheme.TEXT_SECONDARY
const GREEN: Color = UiTheme.ACCENT_GREEN
const RED: Color = UiTheme.ACCENT_RED
const PURPLE: Color = UiTheme.ACCENT_PURPLE

var _world: Node3D
var _body: VBoxContainer
var _library: VBoxContainer
var _editor: BoxContainer
var _grid: GridContainer
var _share_box: LineEdit
var _search: LineEdit
var _notice: Label
var _heading: Label
var _back: Button
var _more: Button
var _filter: OptionButton
var _page: int = 0
var _renaming_id: String = ""
var _deleting_id: String = ""
var _views: Dictionary = {}
var _draft: Dictionary = {}
var _excluded: Dictionary = {}
var _anchor: int = -1
var _name_edit: LineEdit
var _summary: VBoxContainer
var _piece_list: VBoxContainer
var _include_buttons: Array[Button] = []
var _anchor_buttons: Array[Button] = []
var _save: Button


func _ready() -> void:
	_body = UiTheme.build_modal_shell(self, "BLUEPRINT LIBRARY  [P]", func() -> void: close_requested.emit(),
		"Capture nearby builds, share a code or pin a material list. Stamping opens a placement preview.")
	_notice = Catalog.label("", 14, GOLD, true)
	_body.add_child(_notice)
	_library = VBoxContainer.new()
	_library.add_theme_constant_override("separation", 10)
	_body.add_child(_library)
	_editor = BoxContainer.new()
	_editor.add_theme_constant_override("separation", 12)
	_body.add_child(_editor)
	var controls: HFlowContainer = Catalog.flow(_library)
	for mode: String in ["single", "cluster", "room", "area"]:
		var capture: Button = Catalog.button("Capture " + mode, _capture.bind(mode), GOLD)
		capture.tooltip_text = "Capture around your position" if mode == "area" else "Aim at your build before opening the library"
		controls.add_child(capture)
	_share_box = _field("RB-BP1: share code")
	controls.add_child(_share_box)
	controls.add_child(Catalog.button("Import", _import, CYAN))
	var filters: HFlowContainer = Catalog.flow(_library)
	_search = _field("Find by name or piece")
	_search.text_changed.connect(func(_text: String) -> void: _restart())
	filters.add_child(_search)
	_filter = OptionButton.new()
	_filter.custom_minimum_size.y = 44 if UiTheme.is_touch() else 34
	for key: String in ["All blueprints", "Favorites", "My blueprints", "Structures", "Vehicles", "Affordable"]:
		_filter.add_item(key)
	_filter.item_selected.connect(func(_index: int) -> void: _restart())
	filters.add_child(_filter)
	_heading = Catalog.label("", 13, CYAN, true)
	_heading.custom_minimum_size.x = 170
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	filters.add_child(_heading)
	_back = Catalog.button("Previous", _turn.bind(-1))
	_more = Catalog.button("Next", _turn.bind(1))
	filters.add_child(_back)
	filters.add_child(_more)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 10)
	_library.add_child(_grid)
	resized.connect(_resize)


func _field(hint: String) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.placeholder_text = hint
	field.clear_button_enabled = true
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(186, 44 if UiTheme.is_touch() else 34)
	return field


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	_views.clear()
	_share_box.clear()
	_search.clear()
	_filter.select(0)
	_page = 0
	_notice.hide()
	_close_editor()
	_resize()


func _resize() -> void:
	if not is_instance_valid(_grid):
		return
	var extent: Vector2=Catalog.adapt(self)
	_grid.columns = clampi(floori((extent.x - 92.0) / 372.0), 1, 4)
	_editor.vertical = extent.x < 845
	refresh_ui()


func _turn(step: int) -> void:
	_page += step
	_reset_actions()


func _restart() -> void:
	_page = 0
	_reset_actions()


func _message(text: String, tone: Color = GREEN) -> void:
	_notice.visible = not text.is_empty()
	_notice.text = text
	_notice.add_theme_color_override("font_color", tone)
	(_body.get_parent() as ScrollContainer).scroll_vertical = 0


func _matches(bp: Dictionary, custom: bool) -> bool:
	var vehicle: bool = bool(bp.get("is_vehicle", false))
	match _filter.selected:
		1:
			if not _favorite(bp, custom): return false
		2:
			if not custom: return false
		3:
			if vehicle: return false
		4:
			if not vehicle: return false
		5:
			if not GameState.has_materials(BlueprintEngine.action_cost(bp)): return false
	var query: String = _search.text.strip_edges().to_lower()
	if query.is_empty() or str(bp.get("name", "")).to_lower().contains(query):
		return true
	for piece: Dictionary in bp.pieces:
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(piece.type), {})
		if str(spec.get("name", piece.type)).to_lower().contains(query):
			return true
	return false


func refresh_ui() -> void:
	if not is_instance_valid(_grid) or not _library.visible:
		return
	Catalog.clear(_grid)
	var rows: Array[Dictionary] = []
	for i: int in range(GameState.custom_blueprints.size() - 1, -1, -1):
		var bp: Dictionary = GameState.custom_blueprints[i]
		if bp.get("pieces") is Array and _matches(bp, true):
			rows.append({"bp": bp, "index": i})
	for bp: Dictionary in Registry.STARTER_BLUEPRINTS:
		if _matches(bp, false):
			rows.append({"bp": bp, "index": -1})
	var count: int = _grid.columns
	var pages: int = maxi(1, ceili(float(rows.size()) / count))
	_page = clampi(_page, 0, pages - 1)
	_back.disabled = _page == 0
	_more.disabled = _page + 1 == pages
	_heading.text = "%d PLANS    /    PAGE %d OF %d" % [rows.size(), _page + 1, pages]
	for i: int in range(_page * count, mini((_page + 1) * count, rows.size())):
		_card(rows[i].bp, int(rows[i].index))
	if rows.is_empty():
		var empty: Label = Catalog.label("No matching plans. Try another filter.", 14, MUTED)
		empty.custom_minimum_size.x = 205
		_grid.add_child(empty)


func _card(source: Dictionary, index: int) -> void:
	var custom: bool = index >= 0
	var id: String = str(source.get("id", "custom_%d" % index))
	var bp: Dictionary = _views.get(id, source)
	var vehicle: bool = bool(bp.get("is_vehicle", false))
	var ink: Color = PURPLE if custom else (GOLD if vehicle else CYAN)
	var card: PanelContainer = UiTheme.make_card(ink, UiTheme.BG_CARD, 13, 12)
	_grid.add_child(card)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	if custom and _renaming_id == id:
		var row: HFlowContainer = Catalog.flow(box)
		var edit: LineEdit = _field("Blueprint name")
		edit.max_length = 48
		edit.text = str(bp.get("name", ""))
		row.add_child(edit)
		edit.text_submitted.connect(func(_text: String) -> void: _rename(index, edit.text))
		row.add_child(Catalog.button("Save", func() -> void: _rename(index, edit.text), GREEN))
		row.add_child(Catalog.button("Cancel", _reset_actions))
		edit.grab_focus.call_deferred()
	else:
		var header: HBoxContainer = HBoxContainer.new()
		box.add_child(header)
		var title: Label = Catalog.label(str(bp.get("name", "Blueprint")), 18, UiTheme.TEXT_PRIMARY, true)
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		header.add_child(title)
		var favorite: bool = _favorite(source, custom)
		header.add_child(Catalog.button("Favorited" if favorite else "Favorite", _toggle_favorite.bind(source, index), GOLD, favorite))
	var meta: Dictionary = BlueprintEngine.compute_blueprint_meta(bp)
	var tags: HFlowContainer = Catalog.flow(box)
	tags.add_child(UiTheme.make_badge("VEHICLE" if vehicle else "STRUCTURE", ink, 11))
	tags.add_child(UiTheme.make_badge("CUSTOM" if custom else "STARTER", MUTED, 11))
	if _views.has(id):
		tags.add_child(UiTheme.make_badge("MODIFIED", GOLD, 11))
	_summary_contents(box, bp, meta, ink, 106)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(spacer)
	var primary: HFlowContainer = Catalog.flow(box)
	var action: String = ("Deploy" if GameState.in_raid else "Test drive") if vehicle else "Stamp"
	var blocked: bool = false
	if GameState.in_raid and not vehicle:
		for piece: Dictionary in bp.pieces:
			if Catalog.restricted(str(piece.type)):
				blocked = true
	var stamp: Button = Catalog.button("Citadel only" if blocked else action, func() -> void: stamp_blueprint_requested.emit(bp.duplicate(true)), ink, true)
	stamp.disabled = blocked or (vehicle and GameState.in_raid and not GameState.has_materials(BlueprintEngine.action_cost(bp)))
	stamp.size_flags_horizontal = SIZE_EXPAND_FILL
	primary.add_child(stamp)
	if not vehicle:
		primary.add_child(Catalog.button("Pin list", _pin.bind(bp), GREEN))
		primary.add_child(Catalog.button("Edit copy", _edit.bind(bp, true), ink))
	primary.add_child(Catalog.button("Code", _export.bind(bp), CYAN))
	var actions: HFlowContainer = Catalog.flow(box)
	if not vehicle:
		actions.add_child(Catalog.button("Rotate 90°", _transform_card.bind(bp, id, false)))
		actions.add_child(Catalog.button("Mirror", _transform_card.bind(bp, id, true)))
		if _views.has(id):
			actions.add_child(Catalog.button("Reset", func() -> void:
				_views.erase(id)
				refresh_ui()))
	if custom:
		if _deleting_id == id:
			actions.add_child(Catalog.button("Confirm delete", _delete.bind(index), RED, true))
			actions.add_child(Catalog.button("Keep", _reset_actions))
		else:
			actions.add_child(Catalog.button("Rename", func() -> void:
				_renaming_id = id
				refresh_ui(), GOLD))
			actions.add_child(Catalog.button("Delete", func() -> void:
				_deleting_id = id
				refresh_ui(), RED))


func _summary_contents(parent: Control, bp: Dictionary, meta: Dictionary, ink: Color, height: int) -> void:
	var draft: Catalog.Draft = Catalog.Draft.new(bp.pieces, ink, height, true)
	draft.mark_anchor = parent == _summary and _anchor >= 0
	parent.add_child(draft)
	var generated: float = 0.0
	var demand: float = 0.0
	for piece: Dictionary in bp.pieces:
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(piece.type), {})
		if bool(piece.get("enabled", true)):
			generated += float(spec.get("power_gen", 0))
			demand += float(spec.get("power_draw", 0))
	var footprint: String = "%d pieces   /   %s × %s m" % [int(meta.piece_count), meta.footprint_w, meta.footprint_d]
	parent.add_child(Catalog.label(footprint, 15, UiTheme.TEXT_PRIMARY, true))
	var energy: String = "%.0f W generation    /    %.0f W demand" % [generated, demand]
	parent.add_child(Catalog.label(energy, 13, GOLD if demand > generated else GREEN, true))
	parent.add_child(Catalog.label("MATERIALS    /    Available  :  Needed", 12, MUTED, true))
	Catalog.materials(parent, BlueprintEngine.action_cost(bp))


func _transform_card(bp: Dictionary, id: String, mirror: bool) -> void:
	_views[id] = _transform(bp, mirror)
	refresh_ui()


func _transform(bp: Dictionary, mirror: bool) -> Dictionary:
	var transformed: Dictionary = bp.duplicate(true)
	for entry: Dictionary in transformed.pieces:
		var p: Vector3 = Catalog.point(entry)
		var rot: int = int(entry.get("rot", 0))
		if mirror:
			p.x = -p.x
			rot = -rot
			# Local right triangle omits the (+X, -Z) corner.
			if str(entry.type) == "triangle_foundation":
				rot += 90
		else:
			p = Vector3(p.z, p.y, -p.x)
			rot += 90
		entry.offset = [p.x, p.y, p.z]
		entry.rot = posmod(rot, 360)
	return transformed


func _pin(bp: Dictionary) -> void:
	var error: String = GameState.pin_construction(bp.duplicate(true))
	_message(error if not error.is_empty() else "Pinned materials for %s." % bp.name, RED if not error.is_empty() else GREEN)


func _export(bp: Dictionary) -> void:
	_share_box.text = BlueprintEngine.encode_share_code(bp)
	_share_box.grab_focus()
	_share_box.select_all()
	_message("Share code selected. Copy it to send this plan.", CYAN)


func _import() -> void:
	var imported: Dictionary = BlueprintEngine.decode_share_code(_share_box.text.strip_edges())
	if imported.is_empty():
		_message("Invalid share code. Paste a complete RB-BP1 code.", RED)
		return
	if _append(imported, "Imported"):
		_share_box.clear()


func _favorite(bp: Dictionary, custom: bool) -> bool:
	return bool(bp.get("favorite", false)) if custom else str(bp.id) in GameState.estate.get("blueprint_favorites", [])


func _toggle_favorite(bp: Dictionary, index: int) -> void:
	if index >= 0:
		var before: Array[Dictionary] = GameState.custom_blueprints.duplicate(true)
		GameState.custom_blueprints[index].favorite = not _favorite(bp, true)
		_commit(before)
	else:
		var previous: Dictionary = GameState.estate.duplicate(true)
		var favorites: Array = GameState.estate.get("blueprint_favorites", [])
		if str(bp.id) in favorites:
			favorites.erase(str(bp.id))
		else:
			favorites.append(str(bp.id))
		GameState.estate.blueprint_favorites = favorites
		if not GameState.save_estate_preferences(previous):
			_message("Could not save favorites. Please try again.", RED)
	refresh_ui()


func _commit(previous: Array[Dictionary]) -> bool:
	if SaveManager.save_game():
		return true
	GameState.custom_blueprints = previous
	_message("Save failed. Your library is unchanged.", RED)
	return false


func _append(bp: Dictionary, verb: String) -> bool:
	var previous: Array[Dictionary] = GameState.custom_blueprints.duplicate(true)
	var copy: Dictionary = bp.duplicate(true)
	copy.id = "custom_%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	copy.favorite = false
	GameState.custom_blueprints.append(copy)
	if not _commit(previous):
		refresh_ui()
		return false
	_search.clear()
	_filter.select(0)
	_page = 0
	_close_editor()
	_message("%s %s." % [verb, str(copy.get("name", "blueprint"))])
	return true


func _rename(index: int, new_name: String) -> void:
	var clean: String = new_name.strip_edges()
	if clean.is_empty():
		_message("Enter a name first.", GOLD)
		return
	var previous: Array[Dictionary] = GameState.custom_blueprints.duplicate(true)
	GameState.custom_blueprints[index].name = clean
	if _commit(previous):
		if _views.has(_renaming_id):
			_views[_renaming_id].name = clean
		_message("Renamed blueprint to %s." % clean)
	_reset_actions()


func _delete(index: int) -> void:
	var previous: Array[Dictionary] = GameState.custom_blueprints.duplicate(true)
	GameState.custom_blueprints.remove_at(index)
	if _commit(previous):
		_views.erase(_deleting_id)
		AudioManager.play_sfx("build_dismantle")
		_message("Blueprint deleted.", GOLD)
	_reset_actions()


func _reset_actions() -> void:
	_deleting_id = ""
	_renaming_id = ""
	refresh_ui()


func _capture(mode: String) -> void:
	if not is_instance_valid(_world):
		return
	var captured: Dictionary = _world.construction.capture(mode)
	if captured.is_empty() or (captured.get("pieces", []) as Array).is_empty():
		_message("No pieces found. Aim at a nearby build or try an area capture.", GOLD)
		return
	_edit(captured, false)


func _close_editor() -> void:
	_draft = {}
	_excluded.clear()
	_anchor = -1
	_include_buttons.clear()
	_anchor_buttons.clear()
	Catalog.clear(_editor)
	_editor.hide()
	_library.show()
	_reset_actions()
	_message("")


func _edit(bp: Dictionary, as_copy: bool) -> void:
	_library.hide()
	_editor.show()
	_message("")
	_draft = bp.duplicate(true)
	var editor_box: VBoxContainer = VBoxContainer.new()
	editor_box.size_flags_horizontal = SIZE_EXPAND_FILL
	editor_box.add_theme_constant_override("separation", 8)
	_editor.add_child(editor_box)
	editor_box.add_child(UiTheme.make_section_header("Edit copy" if as_copy else "New capture"))
	_name_edit = _field("Blueprint name")
	_name_edit.max_length = 48
	_name_edit.text = str(bp.get("name", "My blueprint")) + (" copy" if as_copy else "")
	editor_box.add_child(_name_edit)
	editor_box.add_child(Catalog.label("Exclude pieces or select a piece as the horizontal pivot. The lowest included piece sets ground height.", 14, MUTED))
	var scroller: ScrollContainer = ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.custom_minimum_size.y = clampf(size.y - 365, 185, 440)
	editor_box.add_child(scroller)
	_piece_list = VBoxContainer.new()
	_piece_list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroller.add_child(_piece_list)
	for i: int in range(_draft.pieces.size()):
		var piece: Dictionary = _draft.pieces[i]
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(piece.type), {})
		var row: HBoxContainer = HBoxContainer.new()
		_piece_list.add_child(row)
		var item: Label = Catalog.label("%02d   %s" % [i + 1, str(spec.get("name", piece.type))], 14, UiTheme.TEXT_PRIMARY, true)
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(item)
		var include: Button = Catalog.button("Exclude", _toggle_piece.bind(i), MUTED)
		_include_buttons.append(include)
		row.add_child(include)
		var anchor: Button = Catalog.button("Set anchor", _choose_anchor.bind(i), GOLD)
		_anchor_buttons.append(anchor)
		row.add_child(anchor)
	var edit_tools: HFlowContainer = Catalog.flow(editor_box)
	edit_tools.add_child(Catalog.button("Rotate 90°", _transform_draft.bind(false)))
	edit_tools.add_child(Catalog.button("Mirror", _transform_draft.bind(true)))
	edit_tools.add_child(Catalog.button("Cancel", _close_editor, RED))
	_save = Catalog.button("Save blueprint", _save_draft, GREEN, true)
	edit_tools.add_child(_save)
	var preview: PanelContainer = UiTheme.make_card(CYAN)
	preview.size_flags_vertical = SIZE_SHRINK_BEGIN
	_editor.add_child(preview)
	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	preview.add_child(_summary)
	_preview()


func _toggle_piece(index: int) -> void:
	if _excluded.has(index):
		_excluded.erase(index)
	else:
		_excluded[index] = true
		if _anchor == index:
			_anchor = -1
	_preview()


func _choose_anchor(index: int) -> void:
	_anchor = -1 if index == _anchor else index
	_preview()


func _transform_draft(mirror: bool) -> void:
	_draft = _transform(_draft, mirror)
	_preview()


func _selection() -> Dictionary:
	var source: Array = _draft.pieces
	var result: Dictionary = {"name": _name_edit.text.strip_edges(), "category": "Custom", "pieces": []}
	var pivot: Vector3 = Catalog.point(source[_anchor]) if _anchor >= 0 else Vector3.ZERO
	pivot.y = INF
	var remap: Dictionary = {}
	for i: int in range(source.size()):
		if not _excluded.has(i):
			remap[i] = remap.size()
			pivot.y = minf(pivot.y, Catalog.point(source[i]).y)
	for i: int in remap:
		var entry: Dictionary = source[i].duplicate(true)
		var point: Vector3 = Catalog.point(entry) - pivot
		entry.offset = [snappedf(point.x, 0.001), snappedf(point.y, 0.001), snappedf(point.z, 0.001)]
		var wire: int = int(entry.get("wire_index", -1))
		if wire >= 0:
			# Never accidentally connect to another endpoint after exclusion.
			entry.wire_index = int(remap.get(wire, -2))
		result.pieces.append(entry)
	return result


func _preview() -> void:
	for i: int in range(_draft.pieces.size()):
		var excluded: bool = _excluded.has(i)
		var include: Button = _include_buttons[i]
		var anchor: Button = _anchor_buttons[i]
		include.text = "Include" if excluded else "Exclude"
		include.modulate = GREEN if excluded else Color.WHITE
		anchor.disabled = excluded
		anchor.text = "Anchor" if _anchor == i else "Set anchor"
		anchor.modulate = GOLD if _anchor == i else Color.WHITE
		var item: Label = _piece_list.get_child(i).get_child(0) as Label
		item.modulate.a = 0.45 if excluded else 1.0
		var piece: Dictionary = _draft.pieces[i]
		var spec: Dictionary = Registry.BUILD_PIECES.get(str(piece.type), {})
		var pos: Vector3 = Catalog.point(piece)
		item.text = "%02d   %s\n%.1f, %.1f, %.1f m" % [i + 1, str(spec.get("name", piece.type)), pos.x, pos.y, pos.z]
	var plan: Dictionary = _selection()
	Catalog.clear(_summary)
	_summary.add_child(UiTheme.make_section_header("Selection preview"))
	_save.disabled = plan.pieces.is_empty() or plan.pieces.size() > 128
	if _save.disabled:
		_summary.add_child(Catalog.label("Include between 1 and 128 pieces.", 14, GOLD))
		return
	_summary_contents(_summary, plan, BlueprintEngine.compute_blueprint_meta(plan), CYAN, 205)
	_summary.add_child(Catalog.label("Anchor: original center" if _anchor < 0 else "Anchor: piece %02d" % (_anchor + 1), 14, GOLD, true))


func _save_draft() -> void:
	var plan: Dictionary = _selection()
	if plan.name.is_empty():
		_message("Enter a name for this blueprint.", GOLD)
		_name_edit.grab_focus()
		return
	if _append(plan, "Saved"):
		AudioManager.play_sfx("blueprint_capture")
