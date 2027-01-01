extends SceneTree
## Ten simulated minutes of an isolated, cap-pressure raid with UI transitions and bounded VFX.

const SOAK_FRAMES: int=36000
const CHECKPOINT_FRAMES: int=600
const SOAK_ENEMY_LIMIT: int=40
var _main: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile: String=OS.get_environment("RIFTBOUND_TEST_PROFILE")
	if profile.is_empty() or not OS.get_user_data_dir().begins_with(profile+"/data/"):
		printerr("Use tests/performance_soak.sh with an isolated profile.")
		quit(2)
		return
	seed(190019)
	var start_usec: int=Time.get_ticks_usec()
	_main=load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)
	current_scene=_main
	await _frames(120)
	var gs: Node=root.get_node("GameState")
	var registry: Node=root.get_node("Registry")
	# Match the soak duration so the timed storm has no opportunity to close the raid early.
	gs.settings["storm_duration"]=3600.0
	_main.load_raid()
	await _frames(120)
	var world: Node=_main.current_world
	if not is_instance_valid(world):
		printerr("Raid scene did not initialize")
		quit(1)
		return
	var player: Node3D=world.get("player")
	var enemy_list: Array=world.get("enemies")
	var vfx: Variant=world.get("vfx_pool")
	var session: Variant=gs.get("session")
	var diff: Dictionary=registry.DIFFICULTIES["Standard"]
	var archetypes: Array[String]=["grunt","rusher","drone","sniper","hound"]
	for i: int in range(SOAK_ENEMY_LIMIT-enemy_list.size()):
		var angle: float=float(i)*TAU/float(SOAK_ENEMY_LIMIT)
		var position:=Vector3(cos(angle)*44.0,1.0,sin(angle)*44.0)
		world.call("_spawn_enemy",position,archetypes[i%archetypes.size()],"Syndicate",float(diff.hp_mult),float(diff.dmg_mult))
	var spawned: int=enemy_list.size()
	if spawned!=SOAK_ENEMY_LIMIT:
		printerr("Expected cap-pressure roster %d, got %d" % [SOAK_ENEMY_LIMIT,spawned])
		quit(1)
		return
	player.health=1000000000.0
	player.shield=1000000000.0
	await _frames(180)
	var baseline_memory: int=int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var baseline_nodes: int=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var baseline_resources: int=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var peak_memory: int=baseline_memory
	var peak_nodes: int=baseline_nodes
	var peak_resources: int=baseline_resources
	var vfx_peak: Dictionary={"particles":0,"tracers":0,"casings":0,"decals":0,"projectiles":0}
	var checkpoints: int=0
	var map_reopens: int=0
	for frame: int in SOAK_FRAMES:
		player.health=1000000000.0
		player.shield=1000000000.0
		if frame%120==0:
			vfx.spawn_burst(player.global_position+Vector3.UP,Color("38bdf8"),24,10.0)
		if frame>0 and frame%1800==0 and session.is_active():
			_main.open_modal("tactical_map")
			await _frames(3)
			_main.close_active_modal()
			map_reopens+=1
		if frame%CHECKPOINT_FRAMES==0:
			await process_frame
			peak_memory=maxi(peak_memory,int(Performance.get_monitor(Performance.MEMORY_STATIC)))
			peak_nodes=maxi(peak_nodes,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
			peak_resources=maxi(peak_resources,int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))
			var usage: Dictionary=vfx.get_usage_stats()
			for pool: String in vfx_peak:
				vfx_peak[pool]=maxi(int(vfx_peak[pool]),int(str(usage.get(pool,"0/0")).get_slice("/",0)))
			checkpoints+=1
		await physics_frame
		if not session.is_active():
			printerr("Raid session ended before soak completed at frame %d" % frame)
			quit(1)
			return
	var memory_growth: int=peak_memory-baseline_memory
	var node_growth: int=peak_nodes-baseline_nodes
	var resource_growth: int=peak_resources-baseline_resources
	var capacities: Dictionary={"particles":192,"tracers":64,"casings":64,"decals":64,"projectiles":64}
	var pools_bounded: bool=true
	for pool: String in capacities:
		if int(vfx_peak.get(pool,0))>int(capacities[pool]): pools_bounded=false
	print("SOAK frames=%d sim_minutes=%.1f roster=%d maps=%d checkpoints=%d elapsed_s=%.1f memory_start_mib=%.1f memory_peak_mib=%.1f node_growth=%d resource_growth=%d vfx_peak=%s vfx_end=%s" % [SOAK_FRAMES,float(SOAK_FRAMES)/3600.0,spawned,map_reopens,checkpoints,float(Time.get_ticks_usec()-start_usec)/1000000.0,float(baseline_memory)/(1024.0*1024.0),float(peak_memory)/(1024.0*1024.0),node_growth,resource_growth,str(vfx_peak),str(vfx.get_usage_stats())])
	_main.queue_free()
	await _frames(4)
	var passed: bool=memory_growth<128*1024*1024 and node_growth<10000 and resource_growth<10000 and pools_bounded and map_reopens==SOAK_FRAMES/1800-1
	if not passed: printerr("Soak budget exceeded: memory=%d nodes=%d resources=%d pools=%s maps=%d" % [memory_growth,node_growth,resource_growth,str(pools_bounded),map_reopens])
	print("PASS performance soak" if passed else "FAIL performance soak")
	quit(0 if passed else 1)


func _frames(count: int) -> void:
	for _i: int in count: await process_frame
