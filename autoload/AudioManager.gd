extends Node
## Procedural AudioStreamWAV SFX synthesizer (48+ cues), pooled 2D + 3D spatial buses,
## per-cue anti-clipping cooldowns, reliable WebGL2/iOS audio unlock, and
## 3 pre-baked seamless looping adaptive background music tracks (high_orbit, transit, aftershock).

const SAMPLE_RATE: float = 22050.0
const SFX_POOL_SIZE: int = 16
const SFX_3D_POOL_SIZE: int = 12
const MIN_CUE_INTERVAL_MS: int = 28
const SAFE_UNKNOWN_CUE: String="hit_tick"
const MAX_INVALID_CUE_IDS: int=64
const MUSIC_CROSSFADE_SECONDS: float=0.72

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _sfx_3d_players: Array[AudioStreamPlayer3D] = []
var _sfx_3d_idx: int = 0
var _sfx_cache: Dictionary = {}
var _cue_last_ms: Dictionary = {}
var _invalid_cue_count: int=0
var _invalid_cue_ids: Dictionary={}

var _music_player: AudioStreamPlayer
var _music_secondary: AudioStreamPlayer
var _music_transition: Tween
var _music_target_db: float=0.0
var _music_cache: Dictionary = {}
var _music_track: String = "high_orbit"
var _audio_unlocked: bool = false
var _music_ready: bool = false

