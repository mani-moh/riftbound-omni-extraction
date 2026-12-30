class_name EnchantingEngine
extends RefCounted
## Arcane Infusion Table logic: 11 infusions, offer rolling, Essence reroll, Lv I->II->III upgrade, disenchant refund.

const REROLL_ESSENCE_COST: int = 20


static func roll_offers(seed_val: int = 0) -> Array[Dictionary]:
	var keys: Array = Registry.INFUSIONS.keys()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	var offers: Array[Dictionary] = []
	for tier: int in range(1, 4):
		var pick: String = str(keys[rng.randi_range(0, keys.size() - 1)])
		offers.append({
			"name": pick,
			"level": tier,
			"essence_cost": tier * 35,
			"desc": str(Registry.INFUSIONS[pick]["desc"]),
		})
	return offers


static func get_upgrade_cost(current_level: int) -> int:
	if current_level >= 3:
		return 0
	return (current_level + 1) * 45


static func get_disenchant_refund(infusion_level: int) -> int:
	return maxi(15, infusion_level * 22)
