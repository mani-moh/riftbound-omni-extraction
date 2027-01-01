extends Node
const TutorialEngine=preload("res://systems/tutorial_engine.gd")
## Root scene orchestrator: manages HomeCitadel / RaidWorld transitions, single CanvasLayer UI,
## modal cursor hygiene, Esc handling, F9 diagnostics, and background station queues.

const CITADEL_SCENE: PackedScene = preload("res://scenes/HomeCitadel.tscn")
const RAID_SCENE: PackedScene = preload("res://scenes/RaidWorld.tscn")

@onready var world_slot: Node = $WorldSlot
@onready var ui_layer: CanvasLayer = $UILayer
@onready var hud: Control = $UILayer/HudUI
@onready var touch_controls: Control = $UILayer/TouchControls
@onready var diagnostics_overlay: Control = $UILayer/DiagnosticsOverlay
@onready var post_raid_modal: Control = $UILayer/PostRaidModal
@onready var loot_container_modal: Control = $UILayer/LootContainerModal

var current_world: Node3D = null
var active_modal: Control = null
var modals: Dictionary = {}
var _modal_history: Array[String] = []
var _control_catalog: RefCounted=preload("res://systems/control_catalog.gd").new()
var _accessibility_presenter: RefCounted=preload("res://systems/accessibility_presenter.gd").new()
var tutorial_overlay: Control


func _enter_tree() -> void:
	# A project-level font is loaded before its TTFs are imported on a clean checkout.
	ThemeDB.fallback_font = load("res://assets/fonts/default_font.tres")
	_control_catalog.ensure_actions()
	_control_catalog.apply_saved_overrides(GameState.control_bindings)


func _ready() -> void:
	var catalog=preload("res://ui/construction_catalog.gd").new()
	catalog.name="ConstructionCatalog"
	ui_layer.add_child(catalog)
	var console=preload("res://ui/estate_console.gd").new()
	console.name="EstateConsole"
	ui_layer.add_child(console)
	tutorial_overlay=preload("res://ui/tutorial_overlay.gd").new()
	tutorial_overlay.name="TutorialOverlay"
	ui_layer.add_child(tutorial_overlay)
	tutorial_overlay.configure(self)
	_register_modals()
	EventBus.home_profile_replaced.connect(load_citadel)
	EventBus.station_opened.connect(open_modal)
	EventBus.loot_container_opened.connect(_on_loot_container_opened)
	EventBus.raid_extracted.connect(_on_raid_finished)
	EventBus.raid_failed.connect(_on_raid_finished)
	EventBus.station_opened.connect(func(_id: String) -> void: _observe_tutorial("station_opened"))
	EventBus.inventory_changed.connect(func() -> void: _observe_tutorial("inventory_changed"))
	EventBus.raid_started.connect(func(_biome: String,_difficulty: String,_mutators: Array) -> void: _observe_tutorial("raid_started"))
	EventBus.item_looted.connect(func(_id: String,_qty: int,_rarity: String) -> void: _observe_tutorial("field_discovery"))
	EventBus.node_harvested.connect(func(_id: int,_material: String,_qty: int,_position: Vector3) -> void: _observe_tutorial("field_discovery"))
	EventBus.raid_extracted.connect(func(_summary: Dictionary) -> void: _observe_tutorial("raid_extracted"))
	EventBus.station_produced.connect(func(_key: String) -> void: _observe_tutorial("station_produced"))
	EventBus.settings_changed.connect(_apply_accessibility)
	if SaveManager.last_recovery_status in ["unsupported_primary_preserved", "unsupported_backup_preserved", "invalid_primary_preserved", "invalid_backup_preserved"]:
		EventBus.notification_pushed.emit(SaveManager.last_error, "#fb7185")
	if bool(GameState.get_tutorial_snapshot().get("eligible",false)) and int(GameState.raids_completed)==0:
		GameState.start_tutorial()
		tutorial_overlay.refresh()
	load_citadel()


