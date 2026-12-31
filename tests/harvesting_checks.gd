extends RefCounted

func run(main, gs, expect: Callable) -> void:
	for tier in range(1, 7):
		var fast := HarvestingEngine.resolve_harvest_swing("Wood", tier, 80.0)
		expect.call(fast.has("swing_interval") and float(fast.swing_interval) > 0.0, "multitool tier returns a bounded swing interval • "+str(tier))
		if tier > 1:
			var slow := HarvestingEngine.resolve_harvest_swing("Wood", tier - 1, 80.0)
			expect.call(float(fast.swing_interval) < float(slow.swing_interval), "multitool speed improves timing • "+str(tier))
	for mat: String in Registry.MATERIALS.keys():
		var info: Dictionary = HarvestingEngine.get_source_info(mat)
		expect.call(info.has("source_tier") and info.has("biomes") and info.has("sources"), "material source contract • "+mat)
		expect.call(HarvestingEngine.can_harvest(mat, int(info.get("source_tier", 1))), "source tier can harvest material • "+mat)
	for arch: Dictionary in Registry.SALVAGE_ARCHETYPES:
		var source_info: Dictionary = SalvageEngine.get_source_info(str(arch.id))
		expect.call(source_info.has("source_tier") and source_info.has("sources"), "salvage source contract • "+str(arch.id))
		var locked: Dictionary = SalvageEngine.resolve_salvage("%s" % arch.id, int(source_info.source_tier) - 1, 999.0)
		expect.call(not locked.ok and not locked.broken, "locked salvage preserves prop • "+str(arch.id))
	var catches: Dictionary = {}
	for seed in range(1, 25):
		var first := FishingEngine.resolve_catch(seed, false)
		var second := FishingEngine.resolve_catch(seed, false)
		expect.call(first == second, "fishing seed is repeatable • "+str(seed))
		catches[str(first.id)] = true
		expect.call(first.has("material") and first.has("fillet_qty") and first.has("credits"), "fish result is a complete bundle")
	expect.call(catches.size() >= 2, "fishing seeds expose more than one catch")
	var sweet := FishingEngine.resolve_catch(90210, true)
	var plain := FishingEngine.resolve_catch(90210, false)
	expect.call(int(sweet.rarity_rank) >= int(plain.rarity_rank), "fishing sweet spot never lowers rarity")
	var fish_fit := FishingEngine.validate_bundle_fit({str(sweet.material): 2, "River Fillet": 1}, {str(sweet.material): 0})
	expect.call(fish_fit.ok and fish_fit.bundle.size() == 2, "fishing validates complete output bundle")
	var fish_block: Dictionary = FishingEngine.validate_bundle_fit({str(sweet.material): 2, "River Fillet": 1}, {"Wood": 1, "Stone": 1, "Coal": 1, "Copper": 1, "Iron": 1, "Sulfur": 1, "Gold": 1, "Quartz": 1})
	expect.call(not fish_block.ok and fish_block.reason != "", "fishing full destination is an atomic no-op")
	for biome: Dictionary in Registry.BIOMES:
		var source_count := 0
		for mat: String in Registry.MATERIALS.keys():
			if str(biome.id) in HarvestingEngine.get_source_info(mat).get("biomes", []): source_count += 1
		expect.call(source_count >= 4, "biome has coherent harvest sources • "+str(biome.id))
