extends Control
## Construction catalogue and shared drafting controls for the blueprint library.

signal close_requested()
signal open_other_modal(modal_id: String)

const CYAN: Color = UiTheme.BORDER_CYAN
const GOLD: Color = UiTheme.ACCENT_AMBER
const MUTED: Color = UiTheme.TEXT_SECONDARY
const GREEN: Color = UiTheme.ACCENT_GREEN
const RED: Color = UiTheme.ACCENT_RED

static func adapt(root: Control) -> Vector2:
	# Compensate for the stretched 1280px canvas on phones.
	var ratio:=root.get_viewport().get_final_transform().get_scale().x
	var factor:=clampf(1.0/maxf(0.1,ratio),1.0,2.7)
	if root.size.x>root.size.y: factor=minf(factor,1.5)
	var frame:=root.get_node("ModalMargin") as MarginContainer
	frame.scale=Vector2.ONE*factor
	frame.offset_right=root.size.x/factor-root.size.x
	frame.offset_bottom=root.size.y/factor-root.size.y
	var dims:=root.size/factor
	if dims.x<800:
		for side in ["top","left","bottom","right"]: frame.add_theme_constant_override("margin_"+side,8)
	return dims

var _world: Node3D
var _body: VBoxContainer
var _filter: LineEdit
var _category: String = "All"
var _selected: String = "foundation"
var _finish: String = "Timber"
var _available_only: bool = false
var _page: int = 0
var _reveal_selection: bool = false
var _layout: BoxContainer
var _grid: GridContainer
var _detail: VBoxContainer
var _tabs: HFlowContainer
var _heading: Label
var _message: Label
var _back: Button
var _more: Button
var _slots: GridContainer


static func label(text: String, font_size: int = 14, color: Color = UiTheme.TEXT_PRIMARY, bold: bool = false) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	if bold:
		result.add_theme_font_override("font", UiTheme.get_bold_font())
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func button(text: String, action: Callable, color: Color = MUTED, active: bool = false) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.custom_minimum_size.y = 44 if UiTheme.is_touch() else 34
	result.add_theme_font_size_override("font_size", 13)
	UiTheme.style_button_accent(result, color, active)
	result.focus_mode = Control.FOCUS_ALL
	result.pressed.connect(action)
	return result


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func flow(parent: Control) -> HFlowContainer:
	var items: HFlowContainer = HFlowContainer.new()
	items.add_theme_constant_override("h_separation", 6)
	items.add_theme_constant_override("v_separation", 6)
	parent.add_child(items)
	return items


static func materials(parent: Control, bill: Dictionary) -> void:
	var badges: HFlowContainer = flow(parent)
	for item: String in bill:
		var have: int = GameState.get_total_item_count(item)
		var need: int = int(bill[item])
		var badge: PanelContainer = UiTheme.make_badge("%s  %d / %d" % [item, have, need], GREEN if have >= need else RED, 12)
		badge.tooltip_text = "Available / needed"
		badges.add_child(badge)


static func restricted(piece: String) -> bool:
	var spec: Dictionary = Registry.BUILD_PIECES.get(piece, {})
	return spec.get("cat") in ["Storage", "Decor"] and piece not in ["loot_crate_storage", "wall_light", "ceiling_light"]


static func point(entry: Dictionary) -> Vector3:
	return Draft.offset_of(entry)


