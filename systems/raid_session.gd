class_name RaidSession
extends RefCounted
## Authoritative expedition lifecycle helper for Riftbound: Omni-Extraction (R1).
## Owned by GameState (no scene-tree singleton, no UI/Node/Resource/Callable retained in saved state).
## Enforces finite states: HOME -> COMMITTING -> ACTIVE -> SETTLING -> DEBRIEF -> HOME.

enum Phase {
	HOME,
	COMMITTING,
	ACTIVE,
	SETTLING,
	DEBRIEF,
}

const AMMO_CRATE_GRANTS: Dictionary = {
	"Ammo Crate": {"Kinetic": 60, "Energy": 45, "Shells": 16, "Heavy": 12},
	"Scrap Ammo Pack": {"Kinetic": 30, "Energy": 22, "Shells": 8, "Heavy": 6},
}

const MUTATOR_ALIASES: Dictionary = {
	"double_loot": "Double Loot",
	"Double Loot": "Double Loot",
	"blood_moon": "Blood Moon",
	"Blood Moon": "Blood Moon",
	"infinite_swarm": "Infinite Swarm",
	"Infinite Swarm": "Infinite Swarm",
	"melee_only": "Blade Mastery",
	"Blade Mastery": "Blade Mastery",
	"shrinking_fast": "Fast Collapse",
	"Fast Collapse": "Fast Collapse",
	"low_gravity": "Low Gravity",
	"Low Gravity": "Low Gravity",
	"overcharge": "Overcharge",
	"Overcharge": "Overcharge",
}

const RULE_SETTING_KEYS: Array[String] = [
	"move_speed", "jump_force", "max_health", "max_shield",
	"storm_duration", "extract_hold", "double_jump",
]

var phase: int = Phase.HOME
var active_run_id: int = 0
var next_run_number: int = 1
var outcome_locked: bool = false
var pending_save: bool = false
var pending_save_error: String = ""

var _departure_manifest: Dictionary = {}
var _departure_checkpoint: Dictionary = {}
var _pending_settlement_payload: Dictionary = {}
var _pending_summary: Dictionary = {}
var _committed_summary: Dictionary = {}
var _prev_run_number_before_commit: int = 1

# Run-local provenance counters (world acquisitions & departure snapshot)
var planned_route := ""
var opening_balance := 0
var field_earnings := 0
var field_expenses := 0
var tokens_spent := 0
var sale_complete := false
var contract_deltas := {}
var contracts_settled := false
var world_acquired_counts: Dictionary = {}


func get_phase_name() -> String:
	match phase:
		Phase.HOME: return "HOME"
		Phase.COMMITTING: return "COMMITTING"
		Phase.ACTIVE: return "ACTIVE"
		Phase.SETTLING: return "SETTLING"
		Phase.DEBRIEF: return "DEBRIEF"
		_: return "UNKNOWN"


func is_home() -> bool:
	return phase == Phase.HOME


func is_committing() -> bool:
	return phase == Phase.COMMITTING


func is_active() -> bool:
	return phase == Phase.ACTIVE


func is_settling() -> bool:
	return phase == Phase.SETTLING


func is_debrief() -> bool:
	return phase == Phase.DEBRIEF


func can_deploy() -> bool:
	return phase == Phase.HOME and not pending_save


func can_edit_home() -> bool:
	return phase == Phase.HOME


var treatment := {}
var treatment_sequence := 0

func reserved(place: String, item: String, qty: int) -> bool:
	return can_use_field_items() and treatment.get("source")==place and treatment.get("id")==item and GameState.get_compartment_dict(place).get(item,0)<=qty

func can_use_field_items() -> bool:
	return phase == Phase.ACTIVE and not outcome_locked


func can_import_save() -> bool:
	return phase == Phase.HOME


func is_run_current(run_id: int) -> bool:
	return run_id > 0 and run_id == active_run_id and phase == Phase.ACTIVE and not outcome_locked


