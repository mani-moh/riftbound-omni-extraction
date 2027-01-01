extends Control
## Full-viewport screen-centered Dynamic Crosshair, Scope Overlay (Sniper / DMR / Thermal 3x),
## Reload Arc, Hitmarker / Crit / Kill Marker, and Low-Health Edge Vignette renderer.

var _state: Dictionary = {}
var _display_gap: float = 10.0
var _hit_timer: float = 0.0
var _hit_is_crit: bool = false
var _hit_is_kill: bool = false
var _hp_ratio: float = 1.0
var _damage_flash: float = 0.0
var _incoming_damage_timer: float = 0.0
var _incoming_damage_direction: Vector2 = Vector2.ZERO
var _incoming_damage_shield: float = 0.0
var _incoming_damage_health: float = 0.0
var _incoming_damage_environmental: bool = false
var _camera_yaw: float = 0.0
var _damage_audio_cooldown: float = 0.0
var _damage_flash_color: Color = UiTheme.ACCENT_RED


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.damage_dealt.connect(_on_damage_dealt)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.player_damage_resolved.connect(_on_player_damage_resolved)


static func source_direction_to_screen(source_dir: Vector3, camera_yaw: float) -> Vector2:
	var flat: Vector3 = Vector3(source_dir.x, 0.0, source_dir.z)
	if flat.length_squared() < 0.0001:
		return Vector2.ZERO
	flat = flat.normalized()
	var right: Vector3 = Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))
	var forward: Vector3 = Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))
	return Vector2(flat.dot(right), -flat.dot(forward)).normalized()


func _on_player_damage_resolved(shield_damage: float, health_damage: float, source_dir: Vector3, is_environmental: bool) -> void:
	if shield_damage <= 0.0 and health_damage <= 0.0:
		return
	_incoming_damage_timer = 0.55 if health_damage > 0.0 else 0.40
	_incoming_damage_shield = shield_damage
	_incoming_damage_health = health_damage
	_incoming_damage_environmental = is_environmental
	_incoming_damage_direction = Vector2.ZERO if is_environmental else source_direction_to_screen(source_dir, _camera_yaw)
	_damage_flash = maxf(_damage_flash, 0.22 if health_damage > 0.0 else 0.12)
	_damage_flash_color = UiTheme.ACCENT_AMBER if is_environmental else (UiTheme.ACCENT_RED if health_damage > 0.0 else UiTheme.BORDER_CYAN)
	if _damage_audio_cooldown <= 0.0:
		if is_environmental:
			AudioManager.play_sfx("player_environment_hit")
			_damage_audio_cooldown = 0.22
		elif health_damage > 0.0:
			AudioManager.play_sfx("player_health_hit")
			_damage_audio_cooldown = 0.12
		elif shield_damage > 0.0:
			AudioManager.play_sfx("player_shield_hit")
			_damage_audio_cooldown = 0.12
	queue_redraw()


func _on_damage_dealt(_target_id: int, _amount: float, _element: String, is_crit: bool, _world_pos: Vector3, is_player: bool) -> void:
	if is_player:
		_damage_flash = 0.32
		queue_redraw()
		return
	_hit_timer = 0.24 if is_crit else 0.15
	_hit_is_crit = is_crit
	_hit_is_kill = false
	queue_redraw()


func _on_enemy_killed(_eid: int, _arch: String, _fac: String, _world_pos: Vector3, _is_boss: bool) -> void:
	_hit_timer = 0.30
	_hit_is_crit = true
	_hit_is_kill = true
	queue_redraw()


func update_state(state: Dictionary, delta: float, hp_ratio: float = 1.0) -> void:
	_state = state
	_hp_ratio = clampf(hp_ratio, 0.0, 1.0)
	_camera_yaw = float(state.get("camera_yaw", _camera_yaw))
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 1.4)
	if _incoming_damage_timer > 0.0:
		_incoming_damage_timer = maxf(0.0, _incoming_damage_timer - delta)
	_damage_audio_cooldown = maxf(0.0, _damage_audio_cooldown - delta)
	var half_h: float = maxf(1.0, size.y * 0.5)
	var fov_deg: float = clampf(float(_state.get("fov", 72.0)), 10.0, 120.0)
	var spread_rad: float = float(_state.get("spread_rad", 0.015))
	var target_gap: float = clampf(tan(spread_rad) / maxf(0.08, tan(deg_to_rad(fov_deg) * 0.5)) * half_h, 4.5, 92.0)
	_display_gap = lerpf(_display_gap, target_gap, minf(1.0, delta * 18.0))
	queue_redraw()


