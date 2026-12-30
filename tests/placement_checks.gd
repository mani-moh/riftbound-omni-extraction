extends RefCounted


func run(expect: Callable) -> void:
	_staging(expect)
	_collision(expect)
	_support(expect)
	_sockets(expect)
	_economy(expect)
	_blueprints(expect)


func _at(kind: String, x: float = 0, y: float = 0, z: float = 0, rot: int = 0) -> Dictionary:
	return {"type": kind, "pos": Vector3(x, y, z), "rot": rot}


func _staging(expect: Callable) -> void:
	var b := BuildingEngine.new()
	var base := b.place_piece("foundation", Vector3.ZERO)
	base["jobs"] = [{"work": 2}]
	var entries := [_at("solar_panel", 0, 4.05), _at("roof", 0, 3.7), _at("wall", 0, 0.5, -2)]
	var trial := b.stage(entries)
	expect.call(trial.ok and trial.ids == [2, 3, 4], "stage resolves loads before supports, keeping input order")
	expect.call(trial.pieces.size() == 4 and trial.next_id == 5, "stage returns whole candidate and cursor")
	expect.call(b.pieces.size() == 1 and b._next_id == 2, "a preview cannot add pieces or advance IDs")
	trial.pieces[1].jobs[0].work = 8
	expect.call(base.jobs[0].work == 2, "scratch graph owns its nested state")
	expect.call(not b.stage([]).ok, "empty stage refused")
	expect.call(not b.stage([_at("foundation", 4), _at("roof", 10, 12)]).ok, "one bad dependency rejects whole batch")
	expect.call(b._next_id == 2 and b.pieces.size() == 1, "failed batch is atomic")
	expect.call(b.place_piece("unknown", Vector3.ZERO).is_empty(), "unknown piece refused")
	expect.call(b.place_piece("power_wheel", Vector3(4, 0, 0)).is_empty(), "vehicle cannot be placed as real estate")
	expect.call(b.place_piece("wall", Vector3(4, 0, 0), 45).is_empty(), "diagonal yaw refused")
	expect.call(b.place_piece("wall", Vector3(NAN, 0, 0)).is_empty(), "nonfinite position refused")
	expect.call(b.place_piece("wall", Vector3(4, 0, 0), 0, "Free").is_empty(), "unknown theme refused")
	var moved := _at("wall", 2, 0.5, 0, -90)
	moved.id = 1
	expect.call(not b.stage([moved]).ok, "cannot relocate over a live ID")
	moved.id = 11
	trial = b.stage([moved])
	expect.call(trial.ok and trial.ids == [11] and trial.next_id == 12, "explicit relocation ID retained")
	expect.call(trial.pieces[11].rot == 270, "canonical yaw for negative turns")
	var terrain := _at("foundation", 16, -5)
	expect.call(not b.stage([terrain]).ok, "negative altitude alone is not terrain")
	terrain.grounded = true
	expect.call(b.stage([terrain]).ok, "raid foundation can anchor below zero")
	terrain.pos.y = 0
	terrain.grounded = false
	expect.call(not b.stage([terrain]).ok, "terrain miss overrides world zero")
	expect.call(b.place_piece("roof", Vector3(16, 0, 0)).is_empty(), "roofs never auto-anchor")
	expect.call(b.place_piece("foundation", Vector3(16, 9, 0), 0, "Timber", true).grounded, "terrain anchor on hill")
	var hill := _at("foundation", 32, 8)
	hill.grounded = true
	trial = b.stage([_at("solar_panel", 32, 15.25), _at("roof", 32, 14.9), _at("wall", 32, 11.7, 2), _at("floor", 32, 11.45), _at("wall", 32, 8.5, 2), hill])
	expect.call(trial.ok and trial.pieces[trial.ids[1]].hops == 3, "two stories on terrain with a load on the roof")
	expect.call(not b.stage([_at("wall", 32, 8.5, 2), _at("roof", 32, 11.7)]).ok, "no incidental support from nearby hill")