func can_open_modal(target_modal: String, _station_id: String = "") -> bool:
	if phase == Phase.SETTLING or phase == Phase.DEBRIEF or phase == Phase.COMMITTING:
		return false
	if phase == Phase.ACTIVE:
		# All existing modal shells remain reachable when legally triggered (HubCommandModal
		# switches to Field Command View; CraftingGridModal locks to 2x2 unless physical workbench).
		return target_modal in [
			"HubCommandModal", "InventoryModal", "TacticalMapModal",
			"CraftingGridModal", "CraftingCodexModal", "FurnaceModal",
			"AnvilModal", "BrewingModal", "EnchantingModal", "LoomModal",
			"CookingModal", "ElectronicsModal", "FishingMinigame",
			"BlueprintModal", "ContraptionGarageModal", "ConstructionCatalog", "EstateConsole",
		]
	return true


func get_departure_manifest() -> Dictionary:
	return _departure_manifest.duplicate(true)


func get_departure_checkpoint() -> Dictionary:
	return _departure_checkpoint.duplicate(true)


func get_committed_summary() -> Dictionary:
	return _committed_summary.duplicate(true)


func get_pending_summary() -> Dictionary:
	return _pending_summary.duplicate(true)


func get_pending_settlement_payload() -> Dictionary:
	return _pending_settlement_payload.duplicate(true)


func get_manifest_field(key: String, default_val: Variant = null) -> Variant:
	if _departure_manifest.has(key):
		var v: Variant = _departure_manifest[key]
		if v is Dictionary:
			return (v as Dictionary).duplicate(true)
		if v is Array:
			return (v as Array).duplicate(true)
		return v
	return default_val


func get_durable_payload(live_payload: Dictionary) -> Dictionary:
	if phase in [Phase.COMMITTING, Phase.ACTIVE, Phase.SETTLING] and not _departure_checkpoint.is_empty():
		var checkpoint := _departure_checkpoint.duplicate(true)
		# Citadel machines consume only pre-paid inputs. During a raid they
		# deliver to their own trays, never live inventory or XP.
		if live_payload.has("workshop"): checkpoint.workshop = live_payload.workshop.duplicate(true)
		# Layout preferences and saved designs contain no field stock. Only stationary
		# energy may advance on the frozen estate during an expedition.
		for k in ["estate","custom_blueprints"]:
			if live_payload.has(k): checkpoint[k]=live_payload[k].duplicate(true)
		var charges := {}
		for r in live_payload.get("citadel_builds",[]):
			if r.has("charge") and r.has("id"): charges[int(r.id)]=r.charge
		for r in checkpoint.get("citadel_builds",[]):
			if charges.has(int(r.get("id",0))): r.charge=charges[int(r.id)]
		return checkpoint
	return live_payload.duplicate(true)


func clear_field_runtime() -> void:
	contract_deltas.clear()
	treatment = {}
	world_acquired_counts.clear()


func record_world_acquisition(item_name: String, qty: int) -> void:
	if qty <= 0 or item_name.is_empty():
		return
	if phase != Phase.ACTIVE:
		return
	world_acquired_counts[item_name] = int(world_acquired_counts.get(item_name, 0)) + qty


func begin_commit(manifest: Dictionary, checkpoint_payload: Dictionary) -> Dictionary:
	if not can_deploy():
		return {"ok": false, "error": "Cannot deploy from phase %s" % get_phase_name()}
	_prev_run_number_before_commit = next_run_number
	active_run_id = maxi(1, next_run_number)
	next_run_number = active_run_id + 1
	var m_copy: Dictionary = manifest.duplicate(true)
	m_copy["run_id"] = active_run_id
	_departure_manifest = m_copy
	_departure_checkpoint = checkpoint_payload.duplicate(true)
	_departure_checkpoint["next_run_number"] = next_run_number
	phase = Phase.COMMITTING
	contracts_settled = false
	outcome_locked = false
	pending_save = false
	pending_save_error = ""
	clear_field_runtime()
	return {"ok": true, "run_id": active_run_id}


func confirm_commit() -> bool:
	if phase != Phase.COMMITTING:
		return false
	opening_balance = GameState.credits
	field_earnings = 0
	field_expenses = 0
	tokens_spent = 0
	sale_complete = false
	phase = Phase.ACTIVE
	outcome_locked = false
	return true


