extends RefCounted
## Compact, live workshop queue pane shared by every permanent and constructed station.
## The host owns the surrounding modal and calls draw() on structural changes, then
## update() at a low frequency while jobs are running.

static func draw(ui, body: VBoxContainer, key: String) -> void:
	ui.meters.clear()
	var w = GameState.workshop
	var st: Dictionary = w.state(key)
	var station: String = key.get_slice("@", 0)

	if station not in ["blast_furnace","brewing_lab"]:
		ui.line(body,"FACILITY  /  MK %d" % st.tier,ui.accent,16)
		var purpose: String = {
			"workbench":"Fabricate parts, load up on ammunition or dismantle spare weapons under Service.",
			"anvil_reforger":"Service an individual weapon. Tempering requires refined metal and restores condition.",
			"electronics_bench":"Assemble electronics. Move drones to your backpack for field deployment.",
			"campfire":"Pack meals in a quick slot. Food uses wood or coal for heat. Shorter buffs never cut an active effect short.",
			"loom_tailor":"Make a spare armor piece or service existing gear. Compare set bonuses before equipping.",
			"arcane_table":"Inspect an infusion before replacing it. Removing Soulbound can expose a weapon to loss."}[station]
		ui.line(body,purpose,UiTheme.TEXT_SECONDARY,14)
		_draw_upgrade(ui,body,key,st)
		body.add_child(HSeparator.new())
		ui.line(body,"TRACKED PROJECTS",UiTheme.ACCENT_AMBER,15)
		if w.pins.is_empty(): ui.line(body,"Pin a recipe to mark missing ingredients in the world and on revealed loot.",UiTheme.TEXT_SECONDARY)
		for id in w.pins:
			ui.button(body,w.recipes[id].name,ui._trace.bind(id),UiTheme.ACCENT_AMBER)
			ui.line(body,w.tracker(id),UiTheme.TEXT_SECONDARY)
		return
	ui.line(body, "PRODUCTION  /  %.2f× %s" % [WorkshopJobs.speed(st),"• GRID" if st.powered else ""], ui.accent, 16)
	var status: Label = ui.line(body, str(w.status(key)), UiTheme.TEXT_SECONDARY, 14)
	ui.meters["status"] = status

	var summary: HFlowContainer = ui.row(body)
	var slots: int = int(w.slots(key))
	var queue: Array = st.get("queue", [])
	var tray: Dictionary = st.get("tray", {})
	var tray_units := WorkshopJobs.tray_count(st)
	var queue_line: Label = ui.line(summary, "%d/%d JOBS" % [queue.size(), slots], UiTheme.BORDER_CYAN, 11)
	var tray_line: Label = ui.line(summary, "%d READY / 40" % tray_units, UiTheme.ACCENT_GREEN if tray_units < 40 else UiTheme.ACCENT_RED, 11)
	ui.meters["queue_summary"] = queue_line
	ui.meters["tray_summary"] = tray_line

	var controls: HFlowContainer = ui.row(body)
	var auto_on: bool = bool(st.get("auto", false))
	var auto_btn: Button = ui.button(controls, "AUTO: %s" % ("ON" if auto_on else "OFF"), func() -> void:
		ui.feedback(w.set_auto(key, not auto_on),"Automatic collection %s." % ("enabled" if not auto_on else "disabled"))
	, UiTheme.ACCENT_TEAL, auto_on)
	auto_btn.custom_minimum_size.x = 112.0
	auto_btn.visible = GameState.session.can_edit_home()
	var collect_all: Button = ui.button(controls, "COLLECT ALL", func() -> void:
		var err: String = w.collect(key)
		if not err.is_empty(): ui.feedback(err)
		else: ui.feedback("","Collected what fits. Check the tray for leftovers.")
	, UiTheme.ACCENT_GREEN, tray_units > 0)
	collect_all.custom_minimum_size.x = 125.0
	collect_all.disabled = tray_units == 0

	if not tray.is_empty():
		ui.line(body, "READY TRAY", UiTheme.ACCENT_GREEN, 12)
		var tray_row: HFlowContainer = ui.row(body)
		for item_variant: Variant in tray.keys():
			var item: String = str(item_variant)
			var amount: int = int(tray[item])
			var collect_item: Button = ui.button(tray_row, "%s ×%d" % [item, amount], func() -> void:
				var err: String = w.collect(key, item)
				if not err.is_empty(): ui.feedback(err)
			, UiTheme.ACCENT_GREEN, true)
			collect_item.tooltip_text = "Collect this output from the tray"

	if station == "blast_furnace":
		_draw_fuel(ui, body, key, st)

	ui.line(body, "ACTIVE JOBS", ui.accent, 12)
	if queue.is_empty():
		var empty: Label = ui.line(body, "No queued work. Select a recipe to load this station.", UiTheme.TEXT_MUTED, 12)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		var meters: Array = []
		for i: int in range(queue.size()):
			var job: Dictionary = queue[i]
			var card: VBoxContainer = VBoxContainer.new()
			card.add_theme_constant_override("separation", 2)
			body.add_child(card)
			var title_row: HFlowContainer = ui.row(card)
			var name: String = str(job.get("name", "Unknown output"))
			var qty: int = int(job.get("qty", 0))
			var title: Label = ui.line(card, "%02d  %s ×%d" % [i + 1, name, qty], UiTheme.TEXT_PRIMARY, 14)
			card.move_child(title,0)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var up: Button = ui.button(title_row, "Up", func() -> void:
				var err: String = w.move_job(key, i, -1)
				if not err.is_empty(): ui.feedback(err)
			, UiTheme.BORDER_CYAN, false)
			up.custom_minimum_size = Vector2(30.0, 28.0)
			up.disabled = i==0
			var down: Button = ui.button(title_row, "Down", func() -> void:
				var err: String = w.move_job(key, i, 1)
				if not err.is_empty(): ui.feedback(err)
			, UiTheme.BORDER_CYAN, false)
			down.custom_minimum_size = Vector2(30.0, 28.0)
			down.disabled = i==queue.size()-1
			var job_id: int = int(job.get("job_id", -1))
			var pending: bool = ui.confirm_code == "cancel:%s:%d:%d" % [key,i,job_id]
			var cancel: Button = ui.button(title_row, "Confirm cancel" if pending else "Cancel", func() -> void:
				_cancel(ui, w, key, i, job_id, name)
			, UiTheme.ACCENT_RED, false)
			cancel.custom_minimum_size = Vector2(30.0, 28.0)
			cancel.disabled = job.mats.is_empty()
			if pending:
				var refund: Dictionary = w._bill(job,qty)
				ui.line(card,"To tray: %s. Burned fuel is spent." % UiTheme.format_mats(refund),UiTheme.ACCENT_AMBER,13)

			var progress: ProgressBar = ProgressBar.new()
			progress.custom_minimum_size.y = 8.0
			progress.max_value = maxf(0.01, float(job.get("duration", 1.0)))
			progress.value = clampf(float(job.get("progress", 0.0)), 0.0, progress.max_value)
			progress.show_percentage = false
			card.add_child(progress)
			var detail: Label = ui.line(card, "Starting…", UiTheme.TEXT_SECONDARY, 13)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			meters.append({"progress": progress, "detail": detail, "job": job})
		ui.meters["jobs"] = meters

	_draw_upgrade(ui, body, key, st)
	update(ui, key)