func _collision(expect: Callable) -> void:
	var b := BuildingEngine.new()
	var base := _at("foundation")
	var frame := _at("doorway", 0, 0.5, 2)
	var door := _at("manual_door", 0, 0.5, 2)
	expect.call(not b.stage([base, base]).ok, "intra-stamp duplicates rejected")
	expect.call(not b.stage([base, _at("foundation", 3.5)]).ok, "overlap detected beyond center radius")
	expect.call(b.stage([base, _at("foundation", 4)]).ok, "touching slabs are legal")
	expect.call(b.stage([door, base, frame]).ok, "door inside frame interlocks")
	expect.call(not b.stage([base, door]).ok, "door needs a frame")
	expect.call(not b.stage([base, frame, door, _at("blast_door", 0, 0.5, 2)]).ok, "frame takes only one door")
	expect.call(not b.stage([base, frame, _at("manual_door", 0, 0.5, 2, 90)]).ok, "door must align with aperture")
	expect.call(b.stage([base, frame, _at("wall", 2, 0.5, 0, 90)]).ok, "right-angle walls meet at seam")
	expect.call(not b.stage([_at("wall"), _at("wall", 0, 0, 0, 90)]).ok, "perpendicular wall centers cannot cross")
	expect.call(b.stage([base, frame, _at("pillar", 2, 0.5, 2)]).ok, "corner pillar interlocks")
	expect.call(not b.stage([_at("workbench"), _at("campfire", 1.6, 0, 0, 90)]).ok, "wide side blocks nearby device")
	expect.call(b.stage([_at("workbench", 0, 0, 0, 90), _at("campfire", 1.6)]).ok, "rotated footprint clears neighboring device")
	var triangle := _at("triangle_foundation")
	expect.call(b.stage([triangle, _at("triangle_foundation", 0, 0, 0, 180)]).ok, "complementary triangles share a diagonal")
	expect.call(not b.stage([triangle, _at("triangle_foundation", 0, 0, 0, 90)]).ok, "crossing triangle interiors refused")
	expect.call(not b.stage([triangle, _at("turret", 1, 0.5, -1)]).ok, "missing corner does not support turret")
	expect.call(b.stage([triangle, _at("turret", -1, 0.5, 1)]).ok, "filled triangle corner supports turret")


func _support(expect: Callable) -> void:
	var b := BuildingEngine.new()
	b.place_piece("foundation", Vector3.ZERO)
	b.place_piece("wall", Vector3(0, 0.5, -2))
	b.place_piece("floor", Vector3(0, 3.45, 0))
	var load := b.place_piece("workbench", Vector3(0, 3.7, 0))
	expect.call(load.hops == 3 and load.stability == 25, "floor load at maximum support distance")
	expect.call(b.place_piece("wall", Vector3(0, 0.8, 2)).is_empty(), "small air gap is not a socket")
	expect.call(b.place_piece("floor", Vector3(4, 3.45, 0)).stability == 25, "edge-adjacent cantilever floors")
	expect.call(b.place_piece("floor", Vector3(8, 3.45, 0)).is_empty(), "cannot exceed support hop budget")
	expect.call(b.dismantle_piece(2).size() == 3 and b.pieces.size() == 1, "wall removal drops both floors and appliance")
	b.place_piece("wall", Vector3(0, 0.5, 2))
	b.place_piece("pillar", Vector3(-2, 0.5, -2))
	b.place_piece("roof", Vector3(0, 3.7, 0))
	expect.call(b.damage_piece(6, 1000).is_empty() and b.pieces.has(8), "alternate pillar keeps roof after wall breaks")
	expect.call(b.damage_piece(1, 1000).size() == 2 and b.pieces.is_empty(), "lethal damage propagates through alternate support")
	b.clear()
	b.place_piece("campfire", Vector3.ZERO)
	expect.call(b.place_piece("turret", Vector3(0, 0.8, 0)).is_empty(), "station is not structural support")
	b.pieces[1].grounded = false
	b.pieces[1].legacy_anchor = true
	expect.call(b.recompute_stability().is_empty(), "legacy anchor survives graph repair")
	expect.call(BuildingEngine.can_link_zipline(Vector3.ZERO, Vector3(4, 0, 0)), "minimum zipline length accepted")
	expect.call(not BuildingEngine.can_link_zipline(Vector3.ZERO, Vector3(86, 0, 0)), "zipline range bounded")


