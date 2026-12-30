extends Node3D
## Construction preview, power/stability overlay, placed display items and outer decks.

var ctl
var ghost:=Node3D.new()
var signs:=Node3D.new()
var decks:=Node3D.new()
var material:=StandardMaterial3D.new()
var shape_key:=""
var marker:=Label3D.new()

func setup(controller) -> void:
	ctl=controller
	for child in [ghost,signs,decks,marker]: add_child(child)
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test=true
	marker.fixed_size=true
	marker.pixel_size=0.00095
	marker.modulate=Color("ffe292")
	marker.visible=false

func _process(_delta: float) -> void:
	if ctl.waypoint.is_empty():
		marker.visible=false
		return
	var at: Vector3=ctl.waypoint.pos
	var d: float=at.distance_to(ctl.world.player.global_position)
	marker.visible=d>2.5
	marker.position=at+Vector3.UP*3.3
	marker.text="◇  %s   %d m" % [ctl.waypoint.name,d]
	if d<=2.5: ctl.waypoint={}

func _clear(root: Node) -> void:
	for n in root.get_children():
		root.remove_child(n)
		n.queue_free()

func hide_preview() -> void:
	ghost.visible=false

func preview(entries: Array,tone: Color) -> void:
	var shape:=""
	for r in entries: shape+=r.type+"/"
	if shape!=shape_key:
		shape_key=shape
		_clear(ghost)
		for r in entries: ghost.add_child(ArchitecturalKit.build_preview(r,material))
	ghost.visible=true
	material.albedo_color=Color(tone,0.45)
	for i in entries.size():
		var r: Dictionary=entries[i]
		var node:=ghost.get_child(i) as Node3D
		node.position=r.pos+Vector3.UP*float(Registry.BUILD_PIECES[r.type].size.y)*0.5
		node.rotation_degrees.y=r.rot

func highlight(r: Dictionary) -> void:
	preview([r],Color("fbbf24"))

func _label(root: Node3D,text: String,at: Vector3,tone: Color) -> Label3D:
	var tag:=Label3D.new()
	tag.position=at
	tag.text=text
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate=tone
	tag.font=UiTheme.get_bold_font()
	tag.font_size=43
	tag.outline_size=9
	tag.visibility_range_end=35
	root.add_child(tag)
	return tag

func overlay(affected: Array=[]) -> void:
	_clear(signs)
	if ctl.overlay=="Off" and affected.is_empty(): return
	for p in ctl.engine.pieces.values():
		var spec: Dictionary=Registry.BUILD_PIECES[p.type]
		var text:=""
		var tone:=Color("5eead4")
		if p.id in affected:
			text="× REMOVE"
			tone=Color("fb7185")
		elif ctl.overlay=="Stability":
			text="%d%%" % p.stability
			tone=Color("fb7185").lerp(tone,float(p.stability)*0.01)
		elif ctl.overlay=="Power" and electric(spec):
			text="#%d  %s" % [p.id,p.get("reason","")]
			if not p.get("powered",false) and spec.has("power_draw"): tone=Color("fbbf24")
			if spec.has("power_gen") or spec.has("is_relay") or spec.has("capacity"):
				var radius:=Registry.RELAY_LINK_RADIUS if spec.has("is_relay") else Registry.GENERATOR_LINK_RADIUS
				var ring:=HqAssetKit.make_portal_ring_mesh(radius-0.045,radius,0.02,64)
				HqAssetKit.add_mesh(signs,ring,p.pos+Vector3.UP*0.09,ArchitecturalKit.make_mat(tone,0.5,0,tone,1.0))
		else: continue
		_label(signs,text,p.pos+Vector3.UP*(spec.size.y+0.4),tone)

static func electric(spec: Dictionary) -> bool:
	return spec.has("power_gen") or spec.has("is_relay") or spec.has("power_draw") or spec.has("capacity") or spec.get("cat")=="Power"

func _box(root: Node3D,size: Vector3,at: Vector3,color: Color,glow:=false) -> MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=size
	return HqAssetKit.add_mesh(root,mesh,at,ArchitecturalKit.make_mat(color,0.48,0.35,color,1.2 if glow else 0.0))

