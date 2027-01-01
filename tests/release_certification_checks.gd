extends RefCounted


func run(main: Node,gs: Node,expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	var starter_armor: String=gs.kit.armor_uid("Chest")
	expect.call(gs.session.is_home() and gs.credits==650 and gs.selected_difficulty=="Standard" and gs.unlocked_weapons.has("ar_vanguard"),"fresh certification starts from the released standard kit")
	main.load_raid()
	await main.get_tree().process_frame
	var extracted_run: int=gs.session.active_run_id
	expect.call(gs.session.is_active() and gs.session.get_manifest_field("difficulty")=="Standard" and extracted_run>0,"fresh standard deployment commits one authoritative manifest")
	gs.add_item_to_active_storage("Encrypted Hard Drive",1,true,true)
	expect.call(not SaveManager.get_durable_save_payload().stash.has("Encrypted Hard Drive"),"field acquisition is absent from active durable checkpoint")
	SaveManager.simulate_local_write_failure=true
	main.current_world.finish_raid_with_reason("EXTRACTED")
	SaveManager.simulate_local_write_failure=false
	var frozen: Dictionary=gs.session.get_pending_summary()
	expect.call(gs.session.is_settling() and gs.session.pending_save and frozen.reason=="EXTRACTED","failed extraction write freezes a single pending result")
	main.current_world.finish_raid_with_reason("EXTRACTED")
	main.post_raid_modal._on_retry_save()
	main.post_raid_modal._on_retry_save()
	var extracted: Dictionary=gs.session.get_committed_summary()
	expect.call(gs.session.is_debrief() and extracted.run_id==extracted_run and extracted.reason=="EXTRACTED" and gs.stash.get("Encrypted Hard Drive")==1 and gs.stash_fir_items.get("Encrypted Hard Drive")==1,"extraction retry banks haul and FiR once")
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.raids_completed==1 and gs.stash.get("Encrypted Hard Drive")==1 and gs.kit.armor_uid("Chest")==starter_armor,"extraction receipt reload preserves progress and exact starter armor")

	var expected_run: int=gs.session.next_run_number
	main.load_raid()
	await main.get_tree().process_frame
	var kia_run: int=gs.session.active_run_id
	gs.add_item_to_active_storage("Gold Bullion Bar",1,true,true)
	main.current_world.finish_raid_with_reason("KIA")
	var kia: Dictionary=gs.session.get_committed_summary()
	expect.call(kia_run==expected_run and kia.reason=="KIA" and int(kia.lost_items.get("Gold Bullion Bar",0))==1 and not gs.stash.has("Gold Bullion Bar"),"KIA records field loss without banking it")
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.raids_completed==1 and gs.stash.get("Gold Bullion Bar",0)==0 and gs.kit.armor_uid("Chest")==starter_armor,"KIA reload preserves completed progression and protected armor")

	expected_run=gs.session.next_run_number
	main.load_raid()
	await main.get_tree().process_frame
	var abandon_run: int=gs.session.active_run_id
	gs.add_item_to_active_storage("Gold Bullion Bar",1,true,true)
	main.current_world.request_abandon_raid()
	var abandoned: Dictionary=gs.session.get_committed_summary()
	expect.call(abandon_run==expected_run and abandoned.run_id==abandon_run and abandoned.reason=="ABANDONED" and not gs.stash.has("Gold Bullion Bar"),"abandon settles the current run and loses unprotected field cargo")
	main._on_debrief_return_citadel()
	expect.call(SaveManager.load_game() and gs.session.is_home() and gs.raids_completed==1 and gs.session.next_run_number==abandon_run+1 and gs.kit.armor_uid("Chest")==starter_armor,"abandon reload returns to a deployable profile with monotonic run identity")

	var next: Dictionary=gs.prepare_departure_commit()
	expect.call(next.ok and next.run_id==abandon_run+1,"certified profile can prepare its next legal deployment")
	gs.abort_departure_commit()
	main.load_citadel()
