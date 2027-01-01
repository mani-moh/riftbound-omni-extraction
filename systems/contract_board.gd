class_name ContractBoard
extends RefCounted
## Definitions and event index are shared. Profile state lives in GameState;
## preliminary progress belongs to the current expedition only.
const FIELD_EVENTS := ["kills","harvests","builds","bosses","vaults","lore"]
const ROUTE_OWNERS: Dictionary = {
	"kills":"field", "harvests":"field", "builds":"field", "bosses":"field", "vaults":"field", "lore":"field",
	"extracts":"settlement", "loot_value":"settlement", "splints":"home",
}
static var by_id := {}
static var by_event := {}
static var next_stage := {}


func validate_catalog(definitions: Array = Registry.CONTRACTS) -> Dictionary:
	var errors: Array[Dictionary] = []
	var ids := {}
	var edges := {}
	var factions := {}
	for faction: Dictionary in Registry.FACTIONS:
		factions[str(faction.get("id", ""))] = true
	for row_index: int in definitions.size():
		var raw: Variant = definitions[row_index]
		if not raw is Dictionary:
			errors.append({"code":"invalid_row", "row":row_index})
			continue
		var job: Dictionary = raw as Dictionary
		var id_value: Variant = job.get("id", null)
		var id: String = str(id_value) if id_value is String else ""
		if id.is_empty() or id.length() > 64:
			errors.append({"code":"invalid_id", "row":row_index})
		elif ids.has(id):
			errors.append({"code":"duplicate_id", "id":id})
		else:
			ids[id] = true
		var event_value: Variant = job.get("type", null)
		var event: String = str(event_value) if event_value is String else ""
		if not ROUTE_OWNERS.has(event): errors.append({"code":"unknown_type", "id":id, "type":event})
		var faction_value: Variant = job.get("faction", null)
		var faction: String = str(faction_value) if faction_value is String else ""
		if not factions.has(faction): errors.append({"code":"unknown_faction", "id":id, "faction":faction})
		var target: Variant = job.get("target", null)
		if typeof(target) != TYPE_INT or int(target) <= 0: errors.append({"code":"invalid_target", "id":id})
		for reward_key: String in ["credits", "xp", "rep"]:
			var reward: Variant = job.get(reward_key, null)
			if typeof(reward) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(reward)) or float(reward) < 0.0:
				errors.append({"code":"invalid_reward", "id":id, "field":reward_key})
		if job.has("requires"):
			var prerequisite_value: Variant = job["requires"]
			var prerequisite: String = str(prerequisite_value) if prerequisite_value is String else ""
			if prerequisite.is_empty():
				errors.append({"code":"invalid_prerequisite", "id":id})
			elif prerequisite == id:
				errors.append({"code":"self_prerequisite", "id":id})
			else:
				edges[id] = prerequisite
	for id: String in edges:
		if not ids.has(edges[id]): errors.append({"code":"missing_prerequisite", "id":id, "requires":edges[id]})
	var sponsor_jobs := {}
	for offer: Dictionary in CitadelMarket.EXTRA:
		if not offer.has("job"): continue
		var offer_id := str(offer.get("id", ""))
		var job_id := str(offer.get("job", ""))
		if not ids.has(job_id):
			errors.append({"code":"unknown_sponsor_job", "offer":offer_id, "job":job_id})
			continue
		if str(offer.get("sponsor", "")) != str(definitions.filter(func(row: Variant) -> bool: return row is Dictionary and str(row.get("id", "")) == job_id)[0].get("faction", "")):
			errors.append({"code":"sponsor_faction_mismatch", "offer":offer_id, "job":job_id})
		sponsor_jobs[job_id] = true

	var indegree := {}
	var children := {}
	var depth := {}
	for id: String in ids.keys(): indegree[id] = 0
	for id: String in edges:
		var prerequisite: String = str(edges[id])
		if ids.has(prerequisite):
			indegree[id] = int(indegree[id]) + 1
			if not children.has(prerequisite): children[prerequisite] = []
			(children[prerequisite] as Array).append(id)
	var ready: Array[String] = []
	for id: String in indegree:
		if int(indegree[id]) == 0:
			ready.append(id)
			depth[id]=0
	var visited := 0
	var max_depth := 0
	while not ready.is_empty():
		var current: String = ready.pop_back()
		visited += 1
		max_depth=maxi(max_depth,int(depth.get(current,0)))
		for child: String in children.get(current, []):
			indegree[child] = int(indegree[child]) - 1
			depth[child]=maxi(int(depth.get(child,0)),int(depth[current])+1)
			if int(indegree[child]) == 0: ready.append(child)
	if visited < ids.size(): errors.append({"code":"dependency_cycle"})
	return {"ok":errors.is_empty(), "errors":errors, "route_owners":ROUTE_OWNERS.duplicate(true), "count":definitions.size(), "dependency_count":edges.size(), "max_depth":max_depth, "sponsor_job_count":sponsor_jobs.size()}