func _draw() -> void:
	if _damage_flash > 0.01 or _hp_ratio < 0.30:
		_draw_damage_vignette()
	if _incoming_damage_timer > 0.0:
		_draw_incoming_damage_direction()
	if _state.is_empty():
		return
	var can_aim: bool = bool(_state.get("can_aim", false))
	var center: Vector2 = size * 0.5
	var ads_blend: float = float(_state.get("ads_blend", 0.0))
	var scoped: bool = bool(_state.get("scoped", false))

	if _state.has("pin") and not scoped and _incoming_damage_timer<=0.0:
		var pt: Vector2 = _state.pin
		var safe := UiTheme.get_display_safe_rect(self,size)
		var tip := pt.clamp(safe.position+safe.size*0.18,safe.end-safe.size*0.18)
		if tip.distance_to(center)<44: tip.y = center.y-50
		if not safe.has_point(pt):
			var d := (pt-center).normalized()
			draw_colored_polygon(PackedVector2Array([tip+d*12,tip-d*6+d.orthogonal()*7,tip-d*6-d.orthogonal()*7]),UiTheme.ACCENT_AMBER)
		else:
			draw_arc(tip,10,0,TAU,4,Color.BLACK,5,true)
			draw_arc(tip,10,0,TAU,4,UiTheme.ACCENT_AMBER,2.5,true)
	if scoped and can_aim:
		var scope_alpha: float = clampf((ads_blend - 0.65) / 0.35, 0.0, 1.0)
		_draw_scope_overlay(center, scope_alpha)
	elif can_aim:
		_draw_dynamic_crosshair(center, ads_blend)

	if _hit_timer > 0.0:
		_draw_hitmarker(center)


func _draw_incoming_damage_direction() -> void:
	if _incoming_damage_environmental or _incoming_damage_direction.is_zero_approx():
		return
	var life: float = clampf(_incoming_damage_timer / 0.55, 0.0, 1.0)
	var direction: Vector2 = _incoming_damage_direction
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.43
	var tip: Vector2 = center + direction * radius
	var inward: Vector2 = -direction
	var side: Vector2 = Vector2(-inward.y, inward.x)
	var half_width: float = 17.0
	var depth: float = 26.0
	var points: PackedVector2Array = PackedVector2Array([
		tip,
		tip + inward * depth + side * half_width,
		tip + inward * depth * 0.62,
		tip + inward * depth - side * half_width,
	])
	var is_health_hit: bool = _incoming_damage_health > 0.0
	var color: Color = UiTheme.ACCENT_RED if is_health_hit else UiTheme.BORDER_CYAN
	color.a = life
	draw_colored_polygon(points, Color(0.01, 0.025, 0.05, 0.88 * life))
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), color, 3.0, true)
	var font: Font = UiTheme.get_bold_font()
	if font != null:
		var label: String = "HEALTH HIT" if is_health_hit else "SHIELD HIT"
		var label_pos: Vector2 = tip + inward * 36.0 + Vector2(-36.0, 0.0)
		draw_string(font, label_pos + Vector2(1.0, 1.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiTheme.font_size(12), Color(0.0, 0.0, 0.0, life))
		draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiTheme.font_size(12), color)


func _draw_damage_vignette() -> void:
	var low_a: float = clampf((0.30 - _hp_ratio) / 0.30, 0.0, 1.0) * 0.28
	var a: float = clampf(maxf(_damage_flash, low_a), 0.0, 0.42)
	if a <= 0.005:
		return
	var col: Color = _damage_flash_color
	col.a = a
	var edge: float = minf(size.x, size.y) * 0.045
	draw_rect(Rect2(0, 0, size.x, edge), col)
	draw_rect(Rect2(0, size.y - edge, size.x, edge), col)
	draw_rect(Rect2(0, edge, edge, size.y - edge * 2.0), col)
	draw_rect(Rect2(size.x - edge, edge, edge, size.y - edge * 2.0), col)


