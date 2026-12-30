extends Node3D
## Companion controller supporting all 6 companions (None, Robo-Dog, Mini-Drone, Crystal Fox, Hover-Cat, Wolf).

var companion_id: String = "robo_dog"
var _attack_timer: float = 0.0


func _ready() -> void:
	rebuild_companion()


func rebuild_companion() -> void:
	companion_id = GameState.equipped_companion
	for c: Node in get_children():
		c.queue_free()
	if companion_id == "none" or not Registry.COMPANIONS.has(companion_id):
		visible = false
		return
	visible = true
	var spec: Dictionary = Registry.COMPANIONS[companion_id]
	var col: Color = Color.html(str(spec["color"]))
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.65, 0.55, 0.85)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.55, 0.0)
	mi.material_override = ArchitecturalKit.make_mat(col, 0.35, 0.45, col, 0.55)
	add_child(mi)


func tick_companion(delta: float, player: Node3D, enemies: Array) -> void:
	if not visible or not is_instance_valid(player):
		return
	var target_pos: Vector3 = player.global_position + player.global_transform.basis.x * 2.1 + Vector3(0.0, 0.25, 0.0)
	global_position = global_position.lerp(target_pos, minf(1.0, delta * 5.0))

	var spec: Dictionary = Registry.COMPANIONS.get(companion_id, {})
	if spec.has("shield_regen") and player.has_method("refresh_stats_from_state"):
		player.shield = minf(player.max_shield, player.shield + float(spec["shield_regen"]) * delta)

	_attack_timer -= delta
	if _attack_timer <= 0.0 and spec.has("dmg"):
		var rng: float = float(spec.get("range", 24.0))
		for e: Variant in enemies:
			if is_instance_valid(e) and e.alive and global_position.distance_to(e.global_position) <= rng:
				e.apply_hit(float(spec["dmg"]), "Shock", false, {})
				_attack_timer = 1.4
				break
