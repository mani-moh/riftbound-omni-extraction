extends Control
## Post-Raid Receipt Modal displaying Extracted / KIA / Abandoned outcome, Paid Now breakdown,
## Items Brought Home, Protected & Recovered, Lost, Uncollected, Available to Sell, and Save Retry.

signal return_citadel_requested()

var _body: VBoxContainer
var _banner_lbl: Label
var _grade_lbl: Label
var _stats_flow: HFlowContainer
var _summary_label: RichTextLabel
var _sell_contraband_btn: Button
var _retry_save_btn: Button
var _return_btn: Button
var _pending_contraband: Dictionary = {}
var _pending_contraband_val: int = 0
var _last_summary: Dictionary = {}


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"EXPEDITION RECEIPT — AFTER-ACTION REPORT",
		func() -> void: _on_return_pressed(),
		"ONE DEPLOYMENT  •  ONE OUTCOME  •  CONSERVED INVENTORY LEDGER",
		UiTheme.ACCENT_AMBER
	)

	var top_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_AMBER, UiTheme.BG_CARD_ALT, 16, 12, 4)
	_body.add_child(top_card)
	var thb: HBoxContainer = HBoxContainer.new()
	thb.add_theme_constant_override("separation", 14)
	top_card.add_child(thb)

	_banner_lbl = Label.new()
	_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_banner_lbl.add_theme_font_size_override("font_size", 22)
	thb.add_child(_banner_lbl)

	var grade_box: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_AMBER, UiTheme.BG_DEEP, 14, 6, 1)
	grade_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	thb.add_child(grade_box)
	_grade_lbl = Label.new()
	_grade_lbl.text = "GRADE S"
	_grade_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	_grade_lbl.add_theme_font_size_override("font_size", 24)
	_grade_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
	grade_box.add_child(_grade_lbl)

	_stats_flow = HFlowContainer.new()
	_stats_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_flow.add_theme_constant_override("h_separation", 8)
	_stats_flow.add_theme_constant_override("v_separation", 8)
	_body.add_child(_stats_flow)

	var sum_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
	_body.add_child(sum_card)
	_summary_label = RichTextLabel.new()
	_summary_label.bbcode_enabled = true
	_summary_label.fit_content = true
	_summary_label.custom_minimum_size = Vector2(0, 200)
	sum_card.add_child(_summary_label)

	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_theme_constant_override("h_separation", 10)
	btn_row.add_theme_constant_override("v_separation", 8)
	_body.add_child(btn_row)

	_retry_save_btn = Button.new()
	_retry_save_btn.text = "RETRY SAVE"
	_retry_save_btn.visible = false
	_retry_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button_accent(_retry_save_btn, UiTheme.ACCENT_RED, true)
	_retry_save_btn.pressed.connect(_on_retry_save)
	btn_row.add_child(_retry_save_btn)

	_sell_contraband_btn = Button.new()
	_sell_contraband_btn.text = "SELL EXTRACTED CONTRABAND"
	_sell_contraband_btn.visible = false
	_sell_contraband_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button_accent(_sell_contraband_btn, UiTheme.ACCENT_AMBER, true)
	_sell_contraband_btn.pressed.connect(_on_sell_all_contraband)
	btn_row.add_child(_sell_contraband_btn)

	_return_btn = Button.new()
	_return_btn.text = "RETURN TO HOME CITADEL"
	_return_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button_accent(_return_btn, UiTheme.ACCENT_GREEN, true)
	_return_btn.pressed.connect(_on_return_pressed)
	btn_row.add_child(_return_btn)


func _on_return_pressed() -> void:
	if GameState.session.is_settling():
		EventBus.notification_pushed.emit("Save pending — click RETRY SAVE first.", "#fbbf24")
		return
	return_citadel_requested.emit()


