class_name CrewEngine
extends RefCounted
## Optional additive specialist duties layered on the founding Citadel charter.

const MAX_DUTIES := 5
const DUTIES: Dictionary = {
	"vex_precision_service": {"npc_id":"vex", "slot":"armory", "station":"anvil_reforger", "name":"Precision Service", "cost":220, "mats":{"Iron":2}, "effect":"armor_repair_discount", "amount":0.05, "detail":"5% armor repair discount; combined armory discount is capped at 15%."},
	"kora_batch_kitchen": {"npc_id":"kora", "slot":"campfire", "station":"campfire", "name":"Batch Kitchen", "cost":180, "mats":{"Wood":2}, "effect":"queue_speed", "amount":0.05, "detail":"5% faster home Campfire recipe queues."},
	"mirel_prepared_clinic": {"npc_id":"mirel", "slot":"brewing_lab", "station":"brewing_lab", "name":"Prepared Clinic", "cost":220, "mats":{"Silicon":1}, "effect":"queue_speed", "amount":0.05, "detail":"5% faster home Brewing Lab queues."},
	"tark_field_engineering": {"npc_id":"tark", "slot":"garage", "station":"contraption_garage", "name":"Field Engineering", "cost":250, "mats":{"Copper":2}, "effect":"field_repair_iron_cost", "amount":1.0, "detail":"Garage repair in a raid uses 1 Iron instead of 2."},
	"orin_relic_appraisal": {"npc_id":"orin", "slot":"arcane_table", "station":"arcane_table", "name":"Relic Appraisal", "cost":300, "mats":{"Quartz":2}, "effect":"trophy_appraisal", "amount":1.0, "detail":"Shows exact earned and missing trophy perks in the Crew Record."},
}


