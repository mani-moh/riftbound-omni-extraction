class_name CitadelMarket
extends RefCounted
## Quotes are transient. Only the day and sold IDs travel in a profile.

const EXTRA := [
	{"id":"sponsor_vanguard","name":"Vanguard patrol kit","sponsor":"vanguard","job":"c_extract_1","mat":"Kinetic rounds","qty":60,"cost":40},
	{"id":"sponsor_synth_guild","name":"Synth-Guild battery kit","sponsor":"synth_guild","job":"c_splint_1","mat":"Nano-Shield Cell","qty":2,"cost":85},
	{"id":"sponsor_wildkeepers","name":"Wildkeepers rescue kit","sponsor":"wildkeepers","job":"c_harvest_5","mat":"Field Splint","qty":2,"cost":70},
	{"id":"sponsor_black_market","name":"Black Market shells","sponsor":"black_market","job":"c_loot_400","mat":"Shells rounds","qty":16,"cost":40},
	{"id":"sponsor_chrono_order","name":"Chrono-Order reserve","sponsor":"chrono_order","job":"c_lore_1","mat":"Energy rounds","qty":40,"cost":45},
	{"id":"deal_rep_meds", "name":"Faction Medkit Case", "rank":1, "mat":"Field Medkit", "qty":3, "cost":195},
	{"id":"deal_rep_core", "name":"Syndicate Rift Core", "rank":2, "mat":"Rift Core", "qty":1, "cost":480},
	{"id":"relief", "name":"Kinetic relief", "mat":"Kinetic rounds", "qty":30, "bill":{"Copper":1,"Coal":1}},
	{"id":"clinic", "name":"Field clinic", "mat":"Field Medkit", "qty":1, "bill":{"Wood":2,"Stone":1}},
]
const AMMO := {"Kinetic":45,"Energy":60,"Shells":50,"Heavy":70}
const TIERS := {"safe_pocket_level":Registry.SAFE_POCKET_TIERS,"stash_level":Registry.STASH_TIERS,
	"queue_speed_level":Registry.QUEUE_SPEED_TIERS,"hydroponics_level":Registry.HYDROPONICS_TIERS,
	"multitool_tier":Registry.MULTITOOLS}
static var offers := {}

static func catalog() -> Dictionary:
	if offers.is_empty():
		for spec in Registry.DAILY_DEALS + EXTRA:
			assert(not offers.has(spec.id))
			offers[spec.id] = spec
	return offers

static func day() -> int:
	return floori(Time.get_unix_time_from_system()/86400.0)