func _register_modals() -> void:
	var names: Array[String] = [
		"HubCommandModal", "InventoryModal", "TacticalMapModal",
		"CraftingGridModal", "CraftingCodexModal", "FurnaceModal",
		"AnvilModal", "BrewingModal", "EnchantingModal", "LoomModal",
		"CookingModal", "ElectronicsModal", "FishingMinigame",
		"BlueprintModal", "ContraptionGarageModal", "ConstructionCatalog", "EstateConsole",
	]
	for n: String in names:
		var m: Control = ui_layer.get_node_or_null(n) as Control
		if m != null:
			m.visible = false
			modals[n] = m
			if m.has_signal("close_requested"):
				m.connect("close_requested", close_active_modal)
			if m.has_signal("deploy_raid_requested"):
				m.connect("deploy_raid_requested", load_raid)
			if m.has_signal("return_citadel_requested"):
				m.connect("return_citadel_requested", _on_hub_abandon_requested)
			if m.has_signal("open_other_modal"):
				m.connect("open_other_modal", open_modal)
			if m.has_signal("stamp_blueprint_requested"):
				m.connect("stamp_blueprint_requested", _on_stamp_blueprint)
			if m.has_signal("deploy_drone_requested"):
				m.connect("deploy_drone_requested", _on_deploy_drone)

	if is_instance_valid(post_raid_modal):
		post_raid_modal.visible = false
		if post_raid_modal.has_signal("return_citadel_requested"):
			post_raid_modal.connect("return_citadel_requested", _on_debrief_return_citadel)
	if is_instance_valid(diagnostics_overlay):
		diagnostics_overlay.visible = false
	if is_instance_valid(loot_container_modal):
		loot_container_modal.visible = false
		if loot_container_modal.has_signal("close_requested"):
			loot_container_modal.connect("close_requested", _on_loot_drawer_closed)


func load_citadel() -> void:
	_control_catalog.apply_saved_overrides(GameState.control_bindings)
	_release_touch_actions()
	close_all_modals()
	if GameState.session.is_debrief():
		GameState.session.return_home()
	GameState.in_raid = false
	GameState.workshop.claim_on_return()
	_clear_world()
	current_world = CITADEL_SCENE.instantiate()
	world_slot.add_child(current_world)
	_bind_world_to_ui()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_apply_accessibility()
	if is_instance_valid(tutorial_overlay): tutorial_overlay.refresh()


func load_raid() -> void:
	if not GameState.session.can_deploy():
		EventBus.notification_pushed.emit("Cannot deploy right now (phase: %s)." % GameState.session.get_phase_name(), "#fb7185")
		return
	if SaveManager.cloud_hydration_pending:
		EventBus.notification_pushed.emit("Waiting for cloud profile sync before deployment...", "#fbbf24")
		return

	var prep: Dictionary = GameState.prepare_departure_commit()
	if not bool(prep.get("ok", false)):
		EventBus.notification_pushed.emit("Deploy blocked: %s" % str(prep.get("error", "Invalid configuration")), "#fb7185")
		return

	SaveManager.bump_profile_generation()
	var saved: bool = SaveManager.save_game()
	if not saved:
		GameState.abort_departure_commit()
		EventBus.notification_pushed.emit("Departure checkpoint save failed (%s). Staying in Citadel." % SaveManager.last_error, "#fb7185")
		return

	if not GameState.confirm_departure_commit():
		GameState.abort_departure_commit()
		return

	_release_touch_actions()
	close_all_modals()
	_clear_world()
	current_world = RAID_SCENE.instantiate()
	world_slot.add_child(current_world)
	_bind_world_to_ui()
	if not DisplayServer.is_touchscreen_available():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_hub_abandon_requested() -> void:
	if GameState.session.is_active() and is_instance_valid(current_world) and current_world.has_method("request_abandon_raid"):
		close_all_modals()
		current_world.call("request_abandon_raid")
	elif GameState.session.is_home():
		close_all_modals()


func _on_debrief_return_citadel() -> void:
	if GameState.session.is_settling():
		EventBus.notification_pushed.emit("Save pending — retry saving before returning to Citadel.", "#fbbf24")
		return
	if GameState.session.is_debrief():
		GameState.session.return_home()
		load_citadel()


func _release_touch_actions() -> void:
	if is_instance_valid(touch_controls) and touch_controls.has_method("release_all_actions"):
		touch_controls.call("release_all_actions")


