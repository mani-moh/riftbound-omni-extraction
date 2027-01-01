class_name PackBoard
extends Control
## One canvas per container. Hit-testing, drag previews and placement share the same cell geometry.

var owner_ui: Control
var place := ""
var cols := 1
var cap := 1
var cell := 48
var rows: Array = []
var hovered := -1
var target := Rect2()
var valid := false
var equipment := false
var filter := ""
var category := "All"

func _ready() -> void:
	mouse_exited.connect(func() -> void:
		hovered = -1
		target = Rect2()
		queue_redraw())

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		target = Rect2()
		queue_redraw()

func rect_for(r: Dictionary) -> Rect2:
	if equipment: return r.rect
	return Rect2((int(r.pos) % cols)*cell, (int(r.pos) / cols)*cell, r.w*cell, r.h*cell).grow(-2)

func at(p: Vector2) -> int:
	if p.x < 0 or p.y < 0 or p.x >= cols*cell: return -1
	return int(p.y/cell)*cols + int(p.x/cell)

func hit(p: Vector2) -> int:
	for i in rows.size():
		if not equipment and rows[i].pos < 0: continue
		if rect_for(rows[i]).has_point(p): return i
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := hit(event.position)
		if hovered != i:
			hovered = i
			tooltip_text = PackGrid.label(rows[i].key) if i >= 0 and not rows[i].get("hidden",false) else ""
			queue_redraw()
	if not event is InputEventMouseButton or not event.pressed or event.button_index not in [1,2]: return
	var i := hit(event.position)
	if i >= 0 and not rows[i].get("hidden",false) and not str(rows[i].key).is_empty():
		owner_ui.select_stack(self, i, event.shift_pressed, event.button_index == 2)
	elif i < 0 and not equipment:
		owner_ui.click_empty(place, at(event.position))
	accept_event()

func _get_drag_data(p: Vector2) -> Variant:
	var i := hit(p)
	if i < 0 or rows[i].get("hidden",false) or str(rows[i].key).is_empty(): return null
	var r: Dictionary = rows[i]
	var preview := Label.new()
	preview.text = "  %s ×%d  " % [PackGrid.label(r.key),r.qty]
	preview.add_theme_stylebox_override("normal",UiTheme.make_panel_style(UiTheme.BG_CARD,UiTheme.BORDER_CYAN,1,3,7,5))
	set_drag_preview(preview)
	return {"place":place,"row":r,"index":i,"revision":owner_ui.revision}

func _can_drop_data(p: Vector2, data: Variant) -> bool:
	if not data is Dictionary or data.get("revision",-1) != owner_ui.revision: return false
	var pos := hit(p) if equipment else at(p)
	if pos < 0: return false
	var shape := PackGrid.footprint(data.row.key, owner_ui.rotated)
	target = rows[pos].rect if equipment else Rect2(pos % cols * cell, pos / cols * cell,shape.x*cell,shape.y*cell)
	valid = owner_ui.can_drop_stack(data,place,pos)
	queue_redraw()
	return valid

func _drop_data(p: Vector2, data: Variant) -> void:
	if _can_drop_data(p,data): owner_ui.drop_stack(data, place, hit(p) if equipment else at(p))

func _text(pos: Vector2, text: String, color: Color, px := 11, width := -1) -> void:
	draw_string(UiTheme.get_bold_font(),pos,text,HORIZONTAL_ALIGNMENT_LEFT,width,UiTheme.font_size(px),color)

