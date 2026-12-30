extends Control
## Tactical Map Modal [M]: Live top-down 2D sector radar plotting Player, Storm Collapse ring,
## Apex Boss, Extraction Beacons, Vaults, and Lore Terminals alongside POI telemetry.

signal close_requested()
var _body: VBoxContainer
var _radar: Control
var _info: Label
var _world: Node3D = null


class TacticalRadar extends Control:
	var player_pos: Vector3 = Vector3.ZERO
	var player_yaw: float = 0.0
	var storm_radius: float = 760.0
	var in_raid: bool = false
	var boss_pos: Vector3 = Vector3.ZERO
	var boss_alive: bool = false
	var pois: Array[Dictionary] = []
	var dynamic_events: Array[Dictionary] = []

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.025, 0.045, 0.085, 0.96))
		var cx: float = size.x * 0.5
		var cy: float = size.y * 0.5
		var center: Vector2 = Vector2(cx, cy)
		var rad: float = minf(size.x, size.y) * 0.44
		var world_half: float = Registry.MAP_HALF if in_raid else 64.0
		var scale_f: float = rad / maxf(1.0, world_half)

		# Tactical grid & concentric rings
		var grid_col: Color = Color(0.22, 0.74, 0.97, 0.12)
		for g: int in range(-4, 5):
			var gx: float = cx + float(g) * (rad * 0.25)
			var gy: float = cy + float(g) * (rad * 0.25)
			draw_line(Vector2(gx, cy - rad), Vector2(gx, cy + rad), grid_col, 1.0)
			draw_line(Vector2(cx - rad, gy), Vector2(cx + rad, gy), grid_col, 1.0)
		for ring: float in [0.33, 0.66, 1.0]:
			draw_arc(center, rad * ring, 0.0, TAU, 48, Color(0.22, 0.74, 0.97, 0.22), 1.0)

		# Threat Zone Sanctum rings (Tier 3 Red Vaults/Boss, Tier 2 Amber Contested)
		if in_raid:
			draw_arc(center, 96.0 * scale_f, 0.0, TAU, 48, Color(0.98, 0.75, 0.14, 0.28), 1.4)
			draw_arc(center, 42.0 * scale_f, 0.0, TAU, 36, Color(0.29, 0.87, 0.50, 0.28), 1.2)
			var b_pt: Vector2 = center + WorldDetails.BOSS_SANCTUM_XZ * scale_f
			draw_arc(b_pt, 34.0 * scale_f, 0.0, TAU, 32, Color(0.98, 0.44, 0.52, 0.50), 1.6)
			for vxz: Vector2 in WorldDetails.VAULT_XZS:
				var v_pt: Vector2 = center + vxz * scale_f
				draw_arc(v_pt, 24.0 * scale_f, 0.0, TAU, 24, Color(0.98, 0.44, 0.52, 0.42), 1.4)
			var sr: float = clampf(storm_radius * scale_f, 4.0, rad)
			draw_arc(center, sr, 0.0, TAU, 64, UiTheme.ACCENT_RED, 2.2)

		# POIs
		for it: Dictionary in pois:
			var pos: Vector3 = it.get("pos", Vector3.ZERO)
			var kind: String = str(it.get("kind", ""))
			var pt: Vector2 = center + Vector2(pos.x, pos.z) * scale_f
			pt.x = clampf(pt.x, 8.0, size.x - 8.0)
			pt.y = clampf(pt.y, 8.0, size.y - 8.0)
			if kind == "extract":
				var tri: PackedVector2Array = PackedVector2Array([pt + Vector2(0, -6), pt + Vector2(5, 4), pt + Vector2(-5, 4)])
				draw_colored_polygon(tri, UiTheme.ACCENT_GREEN)
			elif kind == "vault":
				if GameState.is_npc_passive_active("jett"):
					draw_arc(pt, 8.5, 0.0, TAU, 16, UiTheme.BORDER_CYAN, 1.5)
					draw_rect(Rect2(pt - Vector2(5, 5), Vector2(10, 10)), UiTheme.ACCENT_AMBER)
					draw_rect(Rect2(pt - Vector2(5, 5), Vector2(10, 10)), Color.WHITE, false, 1.2)
			elif kind == "drop_pod":
				var star: PackedVector2Array = PackedVector2Array([pt + Vector2(0, -6), pt + Vector2(6, 0), pt + Vector2(0, 6), pt + Vector2(-6, 0)])
				draw_colored_polygon(star, UiTheme.ACCENT_AMBER)
			elif kind == "lore":
				draw_circle(pt, 3.5, UiTheme.ACCENT_PURPLE)
			else:
				draw_circle(pt, 2.5, Color(0.58, 0.72, 0.85, 0.65))

		# Live RaidDirector Dynamic Events
		for ev: Dictionary in dynamic_events:
			if bool(ev.get("completed", false)):
				continue
			var epos: Vector3 = ev.get("pos", Vector3.ZERO)
			var ept: Vector2 = center + Vector2(epos.x, epos.z) * scale_f
			ept.x = clampf(ept.x, 10.0, size.x - 10.0)
			ept.y = clampf(ept.y, 10.0, size.y - 10.0)
			var ecol: Color = Color.html(str(ev.get("color", "#fbbf24")))
			draw_arc(ept, 10.5, 0.0, TAU, 20, ecol, 1.8)
			var dia_e: PackedVector2Array = PackedVector2Array([
				ept + Vector2(0, -6), ept + Vector2(6, 0), ept + Vector2(0, 6), ept + Vector2(-6, 0),
			])
			draw_colored_polygon(dia_e, ecol)
			draw_circle(ept, 2.2, Color.WHITE)

		# Apex Boss marker
		if in_raid and boss_alive:
			var bp: Vector2 = center + Vector2(boss_pos.x, boss_pos.z) * scale_f
			var dia: PackedVector2Array = PackedVector2Array([
				bp + Vector2(0, -7), bp + Vector2(7, 0), bp + Vector2(0, 7), bp + Vector2(-7, 0),
			])
			draw_colored_polygon(dia, UiTheme.ACCENT_RED)

		# Player chevron
		var pp: Vector2 = center + Vector2(player_pos.x, player_pos.z) * scale_f
		pp.x = clampf(pp.x, 8.0, size.x - 8.0)
		pp.y = clampf(pp.y, 8.0, size.y - 8.0)
		draw_circle(pp, 5.0, UiTheme.BORDER_CYAN)
		draw_circle(pp, 2.2, Color.WHITE)

		# Border frame
		draw_rect(rect, UiTheme.BORDER_MUTED, false, 1.5)


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"TACTICAL SECTOR MAP [M]",
		func() -> void: close_requested.emit(),
		"LIVE RADAR  •  3-TIER THREAT ZONES  •  DYNAMIC EVENTS  •  JETT SCOUT INTEL",
		UiTheme.ACCENT_TEAL
	)
	var radar_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_TEAL, UiTheme.BG_CARD, 8, 8, 2)
	_body.add_child(radar_card)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	radar_card.add_child(rv)

	_radar = TacticalRadar.new()
	_radar.custom_minimum_size = Vector2(0, 220)
	_radar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_child(_radar)

	var legend: HFlowContainer = HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 8)
	legend.add_theme_constant_override("v_separation", 4)
	rv.add_child(legend)
	legend.add_child(UiTheme.make_badge("● YOU", UiTheme.BORDER_CYAN, 10))
	legend.add_child(UiTheme.make_badge("▲ EXTRACT", UiTheme.ACCENT_GREEN, 10))
	legend.add_child(UiTheme.make_badge("◆ BOSS (T3 RED)", UiTheme.ACCENT_RED, 10))
	legend.add_child(UiTheme.make_badge("■ VAULT (T3 RED)", UiTheme.ACCENT_AMBER, 10))
	legend.add_child(UiTheme.make_badge("⚡ LIVE EVENT", UiTheme.ACCENT_AMBER, 10))
	legend.add_child(UiTheme.make_badge("● LORE", UiTheme.ACCENT_PURPLE, 10))

	var info_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
	_body.add_child(info_card)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_card.add_child(_info)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	refresh_ui()


