extends RefCounted


func _piece(id: int, kind: String, x: float, wire: int = -1) -> Dictionary:
	return {"id": id, "type": kind, "pos": Vector3(x, 0, 0), "wire_to": wire}


func run(expect: Callable) -> void:
	var p := {1: _piece(1, "solar_panel", 0), 2: _piece(2, "turret", 2),
		3: _piece(3, "shield_gen", 4), 4: _piece(4, "rift_generator", 60)}
	var grid := PowerGridEngine.solve_grid(p)
	expect.call(grid.get("requested") == 35, "Collect all enabled demand before shedding")
	expect.call(grid.powered_count == 1, "An isolated generator cannot subsidize the solar island")
	expect.call(grid.total_gen == 115 and grid.total_draw == 15, "Report generation separately from delivery")
	expect.call(grid.unserved == 20 and grid.networks.size() == 2, "Island shortfall survives global surplus")
	expect.call(grid.networks[0].members == [1, 2, 3], "A network lists both powered and shed consumers")
	expect.call(grid.networks[0].unserved == 20 and grid.networks[1].requested == 0, "Local unserved demand")
	expect.call(p[2].powered and not p[3].powered, "Lowest id wins equal priority")
	expect.call(p[2].reason != p[3].reason and not p[3].reason.is_empty(), "Shed load has a diagnostic")
	expect.call(PowerGridEngine.solve_grid({4:p[4], 3:p[3], 2:p[2], 1:p[1]}) == grid, "Solve ignores insertion order")
	p[3].priority = 0
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[3].powered and not p[2].powered and grid.total_draw == 20, "Explicit priority preempts earlier device")
	p[3].enabled = false
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.requested == 15 and not p[3].powered and p[3].network == 0, "Disabled devices shed demand and clear stale state")
	p[2].pos = Vector3(0, 18.1, 0)
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.unserved == 15 and p[2].network == 0, "Vertical separation breaks a link, not measured demand")
	expect.call(grid.links.is_empty(), "No stale lines on disconnected update")
	expect.call(grid.overclock_mult == Registry.OVERCLOCK_BONUS_MULT, "Preserve overclock contract")
	_topology(expect)
	_wiring(expect)
	_terminal(expect)
	_storage(expect)
	_conservation(expect)


func _topology(expect: Callable) -> void:
	var p := {1: _piece(1, "solar_panel", 0), 2: _piece(2, "solar_panel", 32),
		3: _piece(3, "shield_gen", 16), 4: _piece(4, "turret", 15)}
	var grid := PowerGridEngine.solve_grid(p)
	expect.call(grid.networks.size() == 2 and grid.powered_count == 1, "Overlapping loads cannot bridge sources")
	expect.call(p[3].network == p[1].network, "Equidistant source tie chooses lower endpoint id")
	p[3].pos.x = 17
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[3].network == p[2].network and grid.powered_count == 2, "Auto load follows nearest island")
	p[3].wire_to = 1
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[3].network == p[1].network and grid.unserved == 15, "Manual connection overrides nearest")
	p[5] = _piece(5, "power_junction", 18)
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.networks.size() == 1 and grid.total_draw == 35, "Backbone junction bridges generation at 18m")
	expect.call(grid.links.size() == 4, "Bridge produces one link per non-root")
	p[5].enabled = false
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.networks.size() == 2 and grid.unserved == 15, "Cutting a bridge splits the network")
	p = {1: _piece(1, "solar_panel", 0), 2: _piece(2, "power_relay", 18),
		3: _piece(3, "power_relay", 42), 4: _piece(4, "turret", 66)}
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[4].powered and grid.links.size() == 3, "Relay chain extends by 24m each hop")
	expect.call(grid.links.back() == {"from":p[3].pos, "to":p[4].pos, "from_id":3, "to_id":4}, "Link overlay positions and IDs")
	p[2].pos.x = 18.1
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered and p[3].network == 0, "Unfed relay chain never supplies itself")
	p[2].pos.x = 18
	p[4].pos.x = 66.1
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered and grid.unserved == 15, "No relay overreach")


func _wiring(expect: Callable) -> void:
	var p := {1: _piece(1, "solar_panel", 0), 2: _piece(2, "power_switch", 5, 1),
		3: _piece(3, "power_junction", 9, 2), 4: _piece(4, "turret", 11, 3),
		5: _piece(5, "wall_light", 14), 6: _piece(6, "power_monitor", 12)}
	var grid := PowerGridEngine.solve_grid(p)
	expect.call(p[4].powered and grid.total_draw == 17, "Switched branch and auto light operate together")
	expect.call(p[6].network == p[1].network and grid.powered_count == 2, "Monitor observes network without phantom load")
	p[2].enabled = false
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered and p[3].network == 0, "Manual branch does not bypass disabled parent")
	expect.call(p[5].powered and grid.total_draw == 2, "Independent automatic load survives switch-off")
	p[2].enabled = true
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[4].powered, "Switch restores nested branch")
	p[2].wire_to = 3
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.unserved == 15 and p[2].network == 0, "Manual cycles are not supply paths")
	p[4].wire_to = 5
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered, "A consumer cannot be a wire parent")
	p[4].wire_to = 9999
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[4].network == 0, "Dangling manual wire never reverts to auto")
	p[4].wire_to = -2
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered and p[4].network == 0, "Isolate overrides generator in range")
	p[4].wire_to = 1
	p[4].pos.x = 19
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[4].powered, "Manual wire obeys source range")
	p[1].wire_to = -2
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.total_gen == 0 and grid.total_draw == 0, "Isolated source cannot export")