func _sockets(expect: Callable) -> void:
	var base := _at("foundation")
	var wall := _at("wall", 0, 0.5, 2)
	var b := BuildingEngine.new()
	var candidates := BuildingEngine.sockets("wall", base, Vector3(0, 0.4, 1.8), 0)
	expect.call(candidates[0] == wall.pos, "nearest parallel edge comes first")
	expect.call(BuildingEngine.sockets("wall", base, Vector3(-2, 0, 0), 90)[0] == Vector3(-2, 0.5, 0), "rotated edge runs along Z")
	expect.call(BuildingEngine.sockets("foundation", base, Vector3.RIGHT, 0)[0] == Vector3(4, 0, 0), "neighbor foundation")
	expect.call(BuildingEngine.sockets("workbench", base, Vector3.ZERO, 0)[0] == Vector3(0, 0.5, 0), "appliance sits on top")
	expect.call(BuildingEngine.sockets("doorway", _at("turret"), Vector3.ZERO, 0).is_empty(), "no structural sockets on appliances")
	expect.call(BuildingEngine.sockets("manual_door", _at("doorway"), Vector3.ZERO, 0) == [Vector3.ZERO], "manual door snaps to doorway")
	expect.call(BuildingEngine.sockets("blast_door", _at("doorway"), Vector3.ZERO, 90).is_empty(), "door rejects wrong yaw")
	var floor_pos := BuildingEngine.sockets("floor", wall, Vector3.ZERO, 0)[0]
	expect.call(floor_pos.is_equal_approx(Vector3(0, 3.45, 0)), "floor finishes flush with wall top")
	var roof := _at("roof", 0, 3.7)
	var light_pos := BuildingEngine.sockets("ceiling_light", roof, Vector3.ZERO, 0)[0]
	expect.call(b.stage([base, wall, roof, {"type":"ceiling_light", "pos":light_pos}]).ok, "underside socket accepts ceiling fixture")
	light_pos = BuildingEngine.sockets("wall_light", wall, Vector3.ZERO, 0)[0]
	expect.call(b.stage([base, wall, {"type":"wall_light", "pos":light_pos}]).ok, "wall socket accepts light fixture")
	var stairs := _at("stairs", 0, 0.5)
	var landing := BuildingEngine.sockets("floor", stairs, Vector3.ZERO, 0)[0]
	expect.call(landing.is_equal_approx(Vector3(0, 3.45, -4)), "stairs ascend toward local minus Z")
	expect.call(b.stage([base, stairs, {"type":"floor", "pos":landing}]).ok, "landing supported at stair top")
	expect.call(not b.stage([base, stairs, _at("floor", 0, 3.45, 4)]).ok, "no landing support at low end")
	expect.call(BuildingEngine.sockets("floor", _at("ramp", 0, 0.5, 0, 90), Vector3.ZERO, 0)[0].is_equal_approx(Vector3(-4, 3.45, 0)), "rotated ramp landing")
	var low_steps := BuildingEngine.sockets("steps", base, Vector3(0, 0, 2), 0)[0]
	expect.call(low_steps.is_equal_approx(Vector3(0, 0, 2.6)), "entrance steps rise to foundation top")
	expect.call(b.stage([base, {"type":"steps", "pos":low_steps}]).ok, "entrance steps sit on terrain")
	var pillar := _at("pillar", -2, 0.5, 2)
	var beam := BuildingEngine.sockets("beam", pillar, Vector3.ZERO, 0)[0]
	expect.call(b.stage([base, pillar, {"type":"beam", "pos":beam}, roof]).ok, "beam interlocks pillar and carries a roof")
	expect.call(b.stage([base, stairs, _at("railing", 2, 0.5, 0, 90)]).ok, "stair side trim interlock")
	expect.call(not b.stage([base, stairs, _at("turret", 0, 0.5)]).ok, "stair volume excludes appliance")


func _economy(expect: Callable) -> void:
	var b := BuildingEngine.new()
	var raw := b.place_piece("foundation", Vector3.ZERO)
	var upgraded := b.upgrade_piece(raw.id)
	expect.call(upgraded.theme == "Sandstone" and is_equal_approx(upgraded.max_hp, 324), "upgrade advances tier and HP")
	b.damage_piece(raw.id, 10)
	expect.call(is_equal_approx(upgraded.hp, 315), "theme applies damage resistance")
	b.upgrade_piece(raw.id)
	b.upgrade_piece(raw.id)
	b.damage_piece(raw.id, 50)
	expect.call(b.tick_self_repair(5) == 0, "repair waits for combat cooldown")
	expect.call(b.tick_self_repair(1) == 1, "Clockwork self-repairs after cooldown")
	for i: int in range(3):
		b.upgrade_piece(raw.id)
	expect.call(raw.theme == "Crystal" and b.upgrade_piece(raw.id).is_empty(), "upgrade capped at Crystal")
	var device := b.place_piece("turret", Vector3(8, 0, 0), 0, "Crystal")
	expect.call(device.theme == "Timber" and device.max_hp == 220, "no free theme buff on defense devices")
	expect.call(b.upgrade_piece(device.id).is_empty(), "devices cannot upgrade as structures")
	expect.call(BuildingEngine.bill("turret", "Crystal") == {"Iron":3, "Copper":2}, "turret uses unmodified material bill")
	expect.call(BuildingEngine.bill("blast_door", "Concrete").Iron == 4, "theme materials add to existing bill")
	var crystal := _at("foundation", 4)
	crystal.theme = "Crystal"
	var inventory := {"Wood": 2}
	var result := BlueprintEngine.validate_stamp([crystal], b.pieces, inventory, true)
	expect.call(not result.can_place and not result.can_afford and not result.has("stage"), "unpaid stamp cannot commit")
	expect.call(result.missing_mats == {"Quartz":3, "Mithril":2, "Aether Shard":1}, "all theme material deficits reported")
	expect.call(inventory.Wood == 2 and b.pieces.size() == 2, "rejected payment leaves resources and buildings intact")
	result = BlueprintEngine.validate_stamp([crystal], b.pieces, result.total_cost, true)
	expect.call(result.can_place and result.stage.pieces.size() == 3, "paid stamp includes ready-to-commit graph")
	result = BlueprintEngine.validate_stamp([crystal, crystal], {}, {"Wood":4}, true)
	expect.call(result.has_overlap and result.overlap_count == 1 and not result.has("stage"), "overlap reason even when short materials")
	expect.call(not BlueprintEngine.validate_stamp([_at("chair")], {}, BuildingEngine.bill("chair"), false).can_place, "hub decor restricted in raids")


