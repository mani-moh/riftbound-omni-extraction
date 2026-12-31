class_name TrainingTarget
extends RefCounted
## Citadel-only target state. It has no progression, save or inventory side effects.

var max_health := 500.0
var max_shield := 100.0
var health := 500.0
var shield := 100.0
var armor := 0.0
var report := {"shots":0,"weakpoints":0,"shield_damage":0.0,"health_damage":0.0,"last":{}}

func configure(hp: float, shield_value: float, armor_value := 0.0) -> void:
	max_health=maxf(1.0,hp); max_shield=maxf(0.0,shield_value); armor=clampf(armor_value,0,1); reset_target()

func apply_impact(impact: Dictionary) -> Dictionary:
	var shield_loss:=minf(shield,float(impact.get("shield_damage",0.0)))
	var health_loss:=minf(health,float(impact.get("health_damage",0.0)))
	shield=maxf(0,shield-shield_loss); health=maxf(0,health-health_loss)
	report.shots=int(report.shots)+1; report.weakpoints=int(report.weakpoints)+(1 if impact.get("is_crit",false) else 0)
	report.shield_damage=float(report.shield_damage)+shield_loss; report.health_damage=float(report.health_damage)+health_loss
	var out:=impact.duplicate(true); out.shield_damage=shield_loss; out.health_damage=health_loss; out.actual_damage=shield_loss+health_loss; report.last=out.duplicate(true)
	return out

func reset_target() -> void:
	health=max_health; shield=max_shield; report={"shots":0,"weakpoints":0,"shield_damage":0.0,"health_damage":0.0,"last":{}}