static func prepare() -> void:
	if not by_id.is_empty(): return
	var validation: Dictionary = ContractBoard.new().validate_catalog()
	if not bool(validation.get("ok", false)):
		push_error("Invalid contract catalog: %s" % str(validation.get("errors", [])))
		return
	for job: Dictionary in Registry.CONTRACTS:
		assert(not by_id.has(job.id))
		by_id[job.id] = job
		if job.has("requires"): next_stage[job.requires] = job
		if not by_event.has(job.type): by_event[job.type] = []
		by_event[job.type].append(job)

static func eligible(job: Dictionary) -> bool:
	if job.is_empty() or job.id in GameState.completed_contracts: return false
	# Older saves could progress later stages in parallel. Honor that work.
	return not job.has("requires") or job.requires in GameState.completed_contracts or GameState.contract_progress.get(job.id,0) > 0

static func restore(data: Dictionary) -> void:
	prepare()
	var paid := {}
	if data.get("completed_contracts") is Array:
		for id in data.completed_contracts:
			if id is String and not id.is_empty() and not paid.has(id):
				paid[id] = true
				GameState.completed_contracts.append(id)
	if data.get("contract_progress") is Dictionary:
		for id in data.contract_progress:
			var value: Variant = data.contract_progress[id]
			if not id is String or typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value): continue
			var target: int = by_id.get(id,{}).get("target",2147483647)
			GameState.contract_progress[id] = clampi(int(value),0,target if paid.has(id) else target-1)
	var pin := str(data.get("pinned_contract",""))
	if eligible(by_id.get(pin,{})): GameState.pinned_contract = pin

static func add_field(event: String, amount: int, run_id: int) -> void:
	if not GameState.session.is_run_current(run_id) or amount <= 0 or event not in FIELD_EVENTS: return
	prepare()
	for job: Dictionary in by_event.get(event,[]):
		if not eligible(job): continue
		var banked := int(GameState.contract_progress.get(job.id,0))
		var pending := GameState.session.contract_deltas
		var previous := int(pending.get(job.id,0))
		var room := int(job.target)-banked-previous
		if room <= 0: continue
		pending[job.id] = previous+mini(room,amount)
		EventBus.contract_updated.emit(job.id,banked+pending[job.id],job.target,false)
		# One event source advances a single stage, even for imported parallel progress.
		break

static func _bank(id: String, amount: int) -> Dictionary:
	var job: Dictionary = by_id[id]
	var total := mini(job.target,int(GameState.contract_progress.get(id,0))+mini(amount,job.target))
	GameState.contract_progress[id] = total
	var row := {"id":id,"name":job.name,"faction":job.faction,"progress":total,"target":job.target,"credits":0,"xp":0,"rep":0}
	if total < job.target: return row
	GameState.completed_contracts.append(id)
	if GameState.pinned_contract == id:
		var follow: Dictionary = next_stage.get(id,{})
		GameState.pinned_contract = follow.id if eligible(follow) else ""
	GameState.credits += job.credits
	row.credits = job.credits
	row.xp = GameState.add_xp(job.xp,"Exploration")
	row.rep = job.rep
	GameState.faction_rep[job.faction] += job.rep
	return row

