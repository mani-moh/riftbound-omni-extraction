class_name SectorLayout
extends RefCounted

const EXITS := {"Perimeter":Vector2(0,-118),"Powered":Vector2(-96,48),"Skiff":Vector2(92,44),"Loud":Vector2(88,-54)}
const BREAKER := Vector2(-82,42)
const VAULTS: Array[Vector2] = [Vector2(-42,-38),Vector2(52,46)]
const ARENA := Vector2(0,92)
const LORE := Vector2(18,-22)
const BASIN := Vector2(-26,24)
const JUMP := Vector2(14,14)
const SUPPLY := Vector2(-6,18)
const LOCATIONS := {
	"shattered_metropolis":["Last Platform",Vector2(60,-10),"weapon_case","Raiders"],
	"neon_undercity":["Relay Nine",Vector2(-58,8),"tech_locker","Automata"],
	"verdant_canopy":["Root Shrine",Vector2(32,-62),"medical_box","Wildlife"],
	"sunken_coral_atoll":["Coral Gate",Vector2(-34,66),"tech_locker","Syndicate"],
	"cinder_spire_caldera":["Ember Vent",Vector2(-72,-24),"weapon_case","Cultists"],
	"glacier_drift_station":["Polar Dome",Vector2(66,-18),"medical_box","Automata"],
	"rustbelt_badlands":["Pump Station",Vector2(-18,-73),"weapon_case","Raiders"],
	"gilded_sand_sea":["Sun Court",Vector2(-62,20),"tech_locker","Cultists"],
	"astral_monolith":["Star Needle",Vector2(54,-46),"tech_locker","Automata"],
	"whispering_mire":["Spore Crossing",Vector2(28,62),"medical_box","Wildlife"],
	"clockwork_citadel":["Brass Watch",Vector2(-56,-10),"weapon_case","Syndicate"],
	"zero_rift":["Fracture Gate",Vector2(10,-70),"tech_locker","Cultists"]
}
const PATROLS := {"Raiders":["grunt","rusher"],"Automata":["drone","drone"],"Wildlife":["hound","hound"],"Cultists":["cultist","cultist"],"Syndicate":["sniper","assassin"]}

static func feature(id: String) -> Dictionary:
	var row: Array = LOCATIONS.get(id,LOCATIONS.shattered_metropolis)
	return {"id":"landmark:"+id,"kind":"landmark","name":row[0],"xz":row[1],"cache":row[2],"faction":row[3]}

static func sites(id: String) -> Array:
	return EXITS.values()+[BREAKER,VAULTS[0],VAULTS[1],LORE,BASIN,JUMP,SUPPLY,feature(id).xz]

static func reserved(at: Vector2, sites_xz: Array, margin: float) -> bool:
	if at.length() < 15 or at.distance_to(ARENA) < 26: return true
	for site: Vector2 in sites_xz:
		if at.distance_squared_to(site) < margin*margin: return true
	return false

static func relocate(at: Vector2, sites_xz: Array, occupied: Array[Vector2]) -> Vector2:
	var candidate := at
	for i in 48:
		var clear := not reserved(candidate,sites_xz,8.0)
		if clear:
			for other in occupied:
				if candidate.distance_squared_to(other) < 12.25:
					clear = false
					break
		if clear: break
		candidate = at.rotated((i+1)*2.39996).normalized()*(at.length()+float(i+1)*1.5)
	occupied.append(candidate)
	return candidate
