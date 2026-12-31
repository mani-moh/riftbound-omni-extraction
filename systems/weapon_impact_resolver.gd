class_name WeaponImpactResolver
extends RefCounted
## Shared deterministic ranged impact math. It returns actual target-facing results.

static func falloff_for(distance: float, weapon_range: float, floor_value: float) -> float:
	if weapon_range <= 0.0 or distance <= weapon_range * 0.5:
		return 1.0
	return lerpf(1.0, clampf(floor_value, 0.25, 1.0), clampf((distance - weapon_range * 0.5) / (weapon_range * 0.5), 0.0, 1.0))

static func resolve(stats: Dictionary, distance: float, target_armor: float, target_shield: float,
		max_health: float, weakpoint := false, attack_element := "", target_primed := "", infusion := {},
		bonus_crit_pct := 0.0) -> Dictionary:
	var weapon_range: float = maxf(0.1, float(stats.get("range", 100.0)))
	var falloff := falloff_for(maxf(0.0, distance), weapon_range, float(stats.get("falloff_floor", 0.55)))
	var element := attack_element if not attack_element.is_empty() else str(stats.get("element", "Kinetic"))
	var reaction := CombatPipeline.resolve_hit(float(stats.get("dmg", 0.0)) * falloff, element, target_primed, weakpoint, false, infusion, bonus_crit_pct)
	var penetration := clampf(float(stats.get("penetration", 0.2)), 0.0, 1.0)
	var armor := clampf(target_armor, 0.0, 1.0)
	var armor_factor := 1.0 if armor <= 0.0 else maxf(0.20, 1.0 - armor * (1.0 - penetration))
	var post_armor: float = maxf(0.0, float(reaction.final_dmg) * armor_factor)
	var shield_damage := minf(maxf(0.0, target_shield), post_armor)
	var health_damage := minf(maxf(0.0, max_health), post_armor - shield_damage)
	return {"raw_damage":float(stats.get("dmg",0.0)),"falloff":falloff,"penetration":penetration,
		"armor_factor":armor_factor,"armor_absorbed":maxf(0.0,float(reaction.final_dmg)-post_armor),
		"shield_damage":shield_damage,"health_damage":health_damage,"actual_damage":shield_damage+health_damage,
		"final_dmg":post_armor,"distance":maxf(0.0,distance),"is_crit":bool(reaction.is_crit),
		"element":element,"reaction_name":reaction.reaction_name,"reaction_color":reaction.reaction_color,
		"reaction_mult":reaction.reaction_mult,"next_prime":reaction.next_prime,"lifesteal":reaction.lifesteal,
		"frostbite_slow":reaction.frostbite_slow}
