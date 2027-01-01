extends RefCounted

const EXPECTED_IDS: Array[String] = [
	"c_kill_6", "c_harvest_5", "c_loot_400", "c_vault_1", "c_boss_1", "c_build_3",
	"c_deploy_4", "c_extract_1", "c_kill_12", "c_harvest_9", "c_splint_1", "c_lore_1",
]
const EXPECTED_EDGES: Dictionary = {
	"c_vault_1":"c_loot_400", "c_boss_1":"c_lore_1", "c_build_3":"c_splint_1",
	"c_deploy_4":"c_build_3", "c_kill_12":"c_kill_6", "c_harvest_9":"c_harvest_5",
}


func run(expect: Callable) -> void:
	var board: ContractBoard = ContractBoard.new()
	if not board.has_method("validate_catalog"):
		expect.call(false, "contract catalog has a persistent validator")
		return
	var valid: Dictionary = board.call("validate_catalog")
	expect.call(valid.get("ok", false), "current 12-contract catalog validates")
	expect.call(int(valid.get("max_depth", -1))==2, "catalog graph has three levels at maximum depth")
	expect.call(int(valid.get("sponsor_job_count",0))==5, "all five sponsor references validate")
	var ids: Array[String] = []
	var edges := {}
	for job: Dictionary in Registry.CONTRACTS:
		ids.append(str(job.get("id", "")))
		if job.has("requires"): edges[str(job.id)] = str(job.requires)
	ids.sort()
	var expected := EXPECTED_IDS.duplicate()
	expected.sort()
	expect.call(ids == expected and edges == EXPECTED_EDGES, "stable contract IDs and six existing prerequisite edges")
	expect.call(valid.get("route_owners", {}) == {
		"kills":"field", "harvests":"field", "builds":"field", "bosses":"field", "vaults":"field", "lore":"field",
		"extracts":"settlement", "loot_value":"settlement", "splints":"home",
	}, "all current event types have one declared owner")
	var unknown_type := _base_job()
	unknown_type.type = "crafted_in_orbit"
	expect.call(_has_error(board.call("validate_catalog", [unknown_type]), "unknown_type"), "validator rejects unknown route type")
	var duplicate := _base_job()
	expect.call(_has_error(board.call("validate_catalog", [duplicate, duplicate.duplicate(true)]), "duplicate_id"), "validator rejects duplicate stable ID")
	var bad_faction := _base_job()
	bad_faction.faction = "unregistered"
	expect.call(_has_error(board.call("validate_catalog", [bad_faction]), "unknown_faction"), "validator rejects unknown sponsor")
	var bad_target := _base_job()
	bad_target.target = 0
	expect.call(_has_error(board.call("validate_catalog", [bad_target]), "invalid_target"), "validator rejects non-positive target")
	var bad_reward := _base_job()
	bad_reward.credits = -1
	expect.call(_has_error(board.call("validate_catalog", [bad_reward]), "invalid_reward"), "validator rejects negative reward")
	var missing := _base_job()
	missing.requires = "absent"
	expect.call(_has_error(board.call("validate_catalog", [missing]), "missing_prerequisite"), "validator rejects missing prerequisite")
	var self_edge := _base_job()
	self_edge.requires = self_edge.id
	expect.call(_has_error(board.call("validate_catalog", [self_edge]), "self_prerequisite"), "validator rejects self prerequisite")
	var cycle_a := _base_job("cycle_a")
	var cycle_b := _base_job("cycle_b")
	cycle_a.requires = "cycle_b"
	cycle_b.requires = "cycle_a"
	expect.call(_has_error(board.call("validate_catalog", [cycle_a, cycle_b]), "dependency_cycle"), "validator rejects prerequisite cycles")


func _base_job(id: String = "synthetic") -> Dictionary:
	return {"id":id, "name":"Synthetic contract", "type":"kills", "target":1, "faction":"vanguard", "credits":1, "xp":1, "rep":1}


func _has_error(result: Dictionary, code: String) -> bool:
	for error: Dictionary in result.get("errors", []):
		if str(error.get("code", "")) == code: return true
	return false
