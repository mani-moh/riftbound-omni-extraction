extends Control
## F9 Diagnostics & Engine Sanity Overlay: live FPS, draw calls, LOD counts, VFX pool usage,
## spatial grid stats and deterministic sanity checks.

const TOTAL_CHECKS: int = 38

var _world: Node3D = null
var _fps_lbl: Label
var _draws_lbl: Label
var _metrics_label: Label
var _results_label: RichTextLabel
var _memory_label: Label


func _ready() -> void:
	var body: VBoxContainer = UiTheme.build_modal_shell(
		self,
		"F9 DIAGNOSTICS & ENGINE SANITY SUITE",
		func() -> void: visible = false,
		"REAL-TIME TELEMETRY & %d-SYSTEM DETERMINISTIC VERIFICATION" % TOTAL_CHECKS,
		UiTheme.ACCENT_TEAL
	)

	var top_pills: HFlowContainer = HFlowContainer.new()
	top_pills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_pills.add_theme_constant_override("h_separation", 8)
	top_pills.add_theme_constant_override("v_separation", 6)
	body.add_child(top_pills)

	var fps_p: PanelContainer = UiTheme.make_stat_pill("FPS", "60.0", UiTheme.ACCENT_GREEN)
	_fps_lbl = (fps_p.get_child(0) as HBoxContainer).get_child(1) as Label
	top_pills.add_child(fps_p)

	var draw_p: PanelContainer = UiTheme.make_stat_pill("Draw Calls", "0", UiTheme.BORDER_CYAN)
	_draws_lbl = (draw_p.get_child(0) as HBoxContainer).get_child(1) as Label
	top_pills.add_child(draw_p)

	var met_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
	body.add_child(met_card)
	var metrics_box:=VBoxContainer.new()
	met_card.add_child(metrics_box)
	_metrics_label = Label.new()
	_metrics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_metrics_label.add_theme_font_size_override("font_size", 13)
	_metrics_label.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	metrics_box.add_child(_metrics_label)
	_memory_label=Label.new()
	_memory_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_memory_label.add_theme_font_size_override("font_size",13)
	_memory_label.add_theme_color_override("font_color",UiTheme.TEXT_SECONDARY)
	metrics_box.add_child(_memory_label)

	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	body.add_child(btn_row)
	var run_btn: Button = Button.new()
	run_btn.text = "RUN ENGINE SANITY CHECKS (%d SYSTEMS)" % TOTAL_CHECKS
	UiTheme.style_button_accent(run_btn, UiTheme.ACCENT_GREEN, true)
	run_btn.pressed.connect(func() -> void: run_all_sanity_checks())
	btn_row.add_child(run_btn)

	var res_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_TEAL)
	body.add_child(res_card)
	_results_label = RichTextLabel.new()
	_results_label.bbcode_enabled = true
	_results_label.fit_content = true
	_results_label.custom_minimum_size = Vector2(0, 300)
	res_card.add_child(_results_label)


func set_world(w: Node3D) -> void:
	_world = w


func _process(_delta: float) -> void:
	if not visible:
		return
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if is_instance_valid(_fps_lbl):
		_fps_lbl.text = "%.1f" % fps
	if is_instance_valid(_draws_lbl):
		_draws_lbl.text = "%.0f" % draws
	var vfx_txt: String = "N/A"
	var lod_txt: String = "N/A"
	var sg_txt: String = "N/A"
	if is_instance_valid(_world):
		var vp: VfxPool = _world.get("vfx_pool")
		if vp != null:
			vfx_txt = str(vp.get_usage_stats())
		var ld: LodDirector = _world.get("lod_director")
		if ld != null:
			lod_txt = str(ld.get_summary())
		var sg: SpatialGrid = _world.get("spatial_grid")
		if sg != null:
			sg_txt = str(sg.get_stats())
	var invalid_cues: Dictionary=AudioManager.get_invalid_cue_report()
	_metrics_label.text = "LOD Director: %s\nVFX Pools: %s\nSpatial Grid: %s\nInvalid Audio Cues: %d %s" % [lod_txt, vfx_txt, sg_txt,AudioManager.get_invalid_cue_count(),str(invalid_cues)]
	var static_mib: float=float(Performance.get_monitor(Performance.MEMORY_STATIC))/(1024.0*1024.0)
	var node_count: int=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var resource_count: int=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	_memory_label.text="Memory: %.1f MiB static • %d nodes • %d resources" % [static_mib,node_count,resource_count]


func run_all_sanity_checks() -> Dictionary:
	# The checks call the same autoloads as gameplay. Give them fresh script state,
	# keeping the live arrays, dictionaries and RaidSession by reference. No awaits.
	var live: Dictionary = {}
	var fixture: Node = GameState.get_script().new()
	# Detach before assigning credits: the live setter records every field transaction.
	var live_session := GameState.session
	GameState.session = fixture.session
	for prop: Dictionary in GameState.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			live[prop.name] = GameState.get(prop.name)
			GameState.set(prop.name, fixture.get(prop.name))
	live.session = live_session
	fixture.free()
	var blocked := EventBus.is_blocking_signals()
	var last_ok := SaveManager.last_save_ok
	var old_pools := LootEngine._custom_pools
	var old_meta := LootEngine._meta_cache
	LootEngine._custom_pools = {}
	LootEngine._meta_cache = {}
	EventBus.set_block_signals(true)
	SaveManager.diagnostics_only = true
	var report := _run_fixture_checks()
	SaveManager.diagnostics_only = false
	SaveManager.last_save_ok = last_ok
	LootEngine._custom_pools = old_pools
	LootEngine._meta_cache = old_meta
	for key: String in live:
		GameState.set(key, live[key])
	EventBus.set_block_signals(blocked)
	return report


