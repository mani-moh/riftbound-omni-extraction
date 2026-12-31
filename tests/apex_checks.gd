extends RefCounted

func run(main,gs,expect: Callable) -> void:
	var ids := {}
	var trophies := {}
	var p := Vector3(0,40,92)
	for biome: Dictionary in Registry.BIOMES:
		var spec: Dictionary = biome.boss
		trophies[spec.trophy.id] = true
		for attack: String in spec.attacks:
			ids[attack] = true
			for phase in [1,2,3]:
				var rows := BossBehaviors.generate_attack_hazards(attack,p,p+Vector3.BACK*14,phase,0)
				expect.call(not rows.is_empty() and rows.size() <= 28 and rows[0].telegraph >= 0.35 and rows[0].attack == attack,attack+" warning phase "+str(phase))
				expect.call(BossBehaviors.generate_attack_hazards(attack,p,p,phase,27).size() == 1 and BossBehaviors.generate_attack_hazards(attack,p,p,phase,28).is_empty(),attack+" cap")
	expect.call(ids.size() == 23 and trophies.size() == 12,"all 23 attacks and 12 trophies")
	expect.call(BossBehaviors.generate_attack_hazards("stalker_summon",p,p,1,0)[0].shape == "summon","Matriarch calls a stalker")
	for outcome in ["KIA","EXTRACTED"]:
		gs.reset_to_fresh_defaults()
		gs.completed_contracts.append("c_lore_1")
		main.load_raid()
		await main.get_tree().process_frame
		var w = main.current_world
		var b = w.boss
		var pl = w.player
		w.set_physics_process(false)
		pl.set_physics_process(false)
		b.global_position = p
		pl.global_position = p+Vector3.BACK*4
		b.attack_timer = 100
		var lane := {"shape":"lane","dir":Vector3.BACK,"pos":p+Vector3.BACK*14,"radius":2.8,"length":28.0,"telegraph":0.01,"dmg":39.0}
		b.active_hazards.assign([lane.duplicate(),lane.duplicate()])
		expect.call(b.tick_boss(.02,pl) == 39,"full lane, one hit per overlap")
		pl.global_position.x = 2.85
		b.active_hazards.assign([lane.duplicate()])
		expect.call(b.tick_boss(.02,pl) == 0,"outside lane edge")
		pl.global_position.x = 0
		b.active_hazards.assign([{"shape":"pool","pos":pl.global_position,"duration":4.5,"radius":3.8,"telegraph":.01,"dmg":22.0}])
		expect.call(b.tick_boss(.02,pl) == 22 and b.active_hazards.size() == 1 and b.tick_boss(.2,pl) == 0,"pool persists without frame damage")
		expect.call(b.tick_boss(.85,pl) > 0,"lingering pool ticks")
		pl.global_position.x += 6
		expect.call(b.tick_boss(4.6,pl) == 0 and b.active_hazards.is_empty(),"pool can be escaped")
		pl.global_position.x = 0
		var bolt := {"shape":"projectile","pos":p+Vector3.UP*1.15,"vel":Vector3.BACK*26,"radius":1.6,"telegraph":.01,"dmg":29.0}
		b.active_hazards.assign([bolt.duplicate()])
		expect.call(b.tick_boss(.02,pl) == 0 and b.tick_boss(.25,pl) == 29 and b.active_hazards.is_empty(),"projectile swept contact")
		b.active_hazards.assign([lane.duplicate()])
		pl.global_position.x += 100
		b.tick_boss(3,pl)
		expect.call(b.active_hazards.is_empty(),"arena disengage clears warnings")
		pl.global_position = p+Vector3.BACK*4
		expect.call(b.core_hit(b._weakpoint_core.global_position) and not b.core_hit(b.to_global(Vector3(0,3.5,-1.4))),"front core only")
		var wall := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4,5,0.3)
		col.shape = box
		wall.add_child(col)
		w.add_child(wall)
		wall.global_position = p+Vector3.BACK*2
		await main.get_tree().physics_frame
		b.active_hazards.assign([bolt.duplicate()])
		expect.call(b.tick_boss(.25,pl) == 0 and b.active_hazards.is_empty(),"boss bolt blocked by wall")
		var lure := Node3D.new()
		w.add_child(lure)
		lure.global_position = b.global_position+Vector3.RIGHT*10
		b.attack_timer = 0
		b.tick_boss(.1,pl,lure)
		expect.call(b.active_hazards[0].pos == lure.global_position and is_equal_approx(b.active_hazards[0].dmg,34.0*0.52),"decoy and standard damage")
		main.hud._process(.2)
		expect.call(main.hud._boss_hp_lbl.text.contains("SH") and main.hud._boss_name_lbl.text.contains("MORTAR"),"boss HUD shows shield and cast")
		b._clear_hazards()
		w._spawn_syndicate_hunter_squad({"uid":"veteran-test"},p+Vector3.RIGHT*40)
		var hunter = w._director_hunter_squads.back().members.front()
		expect.call(hunter._alert_label.text.contains("ELITE"),"elite hunter label")
		var phases := []
		var capture := func(id,n,frac): phases.append(n)
		EventBus.boss_phase_changed.connect(capture)
		b.active_hazards.assign([lane.duplicate()])
		b.shield = 0
		b.hp = b.max_hp*0.65
		b.apply_hit(1,"Kinetic")
		expect.call(phases == [2] and b.active_hazards.is_empty(),"phase break clears threats")
		var args := [b.boss_spec.id,b.biome_id,b.boss_spec.trophy.id]
		b.apply_hit(100000,"Kinetic")
		EventBus.boss_phase_changed.disconnect(capture)
		expect.call(phases == [2],"no phase roar after killing blow")
		w._on_boss_defeated.callv(args)
		var chests: Array = w.interactables.filter(func(x):return x.get("container_kind")=="boss_chest")
		expect.call(gs.raid_boss_defeated and gs.bosses_defeated_count == 1 and chests.size() == 1 and gs.raid_kills == 1,"one real defeat, one chest")
		hunter.apply_hit(50000,"Kinetic")
		expect.call(w.interactables.back().title.contains("Elite"),"elite satchel label")
		SaveManager.simulate_local_write_failure = true
		w._finish_raid(outcome == "EXTRACTED")
		SaveManager.simulate_local_write_failure = false
		main.post_raid_modal._on_retry_save()
		main.post_raid_modal._on_retry_save()
		expect.call(main.post_raid_modal._summary_label.text.contains("Colossus Core Plating"),"trophy receipt "+outcome)
		main._on_debrief_return_citadel()
		expect.call(SaveManager.load_game() and gs.earned_trophies.count(args[2]) == 1 and gs.bosses_defeated_count == 1 and gs.completed_contracts.has("c_boss_1") == (outcome == "EXTRACTED"),"reload trophy and contingent contract "+outcome)
	gs.reset_to_fresh_defaults()
