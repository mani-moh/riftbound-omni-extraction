class_name PackGrid
extends RefCounted
## Spatial index over the actual item counts. Layouts store positions and stack
## boundaries only; loading an old layout can never mint or destroy stock.

const ROUNDS := {"Kinetic":60, "Energy":40, "Shells":16, "Heavy":8}
const FIELD := ["tactical_rig", "raid_bag", "material_pouch", "safe_pocket"]
const HOME := ["stash", "potions_owned", "meals_owned", "gadgets_owned", "drones_owned"]

static func columns(place: String, cap: int) -> int:
	match place:
		"stash": return 10
		"raid_bag": return 5 if cap <= 15 else 6
		"material_pouch": return 8
		_: return mini(cap, 6)

static func label(key: String) -> String:
	if key == "Shells rounds": return "Shells"
	if key.begins_with("gun:"):
		var uid := key.trim_prefix("gun:")
		return str(Registry.get_weapon(uid).name) + serial(uid)
	if key.begins_with("armor:"):
		var uid := key.trim_prefix("armor:")
		var base := uid.get_slice("~", 0)
		var fields := base.rsplit("_",true,1)
		if fields.size() != 2 or not Registry.armor_catalog.families.has(fields[0]): return key
		return str(Registry.armor_catalog.families[fields[0]].name) + " " + fields[1] + (serial(uid) if uid.contains("~") else " #0")
	if key.begins_with("part:"):
		return Registry.ATTACHMENTS.get(key.trim_prefix("part:"), {}).get("name",key)
	return key

static func serial(uid: String) -> String:
	return " #%s" % uid.get_slice("~", 1) if uid.contains("~") else ""

static func limit(key: String) -> int:
	if key.begins_with("gun:") or key.begins_with("armor:") or key.begins_with("part:"): return 1
	if Registry.MATERIALS.has(key): return 20
	if key.ends_with(" rounds"): return ROUNDS.get(key.trim_suffix(" rounds"), 1)
	if key == "Field Splint": return 3
	if key == "Bandage Roll": return 5
	if RaidSession.AMMO_CRATE_GRANTS.has(key): return 1
	var m := LootEngine.get_item_meta(key)
	if m.has("weapon_id") or m.get("category") == "gear": return 1
	if m.get("category") == "contraband": return 3
	if GameState.is_rig_consumable(key) or m.get("category") == "intel": return 2
	return 10

static func footprint(key: String, rotated: bool = false) -> Vector2i:
	var meta := LootEngine.get_item_meta(key)
	var size := Vector2i.ONE
	if meta.has("weapon_id"):
		match Registry.get_weapon(meta.weapon_id)["class"]:
			"Pistol": size = Vector2i(2, 1)
			"Melee": size = Vector2i(3, 1)
			"SMG": size = Vector2i(3, 2)
			"LMG", "Launcher", "Sniper": size = Vector2i(5, 2)
			_: size = Vector2i(4, 2)
	elif meta.has("armor_slot"):
		size = Vector2i(3, 3) if meta.armor_slot == "Chest" else Vector2i(2, 2)
	elif meta.has("drone_id"):
		size = Vector2i(2, 2)
	elif key == "Ammo Crate":
		size = Vector2i(2, 1)
	return Vector2i(size.y, size.x) if rotated else size

static func cells(stock: Dictionary) -> int:
	var total := 0
	for key: String in stock:
		total += footprint(key).x * footprint(key).y * ceili(float(stock[key]) / limit(key))
	return total

static func fits(rows: Array, pos: int, shape: Vector2i, cols: int, cap: int, ignore: int = -1) -> bool:
	if pos < 0 or cols < 1 or pos % cols + shape.x > cols or pos + (shape.y - 1) * cols + shape.x > cap:
		return false
	var area := Rect2i(Vector2i(pos % cols, pos / cols), shape)
	for i in rows.size():
		var row: Dictionary = rows[i]
		if i == ignore or row.pos < 0: continue
		if area.intersects(Rect2i(Vector2i(row.pos % cols, row.pos / cols), Vector2i(row.w, row.h))): return false
	return true

static func place(rows: Array, key: String, qty: int, cols: int, cap: int, at: int = -1, rotated: bool = false) -> bool:
	var size := footprint(key, rotated)
	for p in range(maxi(0, at), cap if at < 0 else at + 1):
		if fits(rows, p, size, cols, cap):
			rows.append({"key":key, "qty":qty, "pos":p, "rot":rotated, "w":size.x, "h":size.y})
			return true
	return false

static func arrange(stock: Dictionary, place_id: String, cap: int, previous: Array = []) -> Array:
	var cols := columns(place_id, cap)
	var remaining := stock.duplicate()
	var rows := []
	for value: Variant in previous:
		if not value is Dictionary: continue
		var key := str(value.get("key", ""))
		var have := int(remaining.get(key, 0))
		if have <= 0 or int(value.get("pos", -1)) < 0: continue
		var qty := mini(have, clampi(int(value.get("qty", 1)), 1, limit(key)))
		if place(rows, key, qty, cols, cap, int(value.pos), bool(value.get("rot", false))):
			remaining[key] = have - qty
	for row: Dictionary in rows:
		var more := mini(int(remaining[row.key]), limit(row.key) - int(row.qty))
		row.qty += more
		remaining[row.key] -= more
	var keys := remaining.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var aa := footprint(a)
		var bb := footprint(b)
		var delta := aa.x * aa.y - bb.x * bb.y
		return a < b if delta == 0 else delta > 0)
	for key: String in keys:
		var count := int(remaining[key])
		while count > 0:
			var qty := mini(count, limit(key))
			if not place(rows, key, qty, cols, cap) and not place(rows, key, qty, cols, cap, -1, true):
				# Visible overflow, including oversized legacy saves. Cannot act as free grid space.
				rows.append({"key":key,"qty":count,"pos":-1,"rot":false,"w":1,"h":1})
				break
			count -= qty
	return rows

static func overflow(rows: Array) -> bool:
	return rows.any(func(r: Dictionary) -> bool: return r.pos < 0)

static func reposition(rows: Array, index: int, qty: int, target: int, rotated: bool, cols: int, cap: int) -> Array:
	if index < 0 or index >= rows.size() or qty <= 0 or target < 0: return []
	var next := rows.duplicate(true)
	var row: Dictionary = next[index]
	if qty > row.qty or qty > limit(row.key): return []
	row.qty -= qty
	if row.qty == 0: next.remove_at(index)
	for other: Dictionary in next:
		if other.pos == target and other.key == row.key and int(other.qty) + qty <= limit(row.key):
			other.qty += qty
			return next
	if not place(next, row.key, qty, cols, cap, target, rotated): return []
	return next