func abort_commit() -> void:
	if phase != Phase.COMMITTING:
		return
	next_run_number = _prev_run_number_before_commit
	active_run_id = 0
	_departure_manifest.clear()
	_departure_checkpoint.clear()
	phase = Phase.HOME
	outcome_locked = false
	pending_save = false
	pending_save_error = ""


func request_outcome(run_id: int, reason: String) -> bool:
	if phase != Phase.ACTIVE or outcome_locked:
		return false
	if run_id <= 0 or run_id != active_run_id:
		return false
	if not (reason in ["EXTRACTED", "KIA", "ABANDONED"]):
		return false
	outcome_locked = true
	phase = Phase.SETTLING
	return true


func record_settlement_result(summary: Dictionary, settled_payload: Dictionary) -> void:
	if phase != Phase.SETTLING:
		return
	_pending_summary = summary.duplicate(true)
	_pending_settlement_payload = settled_payload.duplicate(true)


func mark_save_failed(error_msg: String) -> void:
	if phase != Phase.SETTLING:
		return
	pending_save = true
	pending_save_error = error_msg


func confirm_saved(summary_override: Dictionary = {}) -> bool:
	if phase != Phase.SETTLING:
		return false
	pending_save = false
	pending_save_error = ""
	if not summary_override.is_empty():
		_committed_summary = summary_override.duplicate(true)
	else:
		_committed_summary = _pending_summary.duplicate(true)
	_pending_summary.clear()
	_pending_settlement_payload.clear()
	_departure_checkpoint.clear()
	_departure_manifest.clear()
	clear_field_runtime()
	phase = Phase.DEBRIEF
	for row: Dictionary in _committed_summary.get("contracts",[]):
		ContractBoard.notify_saved(row)
	return true


func return_home() -> bool:
	if phase != Phase.DEBRIEF:
		return false
	phase = Phase.HOME
	active_run_id = 0
	outcome_locked = false
	pending_save = false
	pending_save_error = ""
	_committed_summary.clear()
	_pending_summary.clear()
	_pending_settlement_payload.clear()
	_departure_checkpoint.clear()
	_departure_manifest.clear()
	clear_field_runtime()
	return true


func reset_to_home(run_num: int = 1) -> void:
	planned_route = ""
	phase = Phase.HOME
	active_run_id = 0
	next_run_number = maxi(1, run_num)
	outcome_locked = false
	pending_save = false
	pending_save_error = ""
	_departure_manifest.clear()
	_departure_checkpoint.clear()
	_pending_settlement_payload.clear()
	_pending_summary.clear()
	_committed_summary.clear()
	clear_field_runtime()


static func validate_departure_config(biome_id: String, difficulty: String, mode_id: String, mutators: Array) -> Dictionary:
	var valid_biome: bool = false
	for b: Dictionary in Registry.BIOMES:
		if str(b.get("id", "")) == biome_id:
			valid_biome = true
			break
	if not valid_biome:
		return {"ok": false, "error": "Unknown biome '%s'. Select a valid sector before deploying." % biome_id}

	if not Registry.DIFFICULTIES.has(difficulty):
		return {"ok": false, "error": "Unknown difficulty '%s'. Select Standard, Veteran, Nightmare, or Chaos." % difficulty}

	var all_modes: Dictionary = RaidDirector.get_raid_modes()
	if not all_modes.has(mode_id):
		return {"ok": false, "error": "Unknown raid mode '%s'. Select a valid Raid Mode." % mode_id}
	var mode_spec: Dictionary = (all_modes[mode_id] as Dictionary).duplicate(true)

	var clean_muts: Array[String] = []
	for raw_m: Variant in mutators:
		var ms: String = str(raw_m).strip_edges()
		if ms.is_empty():
			continue
		var canon: String = str(MUTATOR_ALIASES.get(ms, ms))
		if not Registry.MUTATORS.has(canon):
			return {"ok": false, "error": "Unknown mutator '%s'. Clear invalid mutators before deploying." % ms}
		if not clean_muts.has(canon):
			clean_muts.append(canon)

	return {
		"ok": true,
		"error": "",
		"biome_id": biome_id,
		"difficulty": difficulty,
		"mode_id": mode_id,
		"mode_spec": mode_spec,
		"mutators": clean_muts,
	}