const CUE_DEFS: Dictionary = {
	"ui_click": {"f0": 720.0, "f1": 460.0, "dur": 0.032, "wave": "sine", "gain": 0.12},
	"fire_rifle": {"f0": 320.0, "f1": 90.0, "dur": 0.09, "wave": "noise_saw", "gain": 0.32},
	"fire_pistol": {"f0": 460.0, "f1": 140.0, "dur": 0.07, "wave": "square", "gain": 0.28},
	"fire_smg": {"f0": 520.0, "f1": 180.0, "dur": 0.055, "wave": "noise_saw", "gain": 0.26},
	"fire_shotgun": {"f0": 180.0, "f1": 45.0, "dur": 0.16, "wave": "noise", "gain": 0.44},
	"fire_dmr": {"f0": 540.0, "f1": 105.0, "dur": 0.14, "wave": "noise_saw", "gain": 0.38},
	"fire_lmg": {"f0": 260.0, "f1": 78.0, "dur": 0.085, "wave": "noise_saw", "gain": 0.34},
	"fire_sniper": {"f0": 780.0, "f1": 75.0, "dur": 0.22, "wave": "saw", "gain": 0.42},
	"fire_energy": {"f0": 920.0, "f1": 340.0, "dur": 0.14, "wave": "sine_fm", "gain": 0.32},
	"fire_launcher": {"f0": 160.0, "f1": 50.0, "dur": 0.26, "wave": "noise_saw", "gain": 0.42},
	"fire_bow": {"f0": 420.0, "f1": 210.0, "dur": 0.10, "wave": "tri", "gain": 0.28},
	"fire_melee": {"f0": 260.0, "f1": 110.0, "dur": 0.12, "wave": "noise", "gain": 0.30},
	"scope_in": {"f0": 520.0, "f1": 760.0, "dur": 0.05, "wave": "sine", "gain": 0.16},
	"scope_out": {"f0": 680.0, "f1": 440.0, "dur": 0.045, "wave": "sine", "gain": 0.14},
	"weapon_swap": {"f0": 360.0, "f1": 540.0, "dur": 0.06, "wave": "tri", "gain": 0.22},
	"hit_tick": {"f0": 980.0, "f1": 620.0, "dur": 0.045, "wave": "sine", "gain": 0.26},
	"player_shield_hit": {"f0": 840.0, "f1": 390.0, "dur": 0.095, "wave": "sine_fm", "gain": 0.33},
	"player_health_hit": {"f0": 210.0, "f1": 72.0, "dur": 0.15, "wave": "noise_saw", "gain": 0.38},
	"player_environment_hit": {"f0": 360.0, "f1": 130.0, "dur": 0.18, "wave": "tri", "gain": 0.24},
	"weakpoint_ping": {"f0": 1480.0, "f1": 1960.0, "dur": 0.09, "wave": "sine", "gain": 0.34},
	"shield_shatter": {"f0": 1240.0, "f1": 180.0, "dur": 0.26, "wave": "noise_saw", "gain": 0.38},
	"armor_break": {"f0": 480.0, "f1": 110.0, "dur": 0.18, "wave": "square", "gain": 0.34},
	"kill_confirm": {"f0": 660.0, "f1": 1320.0, "dur": 0.14, "wave": "sine", "gain": 0.32},
	"stealth_backstab": {"f0": 880.0, "f1": 220.0, "dur": 0.18, "wave": "saw", "gain": 0.36},
	"reload_click": {"f0": 520.0, "f1": 420.0, "dur": 0.05, "wave": "square", "gain": 0.22},
	"reload_lock": {"f0": 440.0, "f1": 740.0, "dur": 0.08, "wave": "tri", "gain": 0.26},
	"enemy_telegraph": {"f0": 280.0, "f1": 680.0, "dur": 0.22, "wave": "saw", "gain": 0.28},
	"low_hp_pulse": {"f0": 110.0, "f1": 75.0, "dur": 0.16, "wave": "sine", "gain": 0.30},
	"mining_clink": {"f0": 1180.0, "f1": 840.0, "dur": 0.08, "wave": "tri", "gain": 0.28},
	"pickup_chime": {"f0": 620.0, "f1": 1040.0, "dur": 0.10, "wave": "sine", "gain": 0.26},
	"build_snap": {"f0": 320.0, "f1": 640.0, "dur": 0.07, "wave": "square", "gain": 0.24},
	"build_upgrade": {"f0": 420.0, "f1": 960.0, "dur": 0.16, "wave": "tri", "gain": 0.30},
	"build_dismantle": {"f0": 340.0, "f1": 140.0, "dur": 0.12, "wave": "noise_saw", "gain": 0.26},
	"cascade_collapse": {"f0": 160.0, "f1": 40.0, "dur": 0.42, "wave": "noise", "gain": 0.44},
	"blast_door_slide": {"f0": 190.0, "f1": 280.0, "dur": 0.24, "wave": "saw", "gain": 0.24},
	"zipline_whoosh": {"f0": 480.0, "f1": 920.0, "dur": 0.22, "wave": "noise", "gain": 0.24},
	"contraption_mount": {"f0": 240.0, "f1": 480.0, "dur": 0.14, "wave": "tri", "gain": 0.28},
	"contraption_thruster": {"f0": 140.0, "f1": 240.0, "dur": 0.22, "wave": "noise_saw", "gain": 0.32},
	"contraption_ram": {"f0": 130.0, "f1": 42.0, "dur": 0.24, "wave": "noise", "gain": 0.44},
	"contraption_headlight": {"f0": 780.0, "f1": 980.0, "dur": 0.04, "wave": "sine", "gain": 0.20},
	"contraption_drill": {"f0": 220.0, "f1": 180.0, "dur": 0.14, "wave": "saw", "gain": 0.28},
	"contraption_cannon": {"f0": 360.0, "f1": 110.0, "dur": 0.14, "wave": "noise_saw", "gain": 0.36},
	"garage_action": {"f0": 440.0, "f1": 660.0, "dur": 0.12, "wave": "tri", "gain": 0.24},
	"blueprint_capture": {"f0": 520.0, "f1": 1040.0, "dur": 0.15, "wave": "sine", "gain": 0.26},
	"blueprint_stamp": {"f0": 300.0, "f1": 720.0, "dur": 0.18, "wave": "square", "gain": 0.28},
	"slide_whoosh": {"f0": 320.0, "f1": 120.0, "dur": 0.20, "wave": "noise", "gain": 0.22},
	"barrel_explosion": {"f0": 140.0, "f1": 32.0, "dur": 0.45, "wave": "noise", "gain": 0.46},
	"boss_roar": {"f0": 150.0, "f1": 52.0, "dur": 0.55, "wave": "saw", "gain": 0.44},
	"boss_attack": {"f0": 280.0, "f1": 95.0, "dur": 0.28, "wave": "noise_saw", "gain": 0.38},
	"extract_siren": {"f0": 520.0, "f1": 880.0, "dur": 0.38, "wave": "sine_fm", "gain": 0.34},
	"anvil_strike": {"f0": 1340.0, "f1": 780.0, "dur": 0.16, "wave": "tri", "gain": 0.32},
	"kitchen_sizzle": {"f0": 820.0, "f1": 320.0, "dur": 0.32, "wave": "noise", "gain": 0.14},
	"furnace_vent": {"f0": 140.0, "f1": 63.0, "dur": 0.28, "wave": "noise_saw", "gain": 0.17},
	"brewing_clink": {"f0": 980.0, "f1": 1280.0, "dur": 0.11, "wave": "sine", "gain": 0.26},
	"potion_drink": {"f0": 340.0, "f1": 620.0, "dur": 0.18, "wave": "sine", "gain": 0.26},
	"arcane_chime": {"f0": 740.0, "f1": 1480.0, "dur": 0.28, "wave": "sine_fm", "gain": 0.32},
	"loom_weave": {"f0": 420.0, "f1": 580.0, "dur": 0.14, "wave": "tri", "gain": 0.24},
	"elemental_reaction": {"f0": 620.0, "f1": 1440.0, "dur": 0.26, "wave": "sine_fm", "gain": 0.36},
}