func _on_retry_save() -> void:
	if not GameState.session.is_settling() or not GameState.session.pending_save:
		return
	var payload: Dictionary = GameState.session.get_pending_settlement_payload()
	var saved: bool = SaveManager.save_game(payload)
	if not saved:
		EventBus.notification_pushed.emit("Save retry failed: %s" % SaveManager.last_error, "#fb7185")
		return
	var summary: Dictionary = GameState.session.get_pending_summary()
	GameState.session.confirm_saved(summary)
	show_summary(summary)
	if bool(summary.get("extracted", false)):
		EventBus.raid_extracted.emit(summary)
	else:
		EventBus.raid_failed.emit(summary)


func _on_sell_all_contraband() -> void:
	if not GameState.session.is_debrief() or _last_summary.get("run_id") != GameState.session.active_run_id:
		return
	if _pending_contraband.is_empty():
		_sell_contraband_btn.disabled = true
		_sell_contraband_btn.text = "NO CONTRABAND AVAILABLE"
		return
	var res: Dictionary = GameState.commit_stash_sale(_pending_contraband, _pending_contraband_val, false)
	if bool(res.get("stale", false)):
		var nq: Dictionary = res.get("new_quote", {}) as Dictionary
		_pending_contraband_val = int(nq.get("total_credits", 0))
		if _pending_contraband_val <= 0:
			_pending_contraband.clear()
			_sell_contraband_btn.disabled = true
			_sell_contraband_btn.text = "CONTRABAND NO LONGER IN STASH"
			EventBus.notification_pushed.emit("Contraband already moved or sold — no credits paid.", "#fbbf24")
		else:
			_sell_contraband_btn.text = "CONFIRM SALE (+%d cr — UPDATED)" % _pending_contraband_val
			EventBus.notification_pushed.emit("Stock or quote changed — click again to confirm +%d cr." % _pending_contraband_val, "#fbbf24")
		return
	if not bool(res.get("ok", false)):
		if res.get("save_failed",false):
			_sell_contraband_btn.text = "SAVE FAILED • RETRY SALE (+%d cr)" % _pending_contraband_val
		return
	var sold_total: int = int(res.get("credits_earned", 0))
	_pending_contraband.clear()
	_pending_contraband_val = 0
	_sell_contraband_btn.disabled = true
	_sell_contraband_btn.text = "CONTRABAND SOLD (+%d cr)" % sold_total
	AudioManager.play_sfx("pickup_chime")
	_summary_label.text = _summary_label.text.get_slice("[color=#fbbf24][b]AVAILABLE TO SELL",0)+"[b]Optional sale: +%d cr • Balance: %d cr[/b]" % [sold_total,GameState.credits]


func show_save_retry(s: Dictionary, err_msg: String) -> void:
	show_summary(s)
	_retry_save_btn.visible = true
	_sell_contraband_btn.visible = false
	_return_btn.disabled = true
	_banner_lbl.text += "  [SAVE PENDING]"
	_summary_label.text = "[color=#fb7185][b]LOCAL SAVE FAILED (%s)[/b][/color]\nYour expedition outcome is frozen and will NOT be re-run. Click [b]RETRY SAVE[/b] to persist this result before returning to the Citadel.\n\n" % err_msg + _summary_label.text


