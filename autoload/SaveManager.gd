extends Node
## Local-first persistence (user://riftbound_save_v2.json, schema v2) with .bak backup,
## quota-safe rollback, PillowfortStorage web sync, durable checkpoint selection, and Export/Import JSON.

const SAVE_PATH: String = "user://riftbound_save_v2.json"
const BACKUP_PATH: String = "user://riftbound_save_v2.bak"
const CLOUD_KEY: String = "riftbound_save_v2"
const SCHEMA_VERSION: int = 2

var _unsub_auto_save: Callable
var last_save_ok: bool = true
var last_local_ok: bool = true
var last_cloud_status: String = "idle" # "idle" | "pending" | "synced" | "unavailable" | "error"
var last_error: String = ""
var cloud_hydration_pending: bool = false
var _profile_generation: int = 0
var simulate_local_write_failure: bool = false # Used by detached diagnostics only
var diagnostics_only: bool = false


func _ready() -> void:
	load_game()
	_register_auto_save()


func _exit_tree() -> void:
	if _unsub_auto_save.is_valid():
		_unsub_auto_save.call()


func bump_profile_generation() -> void:
	_profile_generation += 1


func get_durable_save_payload() -> Dictionary:
	var live: Dictionary = GameState.serialize()
	var payload: Dictionary = GameState.session.get_durable_payload(live)
	payload["schema_version"] = SCHEMA_VERSION
	return payload


func _register_auto_save() -> void:
	if has_node("/root/PillowfortStorage"):
		_unsub_auto_save = PillowfortStorage.on_auto_save(func(_reason: String) -> Dictionary:
			return {CLOUD_KEY: get_durable_save_payload()}
		, {"intervalMs": 15000})


func save_game(payload_override: Dictionary = {}) -> bool:
	var payload: Dictionary = payload_override.duplicate(true) if not payload_override.is_empty() else get_durable_save_payload()
	payload["schema_version"] = SCHEMA_VERSION
	var json_str: String = JSON.stringify(payload, "\t")
	if json_str.is_empty():
		last_save_ok = false
		last_local_ok = false
		last_error = "Serialization failed"
		return false

	if simulate_local_write_failure:
		last_save_ok = false
		last_local_ok = false
		last_error = "Simulated local write failure"
		return false

	# Insurance and settlement fixtures exercise serialization, never local or cloud writes.
	if diagnostics_only:
		return JSON.parse_string(json_str) is Dictionary

	# Backup existing file before writing
	if FileAccess.file_exists(SAVE_PATH):
		var old_content: String = FileAccess.get_file_as_string(SAVE_PATH)
		if not old_content.is_empty():
			var bak_file: FileAccess = FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
			if bak_file != null:
				bak_file.store_string(old_content)
				bak_file.close()

	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		last_save_ok = false
		last_local_ok = false
		last_error = "Failed to open save file for writing"
		_rollback_from_backup()
		return false

	f.store_string(json_str)
	f.close()

	# Verify written file parses cleanly; rollback on failure
	var verify: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (verify is Dictionary):
		last_save_ok = false
		last_local_ok = false
		last_error = "Save verification failed; rolled back"
		_rollback_from_backup()
		return false

	last_local_ok = true
	last_save_ok = true
	last_error = ""

	# Sync to PillowfortStorage when running in web player; track cloud status separately
	if OS.has_feature("web") and has_node("/root/PillowfortStorage"):
		last_cloud_status = "pending"
		_sync_to_cloud_async(payload)
	else:
		last_cloud_status = "unavailable"
	return true


func _sync_to_cloud_async(payload: Dictionary) -> void:
	var res: Dictionary = await PillowfortStorage.set_value(CLOUD_KEY, payload)
	if bool(res.get("ok", false)):
		last_cloud_status = "synced"
	else:
		last_cloud_status = "error"


func load_game() -> bool:
	var loaded: Dictionary = {}
	if FileAccess.file_exists(SAVE_PATH):
		var raw: String = FileAccess.get_file_as_string(SAVE_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary and EstateData.valid_import(parsed) and WorkshopJobs.valid_save(parsed,GameState.workshop.recipes):
			loaded = parsed
		elif FileAccess.file_exists(BACKUP_PATH):
			var bak_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BACKUP_PATH))
			if bak_parsed is Dictionary and EstateData.valid_import(bak_parsed) and WorkshopJobs.valid_save(bak_parsed,GameState.workshop.recipes):
				loaded = bak_parsed

	if not loaded.is_empty():
		var migrated: Dictionary = migrate_save(loaded)
		bump_profile_generation()
		GameState.hydrate(migrated)
		return true

	if OS.has_feature("web") and has_node("/root/PillowfortStorage"):
		cloud_hydration_pending = true
		last_cloud_status = "pending"
		_load_from_cloud_async(_profile_generation)
	else:
		last_cloud_status = "unavailable"
	return false


func _load_from_cloud_async(expected_gen: int) -> void:
	var res: Dictionary = await PillowfortStorage.get_value(CLOUD_KEY, null)
	apply_cloud_hydration_result(res, expected_gen)


func apply_cloud_hydration_result(res: Dictionary, expected_gen: int) -> bool:
	cloud_hydration_pending = false
	if expected_gen != _profile_generation or not GameState.session.is_home():
		# Ignore stale late cloud completion once a different profile or run has been chosen
		return false
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		if not EstateData.valid_import(res.data) or not WorkshopJobs.valid_save(res.data,GameState.workshop.recipes):
			last_cloud_status = "error"
			return false
		last_cloud_status = "synced"
		var migrated: Dictionary = migrate_save(res["data"])
		bump_profile_generation()
		GameState.hydrate(migrated)
		EventBus.home_profile_replaced.emit()
		return true
	last_cloud_status = "unavailable" if bool(res.get("ok", false)) else "error"
	return false


