extends RefCounted


func _reference(player_pos: Vector3, candidates: Array, max_range: float = 4.8) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -99999.0
	for candidate: Variant in candidates:
		if not (candidate is Dictionary):
			continue
		var dist: float = player_pos.distance_to(candidate.get("pos", Vector3.ZERO))
		var required_range: float = float(candidate.get("range", max_range))
		if dist > required_range:
			continue
		var kind: String = str(candidate.get("kind", "crate"))
		var priority: float = float(InteractionEngine.PRIORITY_ORDER.get(kind, 40))
		var score: float = priority - dist * 4.0
		if score > best_score:
			best_score = score
			best = candidate
	return best


func run(expect: Callable) -> void:
	var cutout_safe: Rect2 = UiTheme.safe_rect_to_local(Vector2(400.0, 900.0), Rect2(20.0, 36.0, 360.0, 828.0), Transform2D.IDENTITY)
	expect.call(cutout_safe == Rect2(20.0, 36.0, 360.0, 828.0), "display cutout safe-area mapping respects viewport insets")
	var scaled_safe: Rect2 = UiTheme.safe_rect_to_local(Vector2(400.0, 900.0), Rect2(20.0, 36.0, 360.0, 828.0), Transform2D(0.0, Vector2(2.0, 2.0), 0.0, Vector2.ZERO))
	expect.call(scaled_safe == Rect2(10.0, 18.0, 180.0, 414.0), "safe area maps through viewport scaling")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 75031
	var kinds: Array[String] = ["extract", "vault", "vehicle", "station", "crate", "unknown"]
	for sample: int in range(240):
		var candidates: Array = []
		var candidate_count: int = rng.randi_range(0, 64)
		for index: int in range(candidate_count):
			candidates.append({
				"kind": kinds[rng.randi_range(0, kinds.size() - 1)],
				"pos": Vector3(rng.randf_range(-12.0, 12.0), rng.randf_range(-2.0, 2.0), rng.randf_range(-12.0, 12.0)),
				"range": rng.randf_range(0.1, 10.0),
				"id": index,
			})
		var player_pos: Vector3 = Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
		expect.call(InteractionEngine.resolve_best_target(player_pos, candidates) == _reference(player_pos, candidates), "optimized interaction resolver matches baseline sample %d" % sample)
	var edge: Array = [{"kind":"station", "pos":Vector3.ZERO, "range":2.0, "id":"range-edge"}]
	expect.call(InteractionEngine.resolve_best_target(Vector3(2.0, 0.0, 0.0), edge).get("id", "") == "range-edge", "interaction range remains inclusive at exact boundary")
