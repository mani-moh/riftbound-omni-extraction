extends RefCounted


func run(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	var fresh: Dictionary=gs.serialize()
	expect.call(fresh.has("onboarding_state"),"schema-v2 profile stores optional onboarding progress")
	expect.call(fresh.has("accessibility"),"schema-v2 profile stores optional accessibility preferences")
	for method_name: String in ["get_tutorial_snapshot","start_tutorial","complete_tutorial_step","skip_tutorial","pause_tutorial","replay_tutorial","update_accessibility"]:
		expect.call(gs.has_method(method_name),"GameState exposes "+method_name)
	var catalog_script: Script=load("res://systems/control_catalog.gd") as Script
	expect.call(catalog_script!=null,"stable ControlCatalog exists")
	if catalog_script==null: return
	var catalog: RefCounted=catalog_script.new() as RefCounted
	expect.call(catalog.has_method("validate_defaults") and catalog.has_method("bindings") and catalog.has_method("apply_override"),"control catalog validates and applies input bindings")
	if not catalog.has_method("validate_defaults"): return
	var defaults: Dictionary=catalog.call("validate_defaults")
	expect.call(defaults.get("ok",false),"current defaults agree with InputMap and supplemental handlers")
	var accessibility: Dictionary=gs.serialize().get("accessibility",{})
	for key: String in ["text_scale","high_contrast","reduced_motion","reduced_flashes","touch_scale","touch_opacity","touch_handedness"]:
		expect.call(accessibility.has(key),"accessibility preference exists: "+key)

	var began: Dictionary=gs.start_tutorial()
	expect.call(began.get("ok",false) and gs.get_tutorial_snapshot().step_id=="citadel_interact","first session starts with Citadel interaction lesson")
	var after_first: Dictionary=gs.serialize()
	var completed: Dictionary=gs.complete_tutorial_step("citadel_interact")
	expect.call(completed.get("ok",false) and gs.get_tutorial_snapshot().step_id=="prepare_kit","tutorial advances through stable step ID")
	SaveManager.simulate_local_write_failure=true
	var failed: Dictionary=gs.complete_tutorial_step("prepare_kit")
	SaveManager.simulate_local_write_failure=false
	expect.call(not failed.get("ok",false) and gs.get_tutorial_snapshot().step_id=="prepare_kit","failed tutorial save restores the prior step")
	var skipped: Dictionary=gs.skip_tutorial()
	expect.call(skipped.get("ok",false) and gs.get_tutorial_snapshot().status=="skipped","skip is immediate and durable")
	expect.call(gs.start_tutorial().get("ok",false)==false,"skipped tutorial does not restart at fresh launch")
	expect.call(gs.replay_tutorial().get("ok",false) and gs.get_tutorial_snapshot().step_id=="citadel_interact","Guidebook replay restarts at step one")
	var legacy: Dictionary=after_first.duplicate(true)
	legacy.erase("onboarding_state")
	legacy.erase("accessibility")
	gs.hydrate(legacy)
	expect.call(gs.get_tutorial_snapshot().status=="not_started" and gs.serialize().accessibility.text_scale==1.0,"legacy profile gets unforced tutorial and readable defaults")
	var future: Dictionary=gs.serialize()
	future.onboarding_state={"status":"active","step_id":"new_future_lesson","completed_steps":["new_future_lesson"],"eligible":true}
	future.accessibility.future_assist={"enabled":true,"mode":"extended"}
	gs.hydrate(future)
	var hydrated: Dictionary=gs.serialize()
	expect.call(hydrated.onboarding_state.step_id=="new_future_lesson","unknown future guide step survives hydration: "+str(hydrated.onboarding_state))
	expect.call(hydrated.accessibility.get("future_assist",{}).get("mode","")=="extended","unknown future accessibility preference survives hydration: "+str(hydrated.accessibility))

	var jump_before: Array[String]=_binding_signature(catalog,"jump")
	var move_events: Array=catalog.call("bindings","move_forward")
	var collision: Dictionary=catalog.call("apply_override","jump",move_events[0])
	expect.call(not collision.get("ok",false) and collision.get("conflict_action","")=="move_forward" and _binding_signature(catalog,"jump")==jump_before,"binding conflict names the occupied action without overwriting it")
	var remap: Dictionary=catalog.call("apply_override","jump",InputEventKey.new())
	expect.call(not remap.get("ok",false) and _binding_signature(catalog,"jump")==jump_before,"unsupported empty binding is rejected")
	var guide_key:=InputEventKey.new(); guide_key.keycode=KEY_F11
	var saved_binding: Dictionary=catalog.call("apply_override","jump",guide_key)
	expect.call(saved_binding.get("ok",false) and gs.control_bindings.has("jump") and _binding_signature(catalog,"jump").has("F11"),"valid key binding updates the live map and saves its stable event data")
	var save_snapshot: Dictionary=gs.control_bindings.duplicate(true)
	var failed_key:=InputEventKey.new(); failed_key.keycode=KEY_F10
	SaveManager.simulate_local_write_failure=true
	var failed_binding: Dictionary=catalog.call("apply_override","jump",failed_key)
	SaveManager.simulate_local_write_failure=false
	expect.call(not failed_binding.get("ok",false) and gs.control_bindings==save_snapshot and _binding_signature(catalog,"jump").has("F11"),"failed binding write restores live and persisted mappings")
	var swapped: Dictionary=catalog.call("swap_bindings","jump","interact")
	expect.call(swapped.get("ok",false) and _binding_signature(catalog,"jump").has("E") and _binding_signature(catalog,"interact").has("F11"),"safe binding conflict offers an atomic swap")
	catalog.call("apply_saved_overrides",gs.control_bindings)
	expect.call(_binding_signature(catalog,"jump").has("E") and _binding_signature(catalog,"interact").has("F11"),"saved swapped controls hydrate together without default collisions")
	var reset: Dictionary=catalog.call("restore_defaults")
	expect.call(reset.get("ok",false) and _binding_signature(catalog,"jump").has("Space") and gs.control_bindings.is_empty(),"restore defaults clears saved overrides and reapplies project bindings")
	var isolated: Dictionary={"jump":[{"kind":"key","keycode":KEY_F11}]}
	catalog.call("apply_saved_overrides",isolated)
	expect.call(_binding_signature(catalog,"jump").has("F11"),"new profile applies its saved binding")
	catalog.call("apply_saved_overrides",{})
	expect.call(_binding_signature(catalog,"jump").has("Space") and not _binding_signature(catalog,"jump").has("F11"),"profile switch clears prior live bindings before applying defaults")
	var malformed: Dictionary={"jump":[{"kind":"key","keycode":int((move_events[0] as InputEventKey).keycode)}]}
	var forward_before_hydrate: Array[String]=_binding_signature(catalog,"move_forward")
	catalog.call("apply_saved_overrides",malformed)
	var jump_after_hydrate: Array[String]=_binding_signature(catalog,"jump")
	var forward_after_hydrate: Array[String]=_binding_signature(catalog,"move_forward")
	expect.call(jump_after_hydrate==jump_before and forward_after_hydrate==forward_before_hydrate,"hydrating conflicting binding preserves defaults: jump="+str(jump_after_hydrate)+" move="+str(forward_after_hydrate))
	var text_update: Dictionary=gs.update_accessibility({"text_scale":1.3,"high_contrast":true,"reduced_motion":true,"reduced_flashes":true,"touch_scale":1.1,"touch_opacity":0.6,"touch_handedness":"left"})
	expect.call(text_update.get("ok",false) and is_equal_approx(gs.serialize().accessibility.text_scale,1.3),"accessibility preview settings persist")
	var bad_accessibility: Dictionary=gs.update_accessibility({"text_scale":9.0,"touch_scale":0.1,"touch_opacity":2.0,"touch_handedness":"up"})
	expect.call(not bad_accessibility.get("ok",false) and is_equal_approx(gs.serialize().accessibility.text_scale,1.3),"invalid preference values leave applied settings unchanged")
	var prior_accessibility: Dictionary=gs.accessibility.duplicate(true)
	SaveManager.simulate_local_write_failure=true
	var failed_accessibility: Dictionary=gs.update_accessibility({"high_contrast":true})
	SaveManager.simulate_local_write_failure=false
	expect.call(not failed_accessibility.get("ok",false) and gs.accessibility==prior_accessibility,"failed accessibility save restores the applied preference snapshot")
	await _tutorial_journey(main,gs,expect)


func _binding_signature(catalog: RefCounted,action: String) -> Array[String]:
	var signature: Array[String]=[]
	for event: InputEvent in catalog.call("bindings",action): signature.append(str(catalog.call("describe_event",event)))
	return signature


func _tutorial_journey(main, gs, expect: Callable) -> void:
	gs.reset_to_fresh_defaults()
	main.load_citadel()
	await main.get_tree().process_frame
	gs.start_tutorial()
	var tutorial_script: Script=load("res://systems/tutorial_engine.gd") as Script
	for step_id: String in ["citadel_interact","prepare_kit","choose_deploy","survey_cache","track_extraction","return_and_craft"]:
		var snapshot: Dictionary=gs.get_tutorial_snapshot()
		var definition: Dictionary={}
		if tutorial_script!=null:
			var engine: RefCounted=tutorial_script.new() as RefCounted
			definition=engine.call("definition",step_id)
		expect.call(snapshot.step_id==step_id and definition.has("trigger"),"tutorial exposes reachable step "+step_id)
		main.call("_observe_tutorial",str(definition.get("trigger","")))
		expect.call(gs.get_tutorial_snapshot().step_id!=step_id,"canonical journey signal advances "+step_id)
	expect.call(gs.get_tutorial_snapshot().status=="complete","first expedition tutorial completes after extraction and home craft")