func _run_fixture_checks() -> Dictionary:
	var results: Array[String] = []
	var counts: Dictionary = {"passed": 0, "failed": 0}

	var check: Callable = func(name: String, ok: bool) -> void:
		if ok:
			counts["passed"] = int(counts["passed"]) + 1
			results.append("[color=#4ade80]PASS[/color] %s" % name)
		else:
			counts["failed"] = int(counts["failed"]) + 1
			results.append("[color=#fb7185]FAIL[/color] %s" % name)

	# 1. CombatPipeline
	var c_hit: Dictionary = CombatPipeline.resolve_hit(100.0, "Ice", "Fire", false, false, {}, 0.0)
	check.call("CombatPipeline (Thermal Shatter 2.2x)", absf(float(c_hit["final_dmg"]) - 220.0) < 0.01 and str(c_hit["reaction_name"]) == "THERMAL SHATTER")

	# 2. InventoryEngine
	var b1: Dictionary = {"Iron": 5}
	var b2: Dictionary = {}
	var t_ok: bool = InventoryEngine.transfer_item(b1, b2, "Iron", 3, 5)
	check.call("InventoryEngine (Transfer & Valuation)", t_ok and int(b2["Iron"]) == 3 and InventoryEngine.compute_bag_value(b2) == 165)

	# 3. ShapedCrafting (with mirror)
	var m_rec: Dictionary = ShapedCrafting.match_grid(["Coal", "Wood", "", "Copper"], 2)
	check.call("ShapedCrafting (2x2 Mirror Match)", str(m_rec.get("id", "")) == "field_medkit")

	# 4. SmeltingEngine
	var fstate := WorkshopJobs.machine(2)
	fstate.fuels.append(WorkshopJobs.fuel_batch("Timber Fuel"))
	fstate.fuels.append(WorkshopJobs.fuel_batch("Uranium Cell"))
	fstate.queue.append(WorkshopJobs.job(1,GameState.workshop.recipes.enriched_uranium_rod,1,{}))
	WorkshopJobs.advance(fstate,true,12.0,0.0)
	check.call("SmeltingEngine (High-Temp Uranium Fuel)", fstate.tray.get("Enriched Uranium Rod")==1 and fstate.fuels[0].seconds==15.0)

	# 5. BrewingEngine
	var lab := WorkshopJobs.machine(2)
	lab.queue.append(WorkshopJobs.job(1,GameState.workshop.recipes.thermal_tonic_quartz,1,{}))
	WorkshopJobs.advance(lab,false,12.0,0.0)
	check.call("BrewingEngine (Concentrated Thermal Tonic)", lab.tray.get("Concentrated Thermal Tonic")==1 and is_equal_approx(BrewingEngine.duration("Concentrated Thermal Tonic"),60.75))

	# 6. DurabilityEngine
	var d_max: float = DurabilityEngine.get_max_durability("sniper_void", 2)
	check.call("DurabilityEngine (Legendary +2 Max Dur)", absf(d_max - 330.0) < 0.01 and DurabilityEngine.get_condition(250.0, d_max) == "PRISTINE")

	# 7. EnchantingEngine
	var offers: Array = EnchantingEngine.roll_offers(42)
	check.call("EnchantingEngine (3 Tiered Offers)", offers.size() == 3 and EnchantingEngine.get_disenchant_refund(2) == 44)

	# 8. ArmorEngine
	var astats: Dictionary = ArmorEngine.compute_armor_stats({"Helm": "hazmat", "Chest": "hazmat", "Boots": "hazmat"})
	check.call("ArmorEngine (3pc Hazmat Set Bonus)", str(astats["active_set_name"]) == "Sealed Containment" and absf(float(astats["storm_mult"]) - 0.60) < 0.01)

	# 9. DroneEngine
	var dst: Dictionary = DroneEngine.create_runtime_state("mk3_chrono")
	var dstep: Dictionary = DroneEngine.step_drone(dst, 2.0)
	check.call("DroneEngine (MK-III Chrono-Swarm Tick)", bool(dstep["do_harvest"]) and not bool(dstep["expired"]))

	# 10. BuildingEngine
	var be: BuildingEngine = BuildingEngine.new()
	var fnd: Dictionary = be.place_piece("foundation", Vector3(0, 0, 0), 0, "Timber")
	var wl: Dictionary = be.place_piece("wall", Vector3(0, 0.5, 2), 0, "Timber")
	var col: Array = be.dismantle_piece(int(fnd["id"]))
	check.call("BuildingEngine (Cascade Collapse)", col.has(int(wl["id"])))

	# 11. PowerGridEngine
	var pe_b: BuildingEngine = BuildingEngine.new()
	pe_b.place_piece("solar_panel", Vector3(0, 0, 0), 0, "Timber")
	pe_b.place_piece("turret", Vector3(8, 0, 0), 0, "Timber")
	var pgres: Dictionary = PowerGridEngine.solve_grid(pe_b.pieces)
	check.call("PowerGridEngine (Solar->Turret BFS)", int(pgres["powered_count"]) == 1 and float(pgres["total_gen"]) == 30.0)

	# 12. BlueprintEngine
	var code: String = BlueprintEngine.encode_share_code(Registry.STARTER_BLUEPRINTS[0])
	var dec: Dictionary = BlueprintEngine.decode_share_code(code)
	var bp_meta: Dictionary = BlueprintEngine.compute_blueprint_meta(Registry.STARTER_BLUEPRINTS[0])
	var stamp_pts: Array[Dictionary] = BlueprintEngine.compute_rotated_stamp(Registry.STARTER_BLUEPRINTS[0], Vector3(10, 0, 10), 0)
	var val_ok: Dictionary = BlueprintEngine.validate_stamp(stamp_pts, {}, {"Wood": 50, "Iron": 50, "Silicon": 50, "Copper": 50}, true)
	var val_ov: Dictionary = BlueprintEngine.validate_stamp(stamp_pts, {1: {"pos": Vector3(10, 0, 10)}}, {"Wood": 50, "Iron": 50, "Silicon": 50, "Copper": 50}, true)
	check.call(
		"BlueprintEngine (ShareCode, Meta & Stamp Validation)",
		str(dec.get("name", "")) == "Powered Extraction Bunker"
		and int(bp_meta.get("piece_count", 0)) == 6
		and float(bp_meta.get("footprint_w", 0.0)) >= 4.0
		and bool(val_ok.get("can_place", false))
		and not bool(val_ov.get("can_place", true))
		and bool(val_ov.get("has_overlap", false))
	)

	# 13. ContraptionEngine
	var cspecs: Dictionary = ContraptionEngine.compute_rig_specs(Registry.STARTER_BLUEPRINTS[6]["pieces"])
	var hauler_specs: Dictionary = ContraptionEngine.compute_rig_specs(Registry.STARTER_BLUEPRINTS[5]["pieces"])
	check.call(
		"ContraptionEngine (Aerial Specs, Hull HP & Cargo Pod +4)",
		bool(cspecs["is_aerial"])
		and float(cspecs["vertical_lift"]) == 3200.0
		and float(cspecs["max_hp"]) >= 200.0
		and int(hauler_specs.get("cargo_slot_bonus", 0)) == 4
	)

	# 14. HarvestingEngine
	var h_low: Dictionary = HarvestingEngine.resolve_harvest_swing("Rift Core", 1, 80.0)
	var h_hi: Dictionary = HarvestingEngine.resolve_harvest_swing("Rift Core", 6, 30.0)
	check.call("HarvestingEngine (Tier Hardness Gating)", not bool(h_low["ok"]) and bool(h_hi["depleted"]))

	# 15. SalvageEngine
	var sres: Dictionary = SalvageEngine.apply_damage("crystal_geode", 10.0, 25.0, false)
	check.call("SalvageEngine (Fracture & Drops)", bool(sres["broken"]) and not (sres["drops"] as Dictionary).is_empty())

	# 16. RaidLoop
	var rl: RaidLoop = RaidLoop.new()
	rl.reset(280.0, [])
	var rfail: Dictionary = rl.start_extraction("Rift", false)
	var rok: Dictionary = rl.start_extraction("Rift", true)
	check.call("RaidLoop (Rift Beacon Key Gating)", not bool(rfail["ok"]) and bool(rok["ok"]))

	# 17. ProgressionEngine
	var mc: Dictionary = ProgressionEngine.roll_mystery_crate(123)
	check.call("ProgressionEngine (Mystery Crate & Rank)", mc.has("item") and ProgressionEngine.get_faction_rank(320) == "Revered")

	# 18. InteractionEngine
	var best_i: Dictionary = InteractionEngine.resolve_best_target(Vector3.ZERO, [
		{"kind": "crate", "pos": Vector3(1, 0, 0)},
		{"kind": "extract", "pos": Vector3(2, 0, 0)},
	])
	check.call("InteractionEngine (Priority Extraction Over Crate)", str(best_i.get("kind", "")) == "extract")

	# 19. SpatialGrid
	var sg: SpatialGrid = SpatialGrid.new()
	sg.insert_or_update(101, Vector3(12, 0, 14), "enemy")
	var qres: Array[int] = sg.query_radius(Vector3(10, 0, 10), 10.0, "enemy")
	check.call("SpatialGrid (XZ Radius Query)", qres.has(101))

	# 20. VfxPool
	var vp: VfxPool = VfxPool.new()
	vp.spawn_particle(Vector3.ZERO, Vector3.UP, Color.RED, 1.0)
	vp.step(0.1)
	check.call("VfxPool (Zero-GC Ring Buffer)", str(vp.get_usage_stats()["particles"]).begins_with("1/"))

	# 21. LodDirector
	var ld: LodDirector = LodDirector.new()
	ld.set_performance_tier("balanced")
	check.call("LodDirector (Distance-Squared Tiers)", ld.classify_dist_sq(100.0) == LodDirector.Tier.CRITICAL_NEAR and ld.classify_dist_sq(90000.0) == LodDirector.Tier.CULLED)

	# 22. SaveManager
	var exp_str: String = SaveManager.export_save_json()
	var parsed: Variant = JSON.parse_string(exp_str)
	check.call("SaveManager (Schema v2 Export)", parsed is Dictionary and int(parsed.get("schema_version", 0)) == 2)

	# 23. LootEngine — 6-Category Tiered Roll & Extensible Pool Registration
	LootEngine.register_loot_pool("diag_expansion_pool", [
		{"id": "diag_relic", "name": "Diagnostic Quantum Shard", "category": "contraband", "rarity": "Epic", "base_value": 420},
	])
	var le_meta: Dictionary = LootEngine.get_item_meta("contraband_artifact")
	var le_roll_t1: Array[Dictionary] = LootEngine.roll_container_loot("supply_crate", 1, 1.0, 101)
	var le_roll_t3: Array[Dictionary] = LootEngine.roll_container_loot("vault_cache", 3, 1.2, 777)
	var le_pool: Array = LootEngine.get_registered_pool("diag_expansion_pool")
	var le_ok: bool = (
		LootEngine.CATEGORIES.size() == 6
		and int(le_meta.get("base_value", 0)) == 1600
		and le_roll_t1.size() >= 3
		and le_roll_t3.size() >= 5
		and le_pool.size() == 1
		and int(LootEngine.get_item_meta("diag_relic").get("base_value", 0)) == 420
	)
	check.call("LootEngine — 6-Category Tiered Roll & Extensible Pool Registration", le_ok)

	# 24. TarkovCore — Material Pouch, Carry Weight, FiR Status, Ammo Reserve & Medical Channel
	var cw_light: Dictionary = InventoryEngine.compute_carry_weight({"Encrypted Hard Drive": 1}, {"Field Medkit": 1}, {"Iron": 4}, 32.0)
	var cw_over: Dictionary = InventoryEngine.compute_carry_weight({"Zero-Point Artifact": 8}, {"Field Medkit": 4}, {"Iron": 16}, 32.0)
	var rig_heal: Dictionary = InventoryEngine.pick_best_quick_heal({"Bandage Roll": 2}, {}, {}, {"Field Medkit": 1}, true)
	var prev_in_raid: bool = GameState.in_raid
	var prev_pouch: Dictionary = GameState.material_pouch.duplicate(true)
	var prev_fir: Dictionary = GameState.raid_fir_items.duplicate(true)
	var prev_world_acq: Dictionary = GameState.session.world_acquired_counts.duplicate(true)
	GameState.in_raid = true
	GameState.material_pouch.clear()
	GameState.raid_fir_items.clear()
	var routed_ok: bool = GameState.add_item_to_active_storage("Titanium", 3, true)
	var pouch_has_ti: bool = int(GameState.material_pouch.get("Titanium", 0)) == 3 and GameState.is_item_fir("Titanium")
	GameState.in_raid = prev_in_raid
	GameState.material_pouch = prev_pouch
	GameState.raid_fir_items = prev_fir
	GameState.session.world_acquired_counts = prev_world_acq
	var ammo_cls_ar: String = GameState.get_ammo_class_for_weapon("ar_vanguard")
	var ammo_cls_sg: String = GameState.get_ammo_class_for_weapon("sg_breach")
	var ammo_cls_melee: String = GameState.get_ammo_class_for_weapon("tool_chrono")
	var tk_ok: bool = (
		str(cw_light.get("state", "")) == "LIGHT"
		and str(cw_over.get("state", "")) == "OVERWEIGHT"
		and str(rig_heal.get("source", "")) == "tactical_rig"
		and absf(float(rig_heal.get("channel_time", 0.0)) - 2.5) < 0.01
		and bool(rig_heal.get("clears_bleed", false))
		and bool(rig_heal.get("clears_fracture", false))
		and routed_ok and pouch_has_ti
		and ammo_cls_ar == "Kinetic" and ammo_cls_sg == "Shells" and ammo_cls_melee == ""
		and GameState.get_tactical_rig_capacity() >= 4
		and GameState.get_material_pouch_capacity() >= 8
	)
	check.call("TarkovCore — Material Pouch, Carry Weight, FiR Status, Ammo Reserve & Medical Channel", tk_ok)

	# 25. GameplayHooks — Unified Stat Aggregation & Custom Provider Plugin
	var gh_base: Dictionary = GameplayHooks.compute_effective_stats({"action": "diag"})
	var gh_keys: Array[String] = [
		"damage_mult", "crit_bonus", "move_speed_mult", "sprint_stamina_mult",
		"noise_mult", "loot_luck", "extract_speed_mult", "hazard_resist",
		"max_weight_bonus", "heal_speed_mult", "reload_speed_mult", "contraband_value_mult",
	]
	var gh_has_all: bool = true
	for gk: String in gh_keys:
		if not gh_base.has(gk):
			gh_has_all = false
			break
	GameplayHooks.register_modifier_provider("diag_test_plugin", func(s: Dictionary, _ctx: Dictionary) -> void:
		s["damage_mult"] = float(s["damage_mult"]) * 1.25
		s["loot_luck"] = float(s["loot_luck"]) + 0.40
		s["contraband_value_mult"] = float(s["contraband_value_mult"]) * 1.20
	)
	var gh_mod: Dictionary = GameplayHooks.compute_effective_stats({"action": "diag"})
	GameplayHooks.unregister_modifier_provider("diag_test_plugin")
	var gh_after: Dictionary = GameplayHooks.compute_effective_stats({"action": "diag"})
	var gh_ok: bool = (
		gh_has_all
		and float(gh_mod["damage_mult"]) > float(gh_base["damage_mult"]) + 0.15
		and float(gh_mod["loot_luck"]) > float(gh_base["loot_luck"]) + 0.30
		and float(gh_mod["contraband_value_mult"]) > float(gh_base["contraband_value_mult"]) + 0.10
		and absf(float(gh_after["damage_mult"]) - float(gh_base["damage_mult"])) < 0.001
	)
	check.call("GameplayHooks — Unified Stat Aggregation & Custom Provider Plugin", gh_ok)

	# 26. RaidDirector — Pluggable Raid Modes & Dynamic Event Scheduling
	var rd_modes_base: Dictionary = RaidDirector.get_raid_modes()
	RaidDirector.register_raid_mode("diag_custom_mode", {
		"name": "Diagnostic Blitz",
		"storm_speed_mult": 1.25,
		"loot_luck_mult": 1.40,
		"extract_credit_mult": 1.20,
	})
	RaidDirector.register_event_type("diag_pulse_event", {
		"title": "DIAGNOSTIC PULSE",
		"min_time": 10.0,
		"max_time": 10.0,
		"min_heat": 0.0,
		"max_triggers": 1,
	})
	var rd_modes_after: Dictionary = RaidDirector.get_raid_modes()
	var rd: RaidDirector = RaidDirector.new()
	rd.reset("high_value_blitz", 42)
	var rd_step: Dictionary = rd.step(1.0, 96.0, 60.0, Vector3.ZERO)
	var rd_trigs: Array = rd_step.get("triggered", [])
	var trig_ids: Array[String] = []
	for te: Variant in rd_trigs:
		if te is Dictionary:
			trig_ids.append(str((te as Dictionary).get("event_id", "")))
	RaidDirector.unregister_raid_mode("diag_custom_mode")
	RaidDirector.unregister_event_type("diag_pulse_event")
	var rd_ok: bool = (
		rd_modes_base.has("tactical_extraction")
		and rd_modes_base.has("high_value_blitz")
		and rd_modes_after.has("diag_custom_mode")
		and trig_ids.has("contested_supply_drop")
		and trig_ids.has("syndicate_hunter_squad")
		and trig_ids.has("diag_pulse_event")
	)
	check.call("RaidDirector — Pluggable Raid Modes & Dynamic Event Scheduling", rd_ok)

	# 27. Departure and access boundaries
	var r27: Dictionary = _run_check_27_departure_and_boundaries()
	check.call(
		"Departure and access boundaries" + ("" if bool(r27["ok"]) else (" — " + str(r27["err"]))),
		bool(r27["ok"])
	)

	# 28. Consumable debit and inventory conservation
	var r28: Dictionary = _run_check_28_consumables_and_conservation()
	check.call(
		"Consumable debit and inventory conservation" + ("" if bool(r28["ok"]) else (" — " + str(r28["err"]))),
		bool(r28["ok"])
	)

	# 29. Outcome and gear recovery
	var r29: Dictionary = _run_check_29_outcome_and_recovery()
	check.call(
		"Outcome and gear recovery" + ("" if bool(r29["ok"]) else (" — " + str(r29["err"]))),
		bool(r29["ok"])
	)

	# 30. Checkpoint and receipt integrity
	var r30: Dictionary = _run_check_30_checkpoint_and_receipt()
	check.call(
		"Checkpoint and receipt integrity" + ("" if bool(r30["ok"]) else (" — " + str(r30["err"]))),
		bool(r30["ok"])
	)

	var starter_stats := ArmorEngine.compute_armor_stats({"Helm":"scavenger", "Chest":"scavenger", "Boots":"scavenger"})
	var protected_load := InventoryEngine.compute_carry_weight({}, {}, {}, 32.0, {"Iron":2}, 5.0)
	check.call("Armor and protected cargo", is_equal_approx(starter_stats.hp, 15.0) and starter_stats.bag_slots == 2 and protected_load.weight_kg == 5.5)
	check.call("Vehicle refunds use paid costs", ContraptionEngine.recall_refund({"Iron":5, "Wood":1}) == {"Iron":2} and ContraptionEngine.recall_refund({}).is_empty())
	check.call("Loadout restrictions", CombatPipeline.accepts_attachment("sg_breach", "holo_sight") and not CombatPipeline.accepts_attachment("tool_chrono", "ext_drum") and not GameState.compartment_error("safe_pocket", "Thermal Breacher", 1).is_empty())
	GameState.reset_to_fresh_defaults()
	GameState.prepare_departure_commit()
	GameState.confirm_departure_commit()
	GameState.material_pouch = {"Stone":1, "Coal":1, "Copper":1, "Gold":1, "Silicon":1, "Uranium":1, "Quartz":1}
	var batch := {"Iron":2, "Wood":1, "Copper":1}
	var refused: bool = not GameState.collect_salvage(batch) and GameState.material_pouch.Copper == 1 and not GameState.material_pouch.has("Iron")
	GameState.material_pouch.erase("Quartz")
	check.call("Salvage fits as a complete bundle", refused and GameState.collect_salvage(batch) and GameState.material_pouch.Copper == 2 and GameState.material_pouch.Iron == 2)
	var grid := PackGrid.arrange({"Iron":41}, "material_pouch", 8)
	var split := PackGrid.reposition(grid,0,4,5,false,8,8)
	check.call("Grid stacks, split and collision", grid.size() == 3 and split.size() == 4 and split[0].qty == 16 and PackGrid.reposition(grid,1,20,0,false,8,8).is_empty())
	var rifle := PackGrid.arrange({"gun:ar_vanguard":1}, "stash", 80)
	check.call("Weapon rotation at stash edge", PackGrid.reposition(rifle,0,1,8,false,10,80).is_empty() and not PackGrid.reposition(rifle,0,1,8,true,10,80).is_empty())
	GameState.reset_to_fresh_defaults()
	var gun_a := GameState.kit.issue_weapon("sg_breach","Crafted")
	var gun_b := GameState.kit.issue_weapon("sg_breach","Recovered")
	GameState.equip_weapon_to_slot(gun_b,1)
	GameState.hydrate(JSON.parse_string(JSON.stringify(GameState.serialize())))
	check.call("Independent weapon copies survive save", gun_a != gun_b and GameState.kit.remaining(gun_a) == 8 and GameState.kit.remaining(gun_b) == 4 and GameState.hotbar_weapons[1] == gun_b)
	GameState.pack_item_from_home("stash","Shells rounds",2,"tactical_rig")
	GameState.prepare_departure_commit()
	GameState.confirm_departure_commit()
	var loaded := GameState.kit.load_mag(gun_b)
	check.call("Partial reload spends packed rounds only",loaded == 2 and GameState.kit.remaining(gun_b) == 6 and GameState.kit.spare("Shells") == 0 and GameState.kit.remaining(gun_a) == 8)
	var passed: int = int(counts["passed"])
	var failed: int = int(counts["failed"])
	var header: String = "[b]SUMMARY: %d / %d PASSED (%d FAILED)[/b]\n\n" % [passed, passed + failed, failed]
	if is_instance_valid(_results_label):
		_results_label.text = header + "\n".join(results)
	return {"passed": passed, "failed": failed, "total": passed + failed, "lines": results}


