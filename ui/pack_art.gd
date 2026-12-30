class_name PackArt
extends RefCounted
## Small, resolution independent quartermaster symbols. All coordinates use a 40-unit canvas.

const INK := Color("07111d")
const STEEL := Color("758da3")
const LIGHT := Color("c4d6e5")
const CYAN := Color("5be4fa")

static func box(c: Control, x: float, y: float, w: float, h: float, color: Color) -> void:
	c.draw_rect(Rect2(x,y,w,h), color)

static func poly(c: Control, points: Array, color: Color) -> void:
	var verts := PackedVector2Array()
	for i in range(0,points.size(),2): verts.append(Vector2(points[i],points[i+1]))
	c.draw_colored_polygon(verts,color)

static func item(c: Control, key: String, area: Rect2, rotated := false) -> void:
	var meta := LootEngine.get_item_meta(key)
	var tint := Registry.get_rarity_color(meta.get("rarity","Common"))
	var long := meta.has("weapon_id")
	var size := Vector2(110 if long else 40,40)
	var bounds := Vector2(area.size.y,area.size.x) if rotated else area.size
	var scale := minf(bounds.x / size.x, bounds.y / size.y)
	if scale <= 0.0: return
	var angle := PI / 2.0 if rotated else 0.0
	c.draw_set_transform(area.get_center() - (size * scale * 0.5).rotated(angle),angle,Vector2.ONE*scale)
	if long:
		_weapon(c, Registry.get_weapon(meta.weapon_id))
	elif meta.has("armor_slot"):
		_armor(c, meta.armor_slot, Color(Registry.ARMOR_SETS[meta.armor_set].color))
	elif Registry.MATERIALS.has(key):
		_material(c, key, Color(Registry.MATERIALS[key].color))
	elif key in Registry.PROVISIONS:
		var hue := ["83db81","efad57","67c6eb","c86254","b5dd6c","52dcec","bc8bff"][Registry.PROVISIONS.find(key)] as String
		box(c,6,6,28,30,Color("344754"))
		box(c,8,3,24,3,LIGHT)
		box(c,8,33,24,3,LIGHT)
		poly(c,[11,26,14,16,27,10,29,19,21,27],Color(hue))
		c.draw_line(Vector2(12,28),Vector2(24,16),Color("203742"),2,true)
	elif key in ["Silicon Wafer","EMP Core","Plasma Capacitor","Heavy Shield Battery","Optical Scope Core","Void Stabilizer"]:
		for i in 5:
			box(c,3,9+5*i,34,2,LIGHT)
			box(c,9+5*i,3,2,34,LIGHT)
		box(c,6,6,28,28,STEEL)
		box(c,8,8,24,24,INK)
		if key == "Optical Scope Core":
			c.draw_circle(Vector2(20,20),10,CYAN)
			c.draw_circle(Vector2(20,20),7,INK)
			c.draw_circle(Vector2(23,17),3,LIGHT)
		elif key in ["Heavy Shield Battery","Plasma Capacitor"]:
			for i in 3: box(c,11+7*i,11,5,18,CYAN if i != 2 else tint)
		else:
			poly(c,[10,20,20,10,30,20,20,30],tint)
			box(c,17,17,6,6,INK)
	elif key.ends_with("Ingot") or key.ends_with(" Bar") or key.ends_with("Plate") or key.ends_with("Alloy"):
		var metal := Color("eb975a") if key == "Copper Ingot" else tint.lerp(LIGHT,0.35)
		for i in 2:
			var y := 23-9*i
			poly(c,[3,y,25,y,37,y-6,37,y+3,25,y+9,3,y+9],metal.darkened(0.5))
			poly(c,[3,y,15,y-6,37,y-6,25,y],metal)
			box(c,4,y,20,2,LIGHT)
	elif key == "Conductive Gold Wire":
		for y in [27,22,17,12]: c.draw_arc(Vector2(20,y),10,0,TAU,20,Color("ffc766"),3,true)
		box(c,30,11,6,3,LIGHT)
	elif key.ends_with(" rounds") or meta.get("category") == "intel" and key.contains("Token"):
		var brass := Color("e8b968")
		var tip: Color = {"Shells":Color("ff7169"),"Energy":CYAN,"Heavy":Color("ca9afa")}.get(key.get_slice(" ",0),LIGHT)
		for i in 3:
			var x := 6 + 10*i
			var y := (i % 2)*4
			box(c,x,14-y,8,19+y,brass.darkened(0.35))
			box(c,x+1,14-y,4,19+y,brass)
			box(c,x,34,8,2,brass)
			poly(c,[x+1,13-y,x+3,6-y,x+5,6-y,x+7,13-y],tip)
	elif key in ["Bandage Roll","Field Medkit","Nano-Shield Cell"]:
		if key == "Bandage Roll":
			for x in [6,17]:
				box(c,x,10+(x-6)*0.55,16,19,STEEL)
				box(c,x+2,9+(x-6)*0.55,11,19,LIGHT)
				c.draw_circle(Vector2(x+8,10+(x-6)*0.55),6,Color.WHITE)
				c.draw_circle(Vector2(x+8,10+(x-6)*0.55),3,INK)
		elif key == "Field Medkit":
			box(c,13,4,14,7,STEEL)
			box(c,16,6,8,4,INK)
			box(c,3,10,34,25,Color("823b4c"))
			box(c,4,10,32,20,Color("d84d61"))
			for x in [6,31]: box(c,x,10,3,25,Color("613345"))
			box(c,17,13,6,15,Color.WHITE)
			box(c,12.5,17.5,15,6,Color.WHITE)
		else:
			poly(c,[20,2,36,9,33,26,20,38,7,26,4,9],CYAN)
			poly(c,[20,6,32,11,29,25,20,33,11,25,8,11],Color("216baf"))
			poly(c,[23,8,13,21,19,21,17,30,27,17,21,17],Color.WHITE)
	elif RaidSession.AMMO_CRATE_GRANTS.has(key):
		box(c,2,11,36,22,Color("556345"))
		box(c,1,8,38,6,Color("96a26c"))
		for x in [5,31]: box(c,x,10,4,23,Color("344330"))
		for x in [14,19,24]: box(c,x,18,3,9,UiTheme.ACCENT_AMBER)
	elif meta.has("attachment_id"):
		box(c,6,29,28,5,STEEL)
		box(c,12,24,16,5,LIGHT)
		c.draw_circle(Vector2(20,16),13,STEEL)
		c.draw_circle(Vector2(20,16),10,INK)
		c.draw_arc(Vector2(20,16),7,3.2,5.1,10,CYAN,2,true)
		c.draw_circle(Vector2(20,16),2,Color("ff766f"))
	elif meta.has("drone_id"):
		for x in [6,34]:
			for y in [10,30]:
				c.draw_line(Vector2(x,y), Vector2(20,20),LIGHT,3,true)
				c.draw_circle(Vector2(x,y),6,STEEL)
				c.draw_circle(Vector2(x,y),4,INK)
		box(c,13,13,14,14,LIGHT)
		box(c,15,17,10,5,CYAN)
	elif GameState.is_potion_item(key) or key.contains("Stim"):
		var liquid := Color("84dfaf")
		for potion: Dictionary in Registry.POTIONS:
			if key.ends_with(potion.name): liquid = Color(potion.color)
		box(c,14,2,12,6,Color("d4a0ff") if key.begins_with("Aether-Infused ") else (CYAN if key.begins_with("Concentrated ") else STEEL))
		poly(c,[15,9,25,9,25,14,31,18,31,34,28,37,12,37,9,34,9,18,15,14],LIGHT)
		box(c,11,19,18,15,liquid.darkened(0.28))
		box(c,11,19,18,3,liquid)
		box(c,14,16,2,14,Color.WHITE)
	elif GameState.is_meal_item(key):
		box(c,8,4,24,32,Color("647c6b"))
		box(c,7,4,26,4,LIGHT)
		box(c,7,32,26,4,LIGHT)
		box(c,8,13,24,14,Color("d8a262"))
		box(c,13,18,14,3,INK)
	else:
		box(c,4,7,32,26,STEEL)
		box(c,6,9,28,22,INK)
		box(c,9,12,12,10,tint)
		for y in [12,16,20]: box(c,24,y,7,2,LIGHT)
		box(c,9,25,22,3,CYAN)
	c.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

