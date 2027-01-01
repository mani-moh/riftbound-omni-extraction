extends Node3D
## Companion controller supporting all 6 companions with bounded run-local support state.

var companion_id: String = "robo_dog"
var _attack_timer: float = 0.0
var _recovery_timer: float = 0.0
var max_health: float = 100.0
var health: float = 100.0
var downed: bool = false
var command_mode: String = "follow"


func _ready() -> void:
	rebuild_companion()


func rebuild_companion() -> void:
	companion_id = GameState.equipped_companion
	_attack_timer = 0.0
	_recovery_timer = 0.0
	downed = false
	command_mode = "follow"
	for c: Node in get_children():
		c.queue_free()
	if companion_id == "none" or not Registry.COMPANIONS.has(companion_id):
		visible = false
		return
	visible = true
	var spec: Dictionary = Registry.COMPANIONS[companion_id]
	max_health = float(spec.get("support_health", 100.0))
	health = max_health
	var col: Color = Color.html(str(spec["color"]))
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.65, 0.55, 0.85)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.55, 0.0)
	mi.material_override = ArchitecturalKit.make_mat(col, 0.35, 0.45, col, 0.55)
	add_child(mi)


func set_command(mode: String) -> bool:
	if mode not in ["follow", "hold", "focus"]:
		return false
	command_mode = mode
	if mode != "focus":
		_focus_target = null
	return true


func cycle_command() -> String:
	var modes := ["follow", "hold", "focus"]
	var next := (modes.find(command_mode) + 1) % modes.size()
	set_command(modes[next])
	return command_mode


var _focus_target: Node3D = null


func take_damage(amount: float) -> void:
	if downed or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if health <= 0.0:
		downed = true
		_recovery_timer = 8.0
		visible = false
		EventBus.notification_pushed.emit("%s is downed • recovery in 8s" % str(Registry.COMPANIONS.get(companion_id, {}).get("name", "Companion")), "#fbbf24")


func _has_line_of_sight(target: CollisionObject3D, player: CollisionObject3D) -> bool:
	if not is_instance_valid(target) or get_world_3d() == null:
		return false
	var from := global_position + Vector3.UP * 0.6
	var to := target.global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [target.get_rid(), player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _legal_hostile(e: Variant, distance_limit: float) -> bool:
	if not is_instance_valid(e) or not e.get("alive") or float(e.get("friendly_timer")) > 0.0:
		return false
	return global_position.distance_to(e.global_position) <= distance_limit


func tick_companion(delta: float, player: Node3D, enemies: Array) -> void:
	if not is_instance_valid(player):
		return
	if downed:
		_recovery_timer -= delta
		if _recovery_timer <= 0.0:
			health = max_health * 0.35
			downed = false
			visible = true
			global_position = player.global_position + Vector3(2.1, 0.25, 0.0)
			EventBus.notification_pushed.emit("%s recovered at 35%% condition" % str(Registry.COMPANIONS.get(companion_id, {}).get("name", "Companion")), "#22d3ee")
		return
	if not visible:
		return
	var spec: Dictionary = Registry.COMPANIONS.get(companion_id, {})
	if command_mode == "follow":
		var target_pos: Vector3 = player.global_position + player.global_transform.basis.x * 2.1 + Vector3(0.0, 0.25, 0.0)
		global_position = global_position.lerp(target_pos, minf(1.0, delta * 5.0))
	elif command_mode == "focus" and is_instance_valid(_focus_target) and bool(_focus_target.get("alive")):
		global_position = global_position.lerp(player.global_position + Vector3(1.8, 0.25, 0.0), minf(1.0, delta * 4.0))

	if spec.has("shield_regen") and player.has_method("refresh_stats_from_state"):
		player.shield = minf(player.max_shield, player.shield + float(spec["shield_regen"]) * delta)

	_attack_timer -= delta
	if _attack_timer > 0.0 or not spec.has("dmg"):
		return
	var attack_range := float(spec.get("range", 24.0))
	var allowed_range := 10.0 if command_mode == "hold" else attack_range
	var chosen: Node3D = null
	var chosen_distance := INF
	for e: Variant in enemies:
		if not _legal_hostile(e, allowed_range):
			continue
		var distance := global_position.distance_to(e.global_position)
		if command_mode == "focus" and is_instance_valid(_focus_target) and e != _focus_target:
			continue
		if distance < chosen_distance:
			chosen = e
			chosen_distance = distance
	if command_mode == "focus" and not is_instance_valid(chosen):
		_focus_target = null
	var chosen_body := chosen as CollisionObject3D
	var player_body := player as CollisionObject3D
	if is_instance_valid(chosen_body) and is_instance_valid(player_body) and _has_line_of_sight(chosen_body, player_body):
		_focus_target = chosen if command_mode == "focus" else _focus_target
		chosen.apply_hit(float(spec["dmg"]), "Shock", false, {})
		_attack_timer = 1.4
