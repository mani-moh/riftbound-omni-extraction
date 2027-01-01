class_name AbilityEngine
extends RefCounted
## Shared ability metadata, loadout validation and bounded elemental reactions.

const SLOTS: Array[String] = ["Movement", "Tactical", "Utility", "Ultimate"]
const DEFAULT_LOADOUT: Dictionary = {
	"Movement": "phase_blink",
	"Tactical": "void_vortex",
	"Utility": "recon_pulse",
	"Ultimate": "orbital_rail",
}
const DEFAULT_ENERGY_COSTS: Dictionary = {
	"Movement": 20,
	"Tactical": 25,
	"Utility": 20,
	"Ultimate": 45,
}


static func validate_loadout(raw: Variant, fallback: Dictionary = DEFAULT_LOADOUT) -> Dictionary:
	var result: Dictionary = fallback.duplicate(true)
	if not raw is Dictionary:
		return result
	for slot: String in SLOTS:
		var requested := str((raw as Dictionary).get(slot, result.get(slot, "")))
		if Registry.ABILITIES.has(requested) and str(Registry.ABILITIES[requested].get("slot", "")) == slot:
			result[slot] = requested
	return result


static func normalize_preset(raw: Variant, fallback: Dictionary = DEFAULT_LOADOUT) -> Dictionary:
	var result: Dictionary = fallback.duplicate(true)
	if not raw is Dictionary:
		return result
	for slot: String in SLOTS:
		if not (raw as Dictionary).has(slot):
			continue
		var requested := str((raw as Dictionary).get(slot, "")).strip_edges()
		if requested.is_empty() or requested.length() > 64:
			continue
		if not Registry.ABILITIES.has(requested) or str(Registry.ABILITIES[requested].get("slot", "")) == slot:
			# Unknown IDs stay visible in the preset for future content; active
			# loadouts still pass through validate_loadout before they can run.
			result[slot] = requested
	return result


static func definition(ability_id: String) -> Dictionary:
	var spec: Dictionary = Registry.ABILITIES.get(ability_id, {})
	if spec.is_empty():
		return {}
	var slot := str(spec.get("slot", "Utility"))
	var out := spec.duplicate(true)
	out["energy_cost"] = maxi(0, int(spec.get("energy_cost", DEFAULT_ENERGY_COSTS.get(slot, 20))))
	out["tags"] = spec.get("tags", [str(spec.get("effect", ability_id))])
	out["effect"] = str(spec.get("effect", ability_id))
	return out


static func energy_cost(ability_id: String) -> int:
	return int(definition(ability_id).get("energy_cost", 0))


static func apply_elemental_reaction(target: Object, element: String, damage: float, params: Dictionary = {}) -> Dictionary:
	if not is_instance_valid(target) or not target.has_method("apply_hit"):
		return {}
	var result: Dictionary = target.call("apply_hit", damage, element, bool(params.get("weakpoint", false)), params.get("infusion", {}))
	if target is CharacterBody3D:
		var body := target as CharacterBody3D
		match element:
			"Fire": body.primed_element = "Fire"
			"Ice": body.slow_timer = maxf(body.slow_timer, float(params.get("slow", 1.5)))
			"Shock": body.stun_timer = maxf(body.stun_timer, float(params.get("stun", 0.45)))
			"Acid": body.shield = maxf(0.0, body.shield - float(params.get("shield_strip", 0.0)))
	return result