static func _material(c: Control, key: String, color: Color) -> void:
	if key == "Wood":
		for i in 3:
			var y := i*8
			poly(c,[3,12+y,27,3+y,37,7+y,37,13+y,12,21+y,3,17+y],Color("874a2c"))
			poly(c,[3,12+y,27,3+y,37,7+y,12,16+y],Color("df9856"))
			box(c,6,13+y,5,3,Color("ffc480"))
	elif key in ["Iron","Copper","Gold","Titanium","Silicon","Mithril"]:
		for i in 2:
			var y := i*11
			poly(c,[2,16+y,6,11+y,24,4+y,35,8+y,38,16+y,15,24+y], color.darkened(0.32))
			poly(c,[6,11+y,24,4+y,35,8+y,15,16+y],color.lightened(0.28))
			poly(c,[2,16+y,6,11+y,15,16+y,15,24+y],color)
			c.draw_line(Vector2(15,16+y),Vector2(35,8+y),color.lightened(0.55),1.2)
	else:
		var tone := color.lightened(0.16)
		var y := 2 if key in ["Quartz","Aether Shard","Rift Core"] else 9
		poly(c,[3,27,9,13,24,y,34,14,37,29,20,37],tone.darkened(0.37))
		poly(c,[3,27,9,13,24,y,18,25],tone.lightened(0.3))
		poly(c,[18,25,24,y,34,14,29,28,20,37],tone)
		poly(c,[3,27,18,25,20,37],tone.darkened(0.17))

