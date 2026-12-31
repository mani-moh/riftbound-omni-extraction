class_name RaidDirector
extends RefCounted
## Pluggable Raid Mode Registry & Dynamic Mid-Raid Event Scheduler.
## Ships with 2 playable Raid Modes (Tactical Extraction, High-Value Blitz) and
## 3 dynamic mid-raid world events (Contested Supply Drop, Syndicate Hunter Squad,
## Scavenger Supply Convoy), plus extensible registration APIs for future modes/events.

static var _raid_modes: Dictionary = {}
static var _event_types: Dictionary = {}
static var _defaults_ready: bool = false

var active_mode_id: String = "tactical_extraction"
var active_events: Array[Dictionary] = []
var _triggered_counts: Dictionary = {}
var _event_cooldowns: Dictionary = {}
var _event_schedule: Dictionary = {}
var _ordered_ids := []
var _seen := {}
var results: Array[String] = []
var _next_start := 0.0
var _proposal := {}
var _generation := 0
var _next_event_uid: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func _ensure_defaults() -> void:
	if _defaults_ready:
		return
	_defaults_ready = true

	register_raid_mode("tactical_extraction", {
		"id": "tactical_extraction",
		"name": "Tactical Extraction",
		"subtitle": "Standard Storm · 4 Conditional Extracts · Balanced Patrols · Dynamic World Events",
		"color": "#38bdf8",
		"storm_speed_mult": 1.0,
		"loot_luck_mult": 1.0,
		"contraband_mult": 1.0,
		"extract_credit_mult": 1.0,
		"hunter_heat_threshold": 55.0,
		"hunter_cooldown": 75.0,
		"event_pace_mult": 1.0,
	})

	register_raid_mode("high_value_blitz", {
		"id": "high_value_blitz",
		"name": "High-Value Blitz",
		"subtitle": "30% Faster Storm · +50% Loot Luck · Aggressive Hunter Squads · +35% Credit Payout",
		"color": "#f59e0b",
		"storm_speed_mult": 1.30,
		"loot_luck_mult": 1.50,
		"contraband_mult": 1.35,
		"extract_credit_mult": 1.35,
		"hunter_heat_threshold": 35.0,
		"hunter_cooldown": 50.0,
		"event_pace_mult": 0.78,
	})

	register_event_type("contested_supply_drop", {
		"id": "contested_supply_drop",
		"title": "CONTESTED SUPPLY DROP",
		"radio": "ORBITAL DROP INBOUND — Golden supply crate descending in contested sector! Raider guards spotted.",
		"color": "#fbbf24",
		"icon": "airdrop",
		"min_time": 65.0,
		"max_time": 95.0,
		"min_heat": 0.0,
		"cooldown": 115.0,
		"max_triggers": 2,
		"duration": 140.0,
	})

	register_event_type("syndicate_hunter_squad", {
		"id": "syndicate_hunter_squad",
		"title": "SYNDICATE HUNTER SQUAD",
		"radio": "WARNING: Syndicate Hunter Squad triangulated your heat signature! Relocate or fortify!",
		"color": "#fb7185",
		"icon": "hunter",
		"min_time": 20.0,
		"max_time": 20.0,
		"min_heat": 55.0,
		"cooldown": 75.0,
		"max_triggers": 3,
		"duration": 95.0,
	})

	register_event_type("scavenger_supply_convoy", {
		"id": "scavenger_supply_convoy",
		"title": "SCAVENGER SUPPLY CONVOY",
		"radio": "INTEL: Armored Scavenger Supply Convoy transiting between sector POIs! Eliminate escort for Lockbox.",
		"color": "#38bdf8",
		"icon": "convoy",
		"min_time": 120.0,
		"max_time": 160.0,
		"min_heat": 0.0,
		"cooldown": 160.0,
		"max_triggers": 1,
		"duration": 150.0,
	})


static func register_raid_mode(mode_id: String, spec: Dictionary) -> void:
	_ensure_defaults()
	if mode_id.is_empty():
		return
	var clean: Dictionary = spec.duplicate(true)
	clean["id"] = mode_id
	if not clean.has("name"):
		clean["name"] = mode_id.capitalize()
	if not clean.has("subtitle"):
		clean["subtitle"] = "Custom Raid Mode"
	if not clean.has("color"):
		clean["color"] = "#38bdf8"
	clean["storm_speed_mult"] = float(clean.get("storm_speed_mult", 1.0))
	clean["loot_luck_mult"] = float(clean.get("loot_luck_mult", 1.0))
	clean["contraband_mult"] = float(clean.get("contraband_mult", 1.0))
	clean["extract_credit_mult"] = float(clean.get("extract_credit_mult", 1.0))
	clean["hunter_heat_threshold"] = float(clean.get("hunter_heat_threshold", 55.0))
	clean["hunter_cooldown"] = float(clean.get("hunter_cooldown", 75.0))
	clean["event_pace_mult"] = float(clean.get("event_pace_mult", 1.0))
	_raid_modes[mode_id] = clean


