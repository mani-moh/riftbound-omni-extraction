extends RefCounted


func run(main: Node,expect: Callable) -> void:
	var director:=LodDirector.new()
	for _i: int in 20: director.record_frame_time(0.035)
	expect.call(director.auto_degrade_hint.is_empty(),"isolated slow frames do not issue a quality advisory")
	for _i: int in 80: director.record_frame_time(0.05)
	expect.call(not director.auto_degrade_hint.is_empty() and director.auto_degrade_hint.contains("Sustained"),"sustained frame pressure reports a measured advisory")
	for _i: int in 480: director.record_frame_time(0.01)
	expect.call(director.auto_degrade_hint.is_empty(),"advisory clears only after sustained healthy frame time")
	director.set_performance_tier("max_fps")
	director.record_frame_time(0.05)
	expect.call(director.get_summary().get("perf_tier","")=="max_fps" and director.get_summary().has("slow_threshold_ms"),"LOD telemetry identifies the actual preset and its thresholds")
	var diagnostics: Control=main.get_node("UILayer/DiagnosticsOverlay")
	diagnostics.visible=true
	diagnostics._process(0.0)
	expect.call(str(diagnostics.get("_memory_label").text).contains("MiB static") and str(diagnostics.get("_memory_label").text).contains("nodes") and str(diagnostics.get("_memory_label").text).contains("resources"),"F9 renders memory, node and resource counts")
	diagnostics.visible=false
