class_name LodDirector
extends RefCounted
## Dynamic LOD & Distance-Culling Director with 5 tiers and 3 performance presets.

enum Tier { CRITICAL_NEAR, NEAR, MID, FAR, CULLED }

const PRESETS: Dictionary = {
	"mobile": {"critical": 30.0, "near": 70.0, "mid": 140.0, "far": 230.0},
	"max_fps": {"critical": 22.0, "near": 48.0, "mid": 90.0, "far": 150.0},
	"balanced": {"critical": 30.0, "near": 70.0, "mid": 140.0, "far": 230.0},
	"ultra": {"critical": 45.0, "near": 110.0, "mid": 220.0, "far": 360.0},
}

var perf_tier: String = "balanced"
var smoothed_frame_ms: float = 16.6
var auto_degrade_hint: String = ""
var tier_counts: Array[int] = [0, 0, 0, 0, 0]
var _frame_counter: int = 0
var _slow_frame_seconds: float=0.0
var _healthy_frame_seconds: float=0.0
const SLOW_FRAME_THRESHOLD_MS: float=28.0
const RECOVERY_FRAME_THRESHOLD_MS: float=22.0
const SLOW_FRAME_DWELL_SECONDS: float=1.5
const RECOVERY_DWELL_SECONDS: float=3.0


func set_performance_tier(tier_name: String) -> void:
	if PRESETS.has(tier_name):
		perf_tier = tier_name


func record_frame_time(delta: float) -> void:
	_frame_counter += 1
	var ms: float = delta * 1000.0
	smoothed_frame_ms = lerpf(smoothed_frame_ms, ms, 0.08)
	if smoothed_frame_ms>SLOW_FRAME_THRESHOLD_MS:
		_slow_frame_seconds+=maxf(0.0,delta)
		_healthy_frame_seconds=0.0
		if _slow_frame_seconds>=SLOW_FRAME_DWELL_SECONDS and perf_tier!="max_fps":
			auto_degrade_hint="Sustained %.1f ms frames — consider the Max FPS preset" % smoothed_frame_ms
	else:
		_slow_frame_seconds=maxf(0.0,_slow_frame_seconds-maxf(0.0,delta)*0.5)
		if smoothed_frame_ms<RECOVERY_FRAME_THRESHOLD_MS:
			_healthy_frame_seconds+=maxf(0.0,delta)
			if _healthy_frame_seconds>=RECOVERY_DWELL_SECONDS: auto_degrade_hint=""
		else:
			_healthy_frame_seconds=0.0


func reset_counts() -> void:
	for i: int in range(5):
		tier_counts[i] = 0


func classify_dist_sq(dist_sq: float) -> int:
	var p: Dictionary = PRESETS.get(perf_tier, PRESETS["balanced"])
	var c: float = float(p["critical"])
	if dist_sq <= c * c:
		tier_counts[Tier.CRITICAL_NEAR] += 1
		return Tier.CRITICAL_NEAR
	var n: float = float(p["near"])
	if dist_sq <= n * n:
		tier_counts[Tier.NEAR] += 1
		return Tier.NEAR
	var m: float = float(p["mid"])
	if dist_sq <= m * m:
		tier_counts[Tier.MID] += 1
		return Tier.MID
	var f: float = float(p["far"])
	if dist_sq <= f * f:
		tier_counts[Tier.FAR] += 1
		return Tier.FAR
	tier_counts[Tier.CULLED] += 1
	return Tier.CULLED


func should_tick_entity(tier: int, entity_id: int) -> bool:
	match tier:
		Tier.CRITICAL_NEAR:
			return true
		Tier.NEAR:
			return true
		Tier.MID:
			return ((_frame_counter + entity_id) & 1) == 0
		Tier.FAR:
			return ((_frame_counter + entity_id) & 3) == 0
		_:
			return false


func get_summary() -> Dictionary:
	return {
		"perf_tier": perf_tier,
		"smoothed_ms": snappedf(smoothed_frame_ms, 0.1),
		"critical_near": tier_counts[0],
		"near": tier_counts[1],
		"mid": tier_counts[2],
		"far": tier_counts[3],
		"culled": tier_counts[4],
		"hint": auto_degrade_hint,
		"slow_frame_seconds": snappedf(_slow_frame_seconds,0.1),
		"slow_threshold_ms": SLOW_FRAME_THRESHOLD_MS,
		"recovery_threshold_ms": RECOVERY_FRAME_THRESHOLD_MS,
	}
