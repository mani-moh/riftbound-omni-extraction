class_name Workshop
extends WorkshopCatalog

const Jobs = preload("res://systems/workshop_jobs.gd")
const SAVE_ERROR := "Save failed. Workshop changes rolled back."
const UPGRADE_MATS := [
	{"Reinforced Timber Plank":2,"Forged Iron Bar":1},
	{"Steel Alloy Plate":1,"Cobalt-Titanium Plate":1,"Silicon Wafer":1},
	{"Enriched Uranium Rod":1,"Stabilized Rift Ingot":1,"Plasma Capacitor":1}]
var home := {}
var field := {}
var lost: Array[String] = []
var favorites := []
var pins := []
var webbing := false
var next_machine := 1
var next_job := 1
var _autosave := 0.0
var _retry_after := 0.0

func _init() -> void:
	super()
	for key in STATIONS: home[key] = Jobs.machine()

func clear_field() -> void:
	field.clear()
	lost.clear()

func access(key: String) -> bool:
	if not is_same(GameState.workshop,self): return false
	if GameState.session.can_edit_home(): return key == "field_craft" or home.has(key)
	if GameState.session.can_use_field_items(): return key == "field_craft" or field.has(key)
	return false

func state(key: String) -> Dictionary:
	var store := field if GameState.session.is_active() else home
	if store.has(key): return store[key]
	return Jobs.machine()

func slots(key: String) -> int:
	return [3,6,10,15][int(state(key).tier)-1]

func running(key: String) -> bool:
	return Jobs.processing(state(key),key.begins_with("blast_furnace"))

func status(key: String) -> String:
	return Jobs.status(state(key),key.begins_with("blast_furnace"),key.get_slice("@",0),GameState.session.is_active() and field.has(key))

func register_piece(rec: Dictionary) -> String:
	if rec.type not in STATIONS: return ""
	var raid := GameState.session.is_active()
	var store := field if raid else home
	var uid := int(rec.id) if raid else int(rec.get("workshop_id",0))
	if uid <= 0: uid = next_machine
	if not raid: next_machine = maxi(next_machine,uid+1)
	rec.workshop_id = uid
	var key := "%s@%d" % [rec.type,uid]
	if not store.has(key): store[key] = Jobs.machine()
	return key

func sync_piece(rec: Dictionary) -> void:
	if rec.type in STATIONS:
		state(register_piece(rec)).powered = bool(rec.get("powered",false))

func has_contents(key: String) -> bool:
	var s := state(key)
	return not s.queue.is_empty() or not s.tray.is_empty()

func describe(s: Dictionary, reason: String) -> Array[String]:
	var lines: Array[String] = []
	for j in s.queue: lines.append("%s ×%d (%s • pending)" % [j.name,j.qty,reason])
	for k in s.tray: lines.append("%s ×%d (%s • tray)" % [k,s.tray[k],reason])
	return lines

func remove_piece(key: String) -> void:
	if not key.contains("@") or not access(key): return
	var s := state(key)
	if GameState.session.is_active():
		lost.append_array(describe(s,"Destroyed"))
		field.erase(key)
	else:
		var base: Dictionary = home[key.get_slice("@",0)]
		while not s.queue.is_empty(): Jobs.refund(s,0)
		for k in s.tray: Jobs.add(base.tray,k,s.tray[k])
		for k in s.fir: Jobs.add(base.fir,k,s.fir[k])
		for k in s.award: Jobs.add(base.award,k,s.award[k])
		base.fuels.append_array(s.fuels)
		home.erase(key)

func _snapshot() -> Dictionary:
	return GameState.serialize() if GameState.session.can_edit_home() else {}

func _commit(before: Dictionary) -> String:
	if not before.is_empty() and not SaveManager.save_game():
		GameState.hydrate(before)
		EventBus.notification_pushed.emit(SAVE_ERROR,"#fb7185")
		return SAVE_ERROR
	EventBus.inventory_changed.emit()
	return ""

