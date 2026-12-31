class_name Mobility
extends RefCounted
const BANDS := {"LIGHT":[1.0,1.0,1.0],"LOADED":[1.0,1.15,1.15],"HEAVY":[0.9,1.35,1.30],"OVERWEIGHT":[0.78,1.60,1.55]}
static func band(ratio: float) -> String:
	if ratio<0.65: return "LIGHT"
	if ratio<=0.85: return "LOADED"
	return "HEAVY" if ratio<=1 else "OVERWEIGHT"

static func profile(p, load_info := {}) -> Dictionary:
	var eff:=GameplayHooks.compute_effective_stats({"actor":"player","action":"move"})
	var weight: Dictionary=GameState.get_carry_weight_info() if load_info.is_empty() else load_info
	var limits: Array=BANDS[weight.state]
	var excess:=clampf(weight.ratio-1.0,0,1.0)
	var inf: Dictionary=GameState.weapon_infusions.get(GameState.get_active_weapon_id(),{})
	var swift:=0.0
	if inf.get("name")=="Swiftness": swift=Registry.INFUSIONS.Swiftness.values[clampi(int(inf.get("level",1))-1,0,2)]
	var walk: float=GameState.get_active_rule_setting("move_speed",8.5)*eff.move_speed_mult*(1.0+swift)*p.weather_speed_mult*(1.0-0.45*excess)
	if p.is_fractured: walk*=0.78
	if p.mech_timer>0: walk*=0.85
	var drain: float=18.0*(limits[1]+excess)*eff.sprint_stamina_mult*(1.2 if p.is_fractured else 1.0)
	var regen: float=24.0*GameState.compute_skill_bonuses().stamina_regen_mult*(1.6 if GameState.active_buffs.has("speed_boost") else 1.0)
	return {"walk":walk,"sprint":walk*maxf(1,1.42*limits[0]-excess),"drain":drain,"regen":regen,"noise":(limits[2]+excess)*eff.noise_mult,"agile":excess<0.5,"seconds":p.stamina/drain}
