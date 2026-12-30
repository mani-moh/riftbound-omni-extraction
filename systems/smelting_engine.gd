class_name SmeltingEngine
extends RefCounted
## Blast Furnace logic: 5 fuels (including High-Temp), 10 smelt recipes, and queue ticking.


static func get_recipe(recipe_id: String) -> Dictionary:
	for r: Dictionary in Registry.SMELT_RECIPES:
		if str(r["id"]) == recipe_id:
			return r
	return {}


static func can_smelt(recipe: Dictionary, fuel_is_high_temp: bool) -> bool:
	if recipe.is_empty():
		return false
	if bool(recipe.get("high_temp", false)) and not fuel_is_high_temp:
		return false
	return true


static func load_fuel(fuel_name: String, state: Dictionary) -> bool:
	if not Registry.FURNACE_FUELS.has(fuel_name):
		return false
	var f: Dictionary = Registry.FURNACE_FUELS[fuel_name]
	state["fuel_remaining"] = float(state.get("fuel_remaining", 0.0)) + float(f["burn_time"])
	state["fuel_speed"] = float(f["speed"])
	state["high_temp"] = bool(f["high_temp"]) or bool(state.get("high_temp", false))
	return true


static func step_queue(queue: Array, delta: float, fuel_state: Dictionary, queue_speed_mult: float = 1.0) -> Array[Dictionary]:
	var completed: Array[Dictionary] = []
	if queue.is_empty():
		return completed
	var rem_fuel: float = float(fuel_state.get("fuel_remaining", 0.0))
	if rem_fuel <= 0.0:
		return completed
	var top: Dictionary = queue[0]
	if bool(top.get("high_temp", false)) and not bool(fuel_state.get("high_temp", false)):
		return completed
	var burn_dt: float = minf(delta, rem_fuel)
	fuel_state["fuel_remaining"] = rem_fuel - burn_dt
	var speed: float = float(fuel_state.get("fuel_speed", 1.0)) * queue_speed_mult
	top["progress"] = float(top.get("progress", 0.0)) + burn_dt * speed
	if float(top["progress"]) >= float(top.get("duration", 6.0)):
		completed.append(top)
		queue.remove_at(0)
	return completed