func _result(error := "", dest := "") -> Dictionary:
	return {"ok":error.is_empty(),"error":error,"dest":dest}

func _route(item: String, qty: int, spent: Dictionary) -> String:
	var locations := ["stash"]
	if GameState.session.is_active():
		var meta := GameState.resolve_supply_meta(item)
		locations = [meta.preferred_comp,meta.fallback_comp]
	for loc: String in locations:
		if loc.is_empty(): continue
		var projected := GameState.kit.stock(loc)
		for step in spent.get("plan",[]):
			if step.source == loc: Jobs.add(projected,step.item,-step.qty)
		Jobs.add(projected,item,qty)
		if GameState.kit.can_fit(loc,projected): return loc
	return ""

func _save_progress() -> void:
	if SaveManager.save_game():
		_retry_after = 0.0
		return
	_retry_after = 10.0
	EventBus.notification_pushed.emit("Production unsaved • retrying in 10 seconds.","#fb7185")

func _bill(r: Dictionary, qty: int) -> Dictionary:
	var mats := {}
	for k in r.mats: mats[k] = qty * int(r.mats[k])
	return mats

func preview(key: String, id: String, qty := 1) -> Dictionary:
	if not access(key) or not recipes.has(id): return _result("Station unavailable.")
	if qty < 1 or qty > 99: return _result("Choose 1–99 batches.")
	var r: Dictionary = recipes[id]
	var kind := key.get_slice("@",0)
	if r.station != kind and not (kind == "workbench" and r.station == "field_craft"):
		return _result("Requires " + source(r.name))
	if GameState.session.is_active() and not r.field: return _result("Citadel production only.")
	var s := state(key)
	if kind=="electronics_bench" and key.contains("@") and r.tier>1 and not s.powered:
		return _result("Advanced assembly requires 10 W. Core electronics remains available.")
	if int(s.tier) < r.tier: return _result("Requires workstation tier %d." % r.tier)
	if r.kind == "upgrade":
		if qty != 1: return _result("One permanent upgrade per order.")
		if r.target == "rig":
			if webbing: return _result("Already fitted.")
		elif GameState.backpack_level != int(r.target):
			return _result("Already fitted." if GameState.backpack_level > int(r.target) else "Fit the previous pack first.")
	if r.time > 0 and s.queue.size() >= slots(key): return _result("Queue full.")
	if GameState.credits < int(r.cost)*qty: return _result("Need %d more credits." % (r.cost*qty - GameState.credits))
	var spend := GameState.plan_material_consumption(_bill(r,qty))
	if not spend.ok: return _result("Missing " + UiTheme.format_mats(spend.missing))
	if r.time > 0: return _result("","Output tray")
	if r.kind == "upgrade": return _result("","Equipped")
	var item: String = r.name
	match r.kind:
		"weapon": item = "gun:"+r.target+"~preview"
		"armor": item = "armor:"+r.target+"~preview"
		"part": item = "part:"+r.target
	var dest := _route(item,qty*r.qty,spend)
	if dest.is_empty(): return _result("No space after using ingredients. Sort or clear storage.")
	return _result("",dest)

func maximum(key: String, id: String) -> int:
	if not recipes.has(id): return 0
	var r: Dictionary = recipes[id]
	var n := 99
	if r.cost: n = mini(n,GameState.credits / int(r.cost))
	for k in r.mats: n = mini(n,GameState.get_total_item_count(k) / int(r.mats[k]))
	# Capacity may improve as a larger batch frees an entire ingredient stack.
	while n > 0 and not preview(key,id,n).ok: n -= 1
	return n

func _reserve(s: Dictionary, r: Dictionary, qty: int) -> void:
	var origin := GameState.raid_fir_items if GameState.session.is_active() else GameState.stash_fir_items
	var prior := origin.duplicate()
	GameState.consume_materials(_bill(r,qty),"",false)
	var fir := {}
	for k in r.mats:
		Jobs.add(fir,k,int(prior.get(k,0))-int(origin.get(k,0)))
	s.queue.append(Jobs.job(next_job,r,qty,fir))
	next_job += 1