# Project piece volumes into a common axonometric view. No 3D viewport or render
# textures are allocated; the same draft works for a single tile or an entire base.
class Draft extends Control:
	var _faces: Array[Dictionary] = []
	var _bounds: Rect2
	var _ink: Color
	var _large: bool
	var mark_anchor: bool = false

	static func offset_of(entry: Dictionary) -> Vector3:
		var offset: Variant = entry.get("offset", Vector3.ZERO)
		if offset is Array and offset.size() >= 3:
			return Vector3(float(offset[0]), float(offset[1]), float(offset[2]))
		return offset if offset is Vector3 else Vector3.ZERO

	func _init(pieces: Array, ink: Color, height: int, large: bool) -> void:
		_large = large
		_ink = ink
		custom_minimum_size = Vector2(0 if large else height, height)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		for entry: Dictionary in pieces:
			var key: String = str(entry.get("type", ""))
			var spec: Dictionary = Registry.BUILD_PIECES.get(key, {})
			var tint: Color = ink
			if spec.has("power_gen"):
				tint = UiTheme.ACCENT_GREEN
			elif spec.has("power_draw"):
				tint = UiTheme.ACCENT_AMBER
			var pose: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(float(entry.get("rot", 0)))), offset_of(entry))
			_shape(key, pose, spec.get("size", Vector3.ONE), tint)
		_faces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.depth < b.depth)

	func _project(v: Vector3) -> Vector2:
		return Vector2(v.x * 0.86 - v.z * 0.62, 0.32 * v.x + 0.44 * v.z - v.y)

	func _shape(key: String, pose: Transform3D, dims: Vector3, tint: Color) -> void:
		var x: float = dims.x
		var y: float = dims.y
		var z: float = dims.z
		match key:
			"doorway", "window":
				for side: float in [-1.0, 1.0]:
					_volume(pose.translated_local(Vector3(x * 0.43 * side, 0, 0)), Vector3(x * 0.14, y, z), tint)
				_volume(pose.translated_local(Vector3(0, y * 0.85, 0)), Vector3(x, y * 0.15, z), tint)
				if key == "window":
					_volume(pose, Vector3(x, y * 0.36, z), tint)
			"stairs", "steps":
				for i: int in range(5):
					_volume(pose.translated_local(Vector3(0, 0, z * (i - 2) / 5.0)), Vector3(x, y * (5 - i) / 5.0, z / 5.0), tint)
			"ladder", "shelf", "trophy_shelf", "weapon_rack":
				for side: float in [-1.0, 1.0]:
					_volume(pose.translated_local(Vector3(x * 0.45 * side, 0, 0)), Vector3(x * 0.1, y, z), tint)
				for i: int in range(5):
					_volume(pose.translated_local(Vector3(0, y * (0.05 + i * 0.21), 0)), Vector3(x, y * 0.05, z), tint)
			"solar_panel":
				_volume(pose, Vector3(x * 0.22, y * 0.8, z * 0.2), tint)
				for i: int in range(3):
					var panel: Transform3D = pose.translated_local(Vector3(x * (i - 1) / 3.0, y * 0.72, 0))
					_volume(panel.rotated_local(Vector3.RIGHT, 0.36), Vector3(x * 0.31, y * 0.09, z), tint)
			"turret", "cryo_turret", "vehicle_turret":
				_volume(pose, Vector3(x, y * 0.15, z), tint)
				_volume(pose, Vector3(x * 0.3, y * 0.8, z * 0.3), tint)
				_volume(pose.translated_local(Vector3(0, y * 0.64, 0)), Vector3(x * 0.72, y * 0.36, z * 0.54), tint)
				_volume(pose.translated_local(Vector3(0, y * 0.76, z * 0.55)), Vector3(x * 0.2, y * 0.16, z * 0.74), tint)
			"blast_furnace", "rift_generator", "battery_bank", "emergency_reserve", "shield_gen":
				_volume(pose, Vector3(x, y * 0.21, z), tint)
				_volume(pose.translated_local(Vector3(0, y * 0.21, 0)), Vector3(x * 0.76, y * 0.58, z * 0.76), tint.lightened(0.28))
				_volume(pose.translated_local(Vector3(0, y * 0.79, 0)), Vector3(x, y * 0.21, z), tint)
			"desk", "workbench", "bench", "chair", "railing", "fence":
				for side: float in [-1.0, 1.0]:
					_volume(pose.translated_local(Vector3(x * 0.4 * side, 0, 0)), Vector3(x * 0.12, y * 0.8, z), tint)
				_volume(pose.translated_local(Vector3(0, y * 0.8, 0)), Vector3(x, y * 0.2, z), tint)
			_:
				_volume(pose, dims, tint, key)

	func _volume(pose: Transform3D, dims: Vector3, tint: Color, key: String = "") -> void:
		var base: Array[Vector3] = []
		var cap: Array[Vector3] = []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
			if key == "triangle_foundation" and corner == Vector2(1, -1):
				continue
			var p: Vector3 = Vector3(corner.x * dims.x * 0.5, 0, corner.y * dims.z * 0.5)
			base.append(pose * p)
			var low_edge: bool = key in ["ramp", "sloped_roof", "roof_corner"] and corner.y > 0
			cap.append(pose * (p + Vector3.UP * (0.15 if low_edge else dims.y)))
		for i: int in range(base.size()):
			var j: int = (i + 1) % base.size()
			var normal: Vector3 = (base[j] - base[i]).cross(Vector3.UP).normalized()
			if normal.dot(Vector3(0.62, 0, 0.86)) > 0:
				_face([base[i], base[j], cap[j], cap[i]], tint, 0.79 if normal.x > 0.4 else 0.62)
		_face(cap, tint, 0.39)

	func _face(vertices: Array[Vector3], tint: Color, shade: float) -> void:
		var polygon: PackedVector2Array = PackedVector2Array()
		var depth: float = 0.0
		for v: Vector3 in vertices:
			var p: Vector2 = _project(v)
			_bounds = Rect2(p, Vector2.ZERO) if _faces.is_empty() and polygon.is_empty() else _bounds.expand(p)
			polygon.append(p)
			depth += v.dot(Vector3(0.62, 0.58, 0.86))
		_faces.append({"polygon": polygon, "tint": tint, "shade": shade, "depth": depth / vertices.size()})

	func _draw() -> void:
		if size.x < 8 or size.y < 8:
			return
		if _large:
			draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BG_DEEP)
			for x: int in range(0, int(size.x), 18):
				draw_line(Vector2(x, 0), Vector2(x, size.y), Color(_ink, 0.09))
			for y: int in range(0, int(size.y), 18):
				draw_line(Vector2(0, y), Vector2(size.x, y), Color(_ink, 0.09))
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				var edge: Vector2 = corner * (size - Vector2.ONE * 8) + Vector2.ONE * 4
				for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
					draw_line(edge, edge + axis * (Vector2.ONE - corner * 2) * 9, Color(_ink, 0.68), 1.5)
		var margin: float = 22.0 if _large else 6.0
		var zoom: float = minf((size.x - margin) / maxf(0.01, _bounds.size.x), (size.y - margin) / maxf(0.01, _bounds.size.y))
		for face: Dictionary in _faces:
			var points: PackedVector2Array = PackedVector2Array()
			for p: Vector2 in face.polygon:
				points.append(size * 0.5 + (p - _bounds.get_center()) * zoom)
			var tint: Color = face.tint
			draw_colored_polygon(points, tint.darkened(float(face.shade)))
			points.append(points[0])
			draw_polyline(points, Color(tint.lightened(0.23), 0.93), 1.15 if _large else 0.95, true)
		if mark_anchor:
			var origin: Vector2 = size * 0.5 - _bounds.get_center() * zoom
			draw_circle(origin, 8, UiTheme.BG_DEEP)
			draw_circle(origin, 6, UiTheme.ACCENT_AMBER, false, 1.6, true)
			draw_circle(origin, 2, UiTheme.ACCENT_AMBER)


