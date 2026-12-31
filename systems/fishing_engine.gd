class_name FishingEngine
extends RefCounted

static func resolve_catch(seed_value: int, sweet_spot: bool, luck_mult: float = 1.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roll: int = rng.randi_range(1, 100)
	if sweet_spot:
		roll = mini(100, roll + 18 + int(round((luck_mult - 1.0) * 10.0)))
	var acc := 0
	var caught: Dictionary = Registry.FISH_CATCHES[0]
	for item: Dictionary in Registry.FISH_CATCHES:
		acc += int(item.get("weight", 0))
		if roll <= acc:
			caught = item
			break
	var out := caught.duplicate(true)
	out["material"] = str(caught.get("mat", "Iron"))
	out["fillet_qty"] = 1
	out["credits"] = int(caught.get("value", 0))
	out["rarity_rank"] = _rarity_rank(str(caught.get("rarity", "Common")))
	return out


static func validate_bundle_fit(bundle: Dictionary, existing: Dictionary, capacity: int = 8) -> Dictionary:
	var projected: Dictionary = existing.duplicate(true)
	for key: String in bundle:
		var qty := int(bundle[key])
		if qty <= 0:
			return {"ok": false, "reason": "Invalid fishing output.", "bundle": {}}
		projected[key] = int(projected.get(key, 0)) + qty
	if projected.size() > capacity:
		return {"ok": false, "reason": "Free material pouch space before fishing.", "bundle": {}}
	return {"ok": true, "reason": "", "bundle": bundle.duplicate(true)}


static func _rarity_rank(rarity: String) -> int:
	return {"Common": 1, "Uncommon": 2, "Rare": 3, "Epic": 4, "Legendary": 5, "Rift-Mythic": 6}.get(rarity, 1)