func _rollback_from_backup() -> void:
	if not FileAccess.file_exists(BACKUP_PATH):
		return
	var bak_str: String = FileAccess.get_file_as_string(BACKUP_PATH)
	if bak_str.is_empty():
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(bak_str)
		f.close()


func migrate_save(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var ver: int = int(out.get("schema_version", 1))
	if ver < 2:
		if not out.has("essence"):
			out["essence"] = 120
		if not out.has("earned_trophies"):
			out["earned_trophies"] = []
		if not out.has("custom_blueprints"):
			out["custom_blueprints"] = []
	out["schema_version"] = SCHEMA_VERSION

	# Safe backward-compatible defaults for both v1 and existing schema v2 saves.
	# Never overwrite legitimate empty dictionaries/arrays or zero quantities!
	if not out.has("tactical_rig"):
		out["tactical_rig"] = {"Field Medkit": 1, "Bandage Roll": 2, "Nano-Shield Cell": 1}
	if not out.has("raid_bag"):
		out["raid_bag"] = {}
	if not out.has("safe_pocket"):
		out["safe_pocket"] = {}
	if not out.has("material_pouch"):
		out["material_pouch"] = {}
	if not out.has("packed_stash_fir"):
		out["packed_stash_fir"] = {}
	if not out.has("armor_durability"):
		out["armor_durability"] = {"Helm": 100.0, "Chest": 100.0, "Boots": 100.0}
	if not out.has("selected_biome"):
		out["selected_biome"] = "shattered_metropolis"
	if not out.has("selected_difficulty"):
		out["selected_difficulty"] = "Standard"
	if not out.has("selected_raid_mode"):
		out["selected_raid_mode"] = "tactical_extraction"
	if not out.has("selected_mutators"):
		out["selected_mutators"] = []
	elif out["selected_mutators"] is Array:
		out["selected_mutators"] = RaidSession.normalize_mutators_lossy(out["selected_mutators"])
	if not out.has("next_run_number"):
		out["next_run_number"] = 1
	if not out.has("furnace_queue"):
		out["furnace_queue"] = []
	if not out.has("furnace_fuel_remaining"):
		out["furnace_fuel_remaining"] = 0.0
	if not out.has("furnace_fuel_speed"):
		out["furnace_fuel_speed"] = 1.0
	if not out.has("furnace_high_temp"):
		out["furnace_high_temp"] = false
	if not out.has("brewing_queue"):
		out["brewing_queue"] = []
	if not out.has("insurance_record"):
		out["insurance_record"] = {}
	if not out.has("discovered_weapons") and out.get("unlocked_weapons") is Array:
		out["discovered_weapons"] = (out["unlocked_weapons"] as Array).duplicate()
	if not out.has("discovered_armor") and out.get("unlocked_armor") is Dictionary:
		out["discovered_armor"] = (out["unlocked_armor"] as Dictionary).duplicate(true)
	return out


func validate_import_candidate(parsed: Variant) -> Dictionary:
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Invalid JSON format (expected object)"}
	var d: Dictionary = parsed as Dictionary
	if not d.has("workshop") and d.has("citadel_builds") and d.citadel_builds is Array:
		d = d.duplicate(true)
		EstateData.normalize_machine_ids(d.citadel_builds)
	var ver: int = int(d.get("schema_version", 0))
	if ver < 1 or ver > SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported schema_version: %d" % ver}
	if d.has("stash") and not (d["stash"] is Dictionary):
		return {"ok": false, "error": "Malformed stash field"}
	if d.has("unlocked_weapons") and not (d["unlocked_weapons"] is Array):
		return {"ok": false, "error": "Malformed unlocked_weapons field"}
	if d.has("settings") and not (d["settings"] is Dictionary):
		return {"ok": false, "error": "Malformed settings field"}
	if not EstateData.valid_import(d) or not WorkshopJobs.valid_save(d,GameState.workshop.recipes):
		return {"ok":false,"error":"Invalid workstation queue, fuel or output data"}
	if d.has("equipment_kit"):
		if not d.equipment_kit is Dictionary or d.equipment_kit.get("version") != 1:
			return {"ok":false,"error":"Unsupported equipment data"}
		for key: String in ["magazines","origins","worn","stored_condition","armor_extensions","layouts","shortcuts"]:
			if not d.equipment_kit.get(key,{}) is Dictionary:
				return {"ok":false,"error":"Malformed equipment: " + key}
		for uid in d.equipment_kit.get("armor_extensions",{}):
			if Registry.armor_catalog.models.has(uid.get_slice("~",0)) and not ArmorCatalog.valid_extension(d.equipment_kit.armor_extensions[uid]):
				return {"ok":false,"error":"Malformed armor progression"}
	return {"ok": true, "data": migrate_save(d)}


func export_save_json() -> String:
	var payload: Dictionary = get_durable_save_payload()
	return JSON.stringify(payload, "  ")


func import_save_json(json_text: String) -> Dictionary:
	if not GameState.session.can_import_save():
		return {"ok": false, "error": "Save import is only allowed in the Citadel (HOME)."}
	var parsed: Variant = JSON.parse_string(json_text)
	var v: Dictionary = validate_import_candidate(parsed)
	if not bool(v["ok"]):
		return {"ok": false, "error": str(v["error"])}
	var prev_backup: Dictionary = GameState.serialize()
	var migrated: Dictionary = v["data"] as Dictionary
	bump_profile_generation()
	GameState.hydrate(migrated)
	var saved: bool = save_game()
	if not saved:
		GameState.hydrate(prev_backup)
		return {"ok": false, "error": last_error}
	EventBus.home_profile_replaced.emit()
	return {"ok": true, "error": ""}