func _ready() -> void:
	_body = UiTheme.build_modal_shell(self, "CONSTRUCTION CATALOGUE", func() -> void: close_requested.emit(),
		"Select a piece to see its cost. Use 1–6 to switch slots while building.")
	resized.connect(_resize)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	_category = "All"
	_page = 0
	_available_only = false
	var player: Variant = _world.get("player")
	if is_instance_valid(player):
		_selected = str(player.selected_build_piece)
		_finish = str(player.build_theme)
	if not Registry.BUILD_PIECES.has(_selected) or _section(_selected) == "Vehicle":
		_selected = "foundation"
	clear(_body)
	var tools: HFlowContainer = flow(_body)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Search pieces or materials"
	_filter.custom_minimum_size = Vector2(220, 44 if UiTheme.is_touch() else 34)
	_filter.clear_button_enabled = true
	_filter.size_flags_horizontal = SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_query: String) -> void: _restart())
	tools.add_child(_filter)
	var available: Button = button("Affordable only", func() -> void:
		_available_only = not _available_only
		_restart(), GREEN)
	available.toggle_mode = true
	tools.add_child(available)
	tools.add_child(button("Blueprints [P]", func() -> void: open_other_modal.emit("blueprint_library"), UiTheme.ACCENT_PURPLE))
	tools.add_child(button("Map [M]", func() -> void: open_other_modal.emit("tactical_map"), UiTheme.ACCENT_TEAL))
	tools.add_child(button("Move", _move, CYAN))
	tools.add_child(button("Manage", _manage, GOLD))
	tools.add_child(button("Garage",func() -> void: open_other_modal.emit("contraption_garage"),UiTheme.ACCENT_PURPLE))
	for key: String in ["Off", "Power", "Stability"]:
		var layer: Button = button("Overlay off" if key == "Off" else key, _set_overlay.bind(key), CYAN, _world.construction.overlay == key)
		layer.set_meta("overlay", key)
		tools.add_child(layer)
	_tabs = flow(_body)
	_layout = BoxContainer.new()
	_layout.add_theme_constant_override("separation", 14)
	_body.add_child(_layout)
	var gallery: VBoxContainer = VBoxContainer.new()
	gallery.size_flags_horizontal = SIZE_EXPAND_FILL
	gallery.add_theme_constant_override("separation", 8)
	_layout.add_child(gallery)
	var pager: HBoxContainer = HBoxContainer.new()
	gallery.add_child(pager)
	_heading = label("", 13, CYAN, true)
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pager.add_child(_heading)
	_back = button("Previous", _turn.bind(-1))
	_more = button("Next", _turn.bind(1))
	pager.add_child(_back)
	pager.add_child(_more)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	gallery.add_child(_grid)
	var detail: PanelContainer = UiTheme.make_card(CYAN, UiTheme.BG_CARD_ALT, 14, 12)
	detail.size_flags_vertical = SIZE_SHRINK_BEGIN
	_layout.add_child(detail)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	detail.add_child(_detail)
	_message = label("", 14, GOLD, true)
	_message.hide()
	_body.add_child(_message)
	_body.add_child(label("QUICK SLOTS    /    Choose a slot to assign the selected piece", 13, MUTED, true))
	_slots = GridContainer.new()
	_slots.add_theme_constant_override("h_separation", 6)
	_body.add_child(_slots)
	(_body.get_parent() as ScrollContainer).scroll_vertical = 0
	_resize()