func show_summary(s: Dictionary) -> void:
	visible = true
	_last_summary = s.duplicate(true)
	_retry_save_btn.visible = false
	_return_btn.disabled = false
	var reason: String = str(s.get("reason", "EXTRACTED" if bool(s.get("extracted", false)) else "KIA"))
	var extracted: bool = (reason == "EXTRACTED")
	var grade: String = str(s.get("grade", "D"))

	match reason:
		"EXTRACTED":
			_banner_lbl.text = "EXTRACTED — CLEAN EXFIL"
			_banner_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN)
		"ABANDONED":
			_banner_lbl.text = "ABANDONED — EMERGENCY EXTRACTION"
			_banner_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
		_:
			_banner_lbl.text = "KILLED IN ACTION"
			_banner_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_RED)
	_grade_lbl.text = "GRADE %s" % grade

	for c: Node in _stats_flow.get_children():
		c.queue_free()
	var status_col: Color = UiTheme.ACCENT_GREEN if extracted else (UiTheme.ACCENT_AMBER if reason == "ABANDONED" else UiTheme.ACCENT_RED)
	_stats_flow.add_child(UiTheme.make_stat_pill("Outcome", reason, status_col))
	_stats_flow.add_child(UiTheme.make_stat_pill("Sector", str(s.get("biome_name", "")), UiTheme.BORDER_CYAN))
	if not str(s.get("mode_name", "")).is_empty():
		_stats_flow.add_child(UiTheme.make_stat_pill("Mode", str(s.get("mode_name", "")), UiTheme.ACCENT_AMBER))
	_stats_flow.add_child(UiTheme.make_stat_pill("Eliminations", "%d" % int(s.get("kills", 0)), UiTheme.ACCENT_RED))
	_stats_flow.add_child(UiTheme.make_stat_pill("Paid Now", "+%d cr" % int(s.get("credits", 0)), UiTheme.ACCENT_GREEN))
	_stats_flow.add_child(UiTheme.make_stat_pill("XP Earned", "+%d XP" % int(s.get("xp", 0)), UiTheme.BORDER_CYAN))

	# Re-quote extracted contraband subset from live stash (read-only; no writes on render)
	_pending_contraband = (s.get("contraband_items", {}) as Dictionary).duplicate(true) if s.get("contraband_items") is Dictionary else {}
	var live_quote: Dictionary = GameState.quote_stash_sale(_pending_contraband, false) if (extracted and not _pending_contraband.is_empty()) else {"total_credits": 0, "total_fir_bonus": 0, "entries": []}
	_pending_contraband_val = int(live_quote.get("total_credits", 0))
	if extracted and _pending_contraband_val > 0 and GameState.session.is_debrief() and not GameState.session.sale_complete:
		_sell_contraband_btn.visible = true
		_sell_contraband_btn.disabled = false
		_sell_contraband_btn.text = "SELL EXTRACTED CONTRABAND (+%d cr)" % _pending_contraband_val
	else:
		_sell_contraband_btn.visible = false

	var sections: Array[String] = []
	sections.append("[b]BALANCE[/b]   %d opening + %d field − %d expenses + %d settlement = %d cr\nTokens spent: %d • Contract XP: +%d" % [s.get("opening_balance",0),s.get("field_earnings",0),s.get("field_expenses",0),s.credits,s.get("final_balance",GameState.credits),s.get("tokens_spent",0),s.get("contract_xp",0)])

	# 1. Paid Now (always clear arithmetic)
	var paid_lines: Array[String] = []
	var sfee: int = int(s.get("success_fee", 0))
	if extracted:
		var sf_info: Dictionary = s.get("success_fee_info", {}) as Dictionary
		var exit_t: String = str(sf_info.get("exit_type", s.get("exit_type", "Perimeter")))
		var rf: float = 1.0+float(sf_info.get("exit_bonus",0))
		paid_lines.append("Success Fee (%s · %.2fx route × %.2fx mode): +%d cr" % [exit_t, rf, sf_info.get("mode_credit_mult",1.0),sfee])
	var dup_cr: int = int(s.get("duplicate_credits", 0))
	if dup_cr > 0:
		var dup_arr: Array = s.get("duplicate_items", []) as Array
		paid_lines.append("Duplicate Salvage: +%d cr (%s)" % [dup_cr, ", ".join(dup_arr)])
	var con_cr: int = int(s.get("contract_credits", 0))
	if con_cr > 0:
		paid_lines.append("Contract Rewards: +%d cr" % con_cr)
	var lv_cr: int = int(s.get("level_up_credits", 0))
	if lv_cr > 0:
		paid_lines.append("Level-Up Bonus: +%d cr" % lv_cr)
	if paid_lines.is_empty():
		paid_lines.append("+0 cr (no extraction payout on %s)" % reason)
	sections.append("[color=#4ade80][b]PAID NOW (+%d cr · +%d XP):[/b][/color]\n • %s" % [int(s.get("credits", 0)), int(s.get("xp", 0)), "\n • ".join(paid_lines)])
	var crew_snapshot: Dictionary=s.get("crew_duties",{})
	if not crew_snapshot.is_empty():
		var duty_names: Array[String]=[]
		for slot: String in crew_snapshot:
			var duty: Dictionary=CrewEngine.DUTIES.get(str(crew_snapshot[slot]),{})
			if not duty.is_empty(): duty_names.append("%s • %s" % [str(duty.npc_id).capitalize(),str(duty.name)])
		if not duty_names.is_empty(): sections.append("[b]CITADEL DUTY SNAPSHOT[/b] • "+", ".join(duty_names))

	if not s.get("events",[]).is_empty(): sections.append("[b]SECTOR EVENTS[/b]\n"+"\n".join(s.events))
	var trophy: Dictionary = s.get("boss_trophy",{})
	if not trophy.is_empty():
		sections.append("[b]APEX DEFEATED[/b] • Trophy retained: %s • %s (unique perk)" % [trophy.name,trophy.perk])
	var jobs: Array[String] = []
	for job: Dictionary in s.get("contracts",[]):
		var line := "%s • %s %d/%d" % [ContractBoard.sponsor_name(job.faction),job.name,job.progress,job.target]
		if job.progress >= job.target:
			line += " • +%d cr, +%d XP, +%d rep" % [job.credits,job.xp,job.rep]
			var offer: Dictionary = CitadelMarket.catalog().get("sponsor_"+job.faction,{})
			if offer.get("job") == job.id: line += " • Unlocked: "+offer.name
		else: line += " • progress saved"
		jobs.append(line)
	if not s.has("contract_losses") and s.get("contracts_lost",0) > 0:
		jobs.append("Field progress lost on %d jobs. Previously banked progress kept." % s.contracts_lost)
	for loss: Dictionary in s.get("contract_losses",[]):
		jobs.append("%s • lost %d • kept %d/%d" % [loss.name,loss.lost,loss.kept,loss.target])
	if not jobs.is_empty(): sections.append("[b]CONTRACTS[/b]\n"+"\n".join(jobs))

	# 2. Items Brought Home (Extracted)
	if extracted:
		var bh: Dictionary = s.get("brought_home", {}) as Dictionary
		var bh_parts: Array[String] = []
		var bh_keys: Array = bh.keys()
		bh_keys.sort()
		for k_v: Variant in bh_keys:
			bh_parts.append("%s x%d" % [str(k_v), int(bh[k_v])])
		var ref_val: int = int(s.get("loot_value", 0))
		var bh_block: String = "[color=#38bdf8][b]ITEMS BROUGHT HOME (New-Haul Ref Value: $%d — not paid as credits):[/b][/color]\n" % ref_val
		bh_block += (", ".join(bh_parts) if not bh_parts.is_empty() else "None")
		var unlocked: Array = s.get("unlocked_items", []) as Array
		if not unlocked.is_empty():
			bh_block += "\n • Recovered equipment: " + ", ".join(unlocked)
		var hy: int = int(s.get("hydro_yield", 0))
		if hy > 0:
			bh_block += "\n • Hydroponics Yield: +%d Wood" % hy
		var npc_y: Array = s.get("npc_yields", []) as Array
		if not npc_y.is_empty():
			bh_block += "\n • Citadel Yields: " + ", ".join(npc_y)
		for key in ["new_haul_items","returned_packed","cargo_recovered","fir_awarded"]:
			var stacks: Dictionary = s.get(key,{})
			if not stacks.is_empty(): bh_block += "\n • %s: %s" % [key.capitalize(),UiTheme.format_mats(stacks)]
		sections.append(bh_block)

	var armor_lines := PackedStringArray()
	for row: Dictionary in s.get("armor_report",[]):
		armor_lines.append("%s  •  %.1f%%  •  %s" % [PackGrid.label("armor:"+row.uid),row.condition,row.outcome])
	if not armor_lines.is_empty():
		armor_lines.append("Individual repair estimate: %d cr • no charge applied" % int(s.get("maintenance_estimate",0)))
		sections.append("[color=#38bdf8][b]ARMOR REPORT[/b][/color]\n • "+"\n • ".join(armor_lines))

	# 3. Protected and Recovered
	var prot_lines: Array[String] = []
	var rec_gear: Array = s.get("recovered_gear", []) as Array
	if not rec_gear.is_empty():
		prot_lines.append("Recovered gear (with wear): " + ", ".join(rec_gear))
	var prot_bag: Dictionary = s.get("protected_bag_items", {}) as Dictionary
	if not prot_bag.is_empty():
		var pb_parts: Array[String] = []
		for pk_v: Variant in prot_bag.keys():
			pb_parts.append("%s x%d" % [str(pk_v), int(prot_bag[pk_v])])
		prot_lines.append("Soulbound Bag Stacks Saved: " + ", ".join(pb_parts))
	var sec_d: Dictionary = s.get("secured_items", {}) as Dictionary
	if not extracted and not sec_d.is_empty():
		var sp_parts: Array[String] = []
		for sk_v: Variant in sec_d.keys():
			sp_parts.append("%s x%d (ref $%d)" % [str(sk_v), int(sec_d[sk_v]), Registry.get_item_value(str(sk_v)) * int(sec_d[sk_v])])
		var fir_note: String = " [FiR Stripped]" if bool(s.get("safe_pocket_fir_stripped", false)) else ""
		prot_lines.append("Safe Pocket Retained%s: %s" % [fir_note, ", ".join(sp_parts)])
	if not prot_lines.is_empty():
		sections.append("[color=#c084fc][b]PROTECTED AND RECOVERED:[/b][/color]\n • " + "\n • ".join(prot_lines))

	# 4. Lost
	var lost_lines: Array[String] = []
	var lost_gear: Array = s.get("lost_gear", []) as Array
	if not lost_gear.is_empty():
		lost_lines.append("Uninsured Gear Lost: " + ", ".join(lost_gear))
	var lost_d: Dictionary = s.get("lost_items", {}) as Dictionary
	if not lost_d.is_empty():
		var li_parts: Array[String] = []
		var lk_arr: Array = lost_d.keys()
		lk_arr.sort()
		for lk_v: Variant in lk_arr:
			li_parts.append("%s x%d" % [str(lk_v), int(lost_d[lk_v])])
		lost_lines.append("Lost Carried Cargo: " + ", ".join(li_parts))
	if not lost_lines.is_empty():
		sections.append("[color=#fb7185][b]LOST:[/b][/color]\n • " + "\n • ".join(lost_lines))

	# 5. Uncollected Field Station Outputs
	for id in GameState.estate.plans:
		sections.append("[color=#38bdf8][b]BUILD • %s[/b][/color]\n%s" % [str(GameState.estate.plans[id].name).replace("[","("),GameState.workshop.tracker("build:"+id)])
	for id in GameState.workshop.pins:
		sections.append("[color=#38bdf8][b]PROJECT • %s[/b][/color]\n%s" % [GameState.workshop.recipes[id].name,GameState.workshop.tracker(id)])
	var uncol: Array = s.get("uncollected_field", []) as Array
	if not uncol.is_empty():
		sections.append("[color=#fbbf24][b]UNCOLLECTED FIELD STATION OUTPUTS (LOST ON EXIT):[/b][/color]\n • " + "\n • ".join(uncol))

	# 6. Available to Sell (Extracted Contraband Subset)
	if extracted and _pending_contraband_val > 0:
		var q_entries: Array = live_quote.get("entries", []) as Array
		var sell_parts: Array[String] = []
		for qe_v: Variant in q_entries:
			var qe: Dictionary = qe_v as Dictionary
			var fir_q: int = int(qe.get("fir_qty", 0))
			var fir_s: String = (" [%d FiR +35%%]" % fir_q) if fir_q > 0 else ""
			sell_parts.append("%s x%d%s -> %d cr" % [str(qe["name"]), int(qe["qty"]), fir_s, int(qe["total_sell_price"])])
		sections.append("[color=#fbbf24][b]AVAILABLE TO SELL (Total: %d cr incl. +%d FiR):[/b][/color]\n • %s" % [
			_pending_contraband_val,
			int(live_quote.get("total_fir_bonus", 0)),
			"\n • ".join(sell_parts),
		])

	_summary_label.text = "\n\n".join(sections)