func _draw() -> void:
	if not equipment:
		for i in cap:
			var area := Rect2(i % cols * cell, i / cols * cell, cell, cell).grow(-1)
			draw_rect(area,Color("101e31"))
			draw_rect(area,Color("21354b"),false,1)
			draw_line(area.position+Vector2(3,3),area.position+Vector2(7,3),Color("395269"))
	for i in rows.size():
		var r: Dictionary = rows[i]
		if not equipment and r.pos < 0: continue
		var rect := rect_for(r)
		var key: String = r.key
		var focus: bool = owner_ui.selection.get("place","") == place and owner_ui.selection.get("index",-1) == i
		var meta := LootEngine.get_item_meta(key)
		var tone := Registry.get_rarity_color(meta.get("rarity", Registry.get_item_rarity(key)))
		if key.ends_with(" rounds"): tone = UiTheme.ACCENT_AMBER
		if key.is_empty() or r.get("hidden",false): tone = UiTheme.TEXT_MUTED
		var edge := UiTheme.BORDER_CYAN if focus else (Color.WHITE if hovered == i else tone.darkened(0.52))
		draw_rect(rect,Color("0d1929").lerp(tone,0.19 if focus or hovered == i else 0.075))
		draw_rect(rect,edge,false,2 if focus else 1)
		if r.get("hidden",false):
			_text(rect.get_center()+Vector2(-4,5),"?",UiTheme.TEXT_SECONDARY,16)
			continue
		if equipment:
			_equipment(r,rect,tone)
			continue
		draw_rect(Rect2(rect.position+Vector2(2,2),Vector2(2,rect.size.y-4)),tone)
		var art := rect.grow(-5)
		art.size.y -= 9
		PackArt.item(self,key,art,r.get("rot",false))
		var name_s := PackGrid.label(key)
		var qty_s := str(r.qty) if r.qty > 1 else ""
		var short := name_s.replace(" rounds", "").replace("Field Medkit","Medkit").replace("Nano-Shield Cell","Shield").replace("Bandage Roll","Wrap").replace("Extraction Beacon Token","Token").replace("MK-I Quarry Micro-Drone","Quarry drone").replace("Vault Bypass Keycard","Keycard").replace("Holo Sight","Holo")
		while not short.is_empty() and UiTheme.get_bold_font().get_string_size(short,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x > rect.size.x-7: short = short.left(-1)
		_text(Vector2(rect.position.x+5,rect.end.y-4),short,UiTheme.TEXT_PRIMARY,10,int(rect.size.x)-5)
		if not qty_s.is_empty():
			var badge := Vector2(rect.end.x-7-qty_s.length()*7,rect.position.y+1)
			draw_rect(Rect2(badge,Vector2(7*qty_s.length()+6,14)),Color("081321"))
			_text(badge+Vector2(3,11),qty_s,UiTheme.ACCENT_AMBER,11)
		if r.get("fir",false): _text(rect.position+Vector2(5,12),"★",UiTheme.ACCENT_AMBER)
		if GameState.workshop.hint(key) != "":
			var shift := Vector2(12,0) if r.get("fir",false) else Vector2.ZERO
			draw_rect(Rect2(rect.position+shift+Vector2(3,2),Vector2(12,13)),Color("0b1826"))
			_text(rect.position+shift+Vector2(5,13),"P",UiTheme.BORDER_CYAN,11)
		if key.begins_with("gun:"):
			var uid := key.trim_prefix("gun:")
			var maximum := DurabilityEngine.get_max_durability(uid,int(GameState.weapon_temper.get(uid,0)))
			var condition := float(GameState.weapon_durability.get(uid,maximum))/maximum
			var status := "%d%%" % roundi(condition*100)
			if rect.size.x > 90 and GameState.kit.mag_capacity(uid) > 0: status += "   %d/%d" % [GameState.kit.remaining(uid),GameState.kit.mag_capacity(uid)]
			var x := rect.end.x - UiTheme.get_bold_font().get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x - 6
			_text(Vector2(x,rect.position.y+13),status,UiTheme.ACCENT_GREEN if condition > 0.8 else UiTheme.ACCENT_AMBER,10)
		if not filter.is_empty() and not name_s.to_lower().contains(filter.to_lower()) or category != "All" and owner_ui.group_for(key) != category:
			draw_rect(rect,Color(0.02,0.04,0.07,0.82))
	if target.size.x > 0:
		var col := UiTheme.ACCENT_GREEN if valid else UiTheme.ACCENT_RED
		draw_rect(target,Color(col,0.24))
		draw_rect(target,col,false,2)

func _equipment(r: Dictionary, area: Rect2, tone: Color) -> void:
	var p := area.position
	var key: String = r.key
	_text(p+Vector2(8,15),r.title,UiTheme.TEXT_SECONDARY,10)
	if key.is_empty():
		_text(p+Vector2(10,45),"+   Empty slot", UiTheme.TEXT_MUTED,14)
		return
	var armor := key.begins_with("armor:")
	var art := Rect2(p + Vector2(6,18), Vector2(area.size.x-12 if armor else 113,area.size.y-30))
	PackArt.item(self,key,art)
	var ratio: float = r.condition
	var end := Vector2(p.x+6,area.end.y-7)
	draw_rect(Rect2(end,Vector2(area.size.x-12,3)),UiTheme.BORDER_SLATE)
	draw_rect(Rect2(end,Vector2((area.size.x-12)*ratio,3)),UiTheme.ACCENT_GREEN if ratio > 0.5 else UiTheme.ACCENT_AMBER)
	if armor:
		_text(Vector2(area.end.x-34,p.y+15),"%d%%" % roundi(ratio*100),UiTheme.ACCENT_GREEN,10)
	else:
		_text(p+Vector2(122,27),PackGrid.label(key),tone,12,int(area.size.x-125))
		_text(p+Vector2(122,45),r.info,UiTheme.TEXT_PRIMARY,11)
		_text(p+Vector2(122,60),r.status,UiTheme.ACCENT_AMBER,10)
