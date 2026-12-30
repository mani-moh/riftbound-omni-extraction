class_name ShapedCrafting
extends RefCounted
## 2x2 and 3x3 exact shaped/shapeless crafting grid matcher with horizontal mirror support and autofill.


static func mirror_pattern(pattern: Array, grid_dim: int) -> Array[String]:
	var mirrored: Array[String] = []
	mirrored.resize(grid_dim * grid_dim)
	for r: int in range(grid_dim):
		for c: int in range(grid_dim):
			mirrored[r * grid_dim + (grid_dim - 1 - c)] = str(pattern[r * grid_dim + c])
	return mirrored


static func _normalize_to_grid(pattern: Array, grid_dim: int) -> Array[String]:
	var out: Array[String] = []
	out.resize(grid_dim * grid_dim)
	for i: int in range(grid_dim * grid_dim):
		out[i] = str(pattern[i]) if i < pattern.size() else ""
	return out


static func _patterns_match(a: Array[String], b: Array[String]) -> bool:
	if a.size() != b.size():
		return false
	for i: int in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


static func match_grid(cells: Array, grid_dim: int) -> Dictionary:
	var norm: Array[String] = _normalize_to_grid(cells, grid_dim)
	var recipes: Array[Dictionary] = Registry.SHAPED_RECIPES_2X2 if grid_dim == 2 else Registry.SHAPED_RECIPES_3X3
	for rec: Dictionary in recipes:
		var pat: Array[String] = _normalize_to_grid(rec["pattern"], grid_dim)
		if _patterns_match(norm, pat):
			return rec
		var mir: Array[String] = mirror_pattern(pat, grid_dim)
		if _patterns_match(norm, mir):
			return rec
	return {}


static func get_recipe_ingredients(recipe: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	var pat: Array = recipe.get("pattern", [])
	for cell: Variant in pat:
		var s: String = str(cell)
		if not s.is_empty():
			counts[s] = int(counts.get(s, 0)) + 1
	return counts


static func get_max_craftable(recipe: Dictionary, available_fn: Callable) -> int:
	var ing: Dictionary = get_recipe_ingredients(recipe)
	if ing.is_empty():
		return 0
	var max_c: int = 999
	for k: String in ing.keys():
		var need: int = int(ing[k])
		var have: int = int(available_fn.call(k))
		max_c = mini(max_c, have / need)
	return max_c


static func autofill_grid(recipe: Dictionary) -> Array[String]:
	var dim: int = int(recipe.get("grid", 2))
	return _normalize_to_grid(recipe.get("pattern", []), dim)
