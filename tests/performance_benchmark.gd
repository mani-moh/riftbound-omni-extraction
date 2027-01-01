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
	print("PERF ENV os=%s display=%s renderer=%s size=%s physics_hz=%s" % [OS.get_name(),DisplayServer.get_name(),str(ProjectSettings.get_setting("rendering/renderer/rendering_method","unknown")),str(DisplayServer.window_get_size()),str(Engine.physics_ticks_per_second)])
	game_state.settings["show_touch_controls"] = true
	var warmup_frames: int = int(OS.get_environment("RIFTBOUND_PERF_WARMUP"))
	var measure_frames: int = int(OS.get_environment("RIFTBOUND_PERF_FRAMES"))
	if warmup_frames <= 0:
		warmup_frames = 90
	if measure_frames <= 0:
		measure_frames = 600
	_main = main_scene.instantiate()
	var home_ready_start: int=Time.get_ticks_usec()
	root.add_child(_main)
	current_scene = _main
	await process_frame
	print("PERF ready_citadel_ms=%.3f" % (float(Time.get_ticks_usec()-home_ready_start)/1000.0))
	await _wait_frames(warmup_frames)
	await _measure("home", warmup_frames, measure_frames)
	if OS.get_environment("RIFTBOUND_PERF_COMPARE") == "1":
		_set_tier(game_state, "mobile")
		await _wait_frames(warmup_frames)
		await _measure("home_mobile_visuals", warmup_frames, measure_frames)
		_set_tier(game_state, "balanced")

	var raid_ready_start: int=Time.get_ticks_usec()
	_main.load_raid()
	await process_frame
	print("PERF ready_raid_ms=%.3f" % (float(Time.get_ticks_usec()-raid_ready_start)/1000.0))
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
	await _measure_biome_terrain(registry)
	_main.queue_free()
	await process_frame
	print("PASS performance benchmark")
	quit(0)


func _measure(label: String, warmup: int, count: int) -> void:
	await _wait_frames(warmup)
	var samples: PackedFloat64Array = []
	samples.resize(count)
	var memory_start: int=int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var memory_peak: int=memory_start
	var nodes_start: int=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var nodes_peak: int=nodes_start
	var resources_start: int=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var resources_peak: int=resources_start
	var previous: int = Time.get_ticks_usec()
	for i: int in range(count):
		await process_frame
		var now: int = Time.get_ticks_usec()
		samples[i] = float(now - previous) / 1000.0
		previous = now
		memory_peak=maxi(memory_peak,int(Performance.get_monitor(Performance.MEMORY_STATIC)))
		nodes_peak=maxi(nodes_peak,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		resources_peak=maxi(resources_peak,int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))
	samples.sort()
	var total: float = 0.0
	for sample: float in samples:
		total += sample
	var mean: float = total / float(samples.size())
	var p50: float = samples[int(float(samples.size() - 1) * 0.50)]
	var p95: float = samples[int(float(samples.size() - 1) * 0.95)]
	var p99: float = samples[int(float(samples.size() - 1) * 0.99)]
	print("PERF %s mean_ms=%.3f p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f fps_mean=%.1f fps_p95=%.1f memory_start_mib=%.1f memory_peak_mib=%.1f nodes_start=%d nodes_peak=%d resources_start=%d resources_peak=%d" % [label, mean, p50, p95, p99, 1000.0 / mean, 1000.0 / p95,float(memory_start)/(1024.0*1024.0),float(memory_peak)/(1024.0*1024.0),nodes_start,nodes_peak,resources_start,resources_peak])


func _measure_biome_terrain(registry: Node) -> void:
	var biome_builder: Script=load("res://scenes/biome_kits.gd") as Script
	if biome_builder==null:
		printerr("Could not load biome terrain builder after autoload startup.")
		quit(1)
		return
	for biome: Dictionary in registry.BIOMES:
		var root_node:=Node3D.new()
		root.add_child(root_node)
		var start_usec: int=Time.get_ticks_usec()
		biome_builder.call("build_biome_terrain",root_node,biome)
		await process_frame
		print("PERF terrain_%s build_ms=%.3f memory_mib=%.1f" % [str(biome.get("id","unknown")),float(Time.get_ticks_usec()-start_usec)/1000.0,float(Performance.get_monitor(Performance.MEMORY_STATIC))/(1024.0*1024.0)])
		root_node.queue_free()
		biome_builder.call("clear_active_terrain")
		await process_frame


func _wait_frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _set_tier(game_state: Node, tier: String) -> void:
	game_state.settings["perf_tier"] = tier
	root.get_node("EventBus").settings_changed.emit()
