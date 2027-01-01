extends Node3D
const PresentationCatalog=preload("res://systems/presentation_catalog.gd")
## Mounted on each workshop model. Replacing the model never modifies the station's jobs.

var _key: String
var _label := Label3D.new()
var _collars: Array[MeshInstance3D] = []
var _chamber: MeshInstance3D
var _lamp := StandardMaterial3D.new()
var _refresh_in := 0.0
var _running := false
var _phase := 0.0
var _accent := Color("67e8f9")
var _pulse := 0.0
var _sparks: Array[MeshInstance3D] = []


func setup(root: Node3D, key: String, mount: Vector3) -> void:
	_key = key
	_accent = Color({"blast_furnace":"ffa354","anvil_reforger":"ffc14d","arcane_table":"be87ff","brewing_lab":"92ff68","campfire":"ffe06c","loom_tailor":"ff779f"}.get(key.get_slice("@",0),"67e8f9"))
	EventBus.station_produced.connect(_on_product)
	name = "WorkshopEffects"
	position = mount
	root.add_child(self)
	_lamp.emission_enabled = true
	_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var housing := CylinderMesh.new()
	housing.height = 0.32
	housing.top_radius = 0.16
	housing.bottom_radius = 0.23
	housing.radial_segments = 8
	HqAssetKit.add_mesh(self, housing, Vector3.UP * 0.14,
		ArchitecturalKit.make_pbr_mat("hull_panel", Color("#33445c"), 0.32, 0.65))
	var ring := HqAssetKit.make_portal_ring_mesh(0.16, 0.245, 0.05, 12)
	for i: int in range(4):
		_collars.append(HqAssetKit.add_mesh(self, ring, Vector3.UP * (0.045 + 0.08 * i), _lamp))
	var core := BoxMesh.new()
	core.size = Vector3(0.18, 0.21, 0.18)
	_chamber = HqAssetKit.add_mesh(self, core, Vector3.UP * 0.425, _lamp, Vector3(35, 45, 0))
	var mote := BoxMesh.new()
	mote.size = Vector3(0.035,0.07,0.035)
	for i in 6:
		var spark := HqAssetKit.add_mesh(self,mote,Vector3.ZERO,_lamp)
		spark.visible = false
		_sparks.append(spark)
	_label.position = Vector3.UP * 0.82
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 36
	_label.outline_size = 8
	_label.visibility_range_end = 20.0
	add_child(_label)
	_refresh()


func _refresh() -> void:
	var w = GameState.workshop
	visible = w.access(_key)
	if not visible:
		return
	var state: Dictionary = w.state(_key)
	var tier := int(state.tier)
	_running = w.running(_key)
	var ready: bool = not state.tray.is_empty()
	var color := _accent
	var text := "T%d" % tier
	if _running:
		color = _accent.lightened(0.25)
		text += " · PROCESSING"
	elif not state.queue.is_empty():
		color = Color("#fda4af")
		text += " · PAUSED"
	if ready:
		text += " · READY"
		if not _running:
			color = Color("#4ade80")
	_label.text = text if ready or _running or not state.queue.is_empty() else ""
	_label.modulate = Color("#4ade80") if ready else color
	_lamp.albedo_color = color
	_lamp.emission = color
	_lamp.emission_energy_multiplier = 1.4 if ready else 0.55
	for i: int in range(_collars.size()):
		_collars[i].visible = i < tier
	_chamber.visible = _running or ready
	if not _running:
		_chamber.position.y = 0.48


func _on_product(key: String) -> void:
	if key == _key: _pulse = 0.9

func _process(delta: float) -> void:
	_refresh_in -= delta
	if _refresh_in <= 0.0:
		_refresh_in = 0.2
		_refresh()
	if _running:
		var motion_scale: float=PresentationCatalog.motion_multiplier(GameState.accessibility,"station")
		_phase += delta * 5.0 * motion_scale
		_chamber.rotation.y += delta * 3.5 * motion_scale
		_chamber.position.y = 0.48 + sin(_phase) * 0.07 * motion_scale
		_lamp.emission_energy_multiplier = 1.1 + sin(_phase) * 0.7 * motion_scale
	if _pulse > 0:
		_pulse = maxf(0.0,_pulse-delta)
		if not PresentationCatalog.flash_enabled(GameState.accessibility,"station"):
			_pulse=0.0
		for i in _sparks.size():
			var angle := TAU*i/6.0 + _pulse*2.0
			var radius := 0.15 + (0.9-_pulse)*0.43
			_sparks[i].visible = _pulse>0.0 and PresentationCatalog.flash_enabled(GameState.accessibility,"station")
			_sparks[i].position = Vector3(cos(angle)*radius,1.3-_pulse,sin(angle)*radius)
			_sparks[i].scale = Vector3.ONE*maxf(0.01,_pulse*1.6)


static func candidate(rec: Dictionary, key: String) -> Dictionary:
	var spec: Dictionary = Registry.BUILD_PIECES[str(rec.get("type", ""))]
	return {
		"kind": "station", "piece_id": int(rec.get("id", -1)), "id": key, "station_id": key,
		"pos": rec.get("pos", Vector3.ZERO) + Vector3.UP * 0.9, "range": 4.4,
		"label": "[E] Use %s" % spec.name,
	}


static func with_status(target: Dictionary) -> Dictionary:
	if target.get("kind") != "station":
		return target
	var key := str(target.get("station_id", target.get("id", "")))
	var spec: Dictionary = Registry.BUILD_PIECES.get(key.get_slice("@", 0), {})
	if not spec.has("station"):
		return target
	# Don't append to the original permanent interaction's label across frames.
	var result := target.duplicate()
	var w = GameState.workshop
	result.label = "%s · %s" % [target.label, w.status(key)]
	return result


static func can_dismantle(engine: BuildingEngine, pid: int, keys: Dictionary) -> bool:
	if not engine.pieces.has(pid):
		return false
	if keys.is_empty():
		return true
	# Predict the live BFS collapse without modifying any of the original records.
	var scratch := BuildingEngine.new()
	scratch.pieces = engine.pieces.duplicate(true)
	var affected: Array[int] = scratch.dismantle_piece(pid)
	affected.append(pid)
	var w = GameState.workshop
	for cid: int in affected:
		if keys.has(cid) and w.has_contents(keys[cid]):
			EventBus.notification_pushed.emit("Empty the station queue and tray before dismantling it or its supports.", "#fbbf24")
			return false
	return true


static func direct_cost(piece_type: String, action: String) -> Dictionary:
	var kit := {"Tactical Turret Kit": 1}
	if piece_type == "turret" and GameState.has_materials(kit, action):
		return kit
	return Registry.BUILD_PIECES[piece_type].get("mats", {})