static func bank_splint() -> Dictionary:
	prepare()
	if not GameState.session.can_edit_home() or not eligible(by_id.c_splint_1): return {}
	return _bank("c_splint_1",1)

static func settle(haul: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not GameState.session.is_settling() or GameState.session.contracts_settled: return rows
	GameState.session.contracts_settled = true
	prepare()
	var pending := GameState.session.contract_deltas.duplicate()
	for event: String in ["extracts","loot_value"]:
		var amount := 1 if event == "extracts" else haul
		if amount <= 0: continue
		for job: Dictionary in by_event.get(event,[]):
			if eligible(job): pending[job.id] = amount
	for id: String in pending:
		if eligible(by_id.get(id,{})): rows.append(_bank(id,pending[id]))
	return rows

static func notify_saved(row: Dictionary) -> void:
	EventBus.contract_updated.emit(row.id,row.progress,row.target,row.progress >= row.target)

const HINTS := {
	"kills":"Defeat hostiles in a raid.", "builds":"Place new modules in the field. Moving modules does not count.",
	"harvests":"Use your multitool on surveyed nodes. Make room for the yield.",
	"extracts":"Complete any extraction route.", "loot_value":"Bring home new loot. Packed goods do not count.",
	"vaults":"Survey a vault and hack it or use a keycard.", "bosses":"Track the sector apex on the map.",
	"lore":"Survey the terminal near 18 / −22 and interact.", "splints":"Citadel workbench • 2 Wood + 1 Iron."
}
const MAP_KIND := {"harvests":"resource","lore":"lore","vaults":"vault","bosses":"boss","extracts":"extract","loot_value":"extract"}

static func tracked() -> Dictionary:
	prepare()
	var selected: Dictionary = by_id.get(GameState.pinned_contract,{})
	if eligible(selected): return selected
	for follow: Dictionary in next_stage.values():
		if eligible(follow): return follow
	for job: Dictionary in Registry.CONTRACTS:
		if job.type != "splints" and eligible(job): return job
	return {}

static func progress(job: Dictionary) -> int:
	return int(GameState.contract_progress.get(job.id,0))+int(GameState.session.contract_deltas.get(job.id,0))

static func marker_kind() -> String:
	var job := tracked()
	if job.is_empty(): return ""
	return "extract" if progress(job) >= job.target else MAP_KIND.get(job.type,"")

const NEXT_ACTION := {
	"kills":"Hunt hostiles", "builds":"Place modules", "harvests":"Use multitool",
	"extracts":"Reach an exit", "loot_value":"Extract new loot", "vaults":"Survey a vault",
	"bosses":"Track apex", "lore":"Survey terminal"
}

static func ticker() -> String:
	var job := tracked()
	if job.is_empty(): return ""
	if job.type == "splints": return "Pinned • Field Splint • craft at home"
	var count := progress(job)
	var prefix := "Pinned" if GameState.pinned_contract == job.id else "Auto"
	if count >= job.target: prefix += " • Extract"
	elif job.type == "loot_value": prefix += " • Banked"
	var hint: String = NEXT_ACTION.get(job.type,"") if count < job.target else ""
	return "%s • %s %d/%d%s" % [prefix,job.name,count,job.target," • "+hint if hint != "" else ""]

static func sponsor_name(id: String) -> String:
	for faction: Dictionary in Registry.FACTIONS:
		if faction.id == id: return faction.name
	return id

static func losses() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: String in GameState.session.contract_deltas:
		var job: Dictionary = by_id[id]
		rows.append({"name":job.name,"lost":GameState.session.contract_deltas[id],"kept":GameState.contract_progress.get(id,0),"target":job.target})
	return rows