static func restore(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("sold") is Dictionary: return {}
	if typeof(data.get("day")) not in [TYPE_INT,TYPE_FLOAT]: return {}
	var sold := {}
	for key in data.sold:
		if key is String and data.sold[key] == true: sold[key] = true
	return {"day":int(data.day),"sold":sold}

static func sold_today(id: String) -> bool:
	var record := GameState.market_stock
	return int(record.get("day",-1)) >= day() and record.get("sold",{}).has(id)

static func mark_sold(id: String) -> void:
	if int(GameState.market_stock.get("day",-1)) < day():
		GameState.market_stock = {"day":day(),"sold":{}}
	GameState.market_stock.sold[id] = true

static func quote(id: String) -> Dictionary:
	var perks := GameState.get_faction_trade_perks()
	var q := {"id":id,"day":day(),"cost":0,"bill":{},"error":"","qty":0,"mat":"","daily":false}
	if not GameState.session.can_edit_home():
		q.error = "Trade at the Citadel."
	elif id == "crate":
		q.cost = GameState.get_mystery_crate_cost()
	elif AMMO.has(id):
		q.cost = AMMO[id]
		q.mat = id + " rounds"
		q.qty = PackGrid.ROUNDS[id]
	elif catalog().has(id):
		var spec: Dictionary = offers[id]
		q.mat = spec.mat
		q.qty = spec.qty
		q.bill = spec.get("bill",{}).duplicate()
		q.daily = q.bill.is_empty()
		if q.daily: q.cost = maxi(40,roundi(spec.cost*(1.0-perks.shop_discount)))
		if spec.has("sponsor") and (spec.job not in GameState.completed_contracts or GameState.get_faction_rank_index(spec.sponsor) < 1):
			ContractBoard.prepare()
			q.error = "Requires Friendly + " + ContractBoard.by_id[spec.job].name
		elif perks.highest_rank < spec.get("rank",0):
			q.error = "Requires Friendly" if spec.rank == 1 else "Requires Honored"
		elif q.daily and sold_today(id): q.error = "Sold out"
	else: q.error = "Unknown offer."
	if q.error == "" and GameState.credits < q.cost: q.error = "Need %d more cr" % (q.cost-GameState.credits)
	for item: String in q.bill:
		if int(GameState.stash.get(item,0)) < q.bill[item]: q.error = "Need %s in stash" % item
	return q

static func deliverable(item: String, qty: int, bill: Dictionary = {}) -> bool:
	var stock := GameState.kit.stock("stash")
	for key in bill:
		stock[key] = int(stock.get(key,0)) - bill[key]
		if stock[key] <= 0: stock.erase(key)
	stock[item] = int(stock.get(item,0)) + qty
	return GameState.kit.can_fit("stash",stock)

static func snapshot(keys: Array) -> Dictionary:
	var values := {}
	for key: String in keys: values[key] = GameState.get(key)
	return values.duplicate(true)

static func persist(before: Dictionary) -> String:
	if not SaveManager.save_game():
		for key: String in before: GameState.set(key,before[key])
		return "Save failed. Nothing exchanged."
	EventBus.inventory_changed.emit()
	return ""

static func purchase(expected: Dictionary) -> Dictionary:
	var q := quote(str(expected.get("id","")))
	if q != expected: return {"error":"Offer changed. Review the current terms."}
	if q.error != "": return q
	var bonus := 0
	if q.id == "crate":
		for outcome: Dictionary in ProgressionEngine.CRATE_TABLE:
			if not deliverable(outcome.item,outcome.qty): return {"error":"Free stash space for any crate outcome."}
		var drop := ProgressionEngine.roll_mystery_crate()
		q.mat = drop.item
		q.qty = drop.qty
		bonus = drop.bonus_credits
	elif not deliverable(q.mat,q.qty,q.bill): return {"error":"Free stash space for %s ×%d." % [q.mat,q.qty]}
	var before := snapshot(["credits","stash","stash_fir_items","market_stock"])
	if not q.bill.is_empty() and not GameState.consume_materials(q.bill,"home_purchase",false): return {"error":"Materials changed."}
	GameState.credits += bonus - q.cost
	GameState.stash[q.mat] = int(GameState.stash.get(q.mat,0)) + q.qty
	if q.daily: mark_sold(q.id)
	var error := persist(before)
	if error != "": return {"error":error}
	return {"error":"","message":"Stashed %s ×%d • %d cr paid%s" % [q.mat,q.qty,q.cost," • +%d cr bonus" % bonus if bonus else ""]}

static func upgrade(key: String, level: int) -> String:
	if not GameState.session.can_edit_home() or not TIERS.has(key) or GameState.get(key) != level or level < 1 or level >= TIERS[key].size():
		return "Upgrade changed. Check your current tier."
	var spec: Dictionary = TIERS[key][level]
	if GameState.credits < spec.cost: return "Insufficient credits."
	var before := snapshot([key,"credits","stash","stash_fir_items"])
	if not GameState.consume_materials(spec.mats,"home_upgrade",false): return "Missing upgrade materials."
	GameState.credits -= spec.cost
	GameState.set(key,level+1)
	return persist(before)

static func recruit(id: String, ability: bool, expected_owned: bool) -> String:
	var defs := Registry.ABILITIES if ability else Registry.COMPANIONS
	var owned := GameState.unlocked_abilities if ability else GameState.unlocked_companions
	if not GameState.session.can_edit_home() or not defs.has(id) or expected_owned != owned.has(id): return "Selection changed."
	var spec: Dictionary = defs[id]
	if not expected_owned and GameState.credits < spec.cost: return "Insufficient credits."
	var before := snapshot(["credits","unlocked_abilities","equipped_abilities","unlocked_companions","equipped_companion"])
	if not expected_owned:
		GameState.credits -= spec.cost
		owned.append(id)
	if ability: GameState.equipped_abilities[spec.slot] = id
	else: GameState.equipped_companion = id
	return persist(before)