static func update(ui, key: String) -> void:
	var w = GameState.workshop
	var st: Dictionary = w.state(key)
	var status: Label = ui.meters.get("status") as Label
	if is_instance_valid(status): status.text = str(w.status(key))
	if ui.meters.has("fuel"):
		var info := []
		for batch in st.fuels: info.append("%s %.1fs" % [batch.name,batch.seconds])
		ui.meters.fuel.text = "   /   ".join(info)
	var jobs: Array = ui.meters.get("jobs", [])
	var queue: Array = st.get("queue", [])
	for i: int in range(mini(jobs.size(), queue.size())):
		var meter: Dictionary = jobs[i]
		var job: Dictionary = queue[i]
		var bar: ProgressBar = meter.get("progress") as ProgressBar
		var detail: Label = meter.get("detail") as Label
		var duration: float = maxf(0.01, float(job.get("duration", 1.0)))
		var progress: float = clampf(float(job.get("progress", 0.0)), 0.0, duration)
		if is_instance_valid(bar):
			bar.max_value = duration
			bar.value = progress
		if is_instance_valid(detail): detail.text = _job_detail(st, str(key), job, progress)


static func _draw_fuel(ui, body: VBoxContainer, key: String, st: Dictionary) -> void:
	ui.line(body, "FUEL LOAD  //  CLICK TO ADD", UiTheme.ACCENT_AMBER, 12)
	var fuel_row: HFlowContainer = ui.row(body)
	var w = GameState.workshop
	var fuels: Array = st.get("fuels", [])
	if fuels.is_empty():
		ui.line(fuel_row, "No heat loaded", UiTheme.ACCENT_RED, 11)
	else:
		ui.meters.fuel = ui.line(body,"",UiTheme.ACCENT_AMBER,13)
	for fuel_name_variant: Variant in Registry.FURNACE_FUELS.keys():
		var fuel_name: String = str(fuel_name_variant)
		var fuel: Dictionary = Registry.FURNACE_FUELS[fuel_name]
		var label: String = "+ %s  %ds  %.2f×%s" % [fuel.mat,fuel.burn_time,fuel.speed," • hot" if fuel.high_temp else ""]
		var fuel_btn: Button = ui.button(fuel_row, label, func() -> void:
			var err: String = w.fuel(key, fuel_name)
			if not err.is_empty(): ui.feedback(err)
		, UiTheme.ACCENT_AMBER, false)
		fuel_btn.tooltip_text = "%s • consumes 1 %s" % [fuel_name,fuel.mat]
		fuel_btn.disabled = GameState.get_total_item_count(fuel.mat)==0


