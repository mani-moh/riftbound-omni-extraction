extends RefCounted
## Stable, data-driven player actions shared by InputMap, the controls screen and tutorials.

const ACTIONS: Array[Dictionary]=[
	{"id":"move_forward","label":"Move forward","group":"Movement"},{"id":"move_back","label":"Move back","group":"Movement"},
	{"id":"move_left","label":"Move left","group":"Movement"},{"id":"move_right","label":"Move right","group":"Movement"},
	{"id":"look_left","label":"Look left","group":"Movement"},{"id":"look_right","label":"Look right","group":"Movement"},
	{"id":"look_up","label":"Look up","group":"Movement"},{"id":"look_down","label":"Look down","group":"Movement"},
	{"id":"jump","label":"Jump","group":"Movement"},{"id":"sprint","label":"Sprint","group":"Movement"},{"id":"crouch","label":"Crouch","group":"Movement"},
	{"id":"fire","label":"Fire","group":"Combat"},{"id":"ads","label":"Aim","group":"Combat"},{"id":"reload","label":"Reload","group":"Combat"},
	{"id":"inspect","label":"Inspect weapon","group":"Combat"},{"id":"quick_heal","label":"Quick heal","group":"Combat"},
	{"id":"ability_move","label":"Movement ability","group":"Combat"},{"id":"ability_tactical","label":"Tactical ability","group":"Combat"},
	{"id":"ability_utility","label":"Utility ability","group":"Combat"},{"id":"ability_ultimate","label":"Ultimate ability","group":"Combat"},
	{"id":"companion_command","label":"Companion command","group":"Combat"},{"id":"weapon_next","label":"Next weapon","group":"Combat"},{"id":"weapon_prev","label":"Previous weapon","group":"Combat"},
	{"id":"hotbar_1","label":"Hotbar slot 1","group":"Combat"},{"id":"hotbar_2","label":"Hotbar slot 2","group":"Combat"},{"id":"hotbar_3","label":"Hotbar slot 3","group":"Combat"},
	{"id":"hotbar_4","label":"Bound item 4","group":"Combat"},{"id":"hotbar_5","label":"Bound item 5","group":"Combat"},{"id":"hotbar_6","label":"Bound item 6","group":"Combat"},
	{"id":"hotbar_7","label":"Bound item 7","group":"Combat"},{"id":"hotbar_8","label":"Bound item 8","group":"Combat"},{"id":"hotbar_9","label":"Bound item 9","group":"Combat"},
	{"id":"interact","label":"Interact / use","group":"Interface"},{"id":"inventory","label":"Inventory","group":"Interface"},
	{"id":"tactical_map","label":"Tactical map","group":"Interface"},{"id":"citadel_hub","label":"Citadel command","group":"Interface"},
	{"id":"ui_accept","label":"Confirm in menus","group":"Interface"},{"id":"ui_cancel","label":"Back / close","group":"Interface"},{"id":"previous_tab","label":"Previous Hub tab","group":"Interface"},
	{"id":"codex","label":"Guidebook / codex","group":"Interface"},{"id":"build_mode","label":"Build mode","group":"Engineering"},
	{"id":"build_upgrade","label":"Repair / upgrade","group":"Engineering"},{"id":"build_blueprints","label":"Blueprints","group":"Engineering"},
	{"id":"vehicle_lights","label":"Vehicle lights","group":"Engineering"},{"id":"diagnostics","label":"Diagnostics","group":"Interface"},
]

const RESERVED: Array[String]=["ui_accept","ui_focus_next","ui_focus_prev","ui_left","ui_right","ui_up","ui_down"]
static var _default_bindings: Dictionary={}


func ensure_actions() -> void:
	for definition: Dictionary in ACTIONS:
		var action: String=str(definition.id)
		if not InputMap.has_action(action):
			InputMap.add_action(action,0.2)
	if InputMap.action_get_events("codex").is_empty():
		var guide_key:=InputEventKey.new()
		guide_key.keycode=KEY_J
		InputMap.action_add_event("codex",guide_key)
	if _default_bindings.is_empty():
		for definition: Dictionary in ACTIONS:
			var action: String=str(definition.id)
			_default_bindings[action]=bindings(action)