func _draw_dynamic_crosshair(center: Vector2, ads_blend: float) -> void:
	var reloading: bool = bool(_state.get("reloading", false))
	var is_melee: bool = bool(_state.get("is_melee", false))
	var build_mode: bool = bool(_state.get("build_mode", false))
	var w_class: String = str(_state.get("weapon_class", "Rifle"))
	var elem_col: Color = _state.get("element_color", Color.WHITE)
	var main_col: Color = Color(1.0, 1.0, 1.0, 0.94).lerp(elem_col, 0.22)
	var outline_col: Color = Color(0.0, 0.0, 0.0, 0.80)

	if build_mode:
		var b: float = 12.0
		var s: float = 5.0
		var bc: Color = UiTheme.BORDER_CYAN
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner: Vector2 = center + Vector2(sx * b, sy * b)
				draw_line(corner, corner + Vector2(-sx * s, 0.0), outline_col, 3.5)
				draw_line(corner, corner + Vector2(0.0, -sy * s), outline_col, 3.5)
				draw_line(corner, corner + Vector2(-sx * s, 0.0), bc, 1.8)
				draw_line(corner, corner + Vector2(0.0, -sy * s), bc, 1.8)
		draw_circle(center, 2.0, bc)
		return

	if reloading:
		var rp: float = clampf(float(_state.get("reload_progress", 0.0)), 0.0, 1.0)
		draw_arc(center, 16.0, 0.0, TAU, 36, Color(0.0, 0.0, 0.0, 0.58), 4.0)
		draw_arc(center, 16.0, -PI * 0.5, -PI * 0.5 + TAU * rp, 36, UiTheme.BORDER_CYAN, 2.4)
		draw_circle(center, 2.0, Color(1.0, 1.0, 1.0, 0.78))
		return

	if is_melee:
		var r: float = 8.5
		var pts: PackedVector2Array = PackedVector2Array([
			center + Vector2(0.0, -r), center + Vector2(r, 0.0),
			center + Vector2(0.0, r), center + Vector2(-r, 0.0), center + Vector2(0.0, -r),
		])
		draw_polyline(pts, outline_col, 3.2, true)
		draw_polyline(pts, elem_col.lightened(0.35), 1.6, true)
		draw_circle(center, 2.0, Color.WHITE)
		return

	# Center precision dot (exact camera center)
	draw_circle(center, 2.8, outline_col)
	draw_circle(center, 1.6, main_col)

	var tick_alpha: float = lerpf(0.92, 0.32, ads_blend)
	var t_col: Color = Color(main_col.r, main_col.g, main_col.b, tick_alpha)
	var o_col: Color = Color(0.0, 0.0, 0.0, tick_alpha * 0.85)
	var gap: float = _display_gap

	if w_class == "Shotgun":
		var ring_r: float = clampf(gap, 14.0, 68.0)
		draw_arc(center, ring_r, 0.0, TAU, 36, o_col, 3.0)
		draw_arc(center, ring_r, 0.0, TAU, 36, t_col, 1.5)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var p0: Vector2 = center + dir * (ring_r - 3.0)
			var p1: Vector2 = center + dir * (ring_r + 5.0)
			draw_line(p0, p1, o_col, 3.0)
			draw_line(p0, p1, t_col, 1.5)
		return

	var tick_len: float = lerpf(9.0, 5.5, ads_blend)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var p0: Vector2 = center + dir * gap
		var p1: Vector2 = center + dir * (gap + tick_len)
		draw_line(p0, p1, o_col, 3.4)
		draw_line(p0, p1, t_col, 1.7)


