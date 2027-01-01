extends RefCounted


func run(gs,expect: Callable) -> void:
	var catalog_script: Script=load("res://systems/presentation_catalog.gd") as Script
	expect.call(catalog_script!=null,"presentation catalog exists and is data-driven")
	expect.call(AudioManager.CUE_DEFS.has("ui_click"),"UI click has a registered procedural cue instead of combat fallback")
	var required: Array[String]=["ui_click","scope_in","scope_out","enemy_telegraph","weakpoint_ping","pickup_chime","reload_click","reload_lock","build_snap","build_upgrade","build_dismantle","extract_siren"]
	for cue: String in _scan_literal_audio_calls("res://"):
		if not required.has(cue): required.append(cue)
	for cue_value: Variant in WorkshopCatalog.SOUNDS.values(): required.append(str(cue_value))
	if catalog_script==null: return
	var catalog: RefCounted=catalog_script.new() as RefCounted
	for method_name: String in ["validate_cue_references","weapon_fire_cue","motion_multiplier","flash_enabled","burst_count","motion_policy"]:
		expect.call(catalog.has_method(method_name),"presentation catalog exposes "+method_name)
	if catalog.has_method("validate_cue_references"):
		var cue_report: Dictionary=catalog.call("validate_cue_references",AudioManager.CUE_DEFS,required)
		expect.call(cue_report.get("ok",false) and cue_report.get("missing",[]).is_empty(),"all UI/workshop/core feedback cue IDs resolve")
	if catalog.has_method("weapon_fire_cue"):
		for weapon_id: String in Registry.WEAPONS:
			var weapon: Dictionary=Registry.get_weapon(weapon_id)
			var fire_cue: String=str(catalog.call("weapon_fire_cue",str(weapon.get("class","Rifle"))))
			expect.call(AudioManager.CUE_DEFS.has(fire_cue),"weapon cue resolves: "+weapon_id)
	if catalog.has_method("motion_multiplier") and catalog.has_method("flash_enabled"):
		expect.call(is_equal_approx(float(catalog.call("motion_multiplier",{"reduced_motion":true})),0.0) and not bool(catalog.call("flash_enabled",{"reduced_flashes":true})),"reduced presentation settings suppress tagged motion/flash")
	if catalog.has_method("burst_count"):
		var high: int=int(catalog.call("burst_count",24,"ultra",false,false))
		var mobile: int=int(catalog.call("burst_count",24,"mobile",false,false))
		var quiet: int=int(catalog.call("burst_count",24,"balanced",false,true))
		expect.call(high==24 and mobile<high and quiet<mobile and quiet>0,"effect density scales by accessibility and performance tier")
		for count: int in [0,1,12,24,64,1000]:
			var bounded: int=int(catalog.call("burst_count",count,"ultra",false,false))
			expect.call(bounded>=0 and bounded<=64,"burst budget is bounded for request "+str(count))
	expect.call(WorldKit.BIOME_SKY_PROFILES.size()==Registry.BIOMES.size()+1,"all twelve raid biomes and Citadel have sky identities")
	expect.call(VfxPool.CAP_PARTICLES+VfxPool.CAP_TRACERS+VfxPool.CAP_CASINGS+VfxPool.CAP_DECALS+VfxPool.CAP_PROJECTILES==448,"visual effect pools have a bounded instance budget")
	var music_state: Dictionary=AudioManager.get_music_transition_state()
	expect.call(music_state.get("player_count",0)==2 and is_equal_approx(float(music_state.get("duration",0.0)),AudioManager.MUSIC_CROSSFADE_SECONDS),"existing music tracks transition with a bounded two-player crossfade")
	expect.call(AudioManager.CUE_DEFS.has("ui_click") and AudioManager.CUE_DEFS["ui_click"].dur<0.06,"UI cue is registered and short")
	var old_invalid: int=int(AudioManager.call("get_invalid_cue_count")) if AudioManager.has_method("get_invalid_cue_count") else -1
	if AudioManager.has_method("resolve_cue"):
		var invalid: Dictionary=AudioManager.call("resolve_cue","sprint18_missing_cue")
		expect.call(not invalid.get("valid",true) and str(invalid.get("resolved_id",""))=="hit_tick","unknown cue retains safe fallback and is observable")
		if old_invalid>=0: expect.call(int(AudioManager.call("get_invalid_cue_count"))==old_invalid+1,"unknown cue counter increments once")
		for index: int in 80: AudioManager.call("resolve_cue","stress_invalid_"+str(index))
		expect.call(AudioManager.get_invalid_cue_report().size()<=64,"invalid cue diagnostics stay bounded")
	else:
		expect.call(false,"audio manager exposes safe cue resolution/diagnostics")
	for subject: String in ["enemy","boss","station","citadel"]:
		expect.call(str(catalog.call("motion_policy",subject))=="accessibility-scaled","motion policy covers "+subject)


func _scan_literal_audio_calls(path: String) -> Array[String]:
	var found: Array[String]=[]
	var directory:=DirAccess.open(path)
	if directory==null: return found
	for file_name: String in directory.get_files():
		if not file_name.ends_with(".gd"): continue
		var source:=FileAccess.get_file_as_string(path.path_join(file_name))
		var regex:=RegEx.new()
		regex.compile("AudioManager\\.play_sfx(?:_3d)?\\(\\s*\\\"([^\\\"]+)\\\"")
		for match: RegExMatch in regex.search_all(source):
			var cue: String=match.get_string(1)
			if not found.has(cue): found.append(cue)
	for dir_name: String in directory.get_directories():
		if dir_name in [".git",".godot"]: continue
		for cue: String in _scan_literal_audio_calls(path.path_join(dir_name)):
			if not found.has(cue): found.append(cue)
	return found
