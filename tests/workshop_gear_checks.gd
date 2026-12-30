extends RefCounted

const Gear = preload("res://systems/workshop_gear.gd")

## Sprint 6 checks are intentionally service-level: the parent wrapper owns saves.
func run(gs, expect: Callable) -> void:
	var home := OS.get_environment("HOME")
	expect.call(not home.is_empty() and not OS.get_environment("RIFTBOUND_TEST_PROFILE").is_empty(), "checks enter with an isolated HOME profile")
	gs.reset_to_fresh_defaults()
	gs.session.phase = RaidSession.Phase.HOME
	gs.credits = 5000
	gs.stash["Tempered Steel Alloy"] = 3
	gs.stash["Conductive Gold Wire"] = 3
	gs.stash["Cobalt-Titanium Plate"] = 3
	gs.stash["Mithril-Aether Bar"] = 3
	gs.stash["Stabilized Rift Ingot"] = 2
	gs.stash["Mithril"] = 4
	gs.stash["Aether Shard"] = 4
	gs.stash["Rift Core"] = 2

	var rifle := "ar_vanguard"
	gs.weapon_durability[rifle] = 60.0
	var inspection := Gear.options("anvil_reforger")
	expect.call(_has_id(inspection, "inspect:weapon:" + rifle), "weapon inspection option")
	expect.call(_has_id(inspection, "repair:weapon:" + rifle), "weapon repair option")
	var before_repair := float(gs.weapon_durability[rifle])
	var repair_error := Gear.apply("anvil_reforger", "repair:weapon:" + rifle)
	expect.call(repair_error.is_empty() and float(gs.weapon_durability[rifle]) > before_repair, "individual weapon repair")

	gs.weapon_durability[rifle] = 25.0
	var temper_options := Gear.options("anvil_reforger")
	var temper_id := _first_id(temper_options, "temper:" + rifle + ":")
	expect.call(not temper_id.is_empty(), "temper offers primary-material action")
	var damage_before := float(CombatPipeline.compute_weapon_stats(rifle, {}, 0).dmg)
	if not temper_id.is_empty():
		var temper_error := Gear.apply("anvil_reforger", temper_id)
		var damage_after := float(CombatPipeline.compute_weapon_stats(rifle, {}, int(gs.weapon_temper.get(rifle, 0))).dmg)
		expect.call(temper_error.is_empty() and damage_after > damage_before, "temper changes before/after weapon stats")

	gs.weapon_infusions[rifle] = {"name":"Unbreaking", "level":1}
	var infuse_options := Gear.options("arcane_table")
	expect.call(_has_group(infuse_options, "infusion") and _has_group(infuse_options, "infusion_reroll"), "arcane compatible offers and reroll")
	expect.call(_has_group(infuse_options, "infusion_upgrade"), "arcane upgrade offer")

	var preview := Gear.scrap_preview(rifle)
	expect.call(not str(preview.get("error", "")).is_empty(), "preview explains protected weapon refusal")
	expect.call(_has_id(Gear.options("workbench"), "scrap:" + rifle), "scrap uses shared inventory option id")
	var starter_error := Gear.apply("workbench", "scrap:" + rifle)
	expect.call(not starter_error.is_empty() and gs.unlocked_weapons.has(rifle), "starter weapon is protected from scrap")

	var owned: String = gs.kit.issue_weapon("sg_breach", "Crafted")
	var second: String = gs.kit.issue_weapon("sg_breach", "Recovered")
	var second_condition: float = gs.weapon_durability[second]
	var old_iron: int = gs.stash.Iron
	var old_shells: int = gs.stash["Shells rounds"]
	gs.unlocked_attachments.clear()
	gs.weapon_attachments[owned] = {"Optic":"holo_sight"}
	gs.weapon_durability[owned] = 31.0
	gs.kit.magazines[owned] = 4
	var scrap_preview := Gear.scrap_preview(owned)
	expect.call(str(scrap_preview.get("error", "")).is_empty() and int(scrap_preview.get("payout", 0)) > 0, "condition-based weapon scrap preview")
	expect.call(_has_id(Gear.options("workbench"), "scrap:" + owned), "owned weapon scrap option")
	var scrap_error := Gear.apply("workbench", "scrap:" + owned)
	expect.call(scrap_error.is_empty() and not gs.unlocked_weapons.has(owned), "weapon disassembly recovers payout")
	expect.call(gs.stash.Iron>old_iron and gs.stash["Shells rounds"]==old_shells+4 and gs.unlocked_attachments.count("holo_sight")==1,"dismantle refunds material, fittings and rounds")
	expect.call(gs.weapon_durability[second]==second_condition and gs.unlocked_weapons.has(second),"identical spare is unchanged")
	expect.call(Gear.apply("workbench","scrap:"+owned)!="","cannot dismantle twice")
	gs.weapon_infusions[second] = {"name":"Soulbound","level":1}
	expect.call(Gear.apply("workbench","scrap:"+second)!="","Soulbound cannot be disassembled")
	expect.call(Gear.apply("workbench","remove_infusion:"+second)!="","wrong station cannot remove protection")
	expect.call(Gear.apply("arcane_table","infuse_direct:"+second+":Auto-Smelt:1")!="","guns cannot receive harvesting infusion")
	gs.workshop.home.arcane_table.tier=2
	var before_essence: int = gs.essence
	var infuse: String = "infuse_direct:"+second+":Frostbite:1"
	var offered := false
	for q in Gear.options("arcane_table"):
		if q.id == infuse: offered = q.confirm and q.desc.contains("Removing Soulbound")
	expect.call(offered,"explicit Soulbound loss warning on the selected copy")
	expect.call(gs.workshop.service("arcane_table",infuse)=="" and gs.essence==before_essence-70 and gs.stash["Rift Core"]==1,"paid direct infusion updates selected weapon")
	expect.call(gs.weapon_infusions[second].name=="Frostbite" and gs.weapon_infusions[rifle].name=="Unbreaking","other infusions unchanged")
	gs.essence = 200
	expect.call(gs.workshop.service("arcane_table","upgrade:"+second)=="" and gs.weapon_infusions[second].level==2 and gs.essence==110,"paid infusion upgrade has exact cost")
	expect.call(gs.workshop.service("arcane_table","remove_infusion:"+second)=="" and not gs.weapon_infusions.has(second) and gs.essence==154,"disenchant pays stated refund once")
	expect.call(gs.workshop.service("arcane_table","remove_infusion:"+second)!="" and gs.essence==154,"repeat disenchant pays nothing")

	var armor_uid: String = gs.kit.issue_armor("vanguard_Chest")
	gs.kit.wear(armor_uid)
	gs.armor_durability.Chest = 40.0
	var armor_repair := Gear.apply("anvil_reforger", "repair:armor:" + armor_uid)
	expect.call(armor_repair.is_empty() and float(gs.armor_durability.Chest) > 40.0, "individual armor repair")
	gs.session.phase = RaidSession.Phase.ACTIVE
	gs.material_pouch = {"Iron":4,"Wood":4}
	var loom: String = gs.workshop.register_piece({"type":"loom_tailor","id":1})
	var anvil: String = gs.workshop.register_piece({"type":"anvil_reforger","id":2})
	gs.armor_durability.Chest = 20.0
	gs.weapon_durability[rifle] = 15.0
	expect.call(gs.workshop.service(loom,"repair:armor:"+armor_uid)=="" and gs.armor_durability.Chest==50.0,"field loom patches worn vest")
	expect.call(gs.workshop.service(anvil,"repair:weapon:"+rifle)=="" and gs.weapon_durability[rifle]==45.0,"emergency weapon fix limited to 30 points")
	expect.call(gs.workshop.service(anvil,"repair:weapon:"+second)!="","field service cannot reach stashed counterpart")
	gs.reset_to_fresh_defaults()

func _has_id(items: Array, wanted: String) -> bool:
	for item_v in items:
		var item: Dictionary = item_v
		if str(item.get("id", "")) == wanted:
			return true
	return false

func _first_id(items: Array, prefix: String) -> String:
	for item_v in items:
		var item: Dictionary = item_v
		var value := str(item.get("id", ""))
		if value.begins_with(prefix) and str(item.get("error", "")).is_empty():
			return value
	return ""

func _has_group(items: Array, wanted: String) -> bool:
	for item_v in items:
		if str((item_v as Dictionary).get("group", "")) == wanted:
			return true
	return false