const MUSIC_DEFS: Dictionary = {
	"high_orbit": {
		"notes": [110.0, 130.81, 146.83, 164.81],
		"step_dur": 0.90,
		"gain": 0.22,
		"pulse_hz": 1.0 / 0.90,
	},
	"transit": {
		"notes": [98.0, 116.54, 130.81, 146.83],
		"step_dur": 0.65,
		"gain": 0.24,
		"pulse_hz": 2.0 / 0.65,
	},
	"aftershock": {
		"notes": [82.41, 98.0, 110.0, 123.47],
		"step_dur": 0.45,
		"gain": 0.26,
		"pulse_hz": 2.0 / 0.45,
	},
}


func _ready() -> void:
	for _i: int in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

	for _j: int in range(SFX_3D_POOL_SIZE):
		var p3d: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3d.unit_size = 12.0
		p3d.max_distance = 75.0
		p3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p3d)
		_sfx_3d_players.append(p3d)

	_music_player = AudioStreamPlayer.new()
	_music_player.autoplay = false
	_music_player.volume_db=-80.0
	add_child(_music_player)
	_music_secondary=AudioStreamPlayer.new()
	_music_secondary.autoplay=false
	_music_secondary.volume_db=-80.0
	add_child(_music_secondary)

	EventBus.settings_changed.connect(_apply_volumes)
	_apply_volumes()
	_deferred_start_music()


func _deferred_start_music() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_music_ready = true
	if not OS.has_feature("web"):
		_audio_unlocked = true
		_start_or_switch_music(_music_track, false)


func _input(event: InputEvent) -> void:
	if _audio_unlocked:
		if is_instance_valid(_music_player) and _music_ready and not _music_player.playing and not bool(GameState.settings.get("muted", false)):
			if event.is_pressed() and (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch):
				_start_or_switch_music(_music_track, false)
		return
	var is_gesture: bool = false
	if event is InputEventMouseButton and event.pressed:
		is_gesture = true
	elif event is InputEventKey and event.pressed and not event.echo:
		is_gesture = true
	elif event is InputEventScreenTouch and event.pressed:
		is_gesture = true
	if is_gesture:
		_audio_unlocked = true
		if _music_ready and not bool(GameState.settings.get("muted", false)):
			_start_or_switch_music(_music_track, true)


