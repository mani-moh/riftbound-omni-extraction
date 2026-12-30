class_name EstateData
extends RefCounted
## Permanent ownership stays in the kit. A display is a reference to a spare,
## and a plan contains requirements only. Neither may mint inventory on load.

const START := ["foundation","wall","doorway","roof","blast_furnace","solar_panel"]
const LEVELS := [
	{"name":"Sanctuary","raids":0,"cost":0,"mats":{}},
	{"name":"Settlement","raids":1,"cost":280,"mats":{"Reinforced Timber Plank":4,"Forged Iron Bar":2}},
	{"name":"Stronghold","raids":3,"cost":640,"mats":{"Steel Alloy Plate":3,"Silicon Wafer":1}},
	{"name":"Bastion","raids":6,"cost":1200,"mats":{"Cobalt-Titanium Plate":2,"Heavy Shield Battery":1}},
	{"name":"Rift Citadel","raids":10,"cost":1800,"mats":{"Stabilized Rift Ingot":1,"Void Stabilizer":1}}]
const WINGS := [Vector3(-60,0,0),Vector3(60,0,0),Vector3(0,0,60),Vector3(0,0,-60)]
const WING_NAMES := ["Foundry","Engineering","Habitat","Observatory"]
const DISPLAY := {"weapon_rack":"gun:","armor_stand":"armor:","trophy_shelf":"trophy:","relic_plinth":"relic:"}
const GROUPS := ["All","Gear","Ammo","Supplies","Materials","Intel"]
const SAVED := ["id","type","rot","theme","hp","max_hp","workshop_id","paid","legacy_anchor","priority","wire_to","enabled","charge","display","label","group","manual_open"]

static func defaults() -> Dictionary:
	return {"level":1,"favorites":[],"slots":START.duplicate(),"blueprint_favorites":[],"plans":{},"next_id":1}

static func restore(data: Dictionary) -> Dictionary:
	var e := defaults()
	if not data.get("estate") is Dictionary: return e
	var d: Dictionary = data.estate
	e.level = clampi(int(d.get("level",1)),1,5)
	e.next_id = maxi(1,int(d.get("next_id",1)))
	for k in ["favorites","blueprint_favorites","slots"]:
		if not d.get(k) is Array: continue
		for i in d[k].size():
			var val := str(d[k][i])
			if k == "blueprint_favorites": e[k].append(val)
			elif Registry.BUILD_PIECES.has(val) and Registry.BUILD_PIECES[val].cat != "Vehicle":
				if k == "slots":
					if i < 6: e.slots[i] = val
				elif not e[k].has(val): e[k].append(val)
	if d.get("plans") is Dictionary:
		for k in d.plans:
			var plan = d.plans[k]
			if plan is Dictionary and plan.get("mats") is Dictionary:
				var mats := {}
				for item in plan.mats:
					if WorkshopJobs.valid_number(plan.mats[item],1,100000,true): mats[item] = int(plan.mats[item])
				if not mats.is_empty(): e.plans[str(k)]={"name":str(plan.get("name","Build")).left(48),"mats":mats}
	return e