func _draw_scope_overlay(center: Vector2, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var style: String = str(_state.get("scope_style", "sniper"))
	var radius: float = minf(size.x, size.y) * 0.41
	var bg_col: Color = Color(0.01, 0.02, 0.04, 0.96 * alpha)

	var segs: int = 56
	var outer_r: float = maxf(size.x, size.y) * 1.15
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var quad: PackedVector2Array = PackedVector2Array([
			center + Vector2(cos(a0), sin(a0)) * radius,
			center + Vector2(cos(a1), sin(a1)) * radius,
			center + Vector2(cos(a1), sin(a1)) * outer_r,
			center + Vector2(cos(a0), sin(a0)) * outer_r,
		])
		draw_colored_polygon(quad, bg_col)

	if style == "thermal":
		draw_circle(center, radius, Color(0.02, 0.22, 0.30, 0.16 * alpha))

	var rim_col: Color = Color("#22d3ee") if style == "thermal" else Color("#94a3b8")
	rim_col.a = 0.65 * alpha
	draw_arc(center, radius, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.9 * alpha), 6.0)
	draw_arc(center, radius, 0.0, TAU, 64, rim_col, 2.0)

	var line_col: Color = Color(0.05, 0.08, 0.12, 0.88 * alpha)
	var accent: Color = Color("#f59e0b") if style == "thermal" else (Color("#38bdf8") if style == "dmr" else Color("#ef4444"))
	accent.a = 0.95 * alpha

	if style == "dmr":
		draw_line(center + Vector2(-radius, 0.0), center + Vector2(-18.0, 0.0), line_col, 2.0)
		draw_line(center + Vector2(18.0, 0.0), center + Vector2(radius, 0.0), line_col, 2.0)
		draw_line(center + Vector2(0.0, 18.0), center + Vector2(0.0, radius), line_col, 2.0)
		var chev: PackedVector2Array = PackedVector2Array([
			center + Vector2(-9.0, 9.0), center, center + Vector2(9.0, 9.0),
		])
		draw_polyline(chev, Color(0.0, 0.0, 0.0, 0.8 * alpha), 3.6, true)
		draw_polyline(chev, accent, 2.0, true)
		for idx: int in range(1, 5):
			var y_off: float = float(idx) * 26.0
			var w: float = maxf(4.0, 16.0 - float(idx) * 2.5)
			draw_line(center + Vector2(-w, y_off), center + Vector2(w, y_off), accent, 1.5)
	elif style == "thermal":
		var br: float = radius * 0.42
		var bl: float = 22.0
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var c: Vector2 = center + Vector2(sx * br, sy * br)
				draw_line(c, c + Vector2(-sx * bl, 0.0), rim_col, 2.2)
				draw_line(c, c + Vector2(0.0, -sy * bl), rim_col, 2.2)
		draw_line(center + Vector2(-radius, 0.0), center + Vector2(-14.0, 0.0), rim_col, 1.4)
		draw_line(center + Vector2(14.0, 0.0), center + Vector2(radius, 0.0), rim_col, 1.4)
		draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, -14.0), rim_col, 1.4)
		draw_line(center + Vector2(0.0, 14.0), center + Vector2(0.0, radius), rim_col, 1.4)
		draw_circle(center, 3.0, accent)
		draw_arc(center, 11.0, 0.0, TAU, 24, accent, 1.4)
	else:
		draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), line_col, 1.5)
		draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), line_col, 1.5)
		var post_start: float = radius * 0.52
		draw_line(center + Vector2(-radius, 0.0), center + Vector2(-post_start, 0.0), line_col, 4.5)
		draw_line(center + Vector2(post_start, 0.0), center + Vector2(radius, 0.0), line_col, 4.5)
		draw_line(center + Vector2(0.0, post_start), center + Vector2(0.0, radius), line_col, 4.5)
		for m: int in range(1, 5):
			var off: float = float(m) * (radius * 0.11)
			draw_line(center + Vector2(-off, -4.5), center + Vector2(-off, 4.5), line_col, 1.5)
			draw_line(center + Vector2(off, -4.5), center + Vector2(off, 4.5), line_col, 1.5)
			draw_line(center + Vector2(-4.5, off), center + Vector2(4.5, off), line_col, 1.5)
			draw_line(center + Vector2(-4.5, -off), center + Vector2(4.5, -off), line_col, 1.5)
		draw_circle(center, 2.5, accent)

	var font: Font = UiTheme.get_bold_font()
	if font == null:
		font = ThemeDB.fallback_font
	if font != null:
		var dist_m: float = float(_state.get("aim_distance", 0.0))
		var tag: String = "THERMAL 3x  |  %.1fm" % dist_m if style == "thermal" else ("DMR 2.2x  |  %.1fm" % dist_m if style == "dmr" else "RAIL 3.5x  |  %.1fm" % dist_m)
		var txt_pos: Vector2 = center + Vector2(radius * 0.18, radius * 0.62)
		draw_string(font, txt_pos + Vector2(1.0, 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.font_size(14), Color(0.0, 0.0, 0.0, 0.85 * alpha))
		draw_string(font, txt_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.font_size(14), accent)


func _draw_hitmarker(center: Vector2) -> void:
	var a: float = clampf(_hit_timer / 0.16, 0.0, 1.0)
	var col: Color = Color("#ef4444") if _hit_is_kill else (Color("#fbbf24") if _hit_is_crit else Color.WHITE)
	col.a = a
	var out_col: Color = Color(0.0, 0.0, 0.0, a * 0.8)
	var inner: float = 6.0 if not _hit_is_crit else 7.0
	var outer: float = 14.0 if not _hit_is_crit else 20.0
	var thick: float = 2.0 if not _hit_is_crit else 2.8
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var d: Vector2 = Vector2(sx, sy).normalized()
			draw_line(center + d * inner, center + d * outer, out_col, thick + 2.0)
			draw_line(center + d * inner, center + d * outer, col, thick)
	if _hit_is_kill:
		draw_arc(center, 11.0, 0.0, TAU, 24, col, 1.5)