func decorate(root: Node3D,p: Dictionary) -> void:
	var size: Vector3=Registry.BUILD_PIECES[p.type].size
	var label:=str(p.get("label",""))
	var key:=str(p.get("display",""))
	var cyan:=Color("63dafa")
	if p.type in ["ceiling_light","wall_light"] and p.get("powered",false):
		var light:=OmniLight3D.new()
		light.light_color=Color("a7e4ff")
		light.omni_range=5.5
		light.light_energy=1.5
		light.position=Vector3.DOWN*0.35 if p.type=="ceiling_light" else Vector3.BACK*0.35
		light.visibility_range_end=22
		root.add_child(light)
	if p.type=="holo_sign" and label=="": label="[E] Edit sign"
	if label!="": _label(root,label,Vector3.UP*(size.y*0.5+0.2),cyan)
	if key=="" or key not in EstateData.display_choices(p.type): return
	var at: Vector3=root.get_meta("display_anchor",Vector3.ZERO)
	var item:=Node3D.new()
	item.position=at
	root.add_child(item)
	var caption:=EstateData.display_label(key)
	if key.begins_with("gun:"):
		var uid:=key.substr(4)
		var weapon:=Registry.get_weapon(uid)
		var c:=Registry.get_element_color(weapon.element)
		var fittings: Dictionary=GameState.weapon_attachments.get(uid,{})
		var width:=0.62 if weapon["class"]=="Pistol" else 1.3
		_box(item,Vector3(width*0.62,0.18,0.16),Vector3.ZERO,Color("617385"))
		_box(item,Vector3(width*0.5,0.08,0.09),Vector3(width*0.54,0,0),Color("2f3c55"))
		_box(item,Vector3(width*0.44,0.04,0.18),Vector3.ZERO,c,true)
		_box(item,Vector3(0.11,0.24,0.09),Vector3(-0.15,-0.16,0),Color("253048")).rotation.z=-0.2
		if fittings.has("Optic"): _box(item,Vector3(0.28,0.1,0.11),Vector3(0,0.14,0),cyan)
		caption+="   +%d  •  %s  •  %d fitted" % [GameState.weapon_temper.get(uid,0),GameState.weapon_infusions.get(uid,{}).get("name","Standard"),fittings.size()]
	elif key.begins_with("armor:"):
		var meta:=LootEngine.get_item_meta(key)
		var color:=Color(Registry.ARMOR_SETS[meta.armor_set].color)
		if meta.armor_slot=="Boots":
			for x in [-0.16,0.16]: _box(item,Vector3(0.22,0.3,0.36),Vector3(x,-0.55,0),color)
		else:
			var helm: bool=meta.armor_slot=="Helm"
			var y:=0.6 if helm else 0.12
			_box(item,Vector3(0.43,0.4,0.4) if helm else Vector3(0.75,0.65,0.4),Vector3.UP*y,color)
			_box(item,Vector3(0.33,0.06,0.04),Vector3(0,y,0.21),cyan,true)
	else:
		_box(item,Vector3.ONE*0.36,Vector3.ZERO,Color("ffc450") if p.type=="trophy_shelf" else Color("c49aff"),true).rotation=Vector3(0.8,0.6,0.5)
	_label(item,caption,Vector3(0,-0.42,0.2),Color("f9df9c")).font_size=26

func _deck(at: Vector3,size: Vector3) -> void:
	var body:=StaticBody3D.new()
	decks.add_child(body)
	body.position=at-Vector3.UP*size.y*0.5
	_box(body,size,Vector3.ZERO,Color("32455d"))
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=size
	body.add_child(col)
	for sign_dir in [-1,1]:
		_box(body,Vector3(size.x,0.08,0.12),Vector3(0,size.y*0.5,sign_dir*(size.z*0.5-0.1)),Color("50d8ff"),true)

func build_wings() -> void:
	_clear(decks)
	for i in GameState.estate.level-1:
		var at: Vector3=EstateData.WINGS[i]
		_deck(at,Vector3(24,1.7,24))
		_deck(at.normalized()*45,Vector3(8,0.6,6) if i<2 else Vector3(6,0.6,8))
		for x in [-10,10]:
			for z in [-10,10]: _box(decks,Vector3(2,3,2),at+Vector3(x,-2.9,z),Color("196880"),true)
		_label(decks,EstateData.WING_NAMES[i].to_upper(),at.normalized()*48+Vector3.UP*2,Color("93edff"))
