extends RefCounted


func run(gs: Node, expect: Callable) -> void:
	var primary_path: String=SaveManager.SAVE_PATH
	var backup_path: String=SaveManager.BACKUP_PATH
	gs.reset_to_fresh_defaults()
	var good_backup: Dictionary=gs.serialize()
	good_backup.credits=777
	good_backup.contract_progress={"future_cert_job":5}
	expect.call(_write(primary_path,"{invalid primary") and _write(backup_path,JSON.stringify(good_backup)),"write corrupt primary and valid recovery backup")
	SaveManager.simulate_local_write_failure=false
	expect.call(SaveManager.load_game() and gs.credits==777 and gs.contract_progress.get("future_cert_job")==5,"valid backup hydrates after corrupt primary")
	expect.call(SaveManager.last_recovery_status=="backup_recovered_primary_repaired","successful backup recovery reports repaired primary")
	var repaired: Variant=JSON.parse_string(FileAccess.get_file_as_string(primary_path))
	expect.call(repaired is Dictionary and int(repaired.get("credits",0))==777,"backup recovery repairs primary save")
	var backup_after_recovery: Variant=JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	expect.call(backup_after_recovery is Dictionary and int(backup_after_recovery.get("credits",0))==777,"backup remains valid during primary repair")
	gs.credits=778
	expect.call(SaveManager.save_game(),"save after backup recovery")
	var backup_after_save: Variant=JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	expect.call(backup_after_save is Dictionary and int(backup_after_save.get("credits",0))==777,"later save never rotates corruption over good backup")
	expect.call(SaveManager.load_game() and gs.credits==778,"post-recovery primary survives reload")

	var repair_failure_backup: Dictionary=gs.serialize()
	repair_failure_backup.credits=901
	_write(primary_path,"{still invalid")
	_write(backup_path,JSON.stringify(repair_failure_backup))
	SaveManager.simulate_local_write_failure=true
	expect.call(SaveManager.load_game() and gs.credits==901,"valid backup remains playable if primary repair write fails")
	expect.call(SaveManager.last_recovery_status=="backup_recovered_primary_repair_failed" and not SaveManager.last_local_ok,"failed backup repair is reported without blocking load")
	SaveManager.simulate_local_write_failure=false
	var preserved_backup: Variant=JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	expect.call(preserved_backup is Dictionary and int(preserved_backup.get("credits",0))==901,"failed repair leaves the known-good backup untouched")
	gs.credits=902
	expect.call(SaveManager.save_game(),"normal save can replace corrupt primary after recovery")
	expect.call(SaveManager.last_recovery_status=="backup_recovered_primary_saved","later successful save resolves backup recovery status")
	var recovered_backup: Variant=JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	expect.call(recovered_backup is Dictionary and int(recovered_backup.get("credits",0))==901,"normal save preserves backup after failed repair")

	var legacy: Dictionary=gs.serialize()
	legacy.schema_version=1
	legacy.erase("progression_state")
	legacy.credits=1234
	legacy.contract_progress={"c_extract_1":1,"future_cert_job":9}
	legacy.settings.muted=true
	expect.call(SaveManager.import_save_json(JSON.stringify(legacy)).ok,"representative schema-v1 profile imports")
	expect.call(SaveManager.load_game() and gs.schema_version==2 and gs.credits==1234 and gs.contract_progress.get("future_cert_job")==9 and gs.settings.muted,"legacy profile continues after migration and reload")

	gs.credits=1555
	_write(primary_path,"{invalid primary")
	_write(backup_path,"{invalid backup")
	expect.call(not SaveManager.load_game() and gs.credits==1555,"two malformed copies never hydrate or replace the live profile")
	var corrupt_primary_bytes: String=FileAccess.get_file_as_string(primary_path)
	var corrupt_backup_bytes: String=FileAccess.get_file_as_string(backup_path)
	expect.call(SaveManager.last_recovery_status=="invalid_primary_preserved" and not SaveManager.save_game(),"normal save is blocked while both save copies are corrupt")
	expect.call(FileAccess.get_file_as_string(primary_path)==corrupt_primary_bytes and FileAccess.get_file_as_string(backup_path)==corrupt_backup_bytes,"corrupt save bytes remain available for manual recovery")
	var explicit_import: Dictionary=gs.serialize()
	expect.call(SaveManager.import_save_json(JSON.stringify(explicit_import)).ok and SaveManager.load_game(),"explicit valid import replaces damaged profile")

	var cloud_profile: Dictionary=gs.serialize()
	cloud_profile.credits=1666
	_write(primary_path,"{invalid cloud primary")
	_write(backup_path,"{invalid cloud backup")
	expect.call(not SaveManager.load_game() and SaveManager.last_recovery_status=="invalid_primary_preserved","damaged local profile remains marked before cloud fallback")
	SaveManager.bump_profile_generation()
	SaveManager.simulate_local_write_failure=true
	var cloud_applied: bool=SaveManager.apply_cloud_hydration_result({"ok":true,"data":cloud_profile},SaveManager._profile_generation)
	expect.call(cloud_applied and gs.credits==1666 and SaveManager.last_recovery_status=="cloud_recovery_primary_repair_failed","validated cloud profile hydrates despite a failed local repair")
	SaveManager.simulate_local_write_failure=false
	expect.call(SaveManager.save_game() and SaveManager.last_local_ok,"normal save persists validated cloud state after repair retry")
	var cloud_primary: Variant=JSON.parse_string(FileAccess.get_file_as_string(primary_path))
	expect.call(cloud_primary is Dictionary and int(cloud_primary.get("credits",0))==1666,"cloud-recovered primary is valid after the next successful save")

	gs.credits=1555
	var future: Dictionary=gs.serialize()
	future.schema_version=3
	future.future_progression={"evolution_tracks":["preserve-me"]}
	var future_bytes: String=JSON.stringify(future)
	var older_backup: Dictionary=gs.serialize()
	older_backup.credits=432
	var older_backup_bytes: String=JSON.stringify(older_backup)
	_write(primary_path,future_bytes)
	_write(backup_path,older_backup_bytes)
	expect.call(not SaveManager.load_game() and gs.credits==1555,"future primary is rejected without loading older backup")
	expect.call(SaveManager.last_recovery_status=="unsupported_primary_preserved" and SaveManager.last_error.contains("newer schema"),"future primary reports unsupported schema")
	expect.call(FileAccess.get_file_as_string(primary_path)==future_bytes,"future primary bytes remain unchanged after rejected load")
	expect.call(not SaveManager.save_game() and FileAccess.get_file_as_string(primary_path)==future_bytes,"ordinary save cannot overwrite unsupported primary")
	expect.call(FileAccess.get_file_as_string(backup_path)==older_backup_bytes,"unsupported primary cannot rotate over the older backup")

	_write(primary_path,"{invalid primary")
	_write(backup_path,future_bytes)
	expect.call(not SaveManager.load_game() and gs.credits==1555,"future backup is rejected without hydrating unknown fields")
	expect.call(SaveManager.last_recovery_status=="unsupported_backup_preserved" and FileAccess.get_file_as_string(backup_path)==future_bytes,"future backup bytes remain unchanged")
	var invalid_primary_bytes: String=FileAccess.get_file_as_string(primary_path)
	expect.call(not SaveManager.save_game() and FileAccess.get_file_as_string(primary_path)==invalid_primary_bytes and FileAccess.get_file_as_string(backup_path)==future_bytes,"save cannot replace either path while only backup uses newer schema")
	_write(primary_path,JSON.stringify(gs.serialize()))
	_write(backup_path,"{invalid backup")
	expect.call(SaveManager.load_game() and SaveManager.last_recovery_status=="none","compatible profile load clears stale unsupported-schema status")
	expect.call(SaveManager.save_game() and SaveManager.last_local_ok,"compatible profile can save after newer file is replaced")


func _write(path: String, content: String) -> bool:
	var file: FileAccess=FileAccess.open(path,FileAccess.WRITE)
	if file==null: return false
	file.store_string(content)
	file.close()
	return true