static func unregister_raid_mode(mode_id: String) -> void:
	_ensure_defaults()
	if mode_id == "tactical_extraction" or mode_id == "high_value_blitz":
		return
	_raid_modes.erase(mode_id)


static func get_raid_modes() -> Dictionary:
	_ensure_defaults()
	return _raid_modes.duplicate(true)


static func get_raid_mode(mode_id: String) -> Dictionary:
	_ensure_defaults()
	if _raid_modes.has(mode_id):
		return (_raid_modes[mode_id] as Dictionary).duplicate(true)
	return (_raid_modes["tactical_extraction"] as Dictionary).duplicate(true)


static func register_event_type(event_id: String, spec: Dictionary) -> void:
	_ensure_defaults()
	if event_id.is_empty():
		return
	var clean: Dictionary = spec.duplicate(true)
	clean["id"] = event_id
	if not clean.has("title"):
		clean["title"] = event_id.to_upper()
	if not clean.has("radio"):
		clean["radio"] = "DYNAMIC SECTOR EVENT: %s" % str(clean["title"])
	if not clean.has("color"):
		clean["color"] = "#fbbf24"
	if not clean.has("icon"):
		clean["icon"] = "event"
	clean["min_time"] = float(clean.get("min_time", 45.0))
	clean["max_time"] = float(clean.get("max_time", clean["min_time"]))
	clean["min_heat"] = float(clean.get("min_heat", 0.0))
	clean["cooldown"] = float(clean.get("cooldown", 90.0))
	clean["max_triggers"] = maxi(1, int(clean.get("max_triggers", 1)))
	clean["duration"] = float(clean.get("duration", 120.0))
	_event_types[event_id] = clean


static func unregister_event_type(event_id: String) -> void:
	_ensure_defaults()
	_event_types.erase(event_id)


static func get_event_types() -> Dictionary:
	_ensure_defaults()
	return _event_types.duplicate(true)


func reset(mode_id: String = "tactical_extraction", seed_val: int = 0) -> void:
	_ensure_defaults()
	active_mode_id = mode_id if _raid_modes.has(mode_id) else "tactical_extraction"
	active_events.clear()
	_seen.clear()
	results.clear()
	_next_start = 0.0
	_generation += 1
	_proposal.clear()
	_ordered_ids = _event_types.keys()
	_ordered_ids.sort()
	_triggered_counts.clear()
	_event_cooldowns.clear()
	_event_schedule.clear()
	_next_event_uid = 1
	if seed_val != 0:
		_rng.seed = seed_val
	else:
		_rng.randomize()

	var mode_spec: Dictionary = get_raid_mode(active_mode_id)
	var pace: float = clampf(float(mode_spec.get("event_pace_mult", 1.0)), 0.4, 2.0)
	for eid: Variant in _event_types.keys():
		var es: Dictionary = _event_types[eid]
		var lo: float = float(es.get("min_time", 45.0)) * pace
		var hi: float = maxf(lo, float(es.get("max_time", lo)) * pace)
		_event_schedule[str(eid)] = _rng.randf_range(lo, hi)
		_triggered_counts[str(eid)] = 0
		_event_cooldowns[str(eid)] = 0.0


func step_live(delta: float, elapsed: float, heat: float, player_pos: Vector3, holding: bool) -> Dictionary:
	_proposal = {}
	var response := step(delta,elapsed,heat,player_pos,true,holding)
	return {} if response.triggered.is_empty() else response.triggered[0]


