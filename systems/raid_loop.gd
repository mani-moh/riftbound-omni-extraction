class_name RaidLoop
extends RefCounted
## Extraction raid state machine: storm collapse, raid heat, 3 extraction beacon types,
## grading (S/A/B/C/D), multiplier aggregation, and payout settlement.

const ROUTES := ["Perimeter", "Powered", "Skiff", "Loud", "Rift"]
const TERMS := {
	"Perimeter":"Free • quiet", "Powered":"20 W or alarm breaker",
	"Skiff":"150 cr or 1 token • no refund", "Loud":"Loud • frequent waves",
	"Rift":"Vault or boss • frequent waves"
}

static func hold_duration(route: String, speed: float) -> float:
	var scale_hold := float(GameState.get_active_rule_setting("extract_hold",12.0))/12.0
	return maxf(4.0,Registry.EXTRACTION_TYPES[route].hold*scale_hold/maxf(0.5,speed))

var elapsed: float = 0.0
var storm_duration: float = 280.0
var storm_radius: float = 760.0
var storm_center: Vector3 = Vector3.ZERO
var heat: float = 0.0
var _next_shot_heat := 0.0
var extracting: bool = false
var extract_type: String = "Loud"
var extract_progress: float = 0.0
var extract_hold_time: float = 32.0
var extract_pos: Vector3 = Vector3.ZERO
var extract_zone_radius: float = 12.0
var extract_in_zone: bool = true
var wave_timer: float = 0.0
var power_lost := false

func pause_reason() -> String:
	if not extracting: return ""
	if not extract_in_zone: return "RETURN + RESTORE POWER" if power_lost else "RETURN TO ZONE"
	return "RESTORE POWER" if power_lost else ""

func cancel() -> void:
	extracting = false
	extract_progress = 0.0
	wave_timer = 0.0
	power_lost = false
	extract_in_zone = true

func storm_eta(at: Vector3) -> float:
	var radius := Vector2(at.x-storm_center.x, at.z-storm_center.z).length()
	if radius <= 36.0: return INF
	return maxf(0,storm_duration*(Registry.MAP_HALF-radius)/(Registry.MAP_HALF-36.0)-elapsed)


func reset(duration_sec: float, mutators: Array = []) -> void:
	cancel()
	elapsed = 0.0
	var mult: float = 1.35 if (mutators.has("Fast Collapse") or mutators.has("shrinking_fast")) else 1.0
	storm_duration = maxf(60.0, duration_sec / mult)
	storm_radius = Registry.MAP_HALF
	storm_center = Vector3.ZERO
	heat = 0.0
	_next_shot_heat = 0.0
	extracting = false
	extract_progress = 0.0
	extract_pos = Vector3.ZERO
	extract_in_zone = true
	wave_timer = 0.0


func step(delta: float, player_pos: Vector3, transit_power := true) -> Dictionary:
	elapsed += delta
	var t: float = clampf(elapsed / storm_duration, 0.0, 1.0)
	storm_radius = lerpf(Registry.MAP_HALF, 36.0, t)
	var dist_center: float = Vector2(player_pos.x - storm_center.x, player_pos.z - storm_center.z).length()
	var in_storm: bool = dist_center > storm_radius
	var storm_dps: float = (6.0 + t * 18.0) if in_storm else 0.0
	var spawn_wave: bool = false
	var extracted_now: bool = false

	if extracting:
		var dist_zone: float = Vector2(player_pos.x - extract_pos.x, player_pos.z - extract_pos.z).length()
		extract_in_zone = dist_zone <= extract_zone_radius
		power_lost = extract_type=="Powered" and not transit_power
		if extract_in_zone and not power_lost:
			extract_progress += delta
			wave_timer += delta
		var spec: Dictionary = Registry.EXTRACTION_TYPES.get(extract_type, Registry.EXTRACTION_TYPES["Loud"])
		if wave_timer >= float(spec["wave_interval"]):
			wave_timer = 0.0
			spawn_wave = true
		if extract_progress >= extract_hold_time:
			spawn_wave = false
			extracted_now = true
			extracting = false

	return {
		"in_storm": in_storm,
		"storm_dps": storm_dps,
		"storm_radius": storm_radius,
		"spawn_wave": spawn_wave,
		"extracted_now": extracted_now,
		"extract_in_zone": extract_in_zone,
	}


func start_extraction(beacon_type: String, has_vault_or_boss: bool, custom_hold_override: float = 0.0, zone_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	if extracting or not Registry.EXTRACTION_TYPES.has(beacon_type): return {"ok":false,"reason":"Route unavailable"}
	power_lost = false
	var spec: Dictionary = Registry.EXTRACTION_TYPES.get(beacon_type, Registry.EXTRACTION_TYPES["Loud"])
	if bool(spec.get("requires_key", false)) and not has_vault_or_boss:
		return {"ok": false, "reason": "Rift Portal requires Vault Data Core or Sector Boss KO!"}
	extract_type = beacon_type
	extracting = true
	extract_progress = 0.0
	extract_pos = zone_pos
	extract_in_zone = true
	wave_timer = 0.0
	extract_hold_time = custom_hold_override if custom_hold_override > 0.0 else float(spec["hold"])
	match beacon_type:
		"Loud":
			add_heat(35.0)
		"Rift":
			add_heat(30.0)
		"Powered":
			add_heat(18.0)
		"Skiff":
			add_heat(14.0)
		_:
			add_heat(8.0)
	return {"ok": true, "reason": "", "hold": extract_hold_time}


func add_heat(amount: float) -> void:
	heat = clampf(heat + amount, 0.0, 100.0)


static func compute_total_multiplier(difficulty: String, mutators: Array, beacon_type: String, armor_extract_bonus: float, trophy_loot_bonus: float) -> float:
	var diff_mult: float = float(Registry.DIFFICULTIES.get(difficulty, Registry.DIFFICULTIES["Standard"])["loot_mult"])
	var mut_mult: float = 1.0
	for m: Variant in mutators:
		var ms: String = str(m)
		if Registry.MUTATORS.has(ms):
			mut_mult *= float(Registry.MUTATORS[ms]["loot_mult"])
	var beacon_bonus: float = float(Registry.EXTRACTION_TYPES.get(beacon_type, Registry.EXTRACTION_TYPES["Loud"])["bonus"])
	return diff_mult * mut_mult * (1.0 + beacon_bonus + armor_extract_bonus + trophy_loot_bonus)


static func compute_grade(loot_value: int, kills: int, boss_ko: bool, extracted: bool) -> String:
	if not extracted:
		return "D"
	var score: int = loot_value + kills * 45 + (600 if boss_ko else 0)
	if score >= 1400:
		return "S"
	elif score >= 900:
		return "A"
	elif score >= 500:
		return "B"
	elif score >= 200:
		return "C"
	return "D"


func shot_radius(radius: float, weather: String) -> float:
	return radius*float(Registry.WEATHER_STATES.get(weather,{}).get("shot_audibility",1.0))


func register_shot(radius: float, weather: String) -> float:
	if radius >= 40.0 and elapsed >= _next_shot_heat:
		add_heat(2.0 if radius >= 56.0 else 1.0)
		_next_shot_heat = elapsed+1.0
	return shot_radius(radius,weather)
