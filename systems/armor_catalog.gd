class_name ArmorCatalog
extends RefCounted
## Indexed once at startup. Instance data references definitions by stable ID only.
var families := {}
var models := {}
var modifiers := {}
var _by_family := {}
var pools := {1:[],2:[],3:[]}
const PROPERTIES := ["kinetic_resist","wear_rate"]
const EFFECT_LABELS := {
	"harvest_speed_bonus":"tool swing & search speed", "reload_mult":"reload time",
	"regen_mult":"shield regen", "storm_mult":"environment damage",
	"crit_bonus":"crit chance (points)", "backstab_mult":"stealth hit damage",
	"cd_mult":"ability cooldown", "extract_bonus":"hold speed & XP multiplier contribution"
}

static func valid_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value)

static func valid_extension(data: Variant) -> bool:
	if not data is Dictionary: return false
	var level: Variant=data.get("level",1)
	if not valid_number(level) or level<1 or level>2147483647 or floorf(level)!=level: return false
	var installed: Variant=data.get("modifiers",[])
	if not installed is Array: return false
	for id in installed:
		if not id is String: return false
	return true

func register_family(spec: Dictionary) -> String:
	var id := str(spec.get("id",""))
	if id.is_empty() or id!=id.to_snake_case() or id.contains("~") or id.contains(":") or families.has(id): return "Invalid or duplicate family: "+id
	for key in ["name","color","rarity","effects","hp","shield","kinetic_resist","hazard_resist","bag_slots","speed_bonus","detect_mult","piece_cost","piece_mats","set_name"]:
		if not spec.has(key): return "Missing "+key
	if not Registry.RARITIES.has(spec.rarity) or not spec.effects is Dictionary: return "Invalid rarity or effects"
	for key in ["hp","shield","kinetic_resist","hazard_resist","bag_slots","speed_bonus","detect_mult","piece_cost"]:
		if not valid_number(spec[key]): return "Invalid "+key
	if spec.kinetic_resist<0 or spec.kinetic_resist>0.65 or spec.hazard_resist<0 or spec.hazard_resist>0.75: return "Invalid protection"
	var wear: Variant = spec.get("wear_rate",0.1)
	if not valid_number(wear) or wear<0 or wear>1: return "Invalid wear"
	if not spec.get("growth",{}) is Dictionary or not spec.get("resistances",{}) is Dictionary: return "Invalid modifiers"
	for channel in spec.get("resistances",{}):
		var value: Variant=spec.resistances[channel]
		if DamageResolver.CHANNELS.get(channel)!="physical" or not valid_number(value) or value<0 or value>0.65: return "Invalid damage channel"
	if not spec.get("slots",[]) is Array or not valid_number(spec.get("required",3)): return "Invalid slots"
	var slots: Array = spec.get("slots",ArmorEngine.SLOTS)
	var seen := {}
	for slot in slots:
		if slot not in ArmorEngine.SLOTS or seen.has(slot): return "Invalid coverage"
		seen[slot]=true
	var required := int(spec.get("required",ArmorEngine.SLOTS.size()))
	if required<1 or required>slots.size(): return "Unreachable set"
	var words := PackedStringArray()
	for effect in spec.effects:
		if not EFFECT_LABELS.has(effect) or typeof(spec.effects[effect]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(spec.effects[effect]): return "Invalid effect"
		var value := float(spec.effects[effect])-float(ArmorEngine.DEFAULT_EFFECTS[effect])
		words.append("%+.0f%% %s" % [100*value,EFFECT_LABELS[effect]])
	for stat in spec.get("growth",{}):
		if stat not in PROPERTIES or not valid_number(spec.growth[stat]): return "Invalid growth"
	var definition := spec.duplicate(true)
	definition.set_desc = ", ".join(words)
	definition.slots = slots.duplicate()
	definition.required = required
	families[id]=definition
	_by_family[id]=[]
	for slot in slots: models[id+"_"+slot]={"family":id,"slot":slot}
	for tier in pools:
		if Registry.RARITIES[spec.rarity].rank<=tier+2: pools[tier].append(id)
	return ""

func register_modifier(id: String, family: String, stat: String, delta: float) -> String:
	if id.is_empty() or modifiers.has(id) or not families.has(family) or stat not in PROPERTIES or not is_finite(delta): return "Invalid modifier: "+id
	modifiers[id]={"family":family,"stat":stat,"delta":delta}
	_by_family[family].append(id)
	return ""

func compatible(family: String) -> Array:
	return _by_family.get(family,[]).duplicate()

func resolve_piece(family: String, slot: String, instance: Dictionary) -> Dictionary:
	if not families.has(family) or slot not in families[family].slots: return {}
	var base: Dictionary=families[family]
	if instance.is_empty(): return base
	var result := base.duplicate()
	result.wear_rate=base.get("wear_rate",0.1)
	var raw_level: Variant=instance.get("level",1)
	var level := clampi(int(raw_level),1,2147483647) if valid_number(raw_level) else 1
	for stat in base.get("growth",{}): result[stat]+=base.growth[stat]*(level-1)
	var installed: Variant=instance.get("modifiers",[])
	if installed is Array:
		var seen := {}
		for id in installed.slice(0,32):
			if seen.has(id) or not modifiers.has(id): continue
			seen[id]=true
			var mod: Dictionary=modifiers[id]
			if mod.family==family: result[mod.stat]+=mod.delta
	result.kinetic_resist=clampf(result.kinetic_resist,0,0.65)
	result.wear_rate=clampf(result.wear_rate,0,1)
	return result
