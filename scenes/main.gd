extends Node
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


func _enter_tree() -> void:
	# A project-level font is loaded before its TTFs are imported on a clean checkout.
	ThemeDB.fallback_font = load("res://assets/fonts/default_font.tres")


func _ready() -> void:
	_register_modals()
	EventBus.station_opened.connect(open_modal)
	EventBus.loot_container_opened.connect(_on_loot_container_opened)
	EventBus.raid_extracted.connect(_on_raid_finished)
	EventBus.raid_failed.connect(_on_raid_finished)
	load_citadel()


func _register_modals() -> void:
	var names: Array[String] = [
		"HubCommandModal", "InventoryModal", "TacticalMapModal",
		"CraftingGridModal", "CraftingCodexModal", "FurnaceModal",
		"AnvilModal", "BrewingModal", "EnchantingModal", "LoomModal",
		"CookingModal", "ElectronicsModal", "FishingMinigame",
		"BlueprintModal", "ContraptionGarageModal",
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
	_release_touch_actions()
	close_all_modals()
	if GameState.session.is_debrief():
		GameState.session.return_home()
	GameState.in_raid = false
	_clear_world()
	current_world = CITADEL_SCENE.instantiate()
	world_slot.add_child(current_world)
	_bind_world_to_ui()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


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


func _on_raid_finished(summary: Dictionary) -> void:
	_release_touch_actions()
	close_all_modals()
	if is_instance_valid(hud) and hud.has_method("_close_vault_hack"):
		hud.call("_close_vault_hack", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_instance_valid(post_raid_modal) and post_raid_modal.has_method("show_summary"):
		post_raid_modal.call("show_summary", summary)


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
	var target_name: String = _map_station_to_modal(station_or_modal_id)
	if not modals.has(target_name):
		return
	if not GameState.session.can_open_modal(target_name, station_or_modal_id):
		return
	# Close top interaction (loot drawer or vault hack) before opening next view
	if is_instance_valid(loot_container_modal) and loot_container_modal.visible:
		loot_container_modal.call("close_drawer")
	if is_instance_valid(hud) and hud.has_method("_close_vault_hack"):
		hud.call("_close_vault_hack", false)
	close_all_modals()
	_release_touch_actions()
	active_modal = modals[target_name]
	active_modal.visible = true
	if active_modal.has_method("open_with_context"):
		active_modal.call("open_with_context", station_or_modal_id, current_world)
	elif active_modal.has_method("refresh_ui"):
		active_modal.call("refresh_ui")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _map_station_to_modal(id: String) -> String:
	match id:
		"hub_command", "HubCommandModal", "deploy", "armory": return "HubCommandModal"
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


func close_active_modal() -> void:
	if is_instance_valid(active_modal):
		var mname: String = active_modal.name
		active_modal.visible = false
		active_modal = null
		EventBus.modal_closed.emit(mname)
	if _is_playable_world_cursor_allowed():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func close_all_modals() -> void:
	for k: String in modals.keys():
		if is_instance_valid(modals[k]):
			modals[k].visible = false
	active_modal = null
	if is_instance_valid(post_raid_modal):
		post_raid_modal.visible = false
	if is_instance_valid(loot_container_modal):
		loot_container_modal.visible = false


func _process(delta: float) -> void:
	if GameState.session.is_settling():
		return

	var qmult: float = GameState.get_queue_speed_mult()
	var sb_craft: Dictionary = GameState.compute_skill_bonuses()
	var bonus_chance: float = float(sb_craft["bonus_yield_chance"])

	# 1. Home Citadel Blast Furnace & Brewing Lab queues (outputs ALWAYS go to Citadel home stores)
	if not GameState.furnace_queue.is_empty() and GameState.furnace_fuel_remaining > 0.0:
		var fstate: Dictionary = {
			"fuel_remaining": GameState.furnace_fuel_remaining,
			"fuel_speed": GameState.furnace_fuel_speed,
			"high_temp": GameState.furnace_high_temp,
		}
		var done_f: Array[Dictionary] = SmeltingEngine.step_queue(GameState.furnace_queue, delta, fstate, qmult)
		GameState.furnace_fuel_remaining = float(fstate["fuel_remaining"])
		for item: Dictionary in done_f:
			var out_name: String = str(item["name"])
			var out_qty: int = 2 if (bonus_chance > 0.0 and randf() < bonus_chance) else 1
			GameState.stash[out_name] = int(GameState.stash.get(out_name, 0)) + out_qty
			GameState.add_xp(20, "Crafting")
			AudioManager.play_sfx("pickup_chime")
			var btag: String = " (x2 Crafting Bonus!)" if out_qty > 1 else ""
			EventBus.notification_pushed.emit("Citadel Smelting Complete: %s%s" % [out_name, btag], "#f97316")

	if not GameState.brewing_queue.is_empty():
		var done_b: Array[Dictionary] = BrewingEngine.step_queue(GameState.brewing_queue, delta, qmult)
		for job: Dictionary in done_b:
			var pname: String = str(job["output_name"])
			GameState.potions_owned[pname] = int(GameState.potions_owned.get(pname, 0)) + 1
			AudioManager.play_sfx("brewing_clink")
			EventBus.notification_pushed.emit("Citadel Brewing Complete: %s" % pname, "#4ade80")

	# 2. Run-local Field Furnace & Field Brewing queues (ACTIVE raid only; outputs go to carried storage or ready buffer)
	if GameState.session.is_active():
		if not GameState.session.field_furnace_queue.is_empty() and GameState.session.field_furnace_fuel_remaining > 0.0:
			var ffstate: Dictionary = {
				"fuel_remaining": GameState.session.field_furnace_fuel_remaining,
				"fuel_speed": GameState.session.field_furnace_fuel_speed,
				"high_temp": GameState.session.field_furnace_high_temp,
			}
			var fdone: Array[Dictionary] = SmeltingEngine.step_queue(GameState.session.field_furnace_queue, delta, ffstate, qmult)
			GameState.session.field_furnace_fuel_remaining = float(ffstate["fuel_remaining"])
			for fitem: Dictionary in fdone:
				var foname: String = str(fitem["name"])
				var foqty: int = 2 if (bonus_chance > 0.0 and randf() < bonus_chance) else 1
				if GameState.add_item_to_active_storage(foname, foqty, false, false):
					EventBus.notification_pushed.emit("Field Smelt Collected: %s x%d" % [foname, foqty], "#f97316")
				else:
					GameState.session.field_furnace_ready.append({"name": foname, "qty": foqty})
					EventBus.notification_pushed.emit("Field Smelt Ready (Bag Full): %s x%d" % [foname, foqty], "#fbbf24")
				GameState.add_xp(20, "Crafting")
				AudioManager.play_sfx("pickup_chime")

		if not GameState.session.field_brewing_queue.is_empty():
			var bfdone: Array[Dictionary] = BrewingEngine.step_queue(GameState.session.field_brewing_queue, delta, qmult)
			for bjob: Dictionary in bfdone:
				var bpname: String = str(bjob["output_name"])
				if GameState.add_item_to_active_storage(bpname, 1, false, false):
					EventBus.notification_pushed.emit("Field Brew Collected: %s" % bpname, "#4ade80")
				else:
					GameState.session.field_brewing_ready.append({"name": bpname, "qty": 1})
					EventBus.notification_pushed.emit("Field Brew Ready (Bag Full): %s" % bpname, "#fbbf24")
				AudioManager.play_sfx("brewing_clink")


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

	if event.is_action_pressed("ui_cancel"):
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

	if event.is_action_pressed("citadel_hub"):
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
		if active_modal == modals.get("TacticalMapModal"):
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