func validate_defaults() -> Dictionary:
	var errors: Array[String]=[]
	for definition: Dictionary in ACTIONS:
		var action: String=str(definition.id)
		if not InputMap.has_action(action): errors.append("missing action: "+action)
		elif InputMap.action_get_events(action).is_empty(): errors.append("missing default binding: "+action)
	return {"ok":errors.is_empty(),"errors":errors,"action_count":ACTIONS.size()}


func definitions() -> Array[Dictionary]:
	return ACTIONS.duplicate(true)


func is_remappable(action: String) -> bool:
	return _known_action(action) and not RESERVED.has(action)


func bindings(action: String) -> Array:
	if not InputMap.has_action(action): return []
	var out: Array=[]
	for event: InputEvent in InputMap.action_get_events(action): out.append(event.duplicate())
	return out


func apply_saved_overrides(overrides: Dictionary) -> void:
	ensure_actions()
	restore_input_defaults()
	var candidates: Dictionary={}
	for action: Variant in overrides.keys():
		var action_id: String=str(action)
		if not _known_action(action_id) or RESERVED.has(action_id) or not (overrides[action] is Array): continue
		var action_events: Array=[]
		for raw: Variant in overrides[action]:
			var event: InputEvent=_decode_event(raw)
			if event==null or not _valid_event(event): continue
			if event is InputEventJoypadButton: (event as InputEventJoypadButton).device=-1
			if event is InputEventJoypadMotion: (event as InputEventJoypadMotion).device=-1
			var category: String=_event_category(event)
			for index: int in range(action_events.size()-1,-1,-1):
				if _event_category(action_events[index])==category: action_events.remove_at(index)
			action_events.append(event)
		if not action_events.is_empty(): candidates[action_id]=action_events
	# Reject candidates that collide with untouched defaults before removing any defaults.
	# A category owned by another saved candidate may be displaced by an atomic swap.
	var accepted: Dictionary={}
	for action: String in candidates:
		for event: InputEvent in candidates[action]:
			var conflict: bool=false
			for definition: Dictionary in ACTIONS:
				var other: String=str(definition.id)
				if other==action: continue
				var other_is_remapped: bool=false
				for other_event: InputEvent in candidates.get(other,[]):
					if _event_category(other_event)==_event_category(event): other_is_remapped=true
				if other_is_remapped: continue
				for current: InputEvent in InputMap.action_get_events(other):
					if _event_key(current)==_event_key(event): conflict=true; break
				if conflict: break
			if not conflict:
				if not accepted.has(action): accepted[action]=[]
				accepted[action].append(event)
	for action: String in accepted:
		for event: InputEvent in accepted[action]:
			for current: InputEvent in InputMap.action_get_events(action).duplicate():
				if _event_category(current)==_event_category(event): InputMap.action_erase_event(action,current)
	for action: String in accepted:
		for event: InputEvent in accepted[action]:
			var conflict: bool=false
			for definition: Dictionary in ACTIONS:
				var other: String=str(definition.id)
				if other==action: continue
				for current: InputEvent in InputMap.action_get_events(other):
					if _event_key(current)==_event_key(event): conflict=true; break
				if conflict: break
			if conflict:
				_restore_default_category(action,_event_category(event))
			else:
				InputMap.action_add_event(action,event.duplicate())


func _restore_default_category(action: String,category: String) -> void:
	for current: InputEvent in InputMap.action_get_events(action).duplicate():
		if _event_category(current)==category: InputMap.action_erase_event(action,current)
	for event: InputEvent in _default_bindings.get(action,[]):
		if _event_category(event)==category: InputMap.action_add_event(action,event.duplicate())


func restore_defaults() -> Dictionary:
	var old_input: Dictionary={}
	for definition: Dictionary in ACTIONS:
		var action: String=str(definition.id)
		old_input[action]=bindings(action)
	restore_input_defaults()
	var old_saved: Dictionary=GameState.control_bindings.duplicate(true)
	GameState.control_bindings={}
	if not SaveManager.save_game():
		for action: String in old_input:
			InputMap.action_erase_events(action)
			for event: InputEvent in old_input[action]: InputMap.action_add_event(action,event)
		GameState.control_bindings=old_saved
		return {"ok":false,"error":SaveManager.last_error}
	return {"ok":true}