func _deliver(item: String, qty: int, dest: String) -> void:
	if dest == "stash":
		var meta := GameState.resolve_supply_meta(item)
		Jobs.add(GameState.get_compartment_dict(meta.home_store),meta.home_key,qty)
	else: Jobs.add(GameState.get_compartment_dict(dest),item,qty)

func craft(key: String, id: String, qty := 1) -> Dictionary:
	var check := preview(key,id,qty)
	if not check.ok: return check
	var before := _snapshot()
	var r: Dictionary = recipes[id]
	if r.time > 0:
		_reserve(state(key),r,qty)
	else:
		GameState.consume_materials(_bill(r,qty),"",false)
		GameState.credits -= qty * int(r.cost)
		for i in qty:
			match r.kind:
				"upgrade":
					if r.target == "rig": webbing = true
					else: GameState.backpack_level += 1
				"weapon":
					var uid := GameState.kit.issue_weapon(r.target,"Crafted")
					GameState.kit.magazines[uid] = 0
				"armor": GameState.kit.issue_armor(r.target)
				"part": GameState.unlocked_attachments.append(r.target)
				_: _deliver(r.name,r.qty,check.dest)
		GameState.add_xp(15*qty,"Crafting")
		pins.erase(id)
	var reward := ContractBoard.bank_splint() if id == "field_splint" else {}
	var error := _commit(before)
	if error.is_empty():
		if not reward.is_empty():
			ContractBoard.notify_saved(reward)
			EventBus.notification_pushed.emit("Synth-Guild • +%d cr, +%d XP, +%d rep • sponsor stock unlocked" % [reward.credits,reward.xp,reward.rep],"#4ade80")
		EventBus.station_produced.emit(key)
		AudioManager.play_sfx(SOUNDS.get(r.station,"anvil_strike"))
	return _result(error,check.dest)

func service(key: String, id: String, expected := {}) -> String:
	if not access(key): return "Station unavailable."
	var before := _snapshot()
	var error := WorkshopGear.apply(key,id,expected)
	if not error.is_empty(): return error
	error = _commit(before)
	if error.is_empty(): EventBus.station_produced.emit(key)
	return error

func fuel(key: String, label: String) -> String:
	if not access(key) or key.get_slice("@",0) != "blast_furnace" or not Registry.FURNACE_FUELS.has(label): return "Invalid fuel or furnace."
	var s := state(key)
	# Reserve an emergency high-temperature slot even on a fully loaded cold hopper.
	if s.fuels.size() >= 20 and (not Registry.FURNACE_FUELS[label].high_temp or Jobs.burn_index(s,true)>=0): return "Fuel hopper full."
	var before := _snapshot()
	var mat: String = Registry.FURNACE_FUELS[label].mat
	if not GameState.consume_materials({mat:1},"",false): return "Need 1 " + mat
	s.fuels.append(Jobs.fuel_batch(label))
	return _commit(before)

func _collect(s: Dictionary, item: String) -> bool:
	var delivered := false
	var xp := 0
	for k: String in s.tray.keys():
		if item != "" and k != item: continue
		var n := mini(99,int(s.tray[k]))
		while n > 0:
			var dest := _route(k,n,{})
			if not dest.is_empty():
				_deliver(k,n,dest)
				var earned := floori(float(s.award.get(k,0))*n/int(s.tray[k]))
				Jobs.add(s.award,k,-earned)
				xp += earned
				Jobs.add(s.tray,k,-n)
				var id := producer(k)
				if recipes.has(id) and recipes[id].time > 0: pins.erase(id)
				var restored := mini(n,int(s.fir.get(k,0)))
				if restored > 0:
					Jobs.add(s.fir,k,-restored)
					Jobs.add(GameState.stash_fir_items if dest == "stash" else GameState.raid_fir_items,k,restored)
				delivered = true
				break
			n -= 1
	if xp>0: GameState.add_xp(xp,"Crafting")
	return delivered

