extends SceneTree
## Repeatable CPU/frame-time benchmark for the main playable scenes.
## Run through tests/performance.sh so saves and cloud state stay isolated.

const STRESS_ENEMIES: int = 18

var _main: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	seed(914009)
	var main_scene: PackedScene = load("res://scenes/Main.tscn")
	var game_state: Node = root.get_node("GameState")
	var registry: Node = root.get_node("Registry")
	game_state.settings["show_touch_controls"] = true
	var warmup_frames: int = int(OS.get_environment("RIFTBOUND_PERF_WARMUP"))
	var measure_frames: int = int(OS.get_environment("RIFTBOUND_PERF_FRAMES"))
	if warmup_frames <= 0:
		warmup_frames = 90
	if measure_frames <= 0:
		measure_frames = 600
	_main = main_scene.instantiate()
	root.add_child(_main)
	current_scene = _main
	await _wait_frames(warmup_frames)
	await _measure("home", warmup_frames, measure_frames)
	if OS.get_environment("RIFTBOUND_PERF_COMPARE") == "1":
		_set_tier(game_state, "mobile")
		await _wait_frames(warmup_frames)
		await _measure("home_mobile_visuals", warmup_frames, measure_frames)
		_set_tier(game_state, "balanced")

	_main.load_raid()
	await _wait_frames(warmup_frames)
	var world: Node = _main.current_world
	if is_instance_valid(world) and world.has_method("_spawn_enemy"):
		var archs: Array[String] = ["grunt", "rusher", "drone", "sniper", "hound"]
		var diff: Dictionary = registry.DIFFICULTIES.get(game_state.get_active_difficulty(), registry.DIFFICULTIES["Standard"])
		for i: int in range(STRESS_ENEMIES):
			var angle: float = float(i) * TAU / float(STRESS_ENEMIES)
			var pos: Vector3 = Vector3(cos(angle) * 38.0, 1.0, sin(angle) * 38.0)
			world.call("_spawn_enemy", pos, archs[i % archs.size()], "Syndicate", float(diff["hp_mult"]), float(diff["dmg_mult"]))
	await _wait_frames(warmup_frames)
	await _measure("raid_%d_enemies" % STRESS_ENEMIES, warmup_frames, measure_frames)
	if OS.get_environment("RIFTBOUND_PERF_COMPARE") == "1":
		_set_tier(game_state, "mobile")
		await _wait_frames(warmup_frames)
		await _measure("raid_%d_enemies_mobile_visuals" % STRESS_ENEMIES, warmup_frames, measure_frames)
		_set_tier(game_state, "balanced")
	_main.queue_free()
	await process_frame
	print("PASS performance benchmark")
	quit(0)


func _measure(label: String, warmup: int, count: int) -> void:
	await _wait_frames(warmup)
	var samples: PackedFloat64Array = []
	samples.resize(count)
	var previous: int = Time.get_ticks_usec()
	for i: int in range(count):
		await process_frame
		var now: int = Time.get_ticks_usec()
		samples[i] = float(now - previous) / 1000.0
		previous = now
	samples.sort()
	var total: float = 0.0
	for sample: float in samples:
		total += sample
	var mean: float = total / float(samples.size())
	var p50: float = samples[int(float(samples.size() - 1) * 0.50)]
	var p95: float = samples[int(float(samples.size() - 1) * 0.95)]
	var p99: float = samples[int(float(samples.size() - 1) * 0.99)]
	print("PERF %s mean_ms=%.3f p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f fps_mean=%.1f fps_p95=%.1f" % [label, mean, p50, p95, p99, 1000.0 / mean, 1000.0 / p95])


func _wait_frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _set_tier(game_state: Node, tier: String) -> void:
	game_state.settings["perf_tier"] = tier
	root.get_node("EventBus").settings_changed.emit()