static func serialize_pieces(pieces: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for r: Dictionary in pieces.values():
		var v: Vector3 = r.pos
		var row := {"pos":[v.x,v.y,v.z]}
		for k in SAVED:
			if r.has(k): row[k]=r[k]
		rows.append(row.duplicate(true))
	return rows

static func normalize_machine_ids(rows: Array) -> void:
	var used := {}
	var next := 1
	for row in rows:
		if not row is Dictionary: continue
		if row.has("workshop_id"):
			var candidate := int(row.workshop_id)
			if candidate>0 and not used.has(candidate):
				used[candidate]=true
				next=maxi(next,candidate+1)
	for row in rows:
		if not row is Dictionary or str(row.get("type","")) not in WorkshopCatalog.STATIONS: continue
		var candidate := int(row.get("workshop_id",0))
		if candidate<=0 or not used.has(candidate):
			while used.has(next): next+=1
			row.workshop_id=next
			used[next]=true
			next+=1

static func deserialize(rows: Array, engine: BuildingEngine) -> void:
	engine.clear()
	engine._next_id = int(GameState.estate.next_id)
	for row: Dictionary in rows:
		engine._next_id = maxi(engine._next_id,int(row.get("id",0))+1)
	for row: Dictionary in rows:
		var spec: Dictionary = Registry.BUILD_PIECES.get(row.get("type",""),{})
		if spec.is_empty() or not row.get("pos") is Array or row.pos.size()!=3: continue
		var uid := int(row.get("id",0))
		var old := uid<=0 or engine.pieces.has(uid)
		if old:
			uid=engine._next_id
			engine._next_id+=1
		var r := row.duplicate(true)
		r.id=uid
		r.pos=Vector3(row.pos[0],row.pos[1],row.pos[2])
		r.rot=int(row.get("rot",0))%360
		var theme := Registry.get_build_theme(row.get("theme","Timber"))
		r.theme=theme.id
		r.max_hp=float(spec.hp)*float(theme.hp_mult)
		r.hp=clampf(float(row.get("hp",r.max_hp)),0.01,r.max_hp)
		r.grounded=absf(r.pos.y)<0.05 and r.type not in ["floor","quarter_floor","roof","roof_corner","sloped_roof","beam","ceiling_light","wall_light","catwalk","manual_door","blast_door"]
		r.legacy_anchor=old or bool(row.get("legacy_anchor",false))
		r.out_of_combat_t=6.0
		r.powered=false
		r.hops=0
		r.stability=100
		r.wire_to=int(row.get("wire_to",-1))
		r.enabled=bool(row.get("enabled",true))
		r.priority=clampi(int(row.get("priority",PowerGridEngine.default_priority(r.type))),0,3)
		r.paid=verified_bill(r) if not old else {}
		engine.pieces[uid]=r
	# Restore in a single pass. Keep pre-socket designs, including older unsupported
	# arrangements, until the player explicitly relocates or removes them.
	var backup := engine.pieces.duplicate(true)
	for id in engine.recompute_stability():
		var r: Dictionary = backup[id]
		r.legacy_anchor = true
		engine.pieces[id]=r
	GameState.estate.next_id = engine._next_id

static func verified_bill(r: Dictionary) -> Dictionary:
	var cap := BuildingEngine.bill(r.type,"Timber").duplicate()
	if not r.get("paid") is Dictionary: return {}
	if r.type=="turret" and r.paid.has("Tactical Turret Kit"): cap={"Tactical Turret Kit":1}
	if Registry.BUILD_PIECES[r.type].cat in ["Structure","Access"]:
		for t in Registry.BUILD_THEMES:
			for k in t.mats: WorkshopJobs.add(cap,k,t.mats[k])
			if t.id == r.theme: break
	var paid := {}
	for k in cap:
		if WorkshopJobs.valid_number(r.paid.get(k),1,int(cap[k]),true): paid[k]=int(r.paid[k])
	return paid

static func refund(r: Dictionary,field: bool) -> Dictionary:
	var result := {}
	var paid := verified_bill(r)
	var fraction := clampf(float(r.hp)/maxf(1,r.max_hp),0,1)*(0.5 if field else 1.0)
	for k in paid: WorkshopJobs.add(result,k,floori(float(paid[k])*fraction+0.00001))
	return result

static func display_choices(kind: String) -> Array:
	var out := []
	match kind:
		"weapon_rack","armor_stand":
			for k: String in GameState.kit.stock("stash"):
				if k.begins_with(DISPLAY[kind]): out.append(k)
		"trophy_shelf":
			for trophy in GameState.earned_trophies: out.append("trophy:"+str(trophy))
		"relic_plinth":
			for k in GameState.stash:
				if LootEngine.is_contraband(k) or Registry.get_item_rarity(k) in ["Legendary","Rift-Mythic"]: out.append("relic:"+k)
	return out

static func display_label(key: String) -> String:
	if key.begins_with("trophy:"):
		for b in Registry.BIOMES:
			if b.boss.trophy.id==key.substr(7): return b.boss.trophy.name
	return PackGrid.label(key.trim_prefix("trophy:").trim_prefix("relic:"))

static func inside(pos: Vector3,level: int) -> bool:
	var p := Vector2(pos.x,pos.z)
	if p.length()<=44.4: return true
	for i in mini(level-1,WINGS.size()):
		var d: Vector3 = pos - WINGS[i]
		if maxf(absf(d.x),absf(d.z))<=12.01: return true
	return false

static func valid_import(data: Dictionary) -> bool:
	var ids := {}
	var machines := {}
	var legacy := not data.has("workshop")
	if data.has("estate"):
		if not data.estate is Dictionary: return false
		if not WorkshopJobs.valid_number(data.estate.get("level",1),1,5,true) or not WorkshopJobs.valid_number(data.estate.get("next_id",1),1,1e10,true): return false
	if not data.get("citadel_builds",[]) is Array: return false
	for r in data.get("citadel_builds",[]):
		if not r is Dictionary or not Registry.BUILD_PIECES.has(r.get("type")): return false
		if not r.get("pos") is Array or r.pos.size()!=3: return false
		for coord in r.pos:
			if not WorkshopJobs.valid_number(coord,-2000,2000): return false
		if r.has("id"):
			if not WorkshopJobs.valid_number(r.id,1,1e10,true) or ids.has(int(r.id)): return false
			ids[int(r.id)]=true
		if r.has("workshop_id") and not legacy:
			if not WorkshopJobs.valid_number(r.workshop_id,1,1e10,true) or machines.has(int(r.workshop_id)): return false
			machines[int(r.workshop_id)]=true
		for k in ["priority","wire_to","rot","hp","charge","workshop_id"]:
			if r.has(k) and not WorkshopJobs.valid_number(r[k],-10000,1e10): return false
		for k in ["theme","label","display","group"]:
			if r.has(k) and not r[k] is String: return false
	return true