func _resize() -> void:
	if not is_instance_valid(_grid) or not is_instance_valid(_world):
		return
	var extent:=adapt(self)
	var compact: bool = extent.x < 880
	_layout.vertical = compact
	var detail: PanelContainer = _detail.get_parent() as PanelContainer
	detail.custom_minimum_size.x = 0 if compact else 336
	detail.size_flags_horizontal = SIZE_EXPAND_FILL if compact else SIZE_FILL
	_grid.columns = clampi(floori((extent.x - (60 if compact else 456)) / 196.0), 1, 5)
	_slots.columns = 6 if extent.x >= 960 else (3 if extent.x >= 520 else 2)
	_reveal_selection = true
	refresh_ui()


func _restart() -> void:
	_page = 0
	refresh_ui()


func _turn(direction: int) -> void:
	_page += direction
	refresh_ui()


func _select_category(category: String) -> void:
	_category = category
	_restart()


func _cost(key: String) -> Dictionary:
	if key == "turret" and GameState.get_total_item_count("Tactical Turret Kit") > 0:
		return {"Tactical Turret Kit": 1}
	return BuildingEngine.bill(key, _finish)


func _section(key: String) -> String:
	if key in ["solar_panel", "rift_generator", "power_relay"]:
		return "Power"
	if key == "loot_crate_storage":
		return "Storage"
	return str(Registry.BUILD_PIECES[key].cat)


