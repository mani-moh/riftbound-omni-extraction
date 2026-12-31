extends "res://ui/inventory_modal.gd"
## The right-hand column is a live world container. Never clone its authoritative items.

var _reveal := 0.0
var _grace := 0.0

func open_container(container_data: Dictionary, world: Node3D) -> void:
	_container = container_data
	_grace = 0.14
	_reveal = float(_container.get("reveal_remaining", 0.22))
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	open_with_context("loot",world)

func _close() -> void:
	close_drawer()

func close_drawer() -> void:
	if not visible: return
	_container["reveal_remaining"] = _reveal
	visible = false
	_container = {}
	close_requested.emit()

func _input(event: InputEvent) -> void:
	if visible and _grace <= 0 and event.is_action_pressed("interact"):
		close_drawer()
		get_viewport().set_input_as_handled()
		return
	super._input(event)

func _can_take() -> bool:
	if not visible or not GameState.session.can_use_field_items() or not is_instance_valid(_world): return false
	var player: Node3D = _world.get("player")
	return is_instance_valid(player) and not _container.get("used", false) and player.global_position.distance_to(_container.get("pos", player.global_position)) <= 8.0

func _process(delta: float) -> void:
	if not visible: return
	if not _can_take():
		close_drawer()
		return
	_grace -= delta
	_reveal -= delta*(1.0+ArmorEngine.compute_armor_stats(GameState.equipped_armor).harvest_speed_bonus)
	if _reveal > 0 or get_viewport().gui_is_dragging(): return
	_reveal = 0.35
	for d: Dictionary in _container.get("loot_items",[]):
		if not d.get("revealed",false):
			d.revealed = true
			AudioManager.play_sfx("arcane_chime" if LootEngine.get_rarity_rank(d.get("rarity","Common")) >= 4 else "reload_click")
			refresh_ui()
			return

func _build_loot(panel: Panel) -> void:
	var items: Array = _container.get("loot_items",[])
	var title: String = _container.get("title",LootEngine.get_container_title(_container.get("container_kind","supply_crate")))
	_label(panel,Vector2(16,12),title.to_upper(),AMBER,16,370)
	_button(panel,"TAKE REVEALED",_on_take_all,GREEN,true,Vector2(403,8))
	var rows := []
	var revealed := 0
	for i in items.size():
		var d: Dictionary = items[i]
		var seen: bool = d.get("revealed",false)
		var key: String = d.name if seen else "?"
		if seen: revealed += 1
		PackGrid.place(rows,key,int(d.qty),10,10*(items.size()+2)*3)
		rows.back().hidden = not seen
		rows.back().loot_index = i
		rows.back().fir = not d.get("returned",false)
	var count := 40
	for r: Dictionary in rows: count = maxi(count,(int(r.pos)/10+int(r.h))*10)
	var tier: int = int(_container.get("threat_tier", 1))
	var ceiling := "RARE" if tier == 1 else ("EPIC" if tier == 2 else "RIFT-MYTHIC")
	_label(panel,Vector2(16,47),"TIER %d • CEILING %s     /     %s    %d of %d     ·     SHIFT-CLICK TO TAKE" % [tier,ceiling,"Searching…" if revealed < items.size() else "Searched",revealed,items.size()],DIM,12)
	var col := _scroll(panel,"loot",Rect2(15,76,536,410))
	_add_grid(col,"loot",rows,10,count,51)
	_label(col,Vector2.ZERO,"Your raid is live. Press E or Esc to close the search.",DIM,13)

func _collect(idx: int, dest: String, target: int) -> String:
	if not _can_take(): return "Out of reach."
	var items: Array = _container.get("loot_items",[])
	if idx < 0 or idx >= items.size(): return "Loot changed."
	var d: Dictionary = items[idx]
	if not d.get("revealed",false) or int(d.qty) <= 0: return "Still searching."
	var key: String = d.name
	var qty: int = d.qty
	var fresh := not bool(d.get("returned",false))
	var gadget_id := GameState.get_gadget_id_for_display_name(key)
	if not gadget_id.is_empty():
		key = GameState.get_gadget_display_name(GameState.normalize_gadget_id(gadget_id))
	if dest == "": dest = GameState.predict_field_route(key,qty)
	if dest == "": return "No space. Move a stack or clear a larger area."
	var definition_id := str(d.get("definition_id", ""))
	var meta := LootEngine.get_item_meta(definition_id) if not definition_id.is_empty() else LootEngine.get_item_meta(key)
	if dest == "equipment":
		if target not in [0,1] or not meta.has("weapon_id") or qty != 1: return "Choose a combat weapon."
		if not GameState.kit.can_exchange(GameState.hotbar_weapons[target]): return "No room for the previous weapon."
	else:
		var error := GameState.compartment_error(dest,key,qty)
		if not error.is_empty(): return error
	if meta.has("weapon_id") and not key.begins_with("gun:"):
		key = "gun:" + GameState.kit.issue_weapon(meta.weapon_id,"Recovered",true)
	elif meta.has("armor_slot") and not key.begins_with("armor:"):
		key = GameState.kit.found_armor(meta)
	items.remove_at(idx)
	if dest == "equipment":
		GameState.kit.equip_found(key.trim_prefix("gun:"),target)
	else:
		var bag := GameState.get_compartment_dict(dest)
		bag[key] = int(bag.get(key,0)) + qty
		if target >= 0: _place_target(dest,key,qty,target)
	if fresh:
		GameState.mark_item_fir(key,qty)
		GameState.session.record_world_acquisition(key,qty)
		EventBus.item_looted.emit(d.name,qty,d.get("rarity","Common"))
	if _container.get("container_kind","") == "enemy_satchel" and not _container.get("ammo_scavenged",false):
		_container.ammo_scavenged = true
		GameState.replenish_raid_ammo(18,12,4,2)
		EventBus.notification_pushed.emit("Loose rounds: 18 Kinetic · 12 Energy · 4 Shells · 2 Heavy","#fbbf24")
	return ""

func _finish_transfer() -> void:
	EventBus.inventory_changed.emit()
	AudioManager.play_sfx("pickup_chime")
	selection.clear()
	if _container.loot_items.is_empty():
		_container.used = true
		for key: String in ["beacon_node","node"]:
			if key == "node" and not _container.get("remove_node_on_empty",false): continue
			var node: Variant = _container.get(key)
			if is_instance_valid(node): node.queue_free()
		close_drawer()
	else: refresh_ui()

func _take_item(idx: int, safe: bool, dest := "", target := -1) -> void:
	var error := _collect(idx,"safe_pocket" if safe else dest,target)
	if error.is_empty(): _finish_transfer()
	else: _error(error)

func _on_take_all() -> void:
	if not _can_take(): return
	var items: Array = _container.loot_items
	var count := items.size()
	var blocked: Array[String] = []
	var i := 0
	while i < items.size():
		var error := _collect(i,"",-1)
		if not error.is_empty():
			blocked.append("%s: %s" % [str(items[i].get("name", "item")), error])
			i += 1
	if count > items.size(): _finish_transfer()
	else: _error("No revealed items fit. " + ("; ".join(blocked.slice(0, 2)) if not blocked.is_empty() else "Wait for the search."))
