class_name WorkshopCatalog
extends RefCounted
## One manufacturing bill for the Codex, projections, reservations and delivery.

const STATIONS := ["workbench", "blast_furnace", "anvil_reforger", "loom_tailor", "electronics_bench", "brewing_lab", "campfire", "arcane_table"]
const SOUNDS := {"loom_tailor":"loom_weave", "brewing_lab":"brewing_clink", "electronics_bench":"garage_action",
	"arcane_table":"arcane_chime", "campfire":"kitchen_sizzle", "field_craft":"reload_click", "blast_furnace":"furnace_vent"}
const FITTINGS := {
	"holo_sight":{"Optical Scope Core":1}, "thermal_3x":{"Optical Scope Core":1,"Volcanic Obsidian Glass":1},
	"rifled_long":{"Tempered Steel Alloy":1,"Forged Iron Bar":1}, "pulse_comp":{"Plasma Capacitor":1},
	"ext_drum":{"Steel Alloy Plate":1}, "chrono_mag":{"Heavy Shield Battery":1,"Silicon Wafer":1},
	"incendiary":{"Sulfur":3,"Copper Ingot":1}, "cryo_rounds":{"Quartz":3,"Copper Ingot":1},
	"emp_shock":{"EMP Core":1}, "void_ap":{"Void Stabilizer":1,"Enriched Uranium Rod":1}
}
const TIERS := {
	"heavy_shield_battery":2,"titanium_chassis":2,"plasma_capacitor":2,"emp_core":2,
	"mythic_relic_case":3,"void_stabilizer":3,"cobalt_titanium_plate":2,"enriched_uranium_rod":2,
	"mithril_aether_bar":2,"stabilized_rift_ingot":3,"dmr_glacier":2,"sniper_void":3,"energy_rift":3,
	"shadow":2,"chrono_aegis":3,"mk3_chrono":3,"thermal_3x":2,"chrono_mag":2,"void_ap":3,
	"stealth_lotus_tea":2,"magma_chili":2,"mythic_chrono_feast":3
}
var recipes := {}
var _outputs := {}
var _uses := {}

func _add(id: String, label: String, station: String, category: String, mats: Dictionary, desc: String,
		kind := "item", target := "", cost := 0, field := true, qty := 1, seconds := 0.0) -> void:
	assert(not recipes.has(id))
	var r := {"id":id,"name":label,"station":station,"category":category,"mats":mats,"desc":desc,
		"tier":TIERS.get(id,1),"field":field,"cost":cost,"time":seconds,"qty":qty,"kind":kind,
		"target":target,"pattern":[],"high_temp":false}
	recipes[id] = r
	if not _outputs.has(label): _outputs[label] = id
	for mat: String in mats:
		if not _uses.has(mat): _uses[mat] = []
		_uses[mat].append(id)

