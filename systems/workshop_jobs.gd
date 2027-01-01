class_name WorkshopJobs
extends RefCounted
## Timed manufacturing. Quantities are remaining batches; one completed batch
## moves to the tray before the next starts. Each fuel retains its own heat.

const TRAY_LIMIT := 40

static func machine(tier := 1) -> Dictionary:
	return {"tier":tier,"queue":[],"tray":{},"fuels":[],"powered":false,"auto":false,"fir":{},"award":{}}

static func add(stock: Dictionary, item: String, qty: int) -> void:
	var sum := int(stock.get(item,0)) + qty
	if sum > 0: stock[item] = sum
	else: stock.erase(item)

static func fuel_batch(label: String) -> Dictionary:
	var f: Dictionary = Registry.FURNACE_FUELS[label]
	return {"name":label,"seconds":f.burn_time,"speed":f.speed,"high_temp":f.high_temp}

static func job(id: int, recipe: Dictionary, count: int, fir: Dictionary) -> Dictionary:
	return {"job_id":id,"recipe":recipe.id,"name":recipe.name,"qty":count,"duration":recipe.time,
		"progress":0.0,"high_temp":recipe.high_temp,"mats":recipe.mats.duplicate(),"fir":fir}

static func tray_count(s: Dictionary) -> int:
	var count := 0
	for qty in s.tray.values(): count += int(qty)
	return count

static func burn_index(s: Dictionary, hot: bool) -> int:
	return SmeltingEngine.select_fuel(s.fuels,hot)

static func processing(s: Dictionary, furnace: bool) -> bool:
	if s.queue.is_empty() or tray_count(s) >= TRAY_LIMIT: return false
	return not furnace or burn_index(s,s.queue[0].high_temp) >= 0

static func speed(s: Dictionary, station: String="", field: bool=false) -> float:
	var duty: float=GameState.get_crew_modifier("queue_speed",station) if not field else 0.0
	return GameState.get_queue_speed_mult() * (1.0 + 0.12 * (int(s.tier)-1)) * (Registry.OVERCLOCK_BONUS_MULT if s.powered else 1.0) * (1.1 if s.get("industrial",false) and s.powered else 1.0) * (1.0+duty)

static func valid_number(value: Variant, lo: float, hi: float, whole := false) -> bool:
	if not (value is float or value is int): return false
	return is_finite(value) and value >= lo and value <= hi and (not whole or int(value)==value)

# Imported saves must not be able to turn arbitrary JSON into a cancellation
# payout, serialized gear, or extra copies of a previously paid job.
static func valid_save(data: Dictionary, recipes: Dictionary) -> bool:
	if not data.has("workshop"): return true
	var raw = data.workshop
	if not raw is Dictionary or not raw.get("home") is Dictionary: return false
	for label in ["pins","favorites"]:
		if not raw.get(label,[]) is Array: return false
		for id in raw.get(label,[]):
			if not id is String: return false
	for counter in ["next_job","next_machine"]:
		if not valid_number(raw.get(counter,1),1,1e12,true): return false
	var seen := {}
	var allowed := {}
	var installed := {}
	var machine_ids := {}
	if not data.get("citadel_builds",[]) is Array: return false
	for rec in data.get("citadel_builds",[]):
		if not rec is Dictionary: return false
		if not rec.has("workshop_id"): continue
		if rec.get("type") not in WorkshopCatalog.STATIONS: return false
		if not valid_number(rec.workshop_id,1,1e12,true) or machine_ids.has(int(rec.workshop_id)): return false
		machine_ids[int(rec.workshop_id)]=true
		installed["%s@%d" % [rec.get("type",""),rec.workshop_id]] = true
	for r in recipes.values():
		if r.time > 0: allowed[r.name] = true
	for key in raw.home:
		var s = raw.home[key]
		if not key is String or not s is Dictionary or not valid_number(s.get("tier",1),1,4,true): return false
		if not key.get_slice("@",0) in WorkshopCatalog.STATIONS: return false
		if key.contains("@") and not installed.has(key): return false
		for label in ["tray","fir","award"]:
			if not s.get(label,{}) is Dictionary: return false
			for k in s.get(label,{}):
				if not (Registry.MATERIALS.has(k) or allowed.has(k)): return false
				if not valid_number(s[label][k],0,99999,true): return false
				if label == "award" and (not allowed.has(k) or s[label][k]>20*int(s.tray.get(k,0))): return false
		if not s.get("fuels",[]) is Array or not s.get("queue",[]) is Array: return false
		for f in s.get("fuels",[]):
			if not f is Dictionary or not valid_number(f.get("seconds"),0,1e7): return false
			if not valid_number(f.get("speed"),0.5,4): return false
			if f.get("name") != "Legacy" and not Registry.FURNACE_FUELS.has(f.get("name")): return false
		for j in s.get("queue",[]):
			if not j is Dictionary or not recipes.has(j.get("recipe")): return false
			var r: Dictionary = recipes[j.recipe]
			if r.time <= 0 or r.station != key.get_slice("@",0): return false
			if not valid_number(j.get("job_id"),1,1e12,true) or seen.has(int(j.job_id)): return false
			seen[int(j.job_id)] = true
			if not valid_number(j.get("qty"),1,99,true) or not valid_number(j.get("duration"),1,600): return false
			if not valid_number(j.get("progress"),0,j.duration): return false
			if not j.get("mats") is Dictionary or not j.get("fir",{}) is Dictionary: return false
			if not j.mats.is_empty() and j.mats.size() != r.mats.size(): return false
			for k in j.mats:
				if not r.mats.has(k) or j.mats[k]!=r.mats[k]: return false
				if not valid_number(j.get("fir",{}).get(k,0),0,int(r.mats[k])*int(j.qty),true): return false
	return true