func _clear_world() -> void:
	if is_instance_valid(current_world):
		current_world.queue_free()
		current_world = null


func _bind_world_to_ui() -> void:
	if is_instance_valid(hud) and hud.has_method("set_world"):
		hud.call("set_world", current_world)
	if is_instance_valid(touch_controls) and touch_controls.has_method("set_world"):
		touch_controls.call("set_world", current_world)
	if is_instance_valid(diagnostics_overlay) and diagnostics_overlay.has_method("set_world"):
		diagnostics_overlay.call("set_world", current_world)
	_apply_accessibility()


func _on_raid_finished(summary: Dictionary) -> void:
	_release_touch_actions()
	close_all_modals()
	if is_instance_valid(hud) and hud.has_method("_close_vault_hack"):
		hud.call("_close_vault_hack", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_instance_valid(post_raid_modal) and post_raid_modal.has_method("show_summary"):
		post_raid_modal.call("show_summary", summary)
	if is_instance_valid(tutorial_overlay): tutorial_overlay.refresh()


func show_settlement_save_retry(summary: Dictionary, err_msg: String) -> void:
	_release_touch_actions()
	close_all_modals()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_instance_valid(post_raid_modal) and post_raid_modal.has_method("show_save_retry"):
		post_raid_modal.call("show_save_retry", summary, err_msg)


func _on_stamp_blueprint(bp: Dictionary) -> void:
	if GameState.session.is_settling() or GameState.session.is_debrief():
		return
	close_active_modal()
	if is_instance_valid(current_world):
		if bool(bp.get("is_vehicle", false)) and current_world.has_method("spawn_contraption_from_blueprint"):
			var ppos: Vector3 = current_world.player.global_position if is_instance_valid(current_world.player) else Vector3.ZERO
			var rig: Node3D = current_world.call("spawn_contraption_from_blueprint", bp, ppos + Vector3(4.0, 1.0, 0.0))
			if is_instance_valid(rig):
				EventBus.notification_pushed.emit("Deployed %s" % str(bp.get("name", "Rig")), "#38bdf8")
		elif current_world.has_method("stamp_blueprint"):
			current_world.call("stamp_blueprint", bp)


func _on_deploy_drone(drone_id: String) -> void:
	if not GameState.session.is_active():
		EventBus.notification_pushed.emit("Deploy Collector Drones inside a Raid Sector!", "#fbbf24")
		return
	close_active_modal()
	if is_instance_valid(current_world) and current_world.has_method("deploy_collector_drone"):
		current_world.call("deploy_collector_drone", drone_id)


func open_modal(station_or_modal_id: String) -> void:
	if station_or_modal_id in ["TacticalMapModal","tactical_map"] and GameState.session.can_edit_home(): station_or_modal_id="estate"
	if station_or_modal_id=="construction" and is_instance_valid(current_world):
		current_world.construction.cancel()
		current_world.player.build_mode=true
	var target_name: String = _map_station_to_modal(station_or_modal_id)
	if not modals.has(target_name):
		return
	if not GameState.session.can_open_modal(target_name, station_or_modal_id):
		return
	var target_modal: Control = modals[target_name] as Control
	if is_instance_valid(active_modal) and active_modal == target_modal:
		return
	# Close top interaction (loot drawer or vault hack) before opening next view
	if is_instance_valid(loot_container_modal) and loot_container_modal.visible:
		loot_container_modal.call("close_drawer")
	if is_instance_valid(hud) and hud.has_method("_close_vault_hack"):
		hud.call("_close_vault_hack", false)
	if is_instance_valid(active_modal):
		_modal_history.append(active_modal.name)
	close_all_modals(false)
	_release_touch_actions()
	active_modal = target_modal
	active_modal.visible = true
	if active_modal.has_method("open_with_context"):
		active_modal.call("open_with_context", station_or_modal_id, current_world)
	elif active_modal.has_method("refresh_ui"):
		active_modal.call("refresh_ui")
	_focus_modal_control.call_deferred(active_modal)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_apply_accessibility()
	if is_instance_valid(tutorial_overlay): tutorial_overlay.refresh()


func _map_station_to_modal(id: String) -> String:
	match id.get_slice("@",0):
		"estate","hydroponics": return "EstateConsole"
		"construction": return "ConstructionCatalog"
		"hub_command", "HubCommandModal", "deploy", "armory", "upgrades": return "HubCommandModal"
		"inventory", "InventoryModal": return "InventoryModal"
		"tactical_map", "TacticalMapModal": return "TacticalMapModal"
		"workbench", "field_craft", "CraftingGridModal": return "CraftingGridModal"
		"codex", "CraftingCodexModal": return "CraftingCodexModal"
		"blast_furnace", "FurnaceModal": return "FurnaceModal"
		"anvil_reforger", "AnvilModal": return "AnvilModal"
		"brewing_lab", "BrewingModal": return "BrewingModal"
		"arcane_table", "EnchantingModal": return "EnchantingModal"
		"loom_tailor", "LoomModal": return "LoomModal"
		"campfire", "CookingModal": return "CookingModal"
		"electronics_bench", "ElectronicsModal": return "ElectronicsModal"
		"fishing_pond", "FishingMinigame": return "FishingMinigame"
		"blueprint_library", "BlueprintModal": return "BlueprintModal"
		"contraption_garage", "ContraptionGarageModal": return "ContraptionGarageModal"
		_: return id


func _on_loot_container_opened(container_data: Dictionary) -> void:
	if not GameState.session.can_use_field_items():
		return
	close_all_modals()
	_release_touch_actions()
	if is_instance_valid(loot_container_modal) and loot_container_modal.has_method("open_container"):
		loot_container_modal.call("open_container", container_data, current_world)


func _is_playable_world_cursor_allowed() -> bool:
	if DisplayServer.is_touchscreen_available():
		return false
	if GameState.session.is_settling() or GameState.session.is_debrief() or GameState.session.is_committing():
		return false
	if is_instance_valid(active_modal) and active_modal.visible:
		return false
	if is_instance_valid(post_raid_modal) and post_raid_modal.visible:
		return false
	if is_instance_valid(loot_container_modal) and loot_container_modal.visible:
		return false
	if is_instance_valid(diagnostics_overlay) and diagnostics_overlay.visible:
		return false
	return true


func _on_loot_drawer_closed() -> void:
	EventBus.modal_closed.emit("LootContainerModal")
	if _is_playable_world_cursor_allowed():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if is_instance_valid(tutorial_overlay): tutorial_overlay.refresh()


func close_active_modal() -> void:
	if is_instance_valid(active_modal):
		var mname: String = active_modal.name
		active_modal.visible = false
		if is_instance_valid(current_world) and is_instance_valid(current_world.player):
			current_world.player._placement_input_held = Input.is_action_pressed("fire") or Input.is_action_pressed("ads")
		active_modal = null
		EventBus.modal_closed.emit(mname)
		while not _modal_history.is_empty():
			var previous_name: String = _modal_history.pop_back()
			var previous: Variant = modals.get(previous_name)
			if not is_instance_valid(previous) or not GameState.session.can_open_modal(previous_name):
				continue
			active_modal = previous as Control
			active_modal.visible = true
			_focus_modal_control.call_deferred(active_modal)
			break
	if _is_playable_world_cursor_allowed():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _focus_modal_control(modal: Control) -> void:
	if not is_instance_valid(modal) or not modal.visible:
		return
	if modal.has_method("focus_selection"):
		modal.focus_selection()
		return
	var stack: Array[Node] = [modal]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is Control:
			var control: Control = current as Control
			if control is Button and control.is_visible_in_tree() and not control.disabled:
				control.focus_mode = Control.FOCUS_ALL
				control.grab_focus()
				return
		for child: Node in current.get_children():
			stack.append(child)


func close_all_modals(clear_history: bool = true) -> void:
	if clear_history:
		_modal_history.clear()
	for k: String in modals.keys():
		if is_instance_valid(modals[k]):
			modals[k].visible = false
	active_modal = null
	if is_instance_valid(post_raid_modal):
		post_raid_modal.visible = false
	if is_instance_valid(loot_container_modal):
		loot_container_modal.visible = false


func gameplay_blocked() -> bool:
	return active_modal != null or loot_container_modal.visible or diagnostics_overlay.visible or hud._hack_active or post_raid_modal.visible


func _process(delta: float) -> void:
	GameState.workshop.tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("diagnostics"):
		if is_instance_valid(diagnostics_overlay):
			diagnostics_overlay.visible = not diagnostics_overlay.visible
			if diagnostics_overlay.visible:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			elif _is_playable_world_cursor_allowed():
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	if diagnostics_overlay.visible:
		if event.is_action_pressed("ui_cancel"): diagnostics_overlay.visible = false
		return
	if event.is_action_pressed("previous_tab") and is_instance_valid(active_modal) and active_modal.has_method("previous_tab"):
		active_modal.call("previous_tab")
		get_viewport().set_input_as_handled()
		return

	# During DEBRIEF: Escape maps to Return to Citadel; block all other gameplay shortcuts!
	if GameState.session.is_debrief():
		if event.is_action_pressed("ui_cancel"):
			if is_instance_valid(diagnostics_overlay) and diagnostics_overlay.visible:
				diagnostics_overlay.visible = false
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			else:
				_on_debrief_return_citadel()
		return

	# During SETTLING or COMMITTING: block all gameplay shortcuts
	if GameState.session.is_settling() or GameState.session.is_committing():
		return

	if event.is_action_pressed("build_mode") and active_modal==modals.get("ConstructionCatalog"):
		current_world.player.build_mode=false
		close_active_modal()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK and GameState.session.is_active() and not active_modal and not loot_container_modal.visible and not diagnostics_overlay.visible:
		open_modal("tactical_map")
		return
	if event.is_action_pressed("ui_cancel"):
		if active_modal and active_modal.has_method("back_local") and active_modal.back_local(): return
		if is_instance_valid(loot_container_modal) and loot_container_modal.visible:
			loot_container_modal.call("close_drawer")
		elif is_instance_valid(active_modal):
			close_active_modal()
		elif is_instance_valid(diagnostics_overlay) and diagnostics_overlay.visible:
			diagnostics_overlay.visible = false
			if _is_playable_world_cursor_allowed():
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		else:
			open_modal("HubCommandModal")
		return

	if event.is_action_pressed("codex") and not (event is InputEventKey and (event as InputEventKey).echo):
		if active_modal == modals.get("CraftingCodexModal"): close_active_modal()
		else: open_modal("codex")
	elif event.is_action_pressed("citadel_hub"):
		if active_modal == modals.get("HubCommandModal"):
			close_active_modal()
		else:
			open_modal("HubCommandModal")
	elif event.is_action_pressed("inventory"):
		if active_modal == modals.get("InventoryModal"):
			close_active_modal()
		else:
			open_modal("InventoryModal")
	elif event.is_action_pressed("tactical_map"):
		if active_modal == modals.get("TacticalMapModal") or active_modal == modals.get("EstateConsole"):
			close_active_modal()
		else:
			open_modal("TacticalMapModal")
	elif event.is_action_pressed("build_blueprints"):
		if active_modal == modals.get("BlueprintModal"):
			close_active_modal()
		else:
			open_modal("BlueprintModal")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _is_playable_world_cursor_allowed() and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _observe_tutorial(event_name: String) -> void:
	var snapshot: Dictionary=GameState.get_tutorial_snapshot()
	if str(snapshot.get("status",""))=="active":
		var definition: Dictionary=TutorialEngine.definition(str(snapshot.get("step_id","")))
		if not definition.is_empty() and str(definition.get("trigger",""))==event_name:
			GameState.complete_tutorial_step(str(snapshot.step_id))
	if is_instance_valid(tutorial_overlay): tutorial_overlay.refresh()


func _apply_accessibility() -> void:
	if not is_instance_valid(ui_layer): return
	UiTheme.set_accessibility_text_scale(float(GameState.accessibility.get("text_scale",1.0)))
	_accessibility_presenter.apply(ui_layer,GameState.accessibility)


func accessible_font_size(base_px: int) -> int:
	return UiTheme.font_size(base_px)
