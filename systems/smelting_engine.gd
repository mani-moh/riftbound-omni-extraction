class_name SmeltingEngine
extends RefCounted
## Fuel selection for the shared workshop scheduler. Cold fuel is never upgraded
## or consumed on behalf of a high-temperature job.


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


static func select_fuel(batches: Array, hot: bool) -> int:
	for i in batches.size():
		if not hot or batches[i].high_temp: return i
	return -1