func _terminal(expect: Callable) -> void:
	expect.call(PowerGridEngine.default_priority("grid_load") == 0, "Extraction priority critical")
	expect.call(PowerGridEngine.default_priority("shield_gen") == 1 and PowerGridEngine.default_priority("healing_beacon") == 1, "Shield and healing default to high")
	expect.call(PowerGridEngine.default_priority("electronics_bench") == 2 and PowerGridEngine.default_priority("wall_light") == 3, "Stations outrank lights")
	var p := {1: _piece(1, "solar_panel", 0), 2: _piece(2, "shield_gen", 2),
		-100: _piece(-100, "grid_load", 24), 3: _piece(3, "electronics_bench", 4)}
	p[2].priority = 0
	var grid := PowerGridEngine.solve_grid(p)
	expect.call(p[-100].powered and not p[2].powered, "Extraction wins critical tie at terminal radius")
	expect.call(p[3].powered and grid.total_draw == 30, "Skip unaffordable load to serve smaller station")
	expect.call(grid.requested == 50 and grid.unserved == 20, "20W extraction included in totals")
	p[-100].pos.x = 24.1
	grid = PowerGridEngine.solve_grid(p)
	expect.call(not p[-100].powered and p[2].powered, "Terminal cannot tap source beyond 24m")
	p[4] = _piece(4, "power_relay", 18)
	p[-100].pos.x = 42
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[-100].powered and grid.networks[0].members.has(-100), "Terminal can use relay within 24m")


func _storage(expect: Callable) -> void:
	var p := {1: _piece(1, "rift_generator", 0), 2: _piece(2, "battery_bank", 6),
		3: _piece(3, "emergency_reserve", 10), 4: _piece(4, "rift_battery", 12)}
	var grid := PowerGridEngine.solve_grid(p)
	expect.call(grid.capacity == 840 and grid.charge == 0, "Storage starts empty; vehicle battery excluded")
	expect.call(not p[4].has("charge") and not p[1].has("charge"), "Only grid storage receives charge field")
	expect.call(grid.networks[0].flow == 50 and grid.total_draw == 0, "Preview reports rate-limited charging separately")
	grid = PowerGridEngine.solve_grid(p, 2.0)
	expect.call(p[2].charge == 60 and p[3].charge == 40, "30W and 20W rates integrate over two seconds")
	expect.call(grid.charge == 100 and grid.networks[0].charge == 100, "Updated storage totals after tick")
	grid = PowerGridEngine.solve_grid(p, 30.0)
	expect.call(grid.charge == grid.capacity, "Large step never overfills")
	expect.call(is_equal_approx(grid.networks[0].flow * 30, 740), "Flow limited by remaining headroom")
	p[2].charge = 601.0
	p[3].charge = -5.0
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[2].charge == 600 and p[3].charge == 0, "Preview clamps invalid saved charge")
	p[2].charge = NAN
	grid = PowerGridEngine.solve_grid(p)
	expect.call(grid.charge == 0, "Nonfinite storage cannot poison accounting")
	p.erase(1)
	p[2].charge = 30.0
	p[5] = _piece(5, "turret", 12, 2)
	grid = PowerGridEngine.solve_grid(p)
	expect.call(p[5].powered and p[2].charge == 30 and grid.networks[0].flow == -15, "Preview discharge spends no stored energy")
	grid = PowerGridEngine.solve_grid(p, 3)
	expect.call(grid.total_draw == 0 and p[2].charge == 30, "Cannot serve full duration: no delivery or debit")
	grid = PowerGridEngine.solve_grid(p, 2)
	expect.call(grid.total_draw == 15 and grid.charge == 0, "Exact emptying serves entire step")
	grid = PowerGridEngine.solve_grid(p, 1)
	expect.call(not p[5].powered and grid.unserved == 15, "Empty bank cannot continue supplying")
	p[3].charge = 80.0
	p[5].wire_to = 3
	grid = PowerGridEngine.solve_grid(p, 1)
	expect.call(grid.total_draw == 0 and grid.charge == 80, "Emergency storage refuses noncritical loads")
	p[5].priority = 0
	grid = PowerGridEngine.solve_grid(p, 1)
	expect.call(p[5].powered and p[3].charge == 65, "Critical override unlocks emergency storage")
	p[-100] = _piece(-100, "grid_load", 14)
	grid = PowerGridEngine.solve_grid(p, 1)
	expect.call(p[-100].powered and not p[5].powered and p[3].charge == 45, "Reserve limited to 20W, extraction first")


func _conservation(expect: Callable) -> void:
	var p := {1: _piece(1, "solar_panel", 0), 2: _piece(2, "battery_bank", 2),
		3: _piece(3, "battery_bank", 4), 4: _piece(4, "shield_gen", 6),
		5: _piece(5, "turret", 8), 6: _piece(6, "power_relay", 10)}
	p[2].charge = 100.0
	var grid := PowerGridEngine.solve_grid(p, 1)
	expect.call(grid.total_gen == 30 and grid.total_draw == 35, "Count source once despite multiple relay routes")
	expect.call(grid.charge == 95 and p[3].charge == 0, "Only the 5W shortfall debited, no storage loop")
	p[4].enabled = false
	grid = PowerGridEngine.solve_grid(p, 2)
	expect.call(grid.charge == 125 and grid.total_draw == 15, "Charge only from surplus after consumers")
	p[1].enabled = false
	p[5].enabled = false
	grid = PowerGridEngine.solve_grid(p, 4)
	expect.call(grid.charge == 125 and p[3].charge == 0, "No automatic bank-to-bank transfer")
	p[1].pos.x = 60
	p[1].enabled = true
	p[4].enabled = true
	p[5].enabled = true
	grid = PowerGridEngine.solve_grid(p, 1)
	expect.call(grid.total_draw == 20 and grid.charge == 105, "Remote generation cannot cover local discharge rate limit")