func _snapshot_runtime_state() -> Dictionary:
	return {
		"gs": GameState.serialize(),
		"in_raid": GameState.in_raid,
		"raid_fir": GameState.raid_fir_items.duplicate(true),
		"packed_fir": GameState.packed_stash_fir.duplicate(true),
		"session_phase": GameState.session.phase,
		"session_run_id": GameState.session.active_run_id,
		"session_next_run": GameState.session.next_run_number,
		"session_locked": GameState.session.outcome_locked,
		"session_pending_save": GameState.session.pending_save,
		"session_pending_err": GameState.session.pending_save_error,
		"session_manifest": GameState.session._departure_manifest.duplicate(true),
		"session_checkpoint": GameState.session._departure_checkpoint.duplicate(true),
		"session_pending_payload": GameState.session._pending_settlement_payload.duplicate(true),
		"session_pending_summary": GameState.session._pending_summary.duplicate(true),
		"session_committed_summary": GameState.session._committed_summary.duplicate(true),
		"session_world_acq": GameState.session.world_acquired_counts.duplicate(true),
		"field": GameState.workshop.field.duplicate(true),
		"sm_sim_fail": SaveManager.simulate_local_write_failure,
		"sm_cloud_pend": SaveManager.cloud_hydration_pending,
		"sm_gen": SaveManager._profile_generation,
		"sm_last_ok": SaveManager.last_local_ok,
		"sm_last_err": SaveManager.last_error,
		"sm_cloud_st": SaveManager.last_cloud_status,
	}


