class_name EstateRooms
extends RefCounted
## Flood contiguous 4 m bays on the same storey. Open edges invalidate a room;
## a separate floor above a bay also counts as a ceiling.

static func _key(p: Vector3) -> Vector3i:
	return Vector3i((p*20.0).round())

static func analyze(pieces: Dictionary) -> Dictionary:
	var floors := {}
	var ceilings := {}
	var edges := {}
	var devices := []
	var result := {"rooms":[],"members":{},"planters":0,"armory":false,"power":false}
	for p in pieces.values():
		var at: Vector3 = p.pos
		match str(p.type):
			"foundation","floor":
				var y: float = Registry.BUILD_PIECES[p.type].size.y
				floors[_key(at+Vector3.UP*y)]=p.id
				if p.type=="floor": ceilings[_key(at+Vector3.UP*y)]=p.id
			"roof","sloped_roof","roof_corner","glass_dome": ceilings[_key(at)]=p.id
			"wall","doorway","window","partition": edges[_key(at)]=p
			_:
				devices.append(p)
				if p.type=="planter" and p.get("powered",false): result.planters+=1
	var visited := {}
	for tile: Vector3i in floors:
		if visited.has(tile): continue
		var queue := [tile]
		var head := 0
		var enclosed := true
		var entrance := false
		var ids := {}
		var bays := {tile:true}
		visited[tile]=true
		while head < queue.size():
			var pos: Vector3i = queue[head]
			head+=1
			ids[floors[pos]]=true
			var top := pos+Vector3i.UP*64
			if not ceilings.has(top): enclosed=false
			else: ids[ceilings[top]]=true
			for dir in [Vector3i.RIGHT,Vector3i.LEFT,Vector3i.FORWARD,Vector3i.BACK]:
				var edge: Dictionary = edges.get(pos+dir*40,{})
				if not edge.is_empty() and (int(edge.rot)%180==0)==(dir.x==0):
					ids[edge.id]=true
					if edge.type=="doorway": entrance=true
					continue
				var next: Vector3i = pos+dir*80
				if not floors.has(next): enclosed=false
				elif not visited.has(next):
					visited[next]=true
					bays[next]=true
					queue.append(next)
		var types := {}
		var powered := false
		for p in devices:
			var center := Vector3(tile)/20.0
			var d: Vector3 = p.pos-center
			if d.y < -0.05 or d.y >= 3.19: continue
			var bay := tile+Vector3i(roundi(d.x/4.0)*80,0,roundi(d.z/4.0)*80)
			if not bays.has(bay): continue
			ids[p.id]=true
			types[p.type]=true
			if p.get("powered",false) or Registry.BUILD_PIECES[p.type].has("power_gen"): powered=true
		var title := "Open deck"
		var effect := "Enclose all bays with walls, an entrance and a roof."
		if enclosed and entrance:
			title="Enclosed room"
			effect="Install equipment for a specialist room."
			if types.has("workbench") and types.has("blast_furnace") and types.has("loot_crate_storage"):
				title="Industrial workshop"
				effect="Powered furnaces and labs • +10% throughput"
			elif types.has("weapon_rack") and types.has("armor_stand") and types.has("anvil_reforger"):
				title="Armory"
				effect="Citadel specialist repair • 10% discount"
				result.armory=true
			elif types.has("battery_bank") and types.has("power_monitor") and types.has("power_relay"):
				title="Power room"
				effect="Battery management • 10% faster furnace and lab processing on this network"
				result.power=true
		var room := {"name":title,"effect":effect,"ids":ids.keys(),"enclosed":enclosed and entrance,"powered":powered,"bays":bays.size()}
		result.rooms.append(room)
		for id in ids: result.members[id]=room
	return result

static func apply(pieces: Dictionary, rooms: Dictionary, field: bool) -> void:
	var networks := {}
	var planters := 0
	for p in pieces.values():
		if p.type=="planter" and p.get("powered",false): planters+=1
		if p.type=="power_monitor" and p.get("powered",false) and rooms.members.get(p.id,{}).get("name")=="Power room": networks[p.network]=true
	rooms.planters=planters
	var stations := GameState.workshop.field if field else GameState.workshop.home
	for p in pieces.values():
		if not p.has("workshop_id"): continue
		var key := "%s@%d" % [p.type,p.workshop_id]
		if not stations.has(key): continue
		var s: Dictionary = stations[key]
		s.powered=bool(p.get("powered",false))
		s.industrial=networks.has(p.get("network",0)) or rooms.members.get(p.id,{}).get("name")=="Industrial workshop"
	if not field: GameState.estate_rooms=rooms