func step(delta: float, elapsed: float, heat: float, player_pos: Vector3, live := false, holding := false) -> Dictionary:
	_ensure_defaults()
	var mode_spec: Dictionary = get_raid_mode(active_mode_id)
	var triggered: Array[Dictionary] = []

	# Decay cooldowns
	for cid: Variant in _event_cooldowns.keys():
		var cd: float = maxf(0.0, float(_event_cooldowns[cid]) - delta)
		_event_cooldowns[cid] = cd

	# Expire stale active events
	var keep_active: Array[Dictionary] = []
	for ev: Dictionary in active_events:
		if bool(ev.get("completed", false)):
			continue
		var ttl: float = float(ev.get("ttl", 120.0)) - delta
		ev["ttl"] = ttl
		if ttl > 0.0:
			keep_active.append(ev)
		else:
			complete_active_event(ev.uid,"EXPIRED")
	active_events = keep_active
	if live and (holding or elapsed < _next_start or active_events.size() >= 2):
		return {"triggered":triggered}

	# Evaluate all registered event types in deterministic order
	for ek: Variant in _ordered_ids:
		if not _event_types.has(ek): continue
		var eid: String = str(ek)
		var spec: Dictionary = _event_types[eid]
		var count: int = int(_triggered_counts.get(eid, 0))
		var max_tr: int = int(spec.get("max_triggers", 1))
		if count >= max_tr:
			continue
		if float(_event_cooldowns.get(eid, 0.0)) > 0.0:
			continue

		var sched_t: float = float(_event_schedule.get(eid, float(spec.get("min_time", 45.0))))
		if elapsed < sched_t:
			continue

		var req_heat: float = float(spec.get("min_heat", 0.0))
		if eid == "syndicate_hunter_squad":
			req_heat = float(mode_spec.get("hunter_heat_threshold", req_heat))
		if heat < req_heat:
			continue

		# Trigger event!
		if not live: _triggered_counts[eid] = count + 1
		var cd_val: float = float(spec.get("cooldown", 90.0))
		if eid == "syndicate_hunter_squad":
			cd_val = float(mode_spec.get("hunter_cooldown", cd_val))
		if not live: _event_cooldowns[eid] = cd_val

		var uid: String = "%s_%d" % [eid, _next_event_uid]
		_next_event_uid += 1
		var target_pos: Vector3 = _pick_event_position(eid, player_pos)

		var payload: Dictionary = {
			"uid": uid,
			"event_id": eid,
			"title": str(spec.get("title", eid.to_upper())),
			"radio": str(spec.get("radio", "")),
			"color": str(spec.get("color", "#fbbf24")),
			"icon": str(spec.get("icon", "event")),
			"pos": target_pos,
			"status": "ACTIVE",
			"ttl": float(spec.get("duration", 120.0)),
			"completed": false,
		}
		triggered.append(payload)
		if live:
			payload["generation"] = _generation
			_proposal = {"uid":uid,"id":eid,"cd":cd_val,"time":elapsed}
			break

	return {
		"triggered": triggered,
		"active_events": active_events,
		"mode_id": active_mode_id,
	}


func _pick_event_position(eid: String, player_pos: Vector3) -> Vector3:
	var limit: float = Registry.MAP_HALF - 24.0
	if eid == "syndicate_hunter_squad":
		var ang: float = _rng.randf() * TAU
		var dist: float = _rng.randf_range(65.0, 85.0)
		return Vector3(
			clampf(player_pos.x + cos(ang) * dist, -limit, limit),
			0.0,
			clampf(player_pos.z + sin(ang) * dist, -limit, limit)
		)
	elif eid == "contested_supply_drop":
		# Drop into Amber/Red contested band (52..105m from center)
		var ang2: float = _rng.randf() * TAU
		var dist2: float = _rng.randf_range(52.0, 105.0)
		return Vector3(
			clampf(cos(ang2) * dist2, -limit, limit),
			0.0,
			clampf(sin(ang2) * dist2, -limit, limit)
		)
	else:
		var ang3: float = _rng.randf() * TAU
		var dist3: float = _rng.randf_range(60.0, 115.0)
		return Vector3(
			clampf(cos(ang3) * dist3, -limit, limit),
			0.0,
			clampf(sin(ang3) * dist3, -limit, limit)
		)


func known(uid: String) -> bool:
	return uid.is_empty() or _seen.has(uid)


func active(uid: String) -> bool:
	for ev in active_events:
		if ev.uid == uid and not ev.get("completed",false): return true
	return false


func can_register(ev: Dictionary) -> bool:
	if known(ev.get("uid","")): return false
	if not ev.has("generation"): return true
	return ev.generation == _generation and ev.uid == _proposal.get("uid") and ev.event_id == _proposal.get("id")


func register_active_event(ev: Dictionary) -> void:
	if not can_register(ev): return
	_seen[ev.uid] = true
	if _proposal.get("uid") == ev.uid:
		var id: String = _proposal.id
		_triggered_counts[id] += 1
		_event_cooldowns[id] = _proposal.cd
		_next_start = _proposal.time+12.0
		_proposal = {}
	active_events.append(ev)


func update_active_event_pos(uid: String, pos: Vector3, status_text: String = "") -> void:
	for ev: Dictionary in active_events:
		if str(ev.get("uid", "")) == uid:
			ev["pos"] = pos
			if not status_text.is_empty():
				ev["status"] = status_text
			return


func complete_active_event(uid: String, outcome := "COMPLETED") -> void:
	for ev: Dictionary in active_events:
		if str(ev.get("uid", "")) == uid:
			if ev.get("completed",false): return
			ev["completed"] = true
			results.append("%s • %s" % [ev.get("title",uid),outcome])
			return


func summary() -> Array[String]:
	var rows := results.duplicate()
	for ev in active_events:
		if not ev.get("completed",false): rows.append("%s • LEFT ACTIVE" % ev.get("title",ev.uid))
	return rows


func get_primary_active_event(preferred := "") -> Dictionary:
	if not preferred.is_empty():
		for ev in active_events:
			if ev.uid == preferred and not ev.get("completed",false): return ev
	for ev: Dictionary in active_events:
		if not bool(ev.get("completed", false)):
			return ev
	return {}
