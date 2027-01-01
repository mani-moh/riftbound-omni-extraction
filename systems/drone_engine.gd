class_name DroneEngine
extends RefCounted
## Autonomous Collector Drone logic for MK-I Quarry, MK-II Salvage, and MK-III Chrono-Swarm.


static func create_runtime_state(drone_id: String) -> Dictionary:
	var spec: Dictionary = Registry.COLLECTOR_DRONES.get(drone_id, Registry.COLLECTOR_DRONES["mk1_quarry"])
	return {
		"id": str(spec["id"]),
		"name": str(spec["name"]),
		"battery": float(spec["battery"]),
		"max_battery": float(spec["battery"]),
		"radius": float(spec["radius"]),
		"max_tier": int(spec["max_tier"]),
		"salvage": bool(spec["salvage"]),
		"vacuum": bool(spec["vacuum"]),
		"auto_smelt": bool(spec["auto_smelt"]),
		"vault_ping": float(spec["vault_ping"]),
		"ping_timer": 0.0,
		"pinged": false,
		"harvest_timer": 0.0,
		"items_collected": 0,
	}


static func step_drone(state: Dictionary, delta: float) -> Dictionary:
	var out: Dictionary = {"expired": false, "do_harvest": false, "do_vault_ping": false}
	if state.is_empty():
		out["expired"] = true
		return out
	state["battery"] = maxf(0.0, float(state["battery"]) - delta)
	if float(state["battery"]) <= 0.0:
		out["expired"] = true
		return out
	state["harvest_timer"] = float(state.get("harvest_timer", 0.0)) + delta
	if float(state["harvest_timer"]) >= 1.8:
		state["harvest_timer"] = 0.0
		out["do_harvest"] = true
	var vp: float = float(state.get("vault_ping", 0.0))
	if vp > 0.0 and not bool(state.get("pinged", false)):
		state["ping_timer"] = float(state.get("ping_timer", 0.0)) + delta
		if float(state["ping_timer"]) >= vp:
			state["ping_timer"] = 0.0
			out["do_vault_ping"] = true
	return out