static func normalize_mutators_lossy(mutators: Array) -> Array[String]:
	var out: Array[String] = []
	for raw_m: Variant in mutators:
		var ms: String = str(raw_m).strip_edges()
		if ms.is_empty():
			continue
		var canon: String = str(MUTATOR_ALIASES.get(ms, ms))
		if Registry.MUTATORS.has(canon) and not out.has(canon):
			out.append(canon)
	return out


static func compute_success_fee(raid_kills: int, boss_defeated: bool, actual_exit: String, mode_credit_mult: float) -> Dictionary:
	var clamped_kills: int = clampi(raid_kills, 0, 10)
	var base_fee: int = 80
	var kill_fee: int = 15 * clamped_kills
	var boss_fee: int = 100 if boss_defeated else 0
	var exit_spec: Dictionary = Registry.EXTRACTION_TYPES.get(actual_exit, Registry.EXTRACTION_TYPES["Perimeter"])
	var exit_bonus: float = float(exit_spec.get("bonus", 0.0))
	var route_factor: float = (1.0 + exit_bonus) * maxf(0.1, mode_credit_mult)
	var total: int = int(round(float(base_fee + kill_fee + boss_fee) * route_factor))
	return {
		"base_fee": base_fee,
		"kill_fee": kill_fee,
		"boss_fee": boss_fee,
		"exit_type": actual_exit,
		"exit_bonus": exit_bonus,
		"mode_credit_mult": mode_credit_mult,
		"route_factor": snappedf(route_factor, 0.001),
		"total": total,
	}


static func compute_new_haul_and_fir(final_carried: Dictionary, packed_departure: Dictionary, world_acquired: Dictionary, raid_fir_budget: Dictionary) -> Dictionary:
	var new_haul: Dictionary = {}
	var fir_awarded: Dictionary = {}
	var returned_packed: Dictionary = {}

	for k_v: Variant in final_carried.keys():
		var item_name: String = str(k_v)
		var total_q: int = maxi(0, int(final_carried.get(item_name, 0)))
		if total_q <= 0:
			continue
		var packed_q: int = maxi(0, int(packed_departure.get(item_name, 0)))
		var excess: int = maxi(0, total_q - packed_q)
		var acq_q: int = maxi(0, int(world_acquired.get(item_name, 0)))
		var eligible_new: int = mini(excess, acq_q)
		var fir_cap: int = maxi(0, int(raid_fir_budget.get(item_name, 0)))
		var eligible_fir: int = mini(eligible_new, fir_cap)
		var returned_q: int = mini(total_q, packed_q)
		if eligible_new > 0:
			new_haul[item_name] = eligible_new
		if eligible_fir > 0:
			fir_awarded[item_name] = eligible_fir
		if returned_q > 0:
			returned_packed[item_name] = returned_q

	return {
		"new_haul": new_haul,
		"fir_awarded": fir_awarded,
		"returned_packed": returned_packed,
	}


static func resolve_legal_sources(phase_val: int, action: String) -> Array[String]:
	var out: Array[String] = []
	match action:
		"home_craft", "home_build", "home_upgrade", "home_repair", "home_purchase":
			if phase_val == Phase.HOME:
				out.assign(["stash"])
		"field_craft", "field_build", "field_repair", "field_prefab", "field_blueprint":
			if phase_val == Phase.ACTIVE:
				out.assign(["material_pouch", "raid_bag", "tactical_rig"])
		"field_skiff_token", "field_heal", "field_consumable":
			if phase_val == Phase.ACTIVE:
				out.assign(["tactical_rig", "raid_bag"])
		"home_heal":
			if phase_val == Phase.HOME:
				out.assign(["tactical_rig", "raid_bag", "meals_owned", "stash"])
		"field_drone":
			if phase_val == Phase.ACTIVE:
				out.assign(["raid_bag"])
		"home_consumable":
			if phase_val == Phase.HOME:
				out.assign(["potions_owned", "meals_owned", "gadgets_owned", "drones_owned", "stash"])
		_:
			if phase_val == Phase.ACTIVE:
				out.assign(["material_pouch", "raid_bag", "tactical_rig"])
			elif phase_val == Phase.HOME:
				out.assign(["stash"])
	return out