func refresh_ui() -> void:
	if not is_instance_valid(_grid):
		return
	var favorites: Array = GameState.estate.favorites
	var items: Array[String] = []
	var sections: Array[String] = ["All", "Favorites"]
	var query: String = _filter.text.strip_edges().to_lower()
	for key: String in Registry.BUILD_PIECES:
		var spec: Dictionary = Registry.BUILD_PIECES[key]
		var section: String = _section(key)
		if section == "Vehicle":
			continue
		if section not in sections:
			sections.append(section)
		if _category == "Favorites" and key not in favorites:
			continue
		if _category not in ["All", "Favorites", section]:
			continue
		var cost: Dictionary = _cost(key)
		if _available_only and (not GameState.has_materials(cost) or (GameState.in_raid and restricted(key))):
			continue
		var search: String = "%s %s %s %s" % [spec.name, key, section, UiTheme.format_mats(cost)]
		if query.is_empty() or search.to_lower().contains(query):
			items.append(key)
	clear(_tabs)
	for section: String in sections:
		var color: Color = GOLD if section == "Favorites" else CYAN
		_tabs.add_child(button(section, _select_category.bind(section), color if section == _category else MUTED, section == _category))
	var limit: int = _grid.columns * (3 if UiTheme.is_touch() or size.y < 660 else 4)
	var pages: int = maxi(1, ceili(float(items.size()) / limit))
	if _reveal_selection and _selected in items:
		_page = floori(float(items.find(_selected)) / limit)
	_reveal_selection = false
	_page = clampi(_page, 0, pages - 1)
	_back.disabled = _page == 0
	_more.disabled = _page + 1 == pages
	_heading.text = "%d PIECES    /    PAGE %d OF %d" % [items.size(), _page + 1, pages]
	clear(_grid)
	if not items.is_empty() and floori(float(items.find(_selected)) / limit) != _page:
		_selected = items[_page * limit]
	for i: int in range(_page * limit, mini(items.size(), (_page + 1) * limit)):
		_tile(items[i], items[i] in favorites)
	(_detail.get_parent() as Control).visible = not items.is_empty()
	if items.is_empty():
		var empty: Label = label("No matches. Check the filters or add a favorite.", 14, MUTED)
		empty.custom_minimum_size.x = 185
		_grid.add_child(empty)
	else:
		_show_detail()
	_show_slots()
	for slot: Button in _slots.get_children():
		slot.disabled = items.is_empty()


func _tile(key: String, favorite: bool) -> void:
	var spec: Dictionary = Registry.BUILD_PIECES[key]
	var active: bool = key == _selected
	var ink: Color = CYAN if active else Color("83a9c9")
	var cost: Dictionary = _cost(key)
	var tile: Button = button("", _select.bind(key), ink, active)
	tile.name = key
	tile.tooltip_text = "%s  •  %s" % [spec.name, UiTheme.format_mats(cost)]
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.custom_minimum_size.y = 76 if not UiTheme.is_touch() else 84
	_grid.add_child(tile)
	var content: HBoxContainer = HBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 8)
	tile.add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_left = 8
	content.offset_right = -8
	content.add_child(Draft.new([{"type": key}], ink, 46, false))
	var data: VBoxContainer = VBoxContainer.new()
	data.mouse_filter = MOUSE_FILTER_IGNORE
	data.size_flags_horizontal = SIZE_EXPAND_FILL
	data.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(data)
	data.add_child(label(str(spec.name), 14, UiTheme.TEXT_PRIMARY, true))
	var ready: bool = GameState.has_materials(cost)
	var state: String = "Ready" if ready else "Missing supplies"
	var tone: Color = GREEN if ready else GOLD
	if GameState.in_raid and restricted(key):
		state = "Citadel only"
		tone = MUTED
	if favorite:
		state = "Fav  /  " + state
	data.add_child(label(state, 12, tone))


func _select(key: String) -> void:
	_selected = key
	refresh_ui()
	if _layout.vertical:
		(_body.get_parent() as ScrollContainer).ensure_control_visible.call_deferred(_detail.get_parent() as Control)


