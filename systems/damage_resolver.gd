class_name DamageResolver
extends RefCounted
## Pure impact arithmetic. No RNG, inventory, scene, audio or health mutations.
const CHANNELS := {
	"kinetic":"physical", "energy":"physical", "melee":"physical", "explosive":"physical",
	"thermal":"environment", "corrosive":"environment", "electrical":"environment",
	"rift":"environment", "weather":"environment", "trauma":"direct"
}

# Player.tscn uses an upright 1.8 metre collision capsule, origin at the feet.
static func region_at_height(y: float) -> String:
	if y<0 or y>1.8 or not is_finite(y): return "torso"
	return "head" if y>=1.45 else ("lower" if y<0.65 else "torso")

static func resolve(amount: float, shield: float, health: float, channel: String, region: String,
		piece: Dictionary, condition: float, multiplier := 1.0) -> Dictionary:
	if not is_finite(amount) or amount <= 0 or health <= 0 or not CHANNELS.has(channel): return {}
	var kind: String = CHANNELS[channel]
	var slot: String = ArmorEngine.REGIONS.get(region,"Chest")
	var incoming := amount * maxf(0.0,multiplier)
	var absorbed := 0.0 if kind == "direct" else minf(maxf(0,shield),incoming)
	var impact := incoming-absorbed
	var resistance := 0.0
	var wear := 0.0
	if kind == "physical":
		var base: float = piece.get("resistances",{}).get(channel,piece.get("kinetic_resist",0.0))
		resistance = ArmorEngine.effective_resistance(base,condition)
		wear = minf(maxf(condition,0),impact*float(piece.get("wear_rate",0.1)))
	var loss := minf(health,impact*(1.0-resistance))
	return {"slot":slot,"channel":channel,"shield":absorbed,"health":loss,"wear":wear,
		"armor":impact*resistance,"injury":kind=="physical" and loss>0,"environment":kind!="physical"}
