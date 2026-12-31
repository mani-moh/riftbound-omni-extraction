class_name ContraptionEngine
extends RefCounted
## Modular Ground & Aerial Contraption physics spec aggregator and kinematic solver.


static func recall_refund(paid: Dictionary) -> Dictionary:
	var refund := {}
	for material: String in paid:
		var qty := floori(int(paid[material]) * 0.5)
		if qty > 0:
			refund[material] = qty
	return refund


static func compute_rig_specs(parts: Array) -> Dictionary:
	var total_mass: float = 0.0
	var total_hp: float = 0.0
	var drive_force: float = 0.0
	var max_speed: float = 12.0
	var thruster_force: float = 0.0
	var thruster_draw: float = 0.0
	var battery_cap: float = 40.0
	var battery_regen: float = 2.5
	var solar_regen: float = 0.0
	var shield_capacity: float = 0.0
	var ram_mult: float = 1.0
	var recoil_red: float = 0.0
	var cargo_bonus: int = 0
	var cargo_pod_count: int = 0
	var vertical_lift: float = 0.0
	var glide_lift: float = 0.0
	var has_seat: bool = false
	var drill_count: int = 0
	var turret_count: int = 0
	var wheel_count: int = 0

	for p: Variant in parts:
		var ptype: String = str(p.get("type", "")) if p is Dictionary else str(p)
		var spec: Dictionary = Registry.BUILD_PIECES.get(ptype, {})
		if spec.is_empty():
			continue
		total_mass += float(spec.get("mass", 45.0))
		total_hp += float(spec.get("hp", 150.0))
		match ptype:
			"power_wheel":
				wheel_count += 1
				drive_force += float(spec["drive_force"])
				max_speed = maxf(max_speed, float(spec["max_speed"]))
			"rocket_thruster":
				thruster_force += float(spec["thrust"])
				thruster_draw += float(spec["power_draw"])
			"driver_seat":
				has_seat = true
			"rift_battery":
				battery_cap += float(spec["capacity"])
				battery_regen += float(spec["regen"])
			"solar_panel":
				solar_regen += float(spec.get("power_gen", 0.0)) * 0.1
			"shield_gen":
				shield_capacity += 40.0
			"ram_bumper":
				ram_mult = maxf(ram_mult, float(spec["ram_mult"]))
				recoil_red = maxf(recoil_red, float(spec["recoil_red"]))
			"cargo_pod":
				cargo_pod_count += 1
				cargo_bonus += int(spec["bag_bonus"])
			"lift_balloon":
				vertical_lift += float(spec["lift"])
			"glider_wing":
				glide_lift += float(spec["glide_lift"])
			"mining_drill":
				drill_count += 1
			"vehicle_turret":
				turret_count += 1

	battery_regen += solar_regen
	return {
		"mass": maxf(250.0, total_mass),
		"max_hp": maxf(200.0, total_hp),
		"drive_force": drive_force,
		"max_speed": max_speed + (6.0 if thruster_force > 0.0 else 0.0),
		"thruster_force": thruster_force,
		"thruster_draw": thruster_draw,
		"battery_cap": battery_cap,
		"battery_regen": battery_regen,
		"solar_regen": solar_regen,
		"shield_capacity": shield_capacity,
		"ram_mult": ram_mult,
		"recoil_red": recoil_red,
		"cargo_bonus": cargo_bonus,
		"cargo_pod_count": cargo_pod_count,
		"cargo_slot_bonus": cargo_pod_count * 4,
		"vertical_lift": vertical_lift,
		"glide_lift": glide_lift,
		"is_aerial": vertical_lift > 0.0 or glide_lift > 0.0,
		"has_seat": has_seat,
		"wheel_count": wheel_count,
		"drill_count": drill_count,
		"turret_count": turret_count,
	}


static func step_kinematics(state: Dictionary, specs: Dictionary, throttle: float, steer: float, boost: bool, climb: float, delta: float) -> void:
	var mass: float = float(specs["mass"])
	var battery: float = float(state.get("battery", float(specs["battery_cap"])))
	var had_power := battery > 0.0
	var max_bat: float = float(specs["battery_cap"])
	var regen: float = float(specs["battery_regen"])
	var vel: Vector3 = state.get("velocity", Vector3.ZERO)
	var yaw: float = float(state.get("yaw", 0.0))

	yaw -= steer * 2.1 * delta
	state["yaw"] = yaw
	var forward: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))

	var accel: float = (float(specs["drive_force"]) / mass) * throttle
	if bool(specs["is_aerial"]) and absf(accel) < 4.0 and absf(throttle) > 0.1:
		accel = 11.0 * throttle
	if boost and float(specs["thruster_force"]) > 0.0 and battery > 2.0:
		accel += float(specs["thruster_force"]) / mass
		battery = maxf(0.0, battery - float(specs["thruster_draw"]) * delta)
	else:
		battery = minf(max_bat, battery + regen * delta)

	var horiz: Vector3 = Vector3(vel.x, 0.0, vel.z)
	horiz += forward * accel * delta
	var drag := 3.2 if absf(throttle) < 0.01 else 0.6
	horiz *= maxf(0.0, 1.0 - drag * delta)
	var max_spd: float = float(specs["max_speed"]) * (1.35 if boost else 1.0)
	if horiz.length() > max_spd:
		horiz = horiz.normalized() * max_spd

	var vy: float = vel.y
	if bool(specs["is_aerial"]):
		var lift_powered := had_power
		var lift_accel: float = (float(specs["vertical_lift"]) / mass) * 1.4
		vy += ((climb * maxf(8.0, lift_accel)) if lift_powered else 0.0) - (3.5 / maxf(1.0, float(specs["glide_lift"]))) * delta
		if lift_powered and absf(climb) > 0.1:
			battery = maxf(0.0, battery - 4.0 * absf(climb) * delta)
		vy = clampf(vy, -12.0, 14.0)
	else:
		vy -= 18.0 * delta

	state["velocity"] = Vector3(horiz.x, vy, horiz.z)
	state["battery"] = minf(max_bat, battery + float(specs.get("solar_regen", 0.0)) * delta)
	state["speed"] = horiz.length()