static func _armor(c: Control, slot: String, accent: Color) -> void:
	if slot == "Helm":
		poly(c,[4,15,8,7,17,3,27,4,36,13,34,29,27,37,12,34,6,27],STEEL)
		poly(c,[8,16,35,13,31,24,17,26,8,22],INK)
		poly(c,[11,17,32,15,29,21,17,23,11,21],CYAN)
		poly(c,[12,6,25,5,33,11,8,13],LIGHT)
		box(c,17,28,10,4,INK)
		box(c,5,17,4,10,accent)
	elif slot == "Chest":
		poly(c,[1,11,9,3,14,3,20,9,26,3,31,3,39,11,35,20,32,19,31,36,9,36,8,19,5,20],STEEL)
		poly(c,[8,11,32,11,29,27,20,31,11,27],INK)
		poly(c,[10,13,19,14,19,23,12,20],LIGHT)
		poly(c,[30,13,21,14,21,23,28,20],LIGHT)
		box(c,13,24,14,2,accent)
		for x in [10,18,26]: box(c,x,29,5,6,Color("44586a"))
	else:
		for x in [2,20]:
			poly(c,[x+2,4,x+14,4,x+12,23,x+18,29,x+18,36,x,36,x,27],STEEL)
			box(c,x+3,8,10,6,LIGHT)
			box(c,x+3,16,9,3,accent)
			box(c,x+1,31,17,4,INK)

static func _weapon(c: Control, w: Dictionary) -> void:
	var glow := Registry.get_element_color(w.element)
	if w.get("is_melee",false):
		poly(c,[6,30,82,6,85,11,9,36],STEEL)
		poly(c,[52,15,76,3,96,7,107,23,85,15,68,16],LIGHT)
		poly(c,[57,14,79,6,95,10,102,19,81,12],CYAN)
		return
	var pistol: bool = w["class"] == "Pistol"
	var long: bool = w["class"] in ["Sniper","DMR"]
	if w["class"] == "Shotgun":
		poly(c,[3,15,12,15,26,19,40,13,51,14,46,22,28,24,5,34],STEEL)
		box(c,3,14,4,19,INK)
		box(c,35,12,28,10,LIGHT)
		box(c,43,14,12,4,INK)
		box(c,57,11,51,5,STEEL)
		box(c,55,17,44,4,LIGHT)
		box(c,64,16,24,9,Color("495668"))
		for i in 5: box(c,65+i*5,17,2,6,glow)
		box(c,98,8,4,3,glow)
		return
	if pistol:
		box(c,22,5,67,13,LIGHT)
		box(c,23,17,57,6,STEEL)
		box(c,61,9,26,3,glow)
		poly(c,[29,19,48,19,41,38,19,38],STEEL)
		box(c,27,34,14,2,glow)
		return
	if not pistol:
		poly(c,[2,12,11,12,26,16,39,14,39,22,21,22,6,30,2,30],STEEL)
		box(c,3,14,3,15,INK)
		box(c,9,15,14,3,LIGHT)
	box(c,68,14,38,5,STEEL)
	box(c,99,13,10,7,Color("3a566e"))
	box(c,106,14,3,5,glow)
	poly(c,[30,12,43,9,71,10,85,14,81,22,34,24,28,20],Color("465e76"))
	box(c,34,12,44,5,LIGHT)
	box(c,37,17,24,5,STEEL)
	box(c,52,13,20,2,glow)
	for x in [67,72,77]: box(c,x,18,3,3,INK)
	poly(c,[37,22,46,22,41,37,32,36],STEEL)
	if not pistol:
		poly(c,[53,20,64,20,69,34,59,37],LIGHT)
		box(c,45,7,12,3,STEEL)
		box(c,35 if long else 45,3,30 if long else 12,5,Color("94bacc"))
		box(c,64 if long else 56,3,2,5,CYAN)