func collect(key: String, item := "") -> String:
	if not access(key): return "Station unavailable."
	var before := _snapshot()
	if not _collect(state(key),item): return "Tray empty or no room. Clear inventory space."
	return _commit(before)

func move_job(key: String,index: int,direction: int) -> String:
	var q: Array = state(key).queue
	var to := index+direction
	if not access(key) or abs(direction) != 1 or mini(index,to)<0 or maxi(index,to)>=q.size(): return "Cannot move this order."
	var before := _snapshot()
	q.insert(to,q.pop_at(index))
	return _commit(before)

func cancel(key: String,index: int, expected := -1) -> String:
	var s := state(key)
	if not access(key) or index < 0 or index >= s.queue.size(): return "Order expired."
	var j: Dictionary = s.queue[index]
	if expected != -1 and int(j.job_id) != expected: return "Queue changed. Review the order."
	if j.mats.is_empty(): return "Legacy order • original bill unknown. Finish this order instead."
	var before := _snapshot()
	Jobs.refund(s,index)
	return _commit(before)

func set_auto(key: String, enabled: bool) -> String:
	if GameState.session.can_edit_home() and home.has(key):
		var before := _snapshot()
		home[key].auto = enabled
		if enabled: _collect(home[key],"")
		return _commit(before)
	return "Citadel facilities only."

func claim_on_return() -> void:
	if not GameState.session.can_edit_home(): return
	var before := {}
	var changed := false
	for s in home.values():
		if not s.auto or s.tray.is_empty(): continue
		if before.is_empty(): before = _snapshot()
		if _collect(s,""): changed = true
	if changed: _commit(before)

func tick(delta: float) -> void:
	if delta <= 0 or not (GameState.session.is_home() or GameState.session.is_active()): return
	var retry := _retry_after > 0.0 and delta >= _retry_after
	_retry_after = maxf(0.0,_retry_after-delta)
	var changed := false
	var active := false
	var bonus := -1.0
	for store: Dictionary in [home,field]:
		for key: String in store:
			var s: Dictionary = store[key]
			var furnace := key.begins_with("blast_furnace")
			var local := is_same(store,field)
			if not Jobs.processing(s,furnace): continue
			if bonus < 0: bonus = GameplayHooks.workshop_yield()
			if not local: active = true
			if Jobs.advance(s,furnace,delta,bonus,key.get_slice("@",0),local) == 0: continue
			changed = true
			if s.auto and GameState.session.can_edit_home(): _collect(s,"")
			if GameState.session.is_active()==local: EventBus.station_produced.emit(key)
			AudioManager.play_sfx("brewing_clink" if key.begins_with("brewing_lab") else "pickup_chime")
			EventBus.notification_pushed.emit(("Field • " if local else "Citadel • ")+Registry.BUILD_PIECES[key.get_slice("@",0)].name+" • "+Jobs.status(s,key.begins_with("blast_furnace")),"#4ade80")
	if active: _autosave += delta
	if changed: EventBus.inventory_changed.emit()
	if retry or active and (changed or _autosave >= 10.0):
		_autosave = 0.0
		_save_progress()

func upgrade(key: String, commit: bool) -> Dictionary:
	var out := {"ok":false,"error":"Citadel facilities only.","summary":""}
	if not GameState.session.can_edit_home() or not home.has(key): return out
	var s := state(key)
	var tier := int(s.tier)
	var kind := key.get_slice("@",0)
	if tier >= (4 if kind == "blast_furnace" else 3):
		out.error = "Fully upgraded."
		return out
	var cost: int = [120,360,850][tier-1]
	var mats: Dictionary = UPGRADE_MATS[tier-1]
	var unlocks := []
	for r in recipes.values():
		if r.station == kind and r.tier == tier+1: unlocks.append(r.name)
	var benefit := ", ".join(unlocks)
	if kind in ["blast_furnace","brewing_lab"]:
		benefit = "%d queue slots • +12%% base speed. " % [3,6,10,15][tier] + benefit
	if tier == 3: benefit += " Two parallel chambers."
	if kind == "arcane_table": benefit += " Advanced infusion services."
	out.summary = "%s • %d cr + %s\n%s" % [["Industrial","Advanced","Rift-Enhanced"][tier-1],cost,UiTheme.format_mats(mats),benefit]
	out.error = "" if GameState.has_materials(mats) and GameState.credits >= cost else "Need more materials or credits."
	if commit and out.error == "":
		var before := _snapshot()
		GameState.consume_materials(mats,"",false)
		GameState.credits -= cost
		s.tier = tier+1
		out.error = _commit(before)
	out.ok = out.error == ""
	return out