static func normalize(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary: return result
	var used_npcs := {}
	for raw_slot: Variant in (raw as Dictionary).keys():
		if not raw_slot is String: continue
		var slot := str(raw_slot).strip_edges()
		var duty_id: Variant=(raw as Dictionary)[raw_slot]
		if not slot.is_empty() and slot.length()<=32 and duty_id is String and str(duty_id).length()<=64:
			var id:=str(duty_id)
			if DUTIES.has(id) and str(DUTIES[id].get("slot",""))==slot:
				var npc_id:=str(DUTIES[id].get("npc_id",""))
				if used_npcs.has(npc_id): continue
				used_npcs[npc_id]=true
			result[slot]=id
	return result


static func duty_for_slot(assignments: Dictionary, slot: String) -> Dictionary:
	var id := str(assignments.get(slot, ""))
	if not DUTIES.has(id): return {}
	var spec: Dictionary = DUTIES[id]
	return spec.duplicate(true) if str(spec.slot)==slot else {}


static func roster(state: Node) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var assignments: Dictionary=state.get_active_crew_duties()
	for npc: Dictionary in Registry.CITADEL_NPCS:
		var npc_id:=str(npc.id)
		var assigned: Dictionary={}
		for slot: String in assignments:
			var spec:=duty_for_slot(assignments,slot)
			if str(spec.get("npc_id",""))==npc_id: assigned=spec; break
		result.append({"npc_id":npc_id,"name":str(npc.name),"role":str(npc.role),"station":str(npc.station),"description":str(npc.desc),"charter_active":state.is_npc_passive_active(npc_id),"duty":assigned.duplicate(true)})
	return result


static func preview(state: Node, duty_id: String) -> Dictionary:
	if not state.session.can_edit_home(): return {"ok":false,"error":"Crew duties can only be changed in the Citadel."}
	if not DUTIES.has(duty_id): return {"ok":false,"error":"Unknown crew duty."}
	var spec: Dictionary=DUTIES[duty_id]
	var assignments: Dictionary=state.crew_duties
	var occupied:=str(assignments.get(spec.slot,""))
	if occupied==duty_id: return {"ok":false,"error":"That duty is already assigned."}
	for slot: String in assignments:
		if slot==str(spec.slot): continue
		var current:=duty_for_slot(assignments,slot)
		if str(current.get("npc_id",""))==str(spec.npc_id):
			return {"ok":false,"error":"%s already has a duty." % Registry.CITADEL_NPCS.filter(func(n: Dictionary)->bool:return str(n.id)==str(spec.npc_id))[0].name}
	return {"ok":true,"duty_id":duty_id,"npc_id":str(spec.npc_id),"slot":str(spec.slot),"station":str(spec.station),"cost":int(spec.cost),"mats":(spec.mats as Dictionary).duplicate(true),"replaces":occupied,"detail":str(spec.detail)}


static func clear_preview(state: Node, slot: String) -> Dictionary:
	if not state.session.can_edit_home(): return {"ok":false,"error":"Crew duties can only be changed in the Citadel."}
	var current:=duty_for_slot(state.crew_duties,slot)
	if current.is_empty(): return {"ok":false,"error":"No active duty is assigned to that service."}
	return {"ok":true,"slot":slot,"duty_id":state.crew_duties[slot],"refund":0,"detail":"Clearing an order refunds no commissioning cost."}


static func modifier(state: Node, effect: String, station: String="") -> float:
	var assignments: Dictionary=state.get_active_crew_duties()
	for slot: String in assignments:
		var spec:=duty_for_slot(assignments,slot)
		if str(spec.get("effect",""))!=effect: continue
		if not station.is_empty() and str(spec.get("station",""))!=station: continue
		return float(spec.get("amount",0.0))
	return 0.0


static func _id_valid(id: String) -> bool:
	for npc: Dictionary in Registry.CITADEL_NPCS:
		if str(npc.id)==id: return true
	return false


static func trophy_record(state: Node) -> Dictionary:
	var perks: Dictionary=state.compute_trophy_perks()
	var rows: Array[Dictionary]=[]
	for biome: Dictionary in Registry.BIOMES:
		var trophy: Dictionary=biome.boss.trophy
		rows.append({"id":str(trophy.id),"name":str(trophy.name),"earned":str(trophy.id) in state.earned_trophies,"perk":str(trophy.perk)})
	return {"earned":ProgressionEngine.trophy_count(state),"total":Registry.BIOMES.size(),"perks":perks,"rows":rows}


static func endgame_goal(state: Node) -> Dictionary:
	var level: int=clampi(state.estate.level,1,EstateData.LEVELS.size())
	if level<EstateData.LEVELS.size():
		var next: Dictionary=EstateData.LEVELS[level]
		var missing := {}
		for item: String in next.mats:
			var count:=int(state.stash.get(item,0))
			if count<int(next.mats[item]): missing[item]=int(next.mats[item])-count
		if state.raids_completed<int(next.raids): return {"id":"estate:raids","title":"Open the %s wing" % next.name,"progress":"%d/%d successful raids" % [state.raids_completed,int(next.raids)],"detail":"Keep preparing materials while the raid milestone advances."}
		if state.credits<int(next.cost) or not missing.is_empty():
			var missing_text: Array[String]=[]
			for item: String in missing: missing_text.append("%s ×%d" % [item,int(missing[item])])
			return {"id":"estate:materials","title":"Prepare the %s expansion" % next.name,"progress":"%d/%d cr" % [mini(state.credits,int(next.cost)),int(next.cost)],"detail":"Missing: %s" % (", ".join(missing_text) if not missing_text.is_empty() else "None")}
		return {"id":"estate:expand","title":"Expand to %s" % next.name,"progress":"READY","detail":"Open the Estate Console and confirm the existing expansion bill."}
	var assigned: Dictionary=state.crew_duties
	for id: String in DUTIES:
		var duty: Dictionary=DUTIES[id]
		if assigned.get(str(duty.slot),"")==id: continue
		var quote: Dictionary=preview(state,id)
		if not quote.get("ok",false) or state.credits<int(duty.cost): continue
		var can_pay:=true
		for item: String in duty.mats:
			if int(state.stash.get(item,0))<int(duty.mats[item]): can_pay=false; break
		if can_pay: return {"id":"crew:"+id,"title":"Commission %s" % duty.name,"progress":"%d cr" % int(duty.cost),"detail":str(duty.detail)}
	var mounted := {}
	for row: Dictionary in state.citadel_builds:
		var display:=str(row.get("display",""))
		if display.begins_with("trophy:"): mounted[display.trim_prefix("trophy:")]=true
	for trophy: Dictionary in state.get_trophy_record().rows:
		if trophy.earned and not mounted.has(str(trophy.id)):
			return {"id":"trophy:"+str(trophy.id),"title":"Display "+str(trophy.name),"progress":"EARNED","detail":"Mounting is cosmetic; its existing global perk remains active."}
	if not str(state.pinned_contract).is_empty(): return {"id":"contract:"+str(state.pinned_contract),"title":"Continue the pinned contract","progress":"TRACKED","detail":"Use the Market & Contracts tab for the current objective."}
	return {"id":"citadel:mastery","title":"Citadel operations ready","progress":"ALL SYSTEMS","detail":"Continue existing contracts, room services or optional duty orders."}
