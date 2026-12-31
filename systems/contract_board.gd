class_name ContractBoard
extends RefCounted
## Definitions and event index are shared. Profile state lives in GameState;
## preliminary progress belongs to the current expedition only.
const FIELD_EVENTS := ["kills","harvests","builds","bosses","vaults","lore"]
static var by_id := {}
static var by_event := {}

static func prepare() -> void:
	if not by_id.is_empty(): return
	for job: Dictionary in Registry.CONTRACTS:
		assert(not by_id.has(job.id))
		by_id[job.id] = job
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
	if GameState.pinned_contract == id: GameState.pinned_contract = ""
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