func _apply_volumes() -> void:
	var muted: bool = bool(GameState.settings.get("muted", false))
	var master: float = 0.0 if muted else clampf(float(GameState.settings.get("master_vol", 0.85)), 0.0, 1.0)
	var sfx: float = clampf(float(GameState.settings.get("sfx_vol", 0.85)), 0.0, 1.0) * master
	var music: float = clampf(float(GameState.settings.get("music_vol", 0.55)), 0.0, 1.0) * master
	var sfx_db: float = -80.0 if sfx <= 0.0005 else linear_to_db(sfx)
	var music_db: float = -80.0 if music <= 0.0005 else linear_to_db(music)
	_music_target_db=music_db
	for p: AudioStreamPlayer in _sfx_players:
		if is_instance_valid(p):
			p.volume_db = sfx_db
	for p3d: AudioStreamPlayer3D in _sfx_3d_players:
		if is_instance_valid(p3d):
			p3d.volume_db = sfx_db
	if _music_transition!=null and _music_transition.is_running():
		_music_transition.kill()
	if is_instance_valid(_music_secondary):
		if _music_secondary.playing: _music_secondary.stop()
		_music_secondary.volume_db=-80.0
	if is_instance_valid(_music_player):
		_music_player.volume_db = music_db
		if muted and _music_player.playing:
			_music_player.stop()
		elif not muted and _audio_unlocked and _music_ready and not _music_player.playing:
			_start_or_switch_music(_music_track, false)


func set_music_track(track_name: String) -> void:
	if not MUSIC_DEFS.has(track_name):
		return
	var changed: bool = (_music_track != track_name)
	_music_track = track_name
	if _music_ready and _audio_unlocked and not bool(GameState.settings.get("muted", false)):
		if changed or not _music_player.playing:
			_start_or_switch_music(_music_track, changed)