static func status(s: Dictionary, furnace: bool, station: String="", field: bool=false) -> String:
	var ready := tray_count(s)
	var prefix := "T%d • " % s.tier
	if ready: prefix += "%d ready • " % ready
	if s.queue.is_empty(): return prefix + "Idle"
	if ready >= TRAY_LIMIT: return prefix + "Tray full"
	var first: Dictionary = s.queue[0]
	var rate := speed(s,station,field)
	if furnace:
		var idx := burn_index(s,first.high_temp)
		if idx < 0: return prefix + ("Needs high heat" if first.high_temp else "Needs fuel")
		rate *= float(s.fuels[idx].speed)
	return prefix + "%s ×%d • %.1fs next" % [first.name,first.qty,(first.duration-first.progress)/rate]

static func advance(s: Dictionary, furnace: bool, delta: float, bonus: float, station: String="", field: bool=false) -> int:
	var finished := 0
	var room := TRAY_LIMIT - tray_count(s)
	var base := speed(s,station,field)
	while delta > 0.000001 and not s.queue.is_empty() and room > 0:
		var rate := base
		var dt := delta
		var idx := -1
		if furnace:
			idx = burn_index(s,s.queue[0].high_temp)
			if idx < 0: break
			rate *= float(s.fuels[idx].speed)
			dt = minf(dt,s.fuels[idx].seconds)
		var lanes := 1
		if furnace and int(s.tier) == 4 and s.queue.size() > 1 and room > 1:
			if not s.queue[1].high_temp or s.fuels[idx].high_temp: lanes = 2
		for i in lanes:
			var j: Dictionary = s.queue[i]
			dt = minf(dt,(j.duration-j.progress)/rate)
		if furnace:
			s.fuels[idx].seconds -= dt
			if s.fuels[idx].seconds < 0.000001: s.fuels.remove_at(idx)
		delta -= dt
		for i in range(lanes-1,-1,-1):
			var j: Dictionary = s.queue[i]
			j.progress += dt * rate
			if j.progress + 0.000001 < j.duration: continue
			var qty := 2 if furnace and room > i+1 and bonus > 0 and randf() < bonus else 1
			add(s.tray,j.name,qty)
			room -= qty
			finished += 1
			add(s.award,j.name,20)
			j.qty -= 1
			j.progress = 0.0
			for k in j.fir.keys():
				j.fir[k] = mini(j.fir[k], int(j.mats[k])*int(j.qty))
			if j.qty <= 0: s.queue.remove_at(i)
	return finished

static func refund(s: Dictionary, index: int) -> void:
	var j: Dictionary = s.queue.pop_at(index)
	for k in j.mats:
		add(s.tray,k,int(j.mats[k])*int(j.qty))
		add(s.fir,k,int(j.fir.get(k,0)))