static func _draw_upgrade(ui, body: VBoxContainer, key: String, _st: Dictionary) -> void:
	if not GameState.session.can_edit_home():
		ui.line(body,"Field station • temporary. Running machines make noise and draw hunter attention. Collect before leaving.",UiTheme.TEXT_SECONDARY,14)
		return
	var w = GameState.workshop
	var preview: Dictionary = w.upgrade(key, false)
	ui.line(body, "STATION UPGRADE", UiTheme.ACCENT_PURPLE, 12)
	var summary: String = str(preview.get("summary", "No upgrade available."))
	var upgrade_line: Label = ui.line(body, summary, UiTheme.TEXT_SECONDARY, 14)
	upgrade_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not bool(preview.get("ok", false)):
		ui.line(body,preview.error,UiTheme.ACCENT_AMBER,13)
		return
	var code := "upgrade:" + key
	ui.button(body, "Confirm upgrade" if ui.confirm_code==code else "Upgrade", func() -> void:
		if not ui.confirmed(code): return
		var result: Dictionary = w.upgrade(key, true)
		ui.feedback(result.error,"Station upgraded.")
	, UiTheme.ACCENT_PURPLE, true)


static func _cancel(ui, w, key: String, index: int, expected_job_id: int, name: String) -> void:
	var code: String = "cancel:%s:%d:%d" % [key, index, expected_job_id]
	if not ui.confirmed(code): return
	var err: String = w.cancel(key, index, expected_job_id)
	if not err.is_empty(): ui.feedback(err)
	else: ui.feedback("","Cancelled %s; materials returned to tray." % name)


static func _job_detail(st: Dictionary, key: String, job: Dictionary, progress: float) -> String:
	var duration: float = maxf(0.01, float(job.get("duration", 1.0)))
	var remaining: float = maxf(0.0, duration - progress)
	var rate: float = WorkshopJobs.speed(st)
	var fuel_text: String = "Fuel forecast: n/a"
	if key.get_slice("@", 0) == "blast_furnace":
		var hot: bool = bool(job.get("high_temp", false))
		var fuels: Array = st.get("fuels", [])
		for f_variant: Variant in fuels:
			var f: Dictionary = f_variant
			if not hot or bool(f.get("high_temp", false)):
				rate *= maxf(0.01, float(f.get("speed", 1.0)))
				fuel_text = "Fuel forecast: %.1fs / batch" % (duration / rate)
				break
		if fuel_text == "Fuel forecast: n/a": fuel_text = "Fuel forecast: NEEDS %s heat" % ("HIGH-TEMP" if hot else "FUEL")
	var eta: float = remaining / maxf(0.01, rate)
	if fuel_text.contains("NEEDS"): return fuel_text
	return "%.0f%%  •  %.1fs left in batch%s" % [progress / duration * 100.0, eta, "  •  "+fuel_text if key.begins_with("blast_furnace") else ""]
