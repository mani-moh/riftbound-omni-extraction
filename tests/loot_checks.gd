extends RefCounted

func run(main, gs, expect: Callable) -> void:
	var names := {}
	for list in [LootEngine.CONTRABAND_ITEMS, LootEngine.CONSUMABLE_ITEMS, LootEngine.INTEL_ITEMS]:
		for item: Dictionary in list:
			var item_name := str(item.name)
			expect.call(not names.has(item_name), "loot display identity is unique • "+item_name)
			names[item_name] = str(item.id)
	var key_meta := LootEngine.get_item_meta("Vault Keycard")
	expect.call(key_meta.get("id", "") == "intel_vault_keycard", "Vault Keycard has one canonical identity")
	expect.call(str(key_meta.get("category", "")) == "intel", "Vault Keycard category is canonical intel")
	var provision_meta := LootEngine.get_item_meta("Sun Cap")
	expect.call(str(provision_meta.get("category", "")) in LootEngine.CATEGORIES, "provisions use a declared loot category")
	for tier in [1, 2, 3]:
		var max_rank := 3 if tier == 1 else (4 if tier == 2 else 6)
		for seed in range(1, 501):
			var roll := LootEngine.roll_container_loot("supply_crate", tier, 1.0, seed)
			for item: Dictionary in roll:
				expect.call(LootEngine.get_rarity_rank(str(item.rarity)) <= max_rank, "tier rarity cap "+str(tier)+" seed "+str(seed))
				expect.call(item.has("definition_id") and item.has("source_container") and int(item.get("source_tier", 0)) == tier, "rolled loot carries stable source metadata")
				expect.call(int(item.get("total_value", 0)) > 0 and int(item.get("qty", 0)) > 0, "rolled loot has positive quantity and value")
				expect.call(str(item.get("source_container", "")) == "supply_crate", "rolled loot source container is exact")
			var names_in_roll := {}
			for item: Dictionary in roll:
				expect.call(not names_in_roll.has(item.name), "container avoids duplicate visible entries")
				names_in_roll[item.name] = true
	for kind in LootEngine.CONTAINER_PROFILES:
		var roll := LootEngine.roll_container_loot(kind, 3, 1.0, 90210)
		expect.call(not roll.is_empty(), "reachable profile produces loot • "+kind)
		if kind == "weapon_case":
			expect.call(roll.any(func(item: Dictionary) -> bool: return item.category == "weapon"), "weapon case keeps weapon guarantee")
		if kind in ["vault_cache", "boss_chest", "airdrop_pod"]:
			expect.call(roll.any(func(item: Dictionary) -> bool: return item.category == "contraband"), "high-value cache keeps contraband guarantee • "+kind)
	var before: int = int(gs.gadgets_owned.get("vault_bypass_keycard", 0))
	gs.session.phase = RaidSession.Phase.ACTIVE
	gs.in_raid = true
	gs.add_item_to_active_storage("Vault Keycard", 1, true)
	var picked := int(gs.tactical_rig.get("Vault Bypass Keycard", 0)) + int(gs.raid_bag.get("Vault Bypass Keycard", 0))
	expect.call(picked == 1 and gs.raid_fir_items.get("Vault Bypass Keycard", 0) == 1, "keycard pickup uses exact carried identity")
	gs.session.request_outcome(gs.session.active_run_id, "EXTRACTED")
	gs.resolve_raid_outcome("EXTRACTED", {"run_id":gs.session.active_run_id,"extraction_type":"Perimeter","kills":0,"boss_killed":false,"vehicle_cargo":{}})
	expect.call(int(gs.gadgets_owned.get("vault_bypass_keycard", 0)) == int(before) + 1, "keycard extraction banks as usable gadget once")
	gs.reset_to_fresh_defaults()