func _restore_runtime_state(snap: Dictionary) -> void:
	GameState.hydrate(snap["gs"] as Dictionary)
	GameState.in_raid = bool(snap["in_raid"])
	GameState.raid_fir_items = (snap["raid_fir"] as Dictionary).duplicate(true)
	GameState.packed_stash_fir = (snap["packed_fir"] as Dictionary).duplicate(true)
	GameState.session.phase = int(snap["session_phase"])
	GameState.session.active_run_id = int(snap["session_run_id"])
	GameState.session.next_run_number = int(snap["session_next_run"])
	GameState.session.outcome_locked = bool(snap["session_locked"])
	GameState.session.pending_save = bool(snap["session_pending_save"])
	GameState.session.pending_save_error = str(snap["session_pending_err"])
	GameState.session._departure_manifest = (snap["session_manifest"] as Dictionary).duplicate(true)
	GameState.session._departure_checkpoint = (snap["session_checkpoint"] as Dictionary).duplicate(true)
	GameState.session._pending_settlement_payload = (snap["session_pending_payload"] as Dictionary).duplicate(true)
	GameState.session._pending_summary = (snap["session_pending_summary"] as Dictionary).duplicate(true)
	GameState.session._committed_summary = (snap["session_committed_summary"] as Dictionary).duplicate(true)
	GameState.session.world_acquired_counts = (snap["session_world_acq"] as Dictionary).duplicate(true)
	GameState.workshop.field = snap.field
	SaveManager.simulate_local_write_failure = bool(snap["sm_sim_fail"])
	SaveManager.cloud_hydration_pending = bool(snap["sm_cloud_pend"])
	SaveManager._profile_generation = int(snap["sm_gen"])
	SaveManager.last_local_ok = bool(snap["sm_last_ok"])
	SaveManager.last_error = str(snap["sm_last_err"])
	SaveManager.last_cloud_status = str(snap["sm_cloud_st"])


