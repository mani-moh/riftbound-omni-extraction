extends SceneTree

var checks: int = 0
var failures: int = 0
var _main: Node


func _initialize() -> void:
	call_deferred("_run")


func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL mobile UI: ", label)


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(390, 844))
	root.size = Vector2i(390, 844)
	var game_state: Node = root.get_node("GameState")
	expect(not Input.is_emulating_mouse_from_touch(), "screen touches do not synthesize mouse fire events")
	game_state.settings["show_touch_controls"] = true
	var packed: PackedScene = load("res://scenes/Main.tscn")
	_main = packed.instantiate()
	root.add_child(_main)
	current_scene = _main
	game_state=root.get_node("GameState")
	await _frames(8)
	var tutorial_buttons: Array[Node]=_main.tutorial_overlay.find_children("*","Button",true,false)
	expect(_main.tutorial_overlay.visible and tutorial_buttons.size()==4,"fresh phone profile offers the skippable first-session guide")
	for tutorial_node: Node in tutorial_buttons:
		var tutorial_rect:=root.get_final_transform()*(tutorial_node as Button).get_global_rect()
		expect(tutorial_rect.size.y>=43.9,"tutorial action meets the 44 display-pixel target")
	var touch: Control = _main.touch_controls
	touch.size = Vector2(390.0, 844.0)
	_main.hud.size = Vector2(390.0, 844.0)
	_main.hud._apply_responsive_layout()
	expect(_main.hud._next_goal.visible and not _main.hud._quick_bar.visible, "portrait HUD keeps the objective while moving keyboard menus to touch menu")
	var capture_path: String = OS.get_environment("RIFTBOUND_CAPTURE")
	if not capture_path.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_path)
	touch.set_world(_main.current_world)
	var primary: GridContainer = touch.get_node("PrimaryActions")
	var secondary: GridContainer = touch.get_node("MoreActionsPanel/Content/SecondaryActions")
	var secondary_panel: Control = touch.get_node("MoreActionsPanel")
	expect(touch.visible, "touch controls can be previewed without a touch device")
	expect(primary.get_child_count() == 6, "five primary actions and one More control")
	expect(secondary.get_child_count() == 17 and not secondary_panel.visible, "combat and menu actions start grouped and closed")
	var bounds: Rect2 = primary.get_global_rect()
	expect(bounds.position.x >= 0.0 and bounds.end.x <= 390.0 and bounds.end.y <= 844.0, "primary controls remain in portrait viewport")
	for child: Node in primary.get_children():
		if child is Control:
			expect(minf((child as Control).custom_minimum_size.x, (child as Control).custom_minimum_size.y) >= 54.0, "primary touch target stays fingertip sized")
	var more: Button = touch.get_node("PrimaryActions/MoreActions")
	more.pressed.emit()
	expect(secondary_panel.visible and more.text.begins_with("CLOSE"), "secondary actions open from More")
	var sprint_button: Button = touch.get_node("MoreActionsPanel/Content/SecondaryActions/Action_sprint")
	sprint_button.button_down.emit()
	expect(Input.is_action_pressed("sprint"), "touch Sprint presses the existing sprint action")
	sprint_button.button_up.emit()
	expect(not Input.is_action_pressed("sprint"), "touch Sprint releases without sticking")
	var support_button: Button = touch.get_node("MoreActionsPanel/Content/SecondaryActions/Action_companion_command")
	expect(minf(support_button.custom_minimum_size.x, support_button.custom_minimum_size.y) >= 54.0, "touch Support command stays fingertip sized")
	more.pressed.emit()
	expect(not secondary_panel.visible, "secondary actions close again")
	var menu_tab: Button = touch.get_node("MoreActionsPanel/Content/Tabs/MenuTab")
	menu_tab.pressed.emit()
	expect(secondary.get_child(10).visible and not secondary.get_child(0).visible, "menu tab exposes goal, guide, bag, map and hub shortcuts")
	(secondary.get_child(10) as Button).pressed.emit()
	expect(_main.hud._next_goal.visible,"touch GOAL shortcut exposes the objective card")
	(secondary.get_child(9) as Button).pressed.emit()
	expect(_main.active_modal==_main.modals["HubCommandModal"] and _main.active_modal._active_tab=="Controls & Guide","touch HELP opens the in-game guide")
	_main.close_active_modal()
	(secondary.get_child(11) as Button).pressed.emit()
	expect(_main.active_modal == _main.modals["InventoryModal"], "Bag shortcut opens inventory from the touch menu")
	_main.close_active_modal()

	var player: Node = _main.current_world.player
	var down: InputEventScreenTouch = InputEventScreenTouch.new()
	down.index = 71
	down.position = Vector2(78.0, 520.0)
	down.pressed = true
	touch._input(down)
	var move: InputEventScreenDrag = InputEventScreenDrag.new()
	move.index = 71
	move.position = Vector2(122.0, 520.0)
	move.relative = Vector2(44.0, 0.0)
	touch._input(move)
	expect(player._touch_move.x > 0.5, "left-thumb drag drives movement")
	var up: InputEventScreenTouch = InputEventScreenTouch.new()
	up.index = 71
	up.position = move.position
	up.pressed = false
	touch._input(up)
	expect(player._touch_move.is_zero_approx(), "releasing the movement finger clears movement")
	var fire_button: Button = touch.get_node("PrimaryActions/Action_fire")
	fire_button.button_down.emit()
	expect(Input.is_action_pressed("fire"), "fire button presses the existing fire action")
	fire_button.button_up.emit()
	expect(not Input.is_action_pressed("fire"), "fire button releases without sticking")
	var look_down: InputEventScreenTouch = InputEventScreenTouch.new()
	look_down.index = 72
	look_down.position = Vector2(320.0, 280.0)
	look_down.pressed = true
	touch._input(look_down)
	var old_yaw: float = player.rotation.y
	var look_drag: InputEventScreenDrag = InputEventScreenDrag.new()
	look_drag.index = 72
	look_drag.position = Vector2(330.0, 280.0)
	look_drag.relative = Vector2(10.0, 0.0)
	touch._input(look_drag)
	expect(not is_equal_approx(player.rotation.y, old_yaw), "independent right finger adjusts camera look")
	look_down.pressed = false
	touch._input(look_down)

	root.size = Vector2i(844, 390)
	DisplayServer.window_set_size(Vector2i(844, 390))
	touch.size = Vector2(844.0, 390.0)
	_main.hud.size = Vector2(844.0, 390.0)
	touch._layout_controls()
	_main.hud._apply_responsive_layout()
	await _frames(3)
	var landscape: Rect2 = primary.get_global_rect()
	expect(landscape.position.x >= 0.0 and landscape.end.x <= 844.0 and landscape.end.y <= 390.0, "primary controls reflow inside landscape viewport")
	root.size = Vector2i(1280, 2800)
	touch.size = Vector2(1280.0, 2800.0)
	_main.hud.size = Vector2(1280.0, 2800.0)
	touch._layout_controls()
	_main.hud._apply_responsive_layout()
	await _frames(2)
	var scaled_portrait: Rect2 = primary.get_global_rect()
	expect(_main.hud._next_goal.visible and not _main.hud._quick_bar.visible, "portrait detected on tall expanded Godot canvas coordinates")
	expect(scaled_portrait.position.x >= 0.0 and scaled_portrait.end.x <= 1280.0 and scaled_portrait.end.y <= 2800.0, "expanded tall phone controls remain in viewport")
	# Restore normal anchors after the synthetic fixed-size touch checks.
	_main.hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lookup = load("res://tests/economy_checks.gd").new()
	_main.open_modal("hub_command")
	var hub = _main.active_modal
	hub.select_tab("Market & Contracts")
	for dims in [Vector2i(1280,720),Vector2i(844,390),Vector2i(390,844),Vector2i(360,800)]:
		root.size = dims
		DisplayServer.window_set_size(dims)
		await _frames(3)
		hub.refresh_ui()
		await _frames(4)
		var scroll: ScrollContainer = hub._body.get_parent()
		for prefix in ["Titanium Bundle","Field clinic","SELL ALL","DONATE TO","Pin • Decode a Rift Lore terminal"]:
			var offer: Button = lookup.button(hub,prefix)
			if not offer:
				expect(false,"Missing button: "+prefix)
				continue
			scroll.ensure_control_visible(offer)
			await _frames(2)
			var box: Rect2 = root.get_final_transform()*offer.get_global_rect()
			expect(Rect2(Vector2.ZERO,Vector2(dims)).grow(2).encloses(box) and box.size.y >= 43.9,"Market "+prefix+" "+str(dims)+" "+str(box))
	_main.close_active_modal()
	_main.open_modal("hub_command")
	var progression_hub = _main.active_modal
	progression_hub.select_tab("Upgrades")
	await _frames(3)
	var progression_scroll: ScrollContainer = progression_hub._body.get_parent()
	for control_name in ["VANGUARD", "PATHFINDER", "ENGINEER", "RESET DISCIPLINE"]:
		var progression_button: Button = lookup.button(progression_hub, control_name)
		expect(progression_button != null, "progression exposes " + control_name)
		if progression_button:
			progression_scroll.ensure_control_visible(progression_button)
			await _frames(1)
			var progression_box := root.get_final_transform() * progression_button.get_global_rect()
			expect(progression_box.size.y >= 43.9, "progression action is touch sized " + control_name)
	_main.close_active_modal()
	_main.open_modal("hub_command")
	var crew_hub=_main.active_modal
	crew_hub.select_tab("Crew & Endgame")
	await _frames(3)
	var crew_scroll: ScrollContainer=crew_hub._body.get_parent()
	var crew_names := ["VEX", "KORA", "MIREL", "TARK", "SORA", "JETT", "NYX", "ORIN"]
	for crew_name: String in crew_names:
		expect(_tree_text_contains(crew_hub,crew_name),"Crew tab exposes founding resident "+crew_name)
	var kora_duty: Button=lookup.button(crew_hub,"COMMISSION Batch Kitchen")
	expect(kora_duty!=null,"Crew tab exposes Kora duty order")
	if kora_duty:
		crew_scroll.ensure_control_visible(kora_duty)
		await _frames(1)
		var duty_box := root.get_final_transform()*kora_duty.get_global_rect()
		expect(duty_box.size.y>=43.9,"Crew duty commissioning action is touch sized")
	expect(_tree_text_contains(crew_hub,"TROPHY RECORD"),"Crew tab exposes trophy record heading")
	var trophy_count: int=game_state.earned_trophies.size()
	var displayed := 0
	for row: Dictionary in game_state.get_trophy_record().rows:
		if row.earned: displayed += 1
	expect(displayed == trophy_count, "trophy record stays readable in Crew tab")
	_main.close_active_modal()
	_main.open_modal("hub_command")
	var control_hub=_main.active_modal
	control_hub.select_tab("Controls & Guide")
	await _frames(5)
	expect(_tree_text_contains(control_hub,"Text size") and _tree_text_contains(control_hub,"High contrast") and _tree_placeholder_contains(control_hub,"Search controls"),"Controls & Guide exposes accessibility and searchable help")
	var defaults_button: Button=lookup.button(control_hub,"RESTORE DEFAULT CONTROLS")
	expect(defaults_button!=null,"Control page exposes restore defaults")
	if defaults_button:
		var cscroll: Node=defaults_button
		while cscroll!=null and not cscroll is ScrollContainer: cscroll=cscroll.get_parent()
		if cscroll is ScrollContainer: (cscroll as ScrollContainer).ensure_control_visible(defaults_button)
		await _frames(2)
		var controls_rect:=root.get_final_transform()*defaults_button.get_global_rect()
		expect(controls_rect.size.y>=43.9,"restore controls action is touch sized")
	game_state.update_accessibility({"text_scale":1.3,"touch_scale":1.2,"touch_opacity":0.62,"touch_handedness":"left"})
	_main.touch_controls._layout_controls()
	var fire_px: int=(_main.touch_controls.get_node("PrimaryActions/Action_fire") as Button).get_theme_font_size("font_size")
	expect(fire_px==16 and int(_main.call("accessible_font_size",12))==16 and _main.touch_controls._primary_grid.position.x<root.size.x*0.5,"text scaling and left-handed touch placement apply to themed and canvas-drawn UI")
	game_state.update_accessibility({"text_scale":1.0,"touch_scale":1.0,"touch_opacity":0.82,"touch_handedness":"right"})
	root.size=Vector2i(390,844); DisplayServer.window_set_size(Vector2i(390,844)); _main.touch_controls._layout_controls()
	_main.close_active_modal()
	_main.open_modal("contraption_garage")
	var garage = _main.active_modal
	garage._active_tab = "hangar"
	garage.refresh_ui()
	for dims in [Vector2i(1280,720),Vector2i(390,844),Vector2i(360,800)]:
		root.size = dims
		DisplayServer.window_set_size(dims)
		await _frames(3)
		var drive_button: Button = lookup.button(garage,"TEST DRIVE")
		expect(drive_button != null,"Garage exposes vehicle test drive "+str(dims))
		if drive_button:
			var scroll_node: Node = drive_button
			while scroll_node != null and not scroll_node is ScrollContainer:
				scroll_node = scroll_node.get_parent()
			if scroll_node is ScrollContainer:
				(scroll_node as ScrollContainer).ensure_control_visible(drive_button)
			await _frames(2)
			var drive_box: Rect2 = root.get_final_transform()*drive_button.get_global_rect()
			expect(Rect2(Vector2.ZERO,Vector2(dims)).grow(2).encloses(drive_box) and drive_box.size.y >= 38,"Garage test drive fits "+str(dims))
	_main.close_active_modal()
	var garage_world = _main.current_world
	_main._on_stamp_blueprint(root.get_node("Registry").STARTER_BLUEPRINTS[3])
	await _frames(2)
	var test_rig = garage_world.contraptions.back()
	garage_world.player.mounted_contraption = test_rig
	test_rig.mounted = true
	_main.hud._process(0.2)
	expect(_main.hud._vehicle_panel.visible and _main.hud._vehicle_lbl.text.contains("RIFT SCOUT BUGGY"),"mounted rig telemetry is visible")
	test_rig.mounted = false
	garage_world.player.mounted_contraption = null
	_main.load_raid()
	await _frames(3)
	touch.set_world(_main.current_world)
	var command_before: String = str(_main.current_world.companion.command_mode)
	support_button.button_down.emit()
	expect(str(_main.current_world.companion.command_mode) != command_before, "touch Support command cycles companion state")
	support_button.button_up.emit()
	_main.hud._process(0.2)
	expect(_main.hud._companion_pill.visible and _main.hud._companion_lbl.text.contains("COMPANION:") and _main.hud._companion_lbl.text.contains("HOLD"), "HUD exposes companion condition and command")
	var enemy = _main.current_world.enemies.front()
	enemy.hear_noise(enemy.global_position,5)
	expect(enemy._alert_label.visible and enemy._alert_label.text.contains("?"),"investigation has a shape cue")
	enemy.ai_state = 4
	enemy._update_alert_indicator()
	expect(enemy._alert_label.text == "FLANK","flank label independent of color")
	enemy.ai_state = 0
	enemy._update_alert_indicator()
	_main.current_world.player.is_bleeding = true
	_main.current_world.player.is_fractured = true
	await _frames(3)
	expect(_main.hud._bleed_pill.visible and _main.hud._fracture_pill.visible, "injury status appears in the HUD")
	expect(_main.hud._bleed_pill.get_child(0).text.contains("2.5"), "bleeding rate is visible")
	_main.current_world.player.is_bleeding = false
	_main.current_world.player.is_fractured = false
	var apex = _main.current_world.boss
	apex.global_position = _main.current_world.player.global_position+Vector3.BACK*12
	apex.arena_origin = apex.global_position
	apex.attack_timer = 0
	await _frames(5)
	_main.hud._process(0.2)
	var apex_panel: Rect2 = root.get_final_transform()*_main.hud._boss_panel.get_global_rect()
	expect(_main.hud._boss_panel.visible and Rect2(Vector2.ZERO,Vector2(360,800)).grow(2).encloses(apex_panel),"portrait boss panel "+str(apex_panel))
	print("Apex cue ",_main.hud._boss_name_lbl.text," display px ",_main.hud._boss_name_lbl.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x," panel ",apex_panel)
	expect(_main.hud._boss_name_lbl.text.contains("MORTAR") and _main.hud._boss_name_lbl.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x >= 10,"readable boss attack cue")
	var event_world = _main.current_world
	var signal_id := "map_test_drop"
	event_world._handle_director_event({"uid":signal_id,"title":"ORBITAL DROP","event_id":"contested_supply_drop","pos":Vector3(45,0,45),"ttl":90.0})
	_main.open_modal("tactical_map@Powered")
	var event_map = _main.active_modal
	expect(not event_map._buttons.has("event:"+signal_id),"Exits filter hides events")
	event_map._filter_button.pressed.emit()
	expect(event_map._buttons.has("event:"+signal_id),"Intel filter exposes event row")
	event_map._buttons["event:"+signal_id].pressed.emit()
	event_map.track.pressed.emit()
	await _frames(3)
	expect(event_world.waypoint_id == "event:"+signal_id and event_map._info.text.contains("CRATE LANDED") and event_map._info.text.contains("s"),"map shows live drop status")
	_main.hud._process(0.2)
	expect(_main.hud._event_ticker_lbl.text.contains("ORBITAL DROP") and _main.hud._event_ticker_lbl.text.contains("s)"),"tracked drop countdown on HUD")
	event_world.raid_director.complete_active_event(signal_id,"EXPIRED")
	event_world._tick_director_events(.1)
	event_map.refresh_ui()
	expect(event_world.waypoint_id.is_empty() and not event_map._buttons.has("event:"+signal_id),"expired signal removes map row and pin")
	event_map._filter_button.pressed.emit()
	event_map._filter_button.pressed.emit()
	event_map.select_point("Powered")
	var map = _main.active_modal
	for dims in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(1024,768),Vector2i(844,390),Vector2i(390,844),Vector2i(360,800)]:
		root.size = dims
		DisplayServer.window_set_size(dims)
		await _frames(5)
		var bounds_map := Rect2(Vector2.ZERO,Vector2(dims)).grow(1)
		var view := root.get_final_transform()
		print("MAP ",dims," canvas ",map.size," track ",view*map.track.get_global_rect()," radar ",view*map._radar.get_global_rect())
		expect(bounds_map.encloses(view*map.track.get_global_rect()) and (view*map.track.get_global_rect()).size.y>=38,"Track fits "+str(dims))
		expect(bounds_map.encloses(view*map._radar.get_global_rect()) and map._radar.size.y>140,"visible radar "+str(dims))
		expect(map._scroll.size.y>=44,"route list accessible "+str(dims))
		var armor= _main.hud.get_node_or_null("%ArmorStatus")
		expect((view*armor.get_global_rect()).size.y>=27,"legible armor readout "+str(dims))
		expect(armor!=null and armor.visible and bounds_map.encloses(view*armor.get_global_rect()),"armor HUD within screen "+str(dims))
		if not capture_path.is_empty():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(capture_path+"-%d.png"%dims.x)
	if failures == 0:
		print("PASS mobile UI: %d/%d" % [checks, checks])
	else:
		print("FAIL mobile UI: %d/%d" % [checks - failures, checks])
	_main.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _tree_text_contains(node: Node, needle: String) -> bool:
	if node is Label and str((node as Label).text).contains(needle): return true
	if node is Button and str((node as Button).text).contains(needle): return true
	for child: Node in node.get_children():
		if not child.is_queued_for_deletion() and _tree_text_contains(child,needle): return true
	return false


func _tree_placeholder_contains(node: Node,needle: String) -> bool:
	if node is LineEdit and str((node as LineEdit).placeholder_text).contains(needle): return true
	for child: Node in node.get_children():
		if not child.is_queued_for_deletion() and _tree_placeholder_contains(child,needle): return true
	return false
