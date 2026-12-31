class_name ProgressionEngine
extends RefCounted
## Next-Goal live progression resolver, Mystery Crate roller, and upgrade/faction helpers.


static func get_next_goal(state: Node) -> Dictionary:
	if state.raids_completed == 0:
		return {"title": "Deploy to Shattered Metropolis", "detail": "Step into the Sector Portal or press [K] to launch your first extraction raid.", "progress": "0/1"}
	if state.backpack_level < 2:
		return {"title": "Upgrade to Trail Pack (Lv.2)", "detail": "Gather 420 cr, 6 Iron & 4 Copper for a 20-cell backpack before armor bonuses.", "progress": "%d/420 cr" % state.credits}
	if state.multitool_tier < 2:
		return {"title": "Forge Stone-Edge Extractor (T2)", "detail": "Upgrade your Multitool in the Hub to harvest Tier 3 nodes (Iron, Silicon, Quartz).", "progress": "Tier %d/6" % state.multitool_tier}
	if state.bosses_defeated_count == 0:
		return {"title": "Defeat a Sector Apex Boss", "detail": "Hunt down the sector boss to earn your first permanent passive Boss Trophy.", "progress": "0/12"}
	if state.earned_trophies.size() < 12:
		return {"title": "Collect All 12 Boss Trophies", "detail": "Conquer every biome up to The Zero-Rift Sovereign.", "progress": "%d/12" % state.earned_trophies.size()}
	return {"title": "Master the Zero-Rift on Chaos", "detail": "Stack mutators & push S-Rank extractions with +5 Masterwork gear.", "progress": "Lv.%d" % state.level}


const CRATE_TABLE := [
	{"until":0.12,"item":"Aether Shard","qty":2,"rarity":"Rift-Mythic","bonus_credits":120},
	{"until":0.30,"item":"Mithril","qty":3,"rarity":"Legendary","bonus_credits":80},
	{"until":0.55,"item":"Titanium","qty":4,"rarity":"Epic","bonus_credits":60},
	{"until":0.80,"item":"Cobalt","qty":4,"rarity":"Epic","bonus_credits":45},
	{"until":1.0,"item":"Silicon","qty":5,"rarity":"Rare","bonus_credits":30},
]

static func roll_mystery_crate(seed_val: int = 0) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	var roll: float = rng.randf()
	for outcome: Dictionary in CRATE_TABLE:
		if roll < outcome.until: return outcome.duplicate()
	return CRATE_TABLE.back().duplicate()


const RANKS := ["Initiate","Friendly","Honored","Revered","Exalted"]
const THRESHOLDS := [0,50,150,300,500]

static func rank_index(rep: int) -> int:
	for i in range(THRESHOLDS.size()-1,0,-1):
		if rep >= THRESHOLDS[i]: return i
	return 0

static func get_faction_rank(rep: int) -> String:
	return RANKS[rank_index(rep)]