func refresh_ui() -> void:
	var r: TacticalRadar = _radar as TacticalRadar
	if not is_instance_valid(_world):
		_info.text = "No active sector loaded."
		return
	var p_var: Variant = _world.get("player")
	var ppos: Vector3 = (p_var as Node3D).global_position if is_instance_valid(p_var) else Vector3.ZERO
	r.player_pos = ppos
	r.in_raid = GameState.in_raid
	r.pois.clear()
	r.dynamic_events.clear()
	r.boss_alive = false

	if not GameState.in_raid:
		_info.text = "LOCATION: Home Citadel Sky-Sanctuary\nPlayer Coords: (%.1f, %.1f)\nJETT SCOUT PASSIVE: Active — Hidden Vault coordinates will be revealed on your tactical map in every Raid Sector." % [ppos.x, ppos.z]
		r.queue_redraw()
		return

	var rl: RaidLoop = _world.get("raid_loop")
	r.storm_radius = rl.storm_radius if rl != null else 760.0
	var boss_var: Variant = _world.get("boss")
	var btxt: String = "DEFEATED"
	if is_instance_valid(boss_var) and boss_var.alive:
		var boss: Node3D = boss_var
		r.boss_alive = true
		r.boss_pos = boss.global_position
		btxt = "%s at (%.0f, %.0f) — Dist: %.0fm" % [str(boss.boss_spec.get("name", "Boss")), boss.global_position.x, boss.global_position.z, ppos.distance_to(boss.global_position)]
	var jett_active: bool = GameState.is_npc_passive_active("jett")
	var t_tier: int = WorldDetails.get_threat_tier(ppos)
	var t_info: Dictionary = WorldDetails.get_threat_zone_info(t_tier)
	var haul_val: int = (
		InventoryEngine.compute_bag_value(GameState.raid_bag)
		+ InventoryEngine.compute_bag_value(GameState.safe_pocket)
		+ InventoryEngine.compute_bag_value(GameState.material_pouch)
	)
	var cw: Dictionary = GameState.get_carry_weight_info()
	var mode_spec: Dictionary = GameState.get_active_raid_mode_spec()
	var lines: Array[String] = [
		"SECTOR: %s (%s · %s) | Weather: %s" % [str(Registry.get_biome(GameState.get_active_biome_id())["name"]), str(mode_spec.get("name", "Tactical Extraction")), GameState.get_active_difficulty(), GameState.current_weather],
		"THREAT ZONE: %s  |  HAUL: $%d cr  |  WEIGHT: %.1f/%.0fkg (%s)" % [str(t_info["label"]), haul_val, float(cw["weight_kg"]), float(cw["max_kg"]), str(cw["state"])],
		"Player Pos: (%.1f, %.1f) | Storm Radius: %.0fm | Heat: %.0f%%" % [ppos.x, ppos.z, r.storm_radius, rl.heat if rl != null else 0.0],
		"APEX BOSS: %s" % btxt,
		"JETT SCOUT PASSIVE: %s" % ("ACTIVE — Hidden Vaults Revealed" if jett_active else "Inactive"),
	]
	var rd_var: Variant = _world.get("raid_director")
	if rd_var != null:
		var evs_var: Variant = rd_var.get("active_events")
		if evs_var is Array and not (evs_var as Array).is_empty():
			lines.append("\nACTIVE DYNAMIC RAID EVENTS:")
			for ev: Variant in (evs_var as Array):
				if ev is Dictionary and not bool((ev as Dictionary).get("completed", false)):
					var evd: Dictionary = ev as Dictionary
					r.dynamic_events.append(evd)
					var epos: Vector3 = evd.get("pos", Vector3.ZERO)
					lines.append(" ⚡ %s [%s] — (%.0f, %.0f) [%.0fm]" % [str(evd.get("title", "EVENT")), str(evd.get("status", "ACTIVE")), epos.x, epos.z, ppos.distance_to(epos)])
	lines.append("\nCONDITIONAL EXTRACTION POINTS (4):")
	if _world.has_method("get_extraction_status_list"):
		var exfils: Array = _world.call("get_extraction_status_list")
		for ex: Dictionary in exfils:
			lines.append(" ▲ %s [%s · %s] — %.0fm  |  %s" % [
				str(ex["name"]), str(ex["status"]), str(ex["mult_text"]), float(ex["dist"]), str(ex["req_text"]),
			])
	lines.append("\nVAULTS & SECTOR POINTS OF INTEREST:")
	var inters: Variant = _world.get("interactables")
	if inters is Array:
		for it: Dictionary in inters:
			if bool(it.get("used", false)):
				continue
			var ikind: String = str(it.get("kind", ""))
			if ikind == "vault" and not jett_active:
				continue
			r.pois.append(it)
			if ikind == "extract":
				continue
			var pos: Vector3 = it.get("pos", Vector3.ZERO)
			var prefix: String = "[SCOUT VAULT] " if ikind == "vault" else ""
			lines.append(" • %s%s — (%.0f, %.0f) [%.0fm]" % [prefix, str(it.get("label", ikind)), pos.x, pos.z, ppos.distance_to(pos)])
	_info.text = "\n".join(lines)
	r.queue_redraw()