func _start_or_switch_music(track_name: String, force_restart: bool) -> void:
	if not is_instance_valid(_music_player) or not is_instance_valid(_music_secondary) or not is_inside_tree():
		return
	var stream: AudioStreamWAV = _get_or_build_music_loop(track_name)
	if stream == null:
		return
	if _music_player.stream==stream and _music_player.playing and not force_restart:
		return
	if _music_transition!=null and _music_transition.is_running(): _music_transition.kill()
	if _music_secondary.playing: _music_secondary.stop()
	var outgoing: AudioStreamPlayer=_music_player
	var incoming: AudioStreamPlayer=_music_secondary
	if not outgoing.playing or outgoing.stream==null:
		incoming=outgoing
		outgoing=_music_secondary
		incoming.stream=stream
		incoming.volume_db=_music_target_db
		incoming.play()
		outgoing.volume_db=-80.0
		_music_player=incoming
		_music_secondary=outgoing
		_music_transition=null
		return
	incoming.stream=stream
	incoming.volume_db=-80.0
	incoming.play()
	_music_player=incoming
	_music_secondary=outgoing
	_music_transition=create_tween()
	_music_transition.set_parallel(true)
	_music_transition.tween_property(outgoing,"volume_db",-80.0,MUSIC_CROSSFADE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_music_transition.tween_property(incoming,"volume_db",_music_target_db,MUSIC_CROSSFADE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_music_transition.finished.connect(func() -> void:
		if is_instance_valid(outgoing) and outgoing.playing:
			outgoing.stop()
			outgoing.volume_db=-80.0
		_music_transition=null
	)


func get_music_transition_state() -> Dictionary:
	return {"track":_music_track,"crossfading":_music_transition!=null and _music_transition.is_running(),"player_count":2,"duration":MUSIC_CROSSFADE_SECONDS}


func _is_cue_rate_limited(cue_id: String) -> bool:
	var now_ms: int = Time.get_ticks_msec()
	var prev_ms: int = int(_cue_last_ms.get(cue_id, -9999))
	if now_ms - prev_ms < MIN_CUE_INTERVAL_MS:
		return true
	_cue_last_ms[cue_id] = now_ms
	return false


func _acquire_sfx_player() -> AudioStreamPlayer:
	for i: int in range(SFX_POOL_SIZE):
		var idx: int = (_sfx_idx + i) % SFX_POOL_SIZE
		var cand: AudioStreamPlayer = _sfx_players[idx]
		if is_instance_valid(cand) and not cand.playing:
			_sfx_idx = (idx + 1) % SFX_POOL_SIZE
			return cand
	var stolen: AudioStreamPlayer = _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % SFX_POOL_SIZE
	return stolen


func _acquire_sfx_3d_player() -> AudioStreamPlayer3D:
	for i: int in range(SFX_3D_POOL_SIZE):
		var idx: int = (_sfx_3d_idx + i) % SFX_3D_POOL_SIZE
		var cand: AudioStreamPlayer3D = _sfx_3d_players[idx]
		if is_instance_valid(cand) and not cand.playing:
			_sfx_3d_idx = (idx + 1) % SFX_3D_POOL_SIZE
			return cand
	var stolen: AudioStreamPlayer3D = _sfx_3d_players[_sfx_3d_idx]
	_sfx_3d_idx = (_sfx_3d_idx + 1) % SFX_3D_POOL_SIZE
	return stolen


func play_sfx(cue_id: String, pitch_jitter: float = 0.05) -> void:
	if bool(GameState.settings.get("muted", false)) or not is_inside_tree():
		return
	if _is_cue_rate_limited(cue_id):
		return
	var stream: AudioStreamWAV = _get_or_build_cue(cue_id)
	if stream == null:
		return
	var p: AudioStreamPlayer = _acquire_sfx_player()
	if not is_instance_valid(p):
		return
	p.stream = stream
	var jitter: float = absf(pitch_jitter)
	p.pitch_scale = maxf(0.25, 1.0 + randf_range(-jitter, jitter))
	p.play()


func play_sfx_3d(cue_id: String, world_pos: Vector3, pitch_jitter: float = 0.05) -> void:
	if bool(GameState.settings.get("muted", false)) or not is_inside_tree():
		return
	if _is_cue_rate_limited("3d_" + cue_id):
		return
	var stream: AudioStreamWAV = _get_or_build_cue(cue_id)
	if stream == null:
		return
	var p3d: AudioStreamPlayer3D = _acquire_sfx_3d_player()
	if not is_instance_valid(p3d):
		return
	p3d.global_position = world_pos
	p3d.stream = stream
	var jitter: float = absf(pitch_jitter)
	p3d.pitch_scale = maxf(0.25, 1.0 + randf_range(-jitter, jitter))
	p3d.play()


func _get_or_build_cue(cue_id: String) -> AudioStreamWAV:
	if _sfx_cache.has(cue_id):
		return _sfx_cache[cue_id]
	var resolution: Dictionary=resolve_cue(cue_id)
	var def: Dictionary=CUE_DEFS[str(resolution["resolved_id"])]
	var dur: float = float(def["dur"])
	var f0: float = float(def["f0"])
	var f1: float = float(def["f1"])
	var wave: String = str(def["wave"])
	var gain: float = float(def["gain"])
	var count: int = maxi(128, int(dur * SAMPLE_RATE))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	var phase: float = 0.0
	var seed_val: int = cue_id.hash() & 0x7fffffff
	var lp_state: float = 0.0
	var lp_alpha: float = 0.42 if wave in ["noise", "noise_saw", "saw"] else 0.78
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / SAMPLE_RATE
		if phase > TAU * 64.0:
			phase = fmod(phase, TAU)
		var env: float = minf(1.0, t * 32.0) * pow(maxf(0.0, 1.0 - t), 1.65)
		var s: float = 0.0
		match wave:
			"sine":
				s = sin(phase)
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"saw":
				s = 2.0 * fmod(phase / TAU, 1.0) - 1.0
			"tri":
				s = asin(sin(phase)) * (2.0 / PI)
			"sine_fm":
				s = sin(phase + 1.6 * sin(phase * 2.5))
			"noise":
				seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
				s = (float(seed_val % 2000) / 1000.0) - 1.0
			"noise_saw":
				seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
				var n: float = (float(seed_val % 2000) / 1000.0) - 1.0
				var sw: float = 2.0 * fmod(phase / TAU, 1.0) - 1.0
				s = n * 0.52 + sw * 0.48
		lp_state += (s - lp_state) * lp_alpha
		var out_s: float = lp_state * env * gain
		# Soft-clip limiter to guarantee zero harsh digital clipping
		out_s = clampf(out_s / (1.0 + absf(out_s) * 0.25), -0.95, 0.95)
		var sample_i16: int = clampi(int(out_s * 32767.0), -32767, 32767)
		bytes.encode_s16(i * 2, sample_i16)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.data = bytes
	_sfx_cache[cue_id] = wav
	return wav


func resolve_cue(cue_id: String) -> Dictionary:
	if CUE_DEFS.has(cue_id): return {"valid":true,"requested_id":cue_id,"resolved_id":cue_id}
	_invalid_cue_count+=1
	if _invalid_cue_ids.has(cue_id):
		_invalid_cue_ids[cue_id]=int(_invalid_cue_ids[cue_id])+1
	elif _invalid_cue_ids.size()<MAX_INVALID_CUE_IDS-1:
		_invalid_cue_ids[cue_id]=1
	else:
		_invalid_cue_ids["__other__"]=int(_invalid_cue_ids.get("__other__",0))+1
	return {"valid":false,"requested_id":cue_id,"resolved_id":SAFE_UNKNOWN_CUE}


func get_invalid_cue_count() -> int:
	return _invalid_cue_count


func get_invalid_cue_report() -> Dictionary:
	return _invalid_cue_ids.duplicate(true)


func _get_or_build_music_loop(track_name: String) -> AudioStreamWAV:
	if _music_cache.has(track_name):
		return _music_cache[track_name]
	var def: Dictionary = MUSIC_DEFS.get(track_name, MUSIC_DEFS["high_orbit"])
	var notes: Array = def["notes"]
	var step_dur: float = float(def["step_dur"])
	var gain: float = float(def["gain"])
	var pulse_hz: float = float(def["pulse_hz"])
	var total_dur: float = step_dur * float(notes.size())
	var count: int = maxi(4096, int(round(total_dur * SAMPLE_RATE)))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)

	var phase: float = 0.0
	var sub_phase: float = 0.0
	var fade_samples: int = mini(512, count / 16)
	var step_samples: float = float(count) / float(notes.size())

	for i: int in range(count):
		var step_idx: int = mini(notes.size() - 1, int(float(i) / step_samples))
		var local_t: float = fmod(float(i), step_samples) / step_samples
		var freq: float = float(notes[step_idx])
		phase += TAU * freq / SAMPLE_RATE
		sub_phase += TAU * (freq * 0.5) / SAMPLE_RATE
		if phase > TAU * 128.0:
			phase = fmod(phase, TAU)
		if sub_phase > TAU * 128.0:
			sub_phase = fmod(sub_phase, TAU)
		# Smooth per-note envelope prevents pitch-jump clicks between steps
		var note_env: float = minf(1.0, local_t * 14.0) * minf(1.0, (1.0 - local_t) * 14.0)
		var pad: float = sin(phase) * 0.52 + sin(phase * 2.0) * 0.16 + sin(phase * 1.5) * 0.10
		var sub: float = sin(sub_phase) * 0.34
		var lfo: float = 0.80 + 0.20 * sin(TAU * pulse_hz * (float(i) / SAMPLE_RATE))
		var v: float = (pad * (0.45 + 0.55 * note_env) + sub) * lfo * gain
		# Smooth boundary taper for click-free loop wrap
		if i < fade_samples:
			v *= float(i) / float(fade_samples)
		elif i >= count - fade_samples:
			v *= float(count - 1 - i) / float(fade_samples)
		var sample_i16: int = clampi(int(clampf(v, -0.92, 0.92) * 32767.0), -32767, 32767)
		bytes.encode_s16(i * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = bytes
	_music_cache[track_name] = wav
	return wav