func toggle(id: String, pin: bool) -> void:
	if not recipes.has(id) or not (GameState.session.is_home() or GameState.session.is_active()): return
	var before := _snapshot()
	var list := pins if pin else favorites
	if list.has(id): list.erase(id)
	else: list.push_front(id)
	_commit(before)

func _expand(id: String, batches: int, stock: Dictionary, plan: Dictionary, path: Array) -> void:
	if id in path:
		plan.cycle = true
		return
	var r: Dictionary = recipes[id]
	plan.cost += int(r.cost) * batches
	_expand_bill(r.mats,batches,stock,plan,path+[id])

func _expand_bill(mats: Dictionary,batches: int,stock: Dictionary,plan: Dictionary,path: Array) -> void:
	for k in mats:
		var qty := int(mats[k])*batches
		var take := mini(qty,int(stock.get(k,0)))
		Jobs.add(stock,k,-take)
		var need := qty-take
		if need <= 0: continue
		var part := producer(k)
		if part == "":
			Jobs.add(plan.missing,k,need)
		else:
			var n := ceili(float(need)/recipes[part].qty)
			_expand(part,n,stock,plan,path)
			Jobs.add(plan.steps,part,n)
			Jobs.add(stock,k,n*int(recipes[part].qty)-need)

func project(id: String) -> Dictionary:
	var plan := {"missing":{},"steps":{},"transit":{},"pending":{},"cost":0,"cycle":false}
	var build: Dictionary = GameState.estate.plans.get(id.trim_prefix("build:"),{}) if id.begins_with("build:") else {}
	if not recipes.has(id) and build.is_empty(): return plan
	var stock := GameState.stash.duplicate()
	for s in home.values():
		for j in s.queue: Jobs.add(plan.pending,j.name,j.qty)
		for k in s.tray: Jobs.add(plan.pending,k,s.tray[k])
	for k in plan.pending: Jobs.add(stock,k,plan.pending[k])
	var pending: Dictionary = plan.pending
	plan.pending = {}
	var label: String = recipes[id].name if build.is_empty() else ""
	if pending.has(label):
		plan.pending[label] = pending[label]
		return plan
	if build.is_empty(): _expand(id,1,stock,plan,[])
	else: _expand_bill(build.mats,1,stock,plan,[])
	for k in pending:
		var allocated := int(pending[k])-int(stock.get(k,0))
		if allocated > 0: plan.pending[k] = allocated
	if GameState.session.is_active():
		for k in plan.missing:
			var n := GameState.get_packed_item_count(k)
			if n: plan.transit[k] = n
	return plan

func hint(item: String) -> String:
	for id in tracked():
		var p := project(id)
		if p.missing.has(item): return "Project • %s %d/%d" % [item,p.transit.get(item,0),p.missing[item]]
		if p.steps.has(producer(item)): return "Project component • "+item
	return ""

func tracked() -> Array:
	var list := []
	for id in GameState.estate.plans: list.append("build:"+id)
	return list+pins