func _init() -> void:
	for r: Dictionary in Registry.SHAPED_RECIPES_2X2 + Registry.SHAPED_RECIPES_3X3:
		var basic: bool = r.grid == 2
		var info: String = {"field_medkit":"Treat injuries using H or a quick slot.","nano_shield_cell":"Restore shields from your rig.",
			"bandage_roll":"Stop bleeding in the field.","cryo_grenade_pack":"Bind to a quick slot to freeze a target area.",
			"scrap_ammo_pack":"Unpack in a raid: 30 kinetic, 22 energy, 8 shells and 6 heavy rounds.",
			"reinforced_plank":"Reinforces industrial workstations.",
			"tactical_turret_kit":"Build an Auto Turret with B. A kit replaces the entire raw material cost.",
			"optical_scope_core":"Precision assembly for targeting sights and marksman weapons.",
			"steel_alloy_plate":"Armored reinforcement for industrial equipment and workshop upgrades.",
			"titanium_chassis":"Lightweight frame for the Chrono-Swarm Harvester.",
			"mythic_relic_case":"Protects a volatile Rift core during Arc Cannon assembly."}.get(r.id,"Fabricated component • inspect its uses below.")
		_add(r.id,r.name,"field_craft" if basic else "workbench","Essentials" if basic else "Components",ShapedCrafting.get_recipe_ingredients(r),info,"item","",0,true,r.qty)
		recipes[r.id].pattern = r.pattern
	for family: String in PackGrid.ROUNDS:
		var material := "Copper" if family == "Energy" else "Iron"
		_add("rounds_"+family,family+" rounds","workbench","Ammunition",{material:2,"Sulfur":1},"Loose ammunition • pack before departure.","item","",0,true,int(PackGrid.ROUNDS[family]))
	for r: Dictionary in Registry.SMELT_RECIPES:
		_add(r.id,r.name,"blast_furnace","High heat" if r.high_temp else "Refining",r.inputs,"High-temperature fuel required." if r.high_temp else "Any furnace fuel. Unused heat stays in this machine.","item","",0,true,1,r.time)
		recipes[r.id].high_temp = r.high_temp
	for r: Dictionary in Registry.STATION_WEAPON_RECIPES:
		var gun: Dictionary = Registry.WEAPONS[r.weapon_id]
		_add(gun.id,gun.name,r.station,"Weapons",r.mats,"%s • %s • %.1f damage × %d • %d m • delivered unloaded" % [gun["class"],gun.element,gun.dmg,gun.pellets,gun.range],"weapon",gun.id,r.cost,false)
	for sid: String in Registry.ARMOR_SETS:
		var spec: Dictionary = Registry.ARMOR_SETS[sid]
		var cost: Dictionary = {"vanguard":{"Steel Alloy Plate":1,"Copper Ingot":1},"shadow":{"Volcanic Obsidian Glass":1,"Cobalt-Titanium Plate":1},"chrono_aegis":{"Mithril-Aether Bar":1,"Heavy Shield Battery":1}}.get(sid,spec.piece_mats)
		for slot: String in ["Helm","Chest","Boots"]:
			var uid := sid+"_"+slot
			_add(uid,spec.name+" "+slot,"loom_tailor","Armor",cost,"Full set • "+spec.set_desc,"armor",uid,spec.piece_cost,false)
			recipes[uid].tier = TIERS.get(sid,1)
	_add("field_patch","Bandage Roll","loom_tailor","Supplies",{"Wood":2,"Rift Greens":1},"Weave four dressings with a herbal lining.","item","",0,true,4)
	_add("rig_webbing","Quick-access webbing","loom_tailor","Rig",{"Reinforced Timber Plank":1,"Copper Ingot":1},"Sew two permanent quick-use cells into your tactical rig.","upgrade","rig",180,false)
	for i in range(1,Registry.BACKPACK_TIERS.size()):
		var pack: Dictionary = Registry.BACKPACK_TIERS[i]
		_add("pack_"+str(i),pack.name,"loom_tailor","Rig",pack.mats,"Upgrade your backpack to %d base cells. Includes a larger material pouch." % pack.slots,"upgrade",str(i),pack.cost,false)
	for did: String in Registry.COLLECTOR_DRONES:
		var d: Dictionary = Registry.COLLECTOR_DRONES[did]
		var cost: Dictionary = d.mats.duplicate()
		if did == "mk3_chrono":
			cost.erase("Titanium")
			cost["Titanium Chassis"] = 1
		_add(did,d.name,"electronics_bench","Drones",cost,"%ds battery • %dm • nodes through T%d • %s. Deploy from backpack in raid." % [d.battery,d.radius,d.max_tier,"ores + salvage" if d.salvage else "ores"],"drone",did,d.cost,false)
	for aid: String in FITTINGS:
		var a: Dictionary = Registry.ATTACHMENTS[aid]
		_add(aid,a.name,"electronics_bench","Attachments",FITTINGS[aid],"%s fitting • fit from stash. Armory price: %d cr" % [a.slot,a.cost],"part",aid,0,false)
	for g: Dictionary in Registry.TECH_GADGETS:
		var bill: Dictionary = {"vault_bypass_keycard":{"Quick Lockpick Pin":1,"Silicon Wafer":1},"tactical_signal_flare":{"Flare Beacon":1,"Light Pylon Kit":1},"portable_emp_mine":{"EMP Core":1}}[g.id]
		_add(g.id,g.name,"electronics_bench","Gadgets",bill,g.desc,"gadget",g.id,0)
	_add("sentry_retrofit","Portable EMP Mine","electronics_bench","Conversion",{"Tactical Turret Kit":1,"Copper Ingot":1},"Rewire turret sensors into two proximity mines.","gadget","portable_emp_mine",0,true,2)
	_add("rift_stim","Combat Stim","arcane_table","Field supplies",{"Aether Shard":1,"Lotus Leaf":1},"Quick slot • damage boost for 15 seconds.","item","",0,true,2)
	for p: Dictionary in Registry.POTIONS:
		for grade in 3:
			var catalyst: String = ["","Quartz","Aether Shard"][grade]
			var job := BrewingEngine.enqueue_potion([],p.id,catalyst)
			var mats: Dictionary = p.mats.duplicate()
			if grade: mats[catalyst] = int(mats.get(catalyst,0)) + 1
			var id: String = p.id + ["","_quartz","_aether"][grade]
			_add(id,job.output_name,"brewing_lab",["Standard","Concentrated","Aether-Infused"][grade],mats,"%.2fs • %s Refreshes only if longer." % [job.buff_duration,p.desc],"potion",p.id,0,true,1,p.brew_time)
			recipes[id].tier = grade + 1
	for m: Dictionary in Registry.MEALS:
		_add(m.id,m.name,"campfire","Meals",m.mats,m.desc+" • wood or coal shown is cooking fuel.","meal",m.id)

func producer(item: String) -> String:
	return _outputs.get(item,"")

func uses(item: String) -> Array:
	return _uses.get(item,[])

func source(item: String) -> String:
	if _outputs.has(item):
		var r: Dictionary = recipes[producer(item)]
		if r.station == "field_craft": return "Hand craft • available anywhere"
		return "%s • tier %d" % [Registry.BUILD_PIECES[r.station].name,r.tier]
	if item in Registry.PROVISIONS:
		if item == "River Fillet": return "Fishing basin or raid provisions"
		return "Supply crates, medical boxes and airdrops" + (" • amber or red zones" if item == "Aether Berry" else "")
	if Registry.MATERIALS.has(item):
		var tier: int = Registry.MATERIALS[item].tier
		var result := "Harvest T%d • %s" % [tier,"red zone" if tier > 4 else ("amber zone" if tier > 2 else "perimeter")]
		for s: Dictionary in Registry.SALVAGE_ARCHETYPES:
			if item in s.drops: result += " • " + s.name
		return result
	return "Expedition loot"