func restore_input_defaults() -> void:
	ensure_actions()
	for definition: Dictionary in ACTIONS:
		var action: String=str(definition.id)
		InputMap.action_erase_events(action)
		for event: InputEvent in _default_bindings.get(action,[]): InputMap.action_add_event(action,event.duplicate())


func apply_override(action: String, event: InputEvent, persist: bool=true) -> Dictionary:
	ensure_actions()
	if not _known_action(action) or RESERVED.has(action): return {"ok":false,"error":"That action is protected."}
	if not _valid_event(event): return {"ok":false,"error":"Choose a key, mouse button or controller input."}
	var candidate: InputEvent=event.duplicate()
	if candidate is InputEventJoypadButton: (candidate as InputEventJoypadButton).device=-1
	if candidate is InputEventJoypadMotion: (candidate as InputEventJoypadMotion).device=-1
	for definition: Dictionary in ACTIONS:
		var other: String=str(definition.id)
		if other==action: continue
		for current: InputEvent in InputMap.action_get_events(other):
			if _event_key(current)==_event_key(candidate):
				return {"ok":false,"error":"Already bound to "+str(definition.label)+".","conflict_action":other}
	var prior: Array=bindings(action)
	_apply_without_save(action,candidate)
	if persist:
		var prior_saved: Dictionary=GameState.control_bindings.duplicate(true)
		var next_saved: Dictionary=prior_saved.duplicate(true)
		var payload:=_encode_event(candidate)
		var saved_events: Array=next_saved.get(action,[]).duplicate(true)
		var category: String=_event_category(candidate)
		for i: int in range(saved_events.size()-1,-1,-1):
			var decoded:=_decode_event(saved_events[i])
			if decoded!=null and _event_category(decoded)==category: saved_events.remove_at(i)
		saved_events.append(payload)
		next_saved[action]=saved_events
		GameState.control_bindings=next_saved
		if not SaveManager.save_game():
			InputMap.action_erase_events(action)
			for previous: InputEvent in prior: InputMap.action_add_event(action,previous)
			GameState.control_bindings=prior_saved
			return {"ok":false,"error":SaveManager.last_error}
	return {"ok":true}


func swap_bindings(action: String,other_action: String) -> Dictionary:
	if action==other_action or not _known_action(action) or not _known_action(other_action) or RESERVED.has(action) or RESERVED.has(other_action): return {"ok":false,"error":"Choose two different remappable actions."}
	var candidate: InputEvent=null
	var displaced: InputEvent=null
	for category: String in ["key","mouse","joy_button","joy_axis"]:
		for event: InputEvent in bindings(action):
			if _event_category(event)!=category: continue
			for other: InputEvent in bindings(other_action):
				if _event_category(other)==category:
					candidate=event; displaced=other; break
			if candidate!=null: break
		if candidate!=null: break
	if candidate==null or displaced==null: return {"ok":false,"error":"These actions do not have compatible bindings to swap."}
	var first: Array=bindings(action)
	var second: Array=bindings(other_action)
	_apply_without_save(action,displaced)
	_apply_without_save(other_action,candidate)
	var next_saved: Dictionary=GameState.control_bindings.duplicate(true)
	_replace_saved_category(next_saved,action,_event_category(displaced),displaced)
	_replace_saved_category(next_saved,other_action,_event_category(candidate),candidate)
	var previous_saved: Dictionary=GameState.control_bindings.duplicate(true)
	GameState.control_bindings=next_saved
	if not SaveManager.save_game():
		InputMap.action_erase_events(action); InputMap.action_erase_events(other_action)
		for event: InputEvent in first: InputMap.action_add_event(action,event)
		for event: InputEvent in second: InputMap.action_add_event(other_action,event)
		GameState.control_bindings=previous_saved
		return {"ok":false,"error":SaveManager.last_error}
	return {"ok":true}


func _replace_saved_category(saved: Dictionary,action: String,category: String,event: InputEvent) -> void:
	var rows: Array=saved.get(action,[]).duplicate(true)
	for i: int in range(rows.size()-1,-1,-1):
		var decoded:=_decode_event(rows[i])
		if decoded!=null and _event_category(decoded)==category: rows.remove_at(i)
	rows.append(_encode_event(event))
	saved[action]=rows