func tracker(id: String) -> String:
	var p := project(id)
	var lines := []
	for k in p.missing:
		lines.append("%s %d/%d" % [k,p.transit.get(k,0),p.missing[k]])
	if not lines.is_empty(): return "  ·  ".join(lines)
	if not p.pending.is_empty(): return "Queued or ready • "+UiTheme.format_mats(p.pending)
	if not p.steps.is_empty(): return "Next: "+str(recipes[p.steps.keys()[0]].name)
	if p.cost > GameState.credits: return "Need %d more credits" % (p.cost-GameState.credits)
	if id.begins_with("build:"): return "Materials ready • open Blueprints [P]"
	return "Materials ready • " + source(recipes[id].name)

func parts(id: String, commit: bool) -> Dictionary:
	var out := {"ok":false,"error":"Queue parts at the Citadel.","summary":""}
	if not GameState.session.can_edit_home() or not (recipes.has(id) or id in tracked()): return out
	var key := "blast_furnace"
	var s := state(key)
	var plan := project(id)
	var order := {}
	var stock := GameState.stash.duplicate()
	var seconds := 0.0
	var hot := 0.0
	var bill := {}
	# Protect ingredients needed for direct assembly from competing uses.
	for part in [id]+plan.steps.keys():
		var r: Dictionary = recipes[part] if recipes.has(part) else {"station":"build","mats":GameState.estate.plans[id.trim_prefix("build:")].mats}
		if r.station == key: continue
		for k in r.mats: Jobs.add(stock,k,-int(r.mats[k])*int(plan.steps.get(part,1)))
	for part in plan.steps:
		var r: Dictionary = recipes[part]
		if r.station != key or r.tier > s.tier or s.queue.size()+order.size() >= slots(key): continue
		var n := mini(99,plan.steps[part])
		for k in r.mats: n = mini(n,int(stock.get(k,0))/int(r.mats[k]))
		if n <= 0: continue
		for k in r.mats:
			Jobs.add(stock,k,-int(r.mats[k])*n)
			Jobs.add(bill,k,int(r.mats[k])*n)
		order[part] = n
		seconds += r.time*n
		if r.high_temp: hot += r.time*n
	if order.is_empty():
		out.error = "No available smelts. Check ingredients, furnace tier and queue."
		return out
	var labels := []
	for part in order: labels.append("%s ×%d" % [recipes[part].name,order[part]])
	out.summary = "%s\nReserve %s • %.1fs base heat (%.1fs high). Load fuel separately at the Blast Furnace." % [", ".join(labels),UiTheme.format_mats(bill),seconds,hot]
	out.error = ""
	if commit:
		var before := _snapshot()
		for part in order: _reserve(s,recipes[part],order[part])
		out.error = _commit(before)
	out.ok = out.error == ""
	return out

func serialize() -> Dictionary:
	return {"home":home.duplicate(true),"next_machine":next_machine,"next_job":next_job,"webbing":webbing,
		"favorites":favorites.duplicate(),"pins":pins.duplicate()}