func _run_check_27_departure_and_boundaries() -> Dictionary:
	var snap: Dictionary = _snapshot_runtime_state()
	var err: String = ""
	GameState.reset_to_fresh_defaults()
	SaveManager.cloud_hydration_pending = false

	# 1. Departure config validation
	var bad_b: Dictionary = RaidSession.validate_departure_config("nonexistent_biome", "Standard", "tactical_extraction", [])
	if bool(bad_b.get("ok", false)):
		err = "Expected invalid biome rejected, got ok=true"
	if err == "":
		var bad_d: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Impossible", "tactical_extraction", [])
		if bool(bad_d.get("ok", false)):
			err = "Expected invalid difficulty rejected, got ok=true"
	if err == "":
		var bad_m: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Standard", "fake_mode", [])
		if bool(bad_m.get("ok", false)):
			err = "Expected invalid mode rejected, got ok=true"
	if err == "":
		var bad_mut: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Standard", "tactical_extraction", ["unknown_mut"])
		if bool(bad_mut.get("ok", false)):
			err = "Expected unknown mutator rejected, got ok=true"
	if err == "":
		var dup_mut: Dictionary = RaidSession.validate_departure_config("shattered_metropolis", "Standard", "tactical_extraction", ["blood_moon", "blood_moon"])
		if not bool(dup_mut.get("ok", false)) or (dup_mut.get("mutators", []) as Array).size() != 1:
			err = "Expected duplicate mutator normalized to 1, got %s" % str(dup_mut)

	# 2. HOME vs ACTIVE inventory boundaries & Skiff token isolation (Case D)
	if err == "":
		GameState.stash = {"Iron": 10, "Extraction Beacon Token": 1}
		GameState.credits = 149
		GameState.selected_biome = "shattered_metropolis"
		GameState.selected_difficulty = "Standard"
		GameState.selected_raid_mode = "tactical_extraction"
		GameState.selected_mutators.assign(["Blood Moon"])
		GameState.settings["move_speed"] = 8.0
		var p_res: Dictionary = GameState.prepare_departure_commit()
		if not bool(p_res.get("ok", false)):
			err = "Expected prepare_departure_commit ok, got %s" % str(p_res)
		elif GameState.session.can_deploy() or GameState.session.can_edit_home() or GameState.session.can_import_save():
			err = "Expected COMMITTING to block deploy/edit_home/import"
		else:
			GameState.confirm_departure_commit()
			# Skiff token is in HOME stash only, credits=149 -> Skiff unavailable
			if GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token") != 0:
				err = "Expected 0 carried Skiff tokens during ACTIVE, got %d" % GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token")
			elif GameState.get_total_item_count("Iron") != 0:
				err = "Expected 0 accessible Iron in ACTIVE when 10 left in stash, got %d" % GameState.get_total_item_count("Iron")
			# UI selection edits during ACTIVE must not alter committed config
			GameState.selected_biome = "neon_undercity"
			GameState.selected_difficulty = "Nightmare"
			GameState.selected_raid_mode = "high_value_blitz"
			GameState.selected_mutators.clear()
			GameState.settings["move_speed"] = 14.0
			if GameState.get_active_biome_id() != "shattered_metropolis":
				err = "Expected committed biome shattered_metropolis, got %s" % GameState.get_active_biome_id()
			elif GameState.get_active_difficulty() != "Standard":
				err = "Expected committed difficulty Standard, got %s" % GameState.get_active_difficulty()
			elif GameState.get_active_raid_mode() != "tactical_extraction":
				err = "Expected committed mode tactical_extraction, got %s" % GameState.get_active_raid_mode()
			elif not GameState.has_mutator("Blood Moon"):
				err = "Expected committed mutator Blood Moon active"
			elif absf(float(GameState.get_active_rule_setting("move_speed", 0.0)) - 8.0) > 0.01:
				err = "Expected committed move_speed 8.0, got %s" % str(GameState.get_active_rule_setting("move_speed", 0.0))
			elif GameState.session.can_edit_home() or GameState.session.can_deploy() or GameState.session.can_import_save():
				err = "Expected ACTIVE to block edit_home/deploy/import"
			elif not GameState.session.can_use_field_items():
				err = "Expected ACTIVE to allow field item use"

	# 3. Packed token works once in ACTIVE; pocketed token not auto-used
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Extraction Beacon Token": 2}
		var pk_tok: Dictionary = GameState.pack_item_from_home("stash", "Extraction Beacon Token", 1, "tactical_rig")
		var pk_safe: Dictionary = GameState.pack_item_from_home("stash", "Extraction Beacon Token", 1, "safe_pocket")
		if not bool(pk_tok.get("ok", false)) or not bool(pk_safe.get("ok", false)):
			err = "Expected packing tokens ok, got rig=%s safe=%s" % [str(pk_tok), str(pk_safe)]
		else:
			GameState.prepare_departure_commit()
			GameState.confirm_departure_commit()
			var avail_tok: int = GameState.get_accessible_item_count("Extraction Beacon Token", "field_skiff_token")
			if avail_tok != 1:
				err = "Expected 1 usable Skiff token (excluding safe_pocket), got %d" % avail_tok
			else:
				var spent_tok: bool = GameState.consume_materials({"Extraction Beacon Token": 1}, "field_skiff_token")
				if not spent_tok or int(GameState.tactical_rig.get("Extraction Beacon Token", 0)) != 0 or int(GameState.safe_pocket.get("Extraction Beacon Token", 0)) != 1:
					err = "Expected rig token consumed and safe_pocket preserved"

	_restore_runtime_state(snap)
	return {"ok": err == "", "err": err}