func _code(payload: Dictionary) -> String:
	return "RB-BP1:" + Marshalls.raw_to_base64(JSON.stringify(payload).to_utf8_buffer())


func _blueprints(expect: Callable) -> void:
	var device := _at("turret", 4)
	device.merge({"wire_to":5, "id":12, "jobs":[{"item":"Free"}], "paid":{"Iron":3}, "enabled":false, "priority":1})
	var generator := _at("solar_panel")
	generator.wire_to = -2
	var captured := BlueprintEngine.capture_cluster({5:generator, 12:device, 13:_at("wall", 90)}, Vector3.ZERO, "Grid")
	expect.call(captured.pieces.size() == 2, "capture excludes distant pieces")
	expect.call(captured.pieces[1].wire_index == 0 and captured.pieces[0].wire_index == -2, "capture rewrites links to relative indices")
	expect.call(not captured.pieces[1].has("id") and not captured.pieces[1].has("jobs") and not captured.pieces[1].has("paid"), "capture strips runtime state")
	captured.pieces[1].id = 1
	var decoded := BlueprintEngine.decode_share_code(BlueprintEngine.encode_share_code(captured))
	expect.call(not decoded.pieces[1].has("id") and decoded.pieces[1].wire_index == 0, "share preserves links but not IDs")
	var rotated := BlueprintEngine.compute_rotated_stamp(decoded, Vector3(8, 0, 4), 90)
	expect.call(rotated[1].pos.is_equal_approx(Vector3(8, 0, 0)) and rotated[1].rot == 90, "positive yaw follows Godot basis")
	expect.call(rotated[1].priority == 1 and not rotated[1].enabled and rotated[1].wire_index == 0, "wiring controls survive share and transform")
	var meta := BlueprintEngine.compute_blueprint_meta(decoded)
	var result := BlueprintEngine.validate_stamp(rotated, {}, meta.total_cost, true)
	expect.call(result.can_place and result.stage.pieces[2].wire_to == 1, "relative links resolve to new stage IDs")
	var legacy := {"pieces":[{"type":"foundation", "offset":[0, 0, 0], "theme":"Crystal", "legacy_anchor":true}]}
	decoded = BlueprintEngine.decode_share_code(_code(legacy))
	expect.call(not decoded.is_empty() and not decoded.pieces[0].has("legacy_anchor"), "legacy RB-BP1 sanitized")
	expect.call(BlueprintEngine.compute_blueprint_meta(decoded).total_cost == BuildingEngine.bill("foundation", "Crystal"), "metadata includes theme costs")
	var vehicle := {"pieces":[{"type":"dynamic_chassis", "offset":Vector3.ZERO}], "is_vehicle":true}
	expect.call(BlueprintEngine.decode_share_code(BlueprintEngine.encode_share_code(vehicle)).is_vehicle, "vehicle codes preserved")
	for bad: Variant in [{"type":"unknown"}, {"type":"wall", "offset":[1, 2]}, {"type":"wall", "rot":45}, {"type":"wall", "wire_index":7}, {"type":"wall", "priority":4}, {"type":"wall", "enabled":"false"}, null]:
		expect.call(BlueprintEngine.decode_share_code(_code({"pieces":[bad]})).is_empty(), "malformed blueprint entry rejected: %s" % [bad])
	var oversized: Array = []
	oversized.resize(129)
	oversized.fill(legacy.pieces[0])
	expect.call(BlueprintEngine.decode_share_code(_code({"pieces":oversized})).is_empty(), "import bounded at 128 entries")
	for bp: Dictionary in Registry.OUTPOST_PREFABS + Registry.STARTER_BLUEPRINTS:
		if bp.get("is_vehicle", false):
			continue
		var origin := Vector3(10, 0, 10)
		var parts := BlueprintEngine.compute_rotated_stamp(bp, origin, 270)
		var cost: Dictionary = BlueprintEngine.compute_blueprint_meta(bp).total_cost
		result = BlueprintEngine.validate_stamp(parts, {}, cost, false)
		expect.call(result.can_place, "%s rotated field stamp: %s" % [bp.name, result.reason])
		result = BlueprintEngine.validate_stamp(parts, {1:{"pos":origin}}, cost, true)
		expect.call(result.has_overlap, "%s blocked by position-only legacy marker" % bp.name)