func _show_detail() -> void:
	clear(_detail)
	var spec: Dictionary = Registry.BUILD_PIECES[_selected]
	var themed: bool = spec.cat in ["Structure", "Access"]
	var finish: Dictionary = Registry.get_build_theme(_finish if themed else "Timber")
	var ink: Color = Color(str(finish.color)).lightened(0.32) if themed else CYAN
	var header: HBoxContainer = HBoxContainer.new()
	_detail.add_child(header)
	header.add_child(label(str(spec.name), 19, UiTheme.TEXT_PRIMARY, true))
	var favorite: bool = _selected in GameState.estate.favorites
	header.add_child(button("Favorited" if favorite else "Favorite", _favorite, GOLD, favorite))
	_detail.add_child(Draft.new([{"type": _selected}], ink, 108, true))
	var dims: Vector3 = spec.size
	var hp: float = float(spec.hp) * float(finish.hp_mult)
	var stats: String = "%s  /  %s × %s × %s m  /  %.0f HP" % [_section(_selected), dims.x, dims.y, dims.z, hp]
	_detail.add_child(label(stats, 13, UiTheme.TEXT_PRIMARY, true))
	if themed:
		var swatches: HBoxContainer = HBoxContainer.new()
		_detail.add_child(swatches)
		var finish_list: OptionButton = OptionButton.new()
		finish_list.custom_minimum_size.y = 44 if UiTheme.is_touch() else 34
		finish_list.size_flags_horizontal = SIZE_EXPAND_FILL
		for entry: Dictionary in Registry.BUILD_THEMES:
			finish_list.add_item("T%d   %s" % [entry.tier, entry.id])
			if str(entry.id) == _finish:
				finish_list.select(finish_list.item_count - 1)
		finish_list.item_selected.connect(func(index: int) -> void:
			_finish = str(Registry.BUILD_THEMES[index].id)
			refresh_ui())
		swatches.add_child(finish_list)
		swatches.add_child(UiTheme.make_badge("%.0f%% RESIST" % (float(finish.resist) * 100), ink))
	var notes: Array[String] = []
	if restricted(_selected):
		notes.append("Citadel only")
	if spec.has("power_draw"):
		notes.append("Needs %d W" % int(spec.power_draw))
	if spec.has("power_gen"):
		notes.append("Generates %d W" % int(spec.power_gen))
	if spec.has("capacity"):
		notes.append("Capacity %d J  /  %d W limit" % [int(spec.capacity), int(spec.get("max_rate", 0))])
	if bool(spec.get("is_relay", false)):
		notes.append("Extends your power network")
	if _selected in ["manual_door", "blast_door"]:
		notes.append("Fits a doorway")
	if not notes.is_empty():
		_detail.add_child(label("   •   ".join(notes), 13, GOLD))
	var cost: Dictionary = _cost(_selected)
	_detail.add_child(label("MATERIALS    /    Available  :  Needed", 12, MUTED, true))
	materials(_detail, cost)
	var blocked: bool = GameState.in_raid and restricted(_selected)
	var action: String = "SELECT FOR BUILDING" if GameState.has_materials(cost) else "PREVIEW  /  MISSING SUPPLIES"
	var place: Button = button("CITADEL ONLY" if blocked else action, _place, CYAN, true)
	place.disabled = blocked
	_detail.add_child(place)


func _show_slots() -> void:
	clear(_slots)
	var slots: Array = GameState.estate.slots
	for i: int in range(slots.size()):
		var key: String = str(slots[i])
		var spec: Dictionary = Registry.BUILD_PIECES.get(key, {})
		var slot: Button = button("%d   %s" % [i + 1, str(spec.get("name", "Empty"))], _assign.bind(i), CYAN if key == _selected else MUTED, key == _selected)
		slot.size_flags_horizontal = SIZE_EXPAND_FILL
		slot.clip_text = true
		slot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		slot.tooltip_text = "Assign %s to slot %d" % [Registry.BUILD_PIECES[_selected].name, i + 1]
		_slots.add_child(slot)


func _assign(index: int) -> void:
	var previous: Dictionary = GameState.estate.duplicate(true)
	var slots: Array = GameState.estate.slots
	var old_slot: int = slots.find(_selected)
	if old_slot >= 0:
		slots[old_slot] = slots[index]
	slots[index] = _selected
	_save(previous)


func _favorite() -> void:
	var previous: Dictionary = GameState.estate.duplicate(true)
	var favorites: Array = GameState.estate.favorites
	if _selected in favorites:
		favorites.erase(_selected)
	else:
		favorites.append(_selected)
	_save(previous)


func _save(previous: Dictionary) -> void:
	_message.visible = not GameState.save_estate_preferences(previous)
	_message.text = "Could not save the change. Please try again."
	refresh_ui()


func _set_overlay(key: String) -> void:
	_world.construction.set_overlay(key)
	for control: Control in _filter.get_parent().get_children():
		if control is Button and control.has_meta("overlay"):
			UiTheme.style_button_accent(control, CYAN, control.get_meta("overlay") == key)
			control.focus_mode = FOCUS_ALL


func _manage() -> void:
	close_requested.emit()
	_world.construction.inspect()


func _move() -> void:
	_world.player.build_mode = true
	_world.player.build_tool = "move"
	close_requested.emit()


func _place() -> void:
	_world.player.selected_build_piece = _selected
	_world.player.build_theme = _finish
	_world.player.build_mode = true
	_world.player.build_tool = "place"
	close_requested.emit()
