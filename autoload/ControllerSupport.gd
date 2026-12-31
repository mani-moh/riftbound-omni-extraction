extends Node
## Adds standard joypad bindings to the existing action map before scenes start.
## D-pad ability actions intentionally share UI navigation buttons: Player ignores
## gameplay actions while a modal is open, so one physical press has one context.

const BUTTON_ACTIONS: Dictionary = {
	JOY_BUTTON_A: ["jump", "ui_accept"],
	JOY_BUTTON_B: ["interact", "ui_cancel"],
	JOY_BUTTON_X: ["reload"],
	JOY_BUTTON_Y: ["inventory"],
	JOY_BUTTON_LEFT_SHOULDER: ["weapon_prev", "previous_tab"],
	JOY_BUTTON_RIGHT_SHOULDER: ["weapon_next"],
	JOY_BUTTON_LEFT_STICK: ["sprint"],
	JOY_BUTTON_RIGHT_STICK: ["crouch"],
	JOY_BUTTON_DPAD_UP: ["ability_utility", "ui_up"],
	JOY_BUTTON_DPAD_DOWN: ["ability_ultimate", "ui_down"],
	JOY_BUTTON_DPAD_LEFT: ["ability_move", "ui_left"],
	JOY_BUTTON_DPAD_RIGHT: ["ability_tactical", "ui_right"],
	JOY_BUTTON_START: ["citadel_hub"],
	JOY_BUTTON_BACK: ["ui_cancel", "tactical_map"],
	JOY_BUTTON_MISC1: ["quick_heal"],
}

const AXIS_ACTIONS: Array[Dictionary] = [
	{"axis": JOY_AXIS_LEFT_X, "direction": -1.0, "action": "move_left"},
	{"axis": JOY_AXIS_LEFT_X, "direction": 1.0, "action": "move_right"},
	{"axis": JOY_AXIS_LEFT_Y, "direction": -1.0, "action": "move_forward"},
	{"axis": JOY_AXIS_LEFT_Y, "direction": 1.0, "action": "move_back"},
	{"axis": JOY_AXIS_RIGHT_X, "direction": -1.0, "action": "look_left"},
	{"axis": JOY_AXIS_RIGHT_X, "direction": 1.0, "action": "look_right"},
	{"axis": JOY_AXIS_RIGHT_Y, "direction": -1.0, "action": "look_up"},
	{"axis": JOY_AXIS_RIGHT_Y, "direction": 1.0, "action": "look_down"},
	{"axis": JOY_AXIS_TRIGGER_LEFT, "direction": 1.0, "action": "ads"},
	{"axis": JOY_AXIS_TRIGGER_RIGHT, "direction": 1.0, "action": "fire"},
]

const ACTIONS: Array[String] = [
	"look_left", "look_right", "look_up", "look_down",
	"previous_tab",
]


func _connection_changed(_device: int, connected: bool) -> void:
	if connected: return
	for actions in BUTTON_ACTIONS.values():
		for action in actions: Input.action_release(action)
	for mapping in AXIS_ACTIONS: Input.action_release(mapping.action)


func _enter_tree() -> void:
	Input.joy_connection_changed.connect(_connection_changed)
	for event in InputMap.action_get_events("ui_accept"):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
			InputMap.action_erase_event("ui_accept",event)
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.22)
	for button: int in BUTTON_ACTIONS:
		for action: String in BUTTON_ACTIONS[button]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = button as JoyButton
			_add_event_once(action, event)
	for mapping: Dictionary in AXIS_ACTIONS:
		var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
		event.axis = int(mapping["axis"]) as JoyAxis
		event.axis_value = float(mapping["direction"])
		_add_event_once(str(mapping["action"]), event)
	for action: String in ["move_left", "move_right", "move_forward", "move_back"]:
		InputMap.action_set_deadzone(action, 0.22)


func _add_event_once(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for current: InputEvent in InputMap.action_get_events(action):
		if current is InputEventJoypadButton and event is InputEventJoypadButton:
			if (current as InputEventJoypadButton).button_index == (event as InputEventJoypadButton).button_index:
				return
		if current is InputEventJoypadMotion and event is InputEventJoypadMotion:
			var old_motion: InputEventJoypadMotion = current as InputEventJoypadMotion
			var new_motion: InputEventJoypadMotion = event as InputEventJoypadMotion
			if old_motion.axis == new_motion.axis and is_equal_approx(old_motion.axis_value, new_motion.axis_value):
				return
	InputMap.action_add_event(action, event)