func restore(data: Dictionary) -> void:
	if not data.has("workshop"):
		_migrate(data)
		return
	if not data.workshop is Dictionary: return
	var saved: Dictionary = data.workshop
	webbing = bool(saved.get("webbing",false))
	for label in ["favorites","pins"]:
		var list := favorites if label == "favorites" else pins
		if saved.get(label) is Array:
			for id in saved[label]:
				if recipes.has(id) and not list.has(id): list.append(id)
	next_machine = maxi(1,int(saved.get("next_machine",1)))
	next_job = maxi(1,int(saved.get("next_job",1)))
	var seen := {}
	for rec in GameState.citadel_builds:
		if not rec.get("type","") in STATIONS: continue
		var uid := int(rec.get("workshop_id",0))
		if seen.has(uid) or uid <= 0: rec.erase("workshop_id")
		seen[uid] = true
		next_machine = maxi(next_machine,uid+1)
	for rec in GameState.citadel_builds:
		if rec.get("type","") in STATIONS: register_piece(rec)
	if not saved.get("home") is Dictionary: return
	var jobs := {}
	for key in home:
		var raw = saved.home.get(key)
		if not raw is Dictionary: continue
		var furnace: bool = key.begins_with("blast_furnace")
		var s: Dictionary = home[key]
		s.tier = clampi(int(raw.get("tier",1)),1,4 if furnace else 3)
		s.auto = bool(raw.get("auto",false))
		s.powered = bool(raw.get("powered",false)) and key.contains("@")
		if not furnace and not key.begins_with("brewing_lab"): continue
		if raw.get("tray") is Dictionary:
			for k in raw.tray:
				if not (Registry.MATERIALS.has(k) or producer(k) != ""): continue
				var n := clampi(int(raw.tray[k]),0,99999)
				Jobs.add(s.tray,k,n)
				if raw.get("fir") is Dictionary: Jobs.add(s.fir,k,clampi(int(raw.fir.get(k,0)),0,n))
		if raw.get("award") is Dictionary:
			for k in s.tray: Jobs.add(s.award,k,clampi(int(raw.award.get(k,0)),0,20*int(s.tray[k])))
		if furnace and raw.get("fuels") is Array:
			for f in raw.fuels:
				if not f is Dictionary: continue
				if f.get("name") == "Legacy": _legacy_fuel(f)
				elif Registry.FURNACE_FUELS.has(f.get("name")):
					var batch := Jobs.fuel_batch(f.name)
					batch.seconds = clampf(float(f.get("seconds",0)),0,batch.seconds)
					if batch.seconds > 0: s.fuels.append(batch)
		if not raw.get("queue") is Array: continue
		for j in raw.queue:
			if not j is Dictionary or not recipes.has(j.get("recipe")): continue
			var r: Dictionary = recipes[j.recipe]
			var uid := int(j.get("job_id",0))
			if r.station != key.get_slice("@",0) or jobs.has(uid) or uid <= 0: continue
			var qty := int(j.get("qty",0))
			if qty < 1 or qty > 99: continue
			jobs[uid] = true
			next_job = maxi(next_job,uid+1)
			var restored := Jobs.job(uid,r,qty,{})
			if not j.get("mats") is Dictionary or j.mats.is_empty(): restored.mats = {}
			for k in restored.mats:
				if j.get("fir") is Dictionary: Jobs.add(restored.fir,k,clampi(int(j.fir.get(k,0)),0,qty*int(r.mats[k])))
			restored.duration = clampf(float(j.get("duration",r.time)),1.0,600.0)
			restored.progress = clampf(float(j.get("progress",0)),0,restored.duration)
			s.queue.append(restored)

func _legacy_fuel(f: Dictionary) -> void:
	var seconds := clampf(float(f.get("seconds",0)),0,1e7)
	if seconds > 0: home.blast_furnace.fuels.append({"name":"Legacy","seconds":seconds,"speed":clampf(float(f.get("speed",1)),0.5,4.0),"high_temp":bool(f.get("high_temp",false))})

func _migrate(data: Dictionary) -> void:
	# Pre-workshop profiles had access to the full old catalog.
	for s in home.values(): s.tier = 3
	_legacy_fuel({"seconds":data.get("furnace_fuel_remaining",0),"speed":data.get("furnace_fuel_speed",1),"high_temp":data.get("furnace_high_temp",false)})
	for category in ["furnace_queue","brewing_queue"]:
		if not data.get(category) is Array: continue
		for raw in data[category]:
			if not raw is Dictionary: continue
			var name := str(raw.get("output_name",raw.get("name","")))
			var r: Dictionary = recipes.get(producer(name),{})
			if r.is_empty() or r.time <= 0: continue
			if name.begins_with("Concentrated ") and float(raw.get("buff_duration",0)) > float(BrewingEngine.get_potion(name).duration)*1.5:
				r = recipes[r.target+"_aether"]
			var j := Jobs.job(next_job,r,1,{})
			j.duration = clampf(float(raw.get("duration",raw.get("brew_time",r.time))),1.0,600.0)
			j.progress = clampf(float(raw.get("progress",0)),0,j.duration)
			j.mats = {}
			home[r.station].queue.append(j)
			next_job += 1