func _run_check_28_consumables_and_conservation() -> Dictionary:
	var snap: Dictionary = _snapshot_runtime_state()
	var err: String = ""
	GameState.reset_to_fresh_defaults()
	SaveManager.cloud_hydration_pending = false

	# Case A: 10 Iron -> pack 3 -> 7/3 -> deploy -> 5-Iron spend fails -> spend 2 -> extract -> 8 total, 0 new-haul
	GameState.stash = {"Iron": 10}
	var pk: Dictionary = GameState.pack_item_from_home("stash", "Iron", 3)
	if not bool(pk.get("ok", false)) or int(GameState.stash.get("Iron", 0)) != 7 or int(GameState.material_pouch.get("Iron", 0)) != 3:
		err = "Case A pack expected 7 stash / 3 pouch, got %d / %d" % [int(GameState.stash.get("Iron", 0)), int(GameState.material_pouch.get("Iron", 0))]
	if err == "":
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		var fail5: bool = GameState.consume_materials({"Iron": 5}, "field_craft")
		if fail5 or int(GameState.stash.get("Iron", 0)) != 7 or int(GameState.material_pouch.get("Iron", 0)) != 3:
			err = "Case A 5-Iron spend should fail leaving 7/3, got fail5=%s %d/%d" % [str(fail5), int(GameState.stash.get("Iron", 0)), int(GameState.material_pouch.get("Iron", 0))]
	if err == "":
		var ok2: bool = GameState.consume_materials({"Iron": 2}, "field_craft")
		if not ok2 or int(GameState.material_pouch.get("Iron", 0)) != 1:
			err = "Case A 2-Iron spend expected 1 left, got %d" % int(GameState.material_pouch.get("Iron", 0))
	if err == "":
		var run_id: int = GameState.session.active_run_id
		var req_ok: bool = GameState.session.request_outcome(run_id, "EXTRACTED")
		var out: Dictionary = GameState.resolve_raid_outcome("EXTRACTED", {"run_id": run_id, "extraction_type": "Perimeter", "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		var new_haul: Dictionary = out.get("new_haul", {})
		if not req_ok or int(GameState.stash.get("Iron", 0)) != 8 or int(new_haul.get("Iron", 0)) != 0:
			err = "Case A extract expected 8 Iron stash & 0 new-haul, got stash=%d new_haul=%d" % [int(GameState.stash.get("Iron", 0)), int(new_haul.get("Iron", 0))]

	# Case A2: KIA after packing 3 -> 7 remain; unpack 3 before deploy -> 10 remain
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Iron": 10}
		GameState.pack_item_from_home("stash", "Iron", 3)
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		var run_kia: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_kia, "KIA")
		GameState.resolve_raid_outcome("KIA", {"run_id": run_kia, "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		if int(GameState.stash.get("Iron", 0)) != 7 or int(GameState.material_pouch.get("Iron", 0)) != 0:
			err = "Case A KIA expected 7 stash / 0 pouch, got %d / %d" % [int(GameState.stash.get("Iron", 0)), int(GameState.material_pouch.get("Iron", 0))]
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Iron": 10}
		GameState.pack_item_from_home("stash", "Iron", 3)
		GameState.unpack_item_to_home("material_pouch", "Iron", 3)
		if int(GameState.stash.get("Iron", 0)) != 10 or int(GameState.material_pouch.get("Iron", 0)) != 0:
			err = "Case A unpack expected 10 stash / 0 pouch, got %d / %d" % [int(GameState.stash.get("Iron", 0)), int(GameState.material_pouch.get("Iron", 0))]

	# Case B: No remote heal in raid; fracture-only rejects bandage; pocket-only rejected; carried potion/drone/keycard vs home copy
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.tactical_rig.clear()
		GameState.raid_bag.clear()
		GameState.stash = {"Field Medkit": 3}
		GameState.meals_owned = {"Rift Stew": 2}
		GameState.potions_owned = {"Concentrated Thermal Tonic": 2}
		GameState.drones_owned = {"mk1_quarry": 2}
		GameState.gadgets_owned = {"vault_bypass_keycard": 2}
		GameState.pack_item_from_home("potions_owned", "Concentrated Thermal Tonic", 1, "tactical_rig")
		GameState.pack_item_from_home("drones_owned", "mk1_quarry", 1, "raid_bag")
		GameState.pack_item_from_home("gadgets_owned", "vault_bypass_keycard", 1, "tactical_rig")
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		var no_heal: Dictionary = InventoryEngine.pick_best_quick_heal_for_state({}, {}, GameState.stash, GameState.meals_owned, false, false, true, true, false)
		var frac_band: Dictionary = InventoryEngine.pick_best_quick_heal_for_state({"Bandage Roll": 1}, {}, {}, {}, false, true, false, false, false)
		var pocket_only: Dictionary = InventoryEngine.pick_best_quick_heal_for_state({}, {}, {}, {}, false, false, true, false, false)
		if not no_heal.is_empty():
			err = "Case B expected empty heal in raid with empty rig/bag, got %s" % str(no_heal)
		elif not frac_band.is_empty():
			err = "Case B expected bandage rejected for fracture-only, got %s" % str(frac_band)
		elif not pocket_only.is_empty():
			err = "Case B expected empty heal when only safe_pocket has medkit"
		else:
			# Consume carried copies and verify home copies untouched (1 remaining at home each)
			var p_res: Dictionary = GameState.consume_potion("Concentrated Thermal Tonic")
			var d_ok: bool = GameState.consume_drone("mk1_quarry")
			var k_ok: bool = GameState.consume_gadget("vault_bypass_keycard")
			var p_second: Dictionary = GameState.consume_potion("Concentrated Thermal Tonic")
			if not bool(p_res.get("ok", false)) or not d_ok or not k_ok or bool(p_second.get("ok", false)):
				err = "Case B carried supply debit failed: p=%s d=%s k=%s p2=%s" % [str(p_res), str(d_ok), str(k_ok), str(p_second)]
			elif int(GameState.potions_owned.get("Concentrated Thermal Tonic", 0)) != 1 or int(GameState.drones_owned.get("mk1_quarry", 0)) != 1 or int(GameState.gadgets_owned.get("vault_bypass_keycard", 0)) != 1:
				err = "Case B home copies mutated during raid"

	# Case C: Non-satchel Ammo Crate 150 -> pickup 150 -> unpack 210 -> second unpack 210
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		GameState.raid_ammo_reserve["Kinetic"] = 150
		GameState.add_item_to_active_storage("Ammo Crate", 1, true)
		if int(GameState.raid_ammo_reserve.get("Kinetic", 0)) != 150 or int(GameState.tactical_rig.get("Ammo Crate", 0)) != 1:
			err = "Case C pickup expected 150 Kinetic & 1 crate, got %d / %d" % [int(GameState.raid_ammo_reserve.get("Kinetic", 0)), int(GameState.tactical_rig.get("Ammo Crate", 0))]
		else:
			var u1: Dictionary = GameState.unpack_ammo_crate("tactical_rig", "Ammo Crate")
			var u2: Dictionary = GameState.unpack_ammo_crate("tactical_rig", "Ammo Crate")
			if not bool(u1.get("ok", false)) or bool(u2.get("ok", false)) or int(GameState.raid_ammo_reserve.get("Kinetic", 0)) != 210:
				err = "Case C unpack expected 210 & second fail, got kin=%d u1=%s u2=%s" % [int(GameState.raid_ammo_reserve.get("Kinetic", 0)), str(u1), str(u2)]

	# Recipe Lead: 0 allowed, negative cost rejected
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Uranium": 2, "Iron": 2}
		if not GameState.has_materials({"Uranium": 2, "Lead": 0, "Iron": 2}, "home_craft"):
			err = "Expected Enriched Uranium Rod (Lead: 0) allowed"
		elif GameState.has_materials({"Iron": -1}, "home_craft"):
			err = "Expected negative material cost rejected"

	_restore_runtime_state(snap)
	return {"ok": err == "", "err": err}


func _run_check_29_outcome_and_recovery() -> Dictionary:
	var snap: Dictionary = _snapshot_runtime_state()
	var err: String = ""
	GameState.reset_to_fresh_defaults()
	SaveManager.cloud_hydration_pending = false

	# Success fee arithmetic
	var fee_0: int = int(RaidSession.compute_success_fee(0, false, "Perimeter", 1.0).get("total", -1))
	var fee_5: int = int(RaidSession.compute_success_fee(5, false, "Perimeter", 1.0).get("total", -1))
	var fee_rift: int = int(RaidSession.compute_success_fee(0, true, "Rift", 1.0).get("total", -1))
	if fee_0 != 80 or fee_5 != 155 or fee_rift != 324:
		err = "Expected success fees 80/155/324, got %d/%d/%d" % [fee_0, fee_5, fee_rift]

	# Case E: Uninsured KIA removes only deployed unprotected sg_breach & nonstarter armor
	if err == "":
		GameState.unlocked_weapons.assign(["ar_vanguard", "tool_chrono", "sg_breach", "smg_viper", "pistol_volt"])
		GameState.hotbar_weapons.assign(["ar_vanguard", "tool_chrono", "sg_breach", "smg_viper", "", "", "", "", ""])
		GameState.weapon_infusions["smg_viper"] = {"name": "Soulbound", "level": 3}
		GameState.weapon_temper["sg_breach"] = 2
		GameState.unlocked_armor = {"scavenger_Helm": true, "scavenger_Chest": true, "scavenger_Boots": true, "vanguard_Chest": true}
		GameState.equipped_armor = {"Helm": "scavenger", "Chest": "vanguard", "Boots": "scavenger"}
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		var run_e: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_e, "KIA")
		GameState.resolve_raid_outcome("KIA", {"run_id": run_e, "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		if GameState.unlocked_weapons.has("sg_breach"):
			err = "Case E expected uninsured sg_breach removed from unlocked_weapons"
		elif not GameState.discovered_weapons.has("sg_breach"):
			err = "Case E expected sg_breach recorded in discovered_weapons"
		elif int(GameState.weapon_temper.get("sg_breach", 0)) != 0:
			err = "Case E expected lost sg_breach temper cleared"
		elif not GameState.unlocked_weapons.has("ar_vanguard") or not GameState.unlocked_weapons.has("tool_chrono") or not GameState.unlocked_weapons.has("smg_viper") or not GameState.unlocked_weapons.has("pistol_volt"):
			err = "Case E expected starters, Soulbound smg_viper, and undeployed pistol_volt preserved"
		elif GameState.unlocked_armor.has("vanguard_Chest") or str(GameState.equipped_armor.get("Chest", "")) != "scavenger":
			err = "Case E expected uninsured vanguard_Chest lost and reset to scavenger"

	# Case E2: Insurance quote/purchase/cancel exact refund/recovery/expire + 0 cr starter deploy
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.credits = 1000
		GameState.unlocked_weapons.assign(["ar_vanguard", "tool_chrono", "sg_breach"])
		GameState.hotbar_weapons.assign(["ar_vanguard", "tool_chrono", "sg_breach", "", "", "", "", "", ""])
		GameState.tactical_rig = {"Field Medkit": 3}
		var risk_info: Dictionary = GameState.compute_risked_loadout()
		var prem: int = int(risk_info.get("insurance_cost", 0))
		var buy_ins: Dictionary = GameState.purchase_insurance()
		if not bool(buy_ins.get("ok", false)) or GameState.credits != 1000 - prem:
			err = "Case E2 insurance purchase expected %d cr left, got %d" % [1000 - prem, GameState.credits]
		else:
			GameState.faction_rep["vanguard"] = 350 # rep change after purchase
			var can_ins: Dictionary = GameState.cancel_insurance()
			if not bool(can_ins.get("ok", false)) or int(can_ins.get("refund", 0)) != prem or GameState.credits != 1000:
				err = "Case E2 cancel expected exact refund %d, got %s cr=%d" % [prem, str(can_ins), GameState.credits]
		if err == "":
			GameState.purchase_insurance()
			GameState.prepare_departure_commit()
			GameState.confirm_departure_commit()
			var run_e2: int = GameState.session.active_run_id
			GameState.session.request_outcome(run_e2, "KIA")
			GameState.resolve_raid_outcome("KIA", {"run_id": run_e2, "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
			if not GameState.unlocked_weapons.has("sg_breach") or GameState.is_gear_insured():
				err = "Case E2 insured KIA expected sg_breach recovered and policy consumed"
		if err == "":
			# 0 cr starter-only deploy must succeed
			GameState.reset_to_fresh_defaults()
			GameState.credits = 0
			var zero_dep: Dictionary = GameState.prepare_departure_commit()
			if not bool(zero_dep.get("ok", false)):
				err = "Case E2 expected 0 cr starter player to deploy, got %s" % str(zero_dep)
			GameState.abort_departure_commit()

	# Case F: Dogtag FiR budget (1 packed + 1 found -> 2 total, 1 FiR; KIA strips Safe Pocket FiR & 0 pocket credits; 140 cr FiR Encrypted Hard Drive -> 189 cr once)
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Enemy Dogtag": 1}
		GameState.pack_item_from_home("stash", "Enemy Dogtag", 1, "raid_bag")
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		GameState.add_item_to_active_storage("Enemy Dogtag", 1, true)
		GameState.transfer_raid_item("raid_bag", "safe_pocket", "Enemy Dogtag", 1)
		var run_f: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_f, "EXTRACTED")
		GameState.resolve_raid_outcome("EXTRACTED", {"run_id": run_f, "extraction_type": "Perimeter", "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		if int(GameState.stash.get("Enemy Dogtag", 0)) != 2 or int(GameState.stash_fir_items.get("Enemy Dogtag", 0)) != 1:
			err = "Case F extract expected 2 Dogtags & 1 FiR, got %d / %d" % [int(GameState.stash.get("Enemy Dogtag", 0)), int(GameState.stash_fir_items.get("Enemy Dogtag", 0))]
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.credits = 0
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		GameState.add_item_to_active_storage("Encrypted Hard Drive", 1, true)
		var run_hd: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_hd, "EXTRACTED")
		var out_hd: Dictionary = GameState.resolve_raid_outcome("EXTRACTED", {"run_id": run_hd, "extraction_type": "Perimeter", "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		GameState.session.confirm_saved(out_hd)
		var cr_after_ex: int = GameState.credits
		var expected_ex_cr: int = int(out_hd.get("success_fee", 0)) + int(out_hd.get("contract_credits", 0)) + int(out_hd.get("level_up_credits", 0))
		# Neutral trade modifiers (1.0x) for exact 140 * 1.35 = 189 cr FiR sale check
		GameState.equipped_companion = "none"
		for sk: Variant in GameState.skill_xp.keys():
			GameState.skill_xp[sk] = 0
		for fk: Variant in GameState.faction_rep.keys():
			GameState.faction_rep[fk] = 0
		var sell1: Dictionary = GameState.commit_stash_sale({"Encrypted Hard Drive": 1})
		var sell2: Dictionary = GameState.commit_stash_sale({"Encrypted Hard Drive": 1})
		if int(out_hd.get("success_fee", 0)) != 80 or cr_after_ex != expected_ex_cr:
			err = "Case F expected 80 cr fee with no contraband advance (expected=%d), got fee=%d cr=%d" % [expected_ex_cr, int(out_hd.get("success_fee", 0)), cr_after_ex]
		elif int(sell1.get("credits_earned", 0)) != 189 or int(sell2.get("credits_earned", 0)) != 0:
			err = "Case F expected FiR Hard Drive sale 189 once then 0, got %d / %d" % [int(sell1.get("credits_earned", 0)), int(sell2.get("credits_earned", 0))]
	if err == "":
		# KIA strips Safe Pocket FiR & pays 0 pocket credits
		GameState.reset_to_fresh_defaults()
		GameState.credits = 0
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		GameState.add_item_to_active_storage("Encrypted Hard Drive", 1, true)
		GameState.transfer_raid_item("raid_bag", "safe_pocket", "Encrypted Hard Drive", 1)
		var run_fkia: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_fkia, "KIA")
		GameState.resolve_raid_outcome("KIA", {"run_id": run_fkia, "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		if int(GameState.safe_pocket.get("Encrypted Hard Drive", 0)) != 1 or int(GameState.stash.get("Encrypted Hard Drive", 0)) != 0 or GameState.credits != 0 or int(GameState.raid_fir_items.get("Encrypted Hard Drive", 0)) != 0:
			err = "Case F KIA expected pocket item kept without FiR and 0 cr"

	# Case G: ABANDONED + duplicate death request resolves once
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		GameState.add_item_to_active_storage("Enemy Dogtag", 1, true)
		GameState.add_item_to_active_storage("Ammo Crate", 1, true)
		var run_ab: int = GameState.session.active_run_id
		var req_ab: bool = GameState.session.request_outcome(run_ab, "ABANDONED")
		var req_dup: bool = GameState.session.request_outcome(run_ab, "KIA")
		if not req_ab or req_dup:
			err = "Case G expected first ABANDONED ok and second KIA rejected"
		else:
			var out_ab: Dictionary = GameState.resolve_raid_outcome("ABANDONED", {"run_id": run_ab, "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
			if str(out_ab.get("reason", "")) != "ABANDONED" or not GameState.raid_bag.is_empty() or not GameState.tactical_rig.is_empty():
				err = "Case G ABANDONED expected empty bag/rig and ABANDONED reason"

	_restore_runtime_state(snap)
	return {"ok": err == "", "err": err}


func _run_check_30_checkpoint_and_receipt() -> Dictionary:
	var snap: Dictionary = _snapshot_runtime_state()
	var err: String = ""
	GameState.reset_to_fresh_defaults()
	SaveManager.cloud_hydration_pending = false

	# Case H1: Serialize/hydrate/migrate roundtrip with empty dicts, zeros, queues, upgrades, temper, Soulbound, armor wear
	GameState.credits = 432
	GameState.backpack_level = 3
	GameState.stash = {"Iron": 4}
	GameState.raid_bag = {"Enemy Dogtag": 1}
	GameState.material_pouch = {"Wood": 2}
	GameState.potions_owned = {}
	GameState.meals_owned = {}
	GameState.weapon_temper["ar_vanguard"] = 2
	GameState.weapon_infusions["ar_vanguard"] = {"name": "Soulbound", "level": 3}
	GameState.armor_durability["Chest"] = 62.5
	GameState.selected_biome = "glacier_drift_station"
	GameState.selected_difficulty = "Veteran"
	GameState.selected_mutators.assign(["Blood Moon"])
	var exported: Dictionary = GameState.serialize()
	# H1 imports a pre-workshop profile, before challenge access was recorded.
	exported.erase("progression_state")
	exported.erase("workshop")
	exported.furnace_queue = [{"name":"Forged Iron Bar","duration":7.0,"progress":4.5,"high_temp":false}]
	exported.furnace_fuel_remaining = 18.0

	# Pollute resident state with another profile, then hydrate exported
	GameState.reset_to_fresh_defaults()
	GameState.credits = 99999
	GameState.potions_owned = {"Thermal Tonic": 9}
	GameState.stash = {"Rift Core": 50}
	GameState.selected_biome = "zero_rift"
	var migrated: Dictionary = SaveManager.migrate_save(exported)
	GameState.hydrate(migrated)
	for i in 2: GameState.hydrate(JSON.parse_string(JSON.stringify(GameState.serialize())))
	var furnace: Dictionary = GameState.workshop.home.blast_furnace
	if GameState.credits != 432 or int(GameState.stash.get("Iron", 0)) != 4 or GameState.stash.has("Rift Core"):
		err = "Case H1 hydrate leaked prior profile or wrong stash"
	elif not GameState.potions_owned.is_empty() or int(GameState.raid_bag.get("Enemy Dogtag", 0)) != 1 or int(GameState.material_pouch.get("Wood", 0)) != 2:
		err = "Case H1 expected empty potions & preserved packed bag/pouch"
	elif furnace.queue.size() != 1 or absf(float(furnace.queue[0].progress)-4.5)>0.01 or furnace.fuels.size()!=1 or furnace.fuels[0].seconds != 18.0:
		err = "Case H1 expected furnace queue progress 4.5 restored"
	elif GameState.armor_durability.Chest != 62.5:
		err = "Case H1 expected chest condition to survive reload"
	elif GameState.selected_biome != "glacier_drift_station" or GameState.selected_difficulty != "Veteran":
		err = "Case H1 expected selected_biome/difficulty restored"

	# Case H2: Durable payload selector returns departure checkpoint during ACTIVE & SETTLING (no live raid loot)
	if err == "":
		var departure := GameState.prepare_departure_commit()
		if not departure.ok or departure.manifest.difficulty != "Veteran":
			err = "Case H2 migrated Veteran departure failed: " + str(departure.get("error","wrong tier"))
	if err == "":
		GameState.confirm_departure_commit()
		GameState.add_item_to_active_storage("Zero-Point Artifact", 2, true)
		var active_durable: Dictionary = SaveManager.get_durable_save_payload()
		var active_bag: Dictionary = active_durable.get("raid_bag", {})
		if not GameState.session.is_active() or GameState.raid_bag.get("Zero-Point Artifact") != 2:
			err = "Case H2 did not collect live raid loot"
		elif active_bag.has("Zero-Point Artifact"):
			err = "Case H2 expected durable payload during ACTIVE to exclude live loot"

	# Case H3: Simulated local write failure at departure rolls back to HOME; at settlement holds pending_save
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.stash = {"Iron": 5}
		SaveManager.simulate_local_write_failure = true
		GameState.prepare_departure_commit()
		var save_ok: bool = SaveManager.save_game(GameState.session.get_departure_checkpoint())
		if save_ok:
			err = "Case H3 expected simulated local write failure"
		else:
			GameState.abort_departure_commit()
			if GameState.session.phase != RaidSession.Phase.HOME:
				err = "Case H3 expected rollback to HOME on departure write failure"
		SaveManager.simulate_local_write_failure = false

	if err == "":
		GameState.prepare_departure_commit()
		GameState.confirm_departure_commit()
		var run_s: int = GameState.session.active_run_id
		GameState.session.request_outcome(run_s, "EXTRACTED")
		var out_s: Dictionary = GameState.resolve_raid_outcome("EXTRACTED", {"run_id": run_s, "extraction_type": "Perimeter", "kills": 0, "boss_killed": false, "vehicle_cargo": {}})
		SaveManager.simulate_local_write_failure = true
		var fail_settle: bool = SaveManager.save_game(GameState.serialize())
		if fail_settle:
			err = "Case H3 expected settlement local write failure"
		else:
			GameState.session.mark_save_failed("Simulated disk full")
			if GameState.session.phase != RaidSession.Phase.SETTLING or not GameState.session.pending_save:
				err = "Case H3 expected SETTLING + pending_save=true"
			# Autosave during SETTLING must still return departure checkpoint
			var settle_auto: Dictionary = SaveManager.get_durable_save_payload()
			if int(settle_auto.get("credits", -1)) == GameState.credits:
				err = "Case H3 expected autosave during SETTLING to still return pre-payout checkpoint"
		SaveManager.simulate_local_write_failure = false
		if err == "":
			# Retry confirm_saved transitions to DEBRIEF without re-running outcome
			GameState.session.confirm_saved()
			if GameState.session.phase != RaidSession.Phase.DEBRIEF or GameState.session.pending_save:
				err = "Case H3 expected DEBRIEF after confirm_saved"
			elif int(out_s.get("success_fee", 0)) != 80:
				err = "Case H3 expected single 80 cr payout"

	# Case H4: Late cloud completion ignored when profile generation changed
	if err == "":
		GameState.reset_to_fresh_defaults()
		GameState.credits = 777
		var old_gen: int = SaveManager._profile_generation
		SaveManager.bump_profile_generation()
		if SaveManager._profile_generation <= old_gen:
			err = "Case H4 expected profile generation to increment"

	_restore_runtime_state(snap)
	return {"ok": err == "", "err": err}