func describe_event(event: InputEvent) -> String:
	if event is InputEventKey: return (event as InputEventKey).as_text().trim_suffix(" (Physical)")
	if event is InputEventMouseButton: return (event as InputEventMouseButton).as_text()
	if event is InputEventJoypadButton: return (event as InputEventJoypadButton).as_text()
	if event is InputEventJoypadMotion: return (event as InputEventJoypadMotion).as_text()
	return "Unbound"


func _apply_without_save(action: String,event: InputEvent) -> void:
	var category: String=_event_category(event)
	for current: InputEvent in InputMap.action_get_events(action).duplicate():
		if _event_category(current)==category: InputMap.action_erase_event(action,current)
	InputMap.action_add_event(action,event.duplicate())


func _event_category(event: InputEvent) -> String:
	if event is InputEventKey: return "key"
	if event is InputEventMouseButton: return "mouse"
	if event is InputEventJoypadButton: return "joy_button"
	if event is InputEventJoypadMotion: return "joy_axis"
	return "unsupported"


func _event_key(event: InputEvent) -> String:
	if event is InputEventKey:
		var key:=event as InputEventKey
		return "key:%d:%s:%s:%s:%s" % [key.keycode,key.shift_pressed,key.alt_pressed,key.ctrl_pressed,key.meta_pressed]
	if event is InputEventMouseButton: return "mouse:%d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton: return "joy:%d:%d" % [(event as InputEventJoypadButton).device,(event as InputEventJoypadButton).button_index]
	if event is InputEventJoypadMotion: return "axis:%d:%d:%s" % [(event as InputEventJoypadMotion).device,(event as InputEventJoypadMotion).axis,(event as InputEventJoypadMotion).axis_value]
	return "unsupported"


func _valid_event(event: InputEvent) -> bool:
	if event is InputEventKey: return (event as InputEventKey).keycode!=KEY_NONE
	if event is InputEventMouseButton: return (event as InputEventMouseButton).button_index>0
	if event is InputEventJoypadButton: return (event as InputEventJoypadButton).button_index>=0
	if event is InputEventJoypadMotion: return true
	return false


func _known_action(action: String) -> bool:
	for definition: Dictionary in ACTIONS:
		if str(definition.id)==action: return true
	return false


func _encode_event(event: InputEvent) -> Dictionary:
	var kind: String=_event_category(event)
	match kind:
		"key":
			var key:=event as InputEventKey
			return {"kind":kind,"keycode":key.keycode,"shift":key.shift_pressed,"alt":key.alt_pressed,"ctrl":key.ctrl_pressed,"meta":key.meta_pressed}
		"mouse": return {"kind":kind,"button":(event as InputEventMouseButton).button_index}
		"joy_button": return {"kind":kind,"device":(event as InputEventJoypadButton).device,"button":(event as InputEventJoypadButton).button_index}
		"joy_axis": return {"kind":kind,"device":(event as InputEventJoypadMotion).device,"axis":(event as InputEventJoypadMotion).axis,"value":(event as InputEventJoypadMotion).axis_value}
	return {}


func _decode_event(raw: Variant) -> InputEvent:
	if not (raw is Dictionary): return null
	var data: Dictionary=raw
	match str(data.get("kind","")):
		"key":
			var key:=InputEventKey.new()
			key.keycode=int(data.get("keycode",0)) as Key
			key.shift_pressed=bool(data.get("shift",false)); key.alt_pressed=bool(data.get("alt",false))
			key.ctrl_pressed=bool(data.get("ctrl",false)); key.meta_pressed=bool(data.get("meta",false))
			return key if _valid_event(key) else null
		"mouse":
			var mouse:=InputEventMouseButton.new(); mouse.button_index=int(data.get("button",0)) as MouseButton
			return mouse if _valid_event(mouse) else null
		"joy_button":
			var button:=InputEventJoypadButton.new(); button.device=int(data.get("device",-1)); button.button_index=int(data.get("button",-1)) as JoyButton
			return button if _valid_event(button) else null
		"joy_axis":
			var axis:=InputEventJoypadMotion.new(); axis.device=int(data.get("device",-1)); axis.axis=int(data.get("axis",0)) as JoyAxis; axis.axis_value=float(data.get("value",0.0))
			return axis if _valid_event(axis) else null
	return null
