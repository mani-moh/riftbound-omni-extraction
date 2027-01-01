extends RefCounted
## Stable, bounded presentation definitions shared by audio, effects and accessibility adapters.

const MOTION_SUBJECTS: Array[String]=["player","enemy","boss","station","citadel"]
const FIRE_CUES: Dictionary={
	"Rifle":"fire_rifle","Pistol":"fire_pistol","SMG":"fire_smg","Shotgun":"fire_shotgun",
	"DMR":"fire_dmr","Sniper":"fire_sniper","LMG":"fire_lmg","Energy":"fire_energy",
	"Launcher":"fire_launcher","Bow":"fire_bow","Melee":"fire_melee",
}


static func validate_cue_references(cue_defs: Dictionary,required: Array[String]) -> Dictionary:
	var missing: Array[String]=[]
	var invalid: Array[String]=[]
	for cue: String in required:
		if not cue_defs.has(cue): missing.append(cue)
		elif not cue_defs[cue] is Dictionary: invalid.append(cue)
	return {"ok":missing.is_empty() and invalid.is_empty(),"missing":missing,"invalid":invalid,"registered":cue_defs.size()}


static func weapon_fire_cue(weapon_class: String) -> String:
	return str(FIRE_CUES.get(weapon_class,"fire_rifle"))


static func motion_multiplier(settings: Dictionary,subject: String="") -> float:
	if not subject.is_empty() and not MOTION_SUBJECTS.has(subject): return 1.0
	return 0.0 if bool(settings.get("reduced_motion",false)) else 1.0


static func flash_enabled(settings: Dictionary,subject: String="") -> bool:
	if not subject.is_empty() and not MOTION_SUBJECTS.has(subject): return true
	return not bool(settings.get("reduced_flashes",false))


static func burst_count(requested: int,tier: String,reduced_motion: bool,reduced_flashes: bool) -> int:
	var safe: int=clampi(requested,0,64)
	if reduced_flashes: return mini(safe,3)
	if reduced_motion: return mini(safe,8)
	if tier=="mobile": return mini(safe,12)
	if tier=="max_fps": return mini(safe,6)
	return safe


static func motion_policy(subject: String) -> String:
	return "accessibility-scaled" if MOTION_SUBJECTS.has(subject) else "unchanged"
