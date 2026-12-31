class_name Survival
extends RefCounted
## Indexed care definitions. Temporary actions live on the player, never in the save.
const CARE := {
	"Field Medkit":{"hp":75.0,"shield":15.0,"time":2.5,"bleed":true,"fracture":true},
	"Bandage Roll":{"hp":35.0,"time":1.4,"bleed":true},
	"Nano-Shield Cell":{"shield":75.0,"time":2.0},
	"Field Splint":{"time":1.8,"fracture":true}
}
const BLEED_RATE := 2.5
const INJURY := [[50.0,0.35,0.22],[25.0,0.24,0.14],[8.0,0.15,0.05],[0.0,0.05,0.0]]
const ESSENTIALS := {"Field Medkit":1,"Bandage Roll":2,"Nano-Shield Cell":1,"Field Splint":1}
static var meals := {}

static func odds(loss: float) -> Vector2:
	if loss>0:
		for band in INJURY:
			if loss>=band[0]: return Vector2(band[1],band[2])
	return Vector2.ZERO

static func definition(item: String) -> Dictionary:
	if CARE.has(item): return CARE[item]
	if meals.is_empty():
		for meal in Registry.MEALS: meals[meal.name]=meal
	return meals.get(item,{})

static func benefit(p, spec: Dictionary) -> Dictionary:
	var hp := maxf(0,minf(p.max_health-p.health,spec.get("hp",0)))
	var sh := maxf(0,minf(p.max_shield-p.shield,spec.get("shield",0)))
	var bleed: bool=p.is_bleeding and spec.get("bleed",false)
	var fracture: bool=p.is_fractured and spec.get("fracture",false)
	var buff: String=spec.get("buff","")
	var duration: float=spec.get("duration",0)
	var extend := buff!="" and duration>float(GameState.active_buffs.get(buff,0))+0.001
	return {"hp":hp,"shield":sh,"bleed":bleed,"fracture":fracture,"buff":buff if extend else "","duration":duration,"useful":hp>0 or sh>0 or bleed or fracture or extend}

static func choose(p, source := "", item := "") -> Dictionary:
	if p.health<=0 or not GameState.session.can_use_field_items(): return {}
	var speed: float=GameplayHooks.compute_effective_stats({"actor":"player","action":"heal"}).heal_speed_mult
	var order: Array=[]
	if item!="":
		if source not in ["tactical_rig","raid_bag"]: return {}
		order=[item]
	else:
		var missing: float=p.max_health-p.health
		if p.is_bleeding:
			order=["Bandage Roll","Field Medkit"]
			if p.is_fractured and p.health>BLEED_RATE*maxf(0.35,2.5/speed): order.reverse()
		elif p.is_fractured: order=["Field Splint","Field Medkit"]
		if missing>=5: order.append_array(["Bandage Roll","Field Medkit"] if missing<=35 else ["Field Medkit","Bandage Roll"])
		if p.max_shield-p.shield>=5: order.append("Nano-Shield Cell")
		if order.is_empty(): return {}
		for meal in Registry.MEALS:
			if meal.id!="mythic_chrono_feast" and ((missing>=5 and meal.hp>0) or (p.max_shield-p.shield>=5 and meal.shield>0)): order.append(meal.name)
	for key: String in order:
		var spec:=definition(key)
		if spec.is_empty() or not benefit(p,spec).useful: continue
		for place: String in ([source] if item!="" else ["tactical_rig","raid_bag"]):
			if GameState.get_compartment_dict(place).get(key,0)>0:
				return {"source":place,"id":key,"channel_time":maxf(0.35,float(spec.get("time",2.8))/speed),"run_id":GameState.session.active_run_id,"actor":p.get_instance_id()}
	return {}

static func consume(p, action: Dictionary) -> Dictionary:
	if action.is_empty() or p.health<=0 or action.actor!=p.get_instance_id() or not GameState.session.is_run_current(action.run_id): return {}
	if action.source not in ["tactical_rig","raid_bag"]: return {}
	var stock:=GameState.get_compartment_dict(action.source)
	var result:=benefit(p,definition(action.id))
	if stock.get(action.id,0)<1 or not result.useful: return {}
	stock[action.id]-=1
	if stock[action.id]==0: stock.erase(action.id)
	GameState._clamp_raid_fir_to_carried(action.id)
	p.health+=result.hp
	p.shield+=result.shield
	if result.bleed: p.is_bleeding=false
	if result.fracture: p.is_fractured=false
	if result.buff!="": GameState.active_buffs[result.buff]=result.duration
	GameState.add_xp(18,"Survival")
	EventBus.player_healed.emit(result.hp,result.shield)
	EventBus.inventory_changed.emit()
	return result
