extends Control
const TutorialEngine=preload("res://systems/tutorial_engine.gd")
## Citadel Command Hub [K]: Deployment (12 Biomes, 4 Difficulties, 7 Mutators, Insurance),
## Armory (24 Weapons, 10 Attachments), Abilities (31) & Companions (6), Upgrades, Economy & Contracts, Settings & Save Export/Import.

signal close_requested()
signal deploy_raid_requested()
signal return_citadel_requested()
signal open_other_modal(modal_id: String)

var _body: VBoxContainer
var _tab_bar: HFlowContainer
var _tab_buttons: Dictionary = {}
var _tab_content: VBoxContainer
var _active_tab: String = "Deploy"
var _tab_history: Array[String] = []
var _world: Node3D = null
var _selected_hotbar_slot: int = 0
var _abandon_confirm_open: bool = false
var _abandon_confirm_run_id: int = 0
var _control_catalog: RefCounted=preload("res://systems/control_catalog.gd").new()
var _capture_action: String=""
var _capture_status: Label
var _swap_button: Button
var _pending_swap: Array[String]=[]
var _guide_list: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"CITADEL COMMAND HUB [K]",
		func() -> void: close_requested.emit(),
		"TACTICAL DEPLOYMENT  •  ARMORY  •  ABILITIES  •  UPGRADES  •  CONTRACTS"
	)

	_tab_bar = HFlowContainer.new()
	_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.add_theme_constant_override("h_separation", 6)
	_tab_bar.add_theme_constant_override("v_separation", 6)
	_body.add_child(_tab_bar)
	var previous_tab_button: Button = Button.new()
	previous_tab_button.name = "PreviousTab"
	previous_tab_button.text = "◀ PREVIOUS TAB"
	previous_tab_button.tooltip_text = "Return to the last different Hub tab. Controller: Left Bumper."
	previous_tab_button.focus_mode = Control.FOCUS_ALL
	UiTheme.style_button_accent(previous_tab_button, UiTheme.ACCENT_AMBER, false)
	previous_tab_button.pressed.connect(previous_tab)
	_tab_bar.add_child(previous_tab_button)

	for tname: String in ["Deploy", "Armory", "Abilities", "Upgrades", "Crew & Endgame", "Market & Contracts", "Controls & Guide", "Settings & Save"]:
		var btn: Button = Button.new()
		btn.text = tname.to_upper()
		btn.focus_mode = Control.FOCUS_ALL
		var tn: String = tname
		btn.pressed.connect(func() -> void:
			select_tab(tn)
		)
		_tab_bar.add_child(btn)
		_tab_buttons[tname] = btn

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 10)
	_body.add_child(_tab_content)


func open_with_context(_ctx: String, world: Node3D) -> void:
	_world = world
	if _ctx == "armory": _active_tab = "Armory"
	if _ctx == "upgrades": _active_tab = "Upgrades"
	if _ctx == "deploy": _active_tab = "Deploy"
	_abandon_confirm_open = false
	_abandon_confirm_run_id = GameState.session.active_run_id
	_selected_hotbar_slot = clampi(GameState.active_hotbar_slot, 0, 1)
	refresh_ui()


func select_tab(tab_name: String) -> void:
	if not _tab_buttons.has(tab_name) or tab_name == _active_tab:
		return
	if _tab_history.is_empty() or _tab_history.back() != _active_tab:
		_tab_history.append(_active_tab)
	while _tab_history.size() > 8:
		_tab_history.pop_front()
	_active_tab = tab_name
	refresh_ui()


func previous_tab() -> void:
	while not _tab_history.is_empty():
		var previous: String = _tab_history.pop_back()
		if previous != _active_tab and _tab_buttons.has(previous):
			_active_tab = previous
			refresh_ui()
			return


func refresh_ui() -> void:
	for c: Node in _tab_content.get_children():
		c.queue_free()

	# During ACTIVE raid: render Field Command View only (no Deploy, Market, Armory edits, Insurance, Import, or Gameplay Sliders!)
	if GameState.session.is_active():
		_tab_bar.visible = false
		_build_field_command_view()
		return

	_tab_bar.visible = true
	for k: String in _tab_buttons.keys():
		var tb: Button = _tab_buttons[k] as Button
		if is_instance_valid(tb):
			UiTheme.style_button_accent(tb, UiTheme.BORDER_CYAN, k == _active_tab)

	# Resource Telemetry Bar
	var stat_flow: HFlowContainer = HFlowContainer.new()
	stat_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_flow.add_theme_constant_override("h_separation", 8)
	stat_flow.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(stat_flow)
	stat_flow.add_child(UiTheme.make_stat_pill("Credits", "%d cr" % GameState.credits, UiTheme.ACCENT_AMBER))
	stat_flow.add_child(UiTheme.make_stat_pill("Essence", "%d" % GameState.essence, UiTheme.ACCENT_PURPLE))
	stat_flow.add_child(UiTheme.make_stat_pill("Level", "Lv.%d" % GameState.level, UiTheme.BORDER_CYAN))
	stat_flow.add_child(UiTheme.make_stat_pill("Trophies", "%d / 12" % GameState.earned_trophies.size(), UiTheme.ACCENT_GREEN))

	match _active_tab:
		"Deploy": _build_deploy_tab()
		"Armory": _build_armory_tab()
		"Abilities": _build_abilities_tab()
		"Upgrades": _build_upgrades_tab()
		"Crew & Endgame": _build_crew_tab()
		"Market & Contracts": _build_market_tab()
		"Controls & Guide": _build_controls_tab()
		"Settings & Save": _build_settings_tab()


func _input(event: InputEvent) -> void:
	if _capture_action.is_empty() or not visible: return
	if event is InputEventKey and (event as InputEventKey).pressed:
		var key:=event as InputEventKey
		if key.keycode==KEY_ESCAPE:
			_capture_action=""
			_capture_status.text="Rebind cancelled."
		else:
			_finish_capture(key)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_finish_capture(event)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		_finish_capture(event)
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value)>=0.75:
		_finish_capture(event)
	if not _capture_action.is_empty() or event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func _finish_capture(event: InputEvent) -> void:
	var target: String=_capture_action
	var result: Dictionary=_control_catalog.apply_override(target,event)
	_capture_action=""
	_pending_swap=[]
	refresh_ui()
	_capture_status.text="Binding saved." if result.get("ok",false) else str(result.get("error","Binding rejected."))
	if not result.get("ok",false) and not str(result.get("conflict_action","")).is_empty():
		_pending_swap=[target,str(result.conflict_action)]
		_swap_button.visible=true
		_swap_button.text="SWAP WITH "+_action_label(str(result.conflict_action))


func _action_label(action: String) -> String:
	for definition: Dictionary in _control_catalog.definitions():
		if str(definition.id)==action: return str(definition.label)
	return action


func _perform_pending_swap() -> void:
	if _pending_swap.size()!=2: return
	var result: Dictionary=_control_catalog.swap_bindings(_pending_swap[0],_pending_swap[1])
	_pending_swap=[]
	refresh_ui()
	_capture_status.text="Bindings swapped." if result.get("ok",false) else str(result.get("error","Swap failed."))


func _build_controls_tab() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Controls & Accessibility",UiTheme.BORDER_CYAN))
	var explain:=Label.new()
	explain.text="Select REBIND, then press one key, mouse button or controller button. Changes apply in the Citadel and take effect on the next action."
	explain.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_tab_content.add_child(explain)
	_capture_status=Label.new()
	_capture_status.text="Bindings are saved with this profile."
	_capture_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_capture_status.add_theme_color_override("font_color",UiTheme.ACCENT_AMBER)
	_tab_content.add_child(_capture_status)
	_swap_button=Button.new(); _swap_button.visible=false; _swap_button.custom_minimum_size=Vector2(0,46)
	UiTheme.style_button_accent(_swap_button,UiTheme.ACCENT_AMBER)
	_swap_button.pressed.connect(_perform_pending_swap)
	_tab_content.add_child(_swap_button)
	for group: String in ["Movement","Combat","Interface","Engineering"]:
		_tab_content.add_child(UiTheme.make_section_header(group,UiTheme.BORDER_CYAN))
		for definition: Dictionary in _control_catalog.definitions():
			if str(definition.group)!=group: continue
			var row:=HBoxContainer.new()
			row.add_theme_constant_override("separation",8)
			row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_tab_content.add_child(row)
			var label:=Label.new()
			label.text=str(definition.label)
			label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			row.add_child(label)
			var assigned:=Label.new()
			var current: Array=_control_catalog.bindings(str(definition.id))
			assigned.text=" + ".join(_binding_names(current))
			assigned.custom_minimum_size.x=110
			assigned.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			row.add_child(assigned)
			var rebind:=Button.new()
			rebind.text="REBIND"
			var view_scale: Vector2=get_viewport().get_final_transform().get_scale()
			rebind.custom_minimum_size=Vector2(maxf(86.0,ceil(76.0/maxf(0.1,view_scale.x))),maxf(48.0,ceil(48.0/maxf(0.1,view_scale.y))))
			UiTheme.style_button_accent(rebind,UiTheme.BORDER_CYAN)
			var action_id: String=str(definition.id)
			if not _control_catalog.is_remappable(action_id):
				rebind.disabled=true
				rebind.tooltip_text="This menu navigation action is reserved."
			rebind.pressed.connect(func() -> void:
				_capture_action=action_id
				_capture_status.text="Press a new binding for "+str(definition.label)+" (Escape cancels)."
			)
			row.add_child(rebind)
	var reset:=Button.new()
	reset.text="RESTORE DEFAULT CONTROLS"
	var reset_scale: Vector2=get_viewport().get_final_transform().get_scale()
	reset.custom_minimum_size=Vector2(0,maxf(48.0,ceil(48.0/maxf(0.1,reset_scale.y))))
	UiTheme.style_button_accent(reset,UiTheme.ACCENT_AMBER)
	reset.pressed.connect(func() -> void:
		var result: Dictionary=_control_catalog.restore_defaults()
		_capture_status.text="Defaults restored." if result.get("ok",false) else str(result.get("error","Could not save defaults."))
		refresh_ui()
	)
	_tab_content.add_child(reset)
	_tab_content.add_child(UiTheme.make_section_header("Accessibility",UiTheme.ACCENT_GREEN))
	var text_row:=HBoxContainer.new()
	text_row.add_child(_settings_label("Text size"))
	var text_scale:=HSlider.new()
	text_scale.min_value=0.85; text_scale.max_value=1.5; text_scale.step=0.05
	text_scale.value=float(GameState.accessibility.get("text_scale",1.0)); text_scale.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text_scale.value_changed.connect(func(value: float) -> void:
		var result: Dictionary=GameState.update_accessibility({"text_scale":value})
		if not result.get("ok",false): _capture_status.text=str(result.get("error","Could not save text size."))
	)
	text_row.add_child(text_scale); _tab_content.add_child(text_row)
	var touch_row:=HBoxContainer.new()
	touch_row.add_child(_settings_label("Touch control size"))
	var touch_scale:=HSlider.new(); touch_scale.min_value=0.85; touch_scale.max_value=1.4; touch_scale.step=0.05
	touch_scale.value=float(GameState.accessibility.get("touch_scale",1.0)); touch_scale.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	touch_scale.value_changed.connect(func(value: float) -> void: GameState.update_accessibility({"touch_scale":value}))
	touch_row.add_child(touch_scale); _tab_content.add_child(touch_row)
	var opacity_row:=HBoxContainer.new()
	opacity_row.add_child(_settings_label("Touch control opacity"))
	var opacity:=HSlider.new(); opacity.min_value=0.35; opacity.max_value=1.0; opacity.step=0.05
	opacity.value=float(GameState.accessibility.get("touch_opacity",0.82)); opacity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	opacity.value_changed.connect(func(value: float) -> void: GameState.update_accessibility({"touch_opacity":value}))
	opacity_row.add_child(opacity); _tab_content.add_child(opacity_row)
	var handedness:=OptionButton.new()
	handedness.add_item("Right-handed touch layout",0); handedness.add_item("Left-handed touch layout",1)
	handedness.selected=1 if str(GameState.accessibility.touch_handedness)=="left" else 0
	handedness.item_selected.connect(func(index: int) -> void: GameState.update_accessibility({"touch_handedness":"left" if index==1 else "right"}))
	_tab_content.add_child(handedness)
	var show_touch:=CheckButton.new(); show_touch.text="Show touch controls on this device"; show_touch.button_pressed=bool(GameState.settings.get("show_touch_controls",false))
	show_touch.toggled.connect(func(enabled: bool) -> void:
		var previous: bool=bool(GameState.settings.get("show_touch_controls",false))
		GameState.settings["show_touch_controls"]=enabled
		if not SaveManager.save_game():
			GameState.settings["show_touch_controls"]=previous
		_capture_status.text=SaveManager.last_error
		EventBus.settings_changed.emit()
	)
	_tab_content.add_child(show_touch)
	for pair: Array in [["High contrast","high_contrast"],["Reduce camera and interface motion","reduced_motion"],["Reduce flashing effects","reduced_flashes"]]:
		var toggle:=CheckButton.new(); toggle.text=str(pair[0]); toggle.button_pressed=bool(GameState.accessibility.get(str(pair[1]),false))
		var setting_key: String=str(pair[1])
		toggle.toggled.connect(func(enabled: bool) -> void: GameState.update_accessibility({setting_key:enabled}))
		_tab_content.add_child(toggle)
	var replay:=Button.new(); replay.text="REPLAY FIRST EXPEDITION GUIDE"; replay.custom_minimum_size=Vector2(0,48)
	UiTheme.style_button_accent(replay,UiTheme.ACCENT_GREEN)
	replay.pressed.connect(func() -> void:
		GameState.replay_tutorial()
		var main: Node=get_tree().current_scene
		var overlay: Variant=main.get("tutorial_overlay") if is_instance_valid(main) else null
		if is_instance_valid(overlay): overlay.call("refresh")
	)
	_tab_content.add_child(replay)
	_tab_content.add_child(UiTheme.make_section_header("Guidebook",UiTheme.ACCENT_PURPLE))
	var search:=LineEdit.new(); search.placeholder_text="Search controls, extraction, crafting, contracts…"
	search.text_changed.connect(_refresh_guidebook)
	_tab_content.add_child(search)
	_guide_list=VBoxContainer.new(); _guide_list.add_theme_constant_override("separation",8); _tab_content.add_child(_guide_list)
	_refresh_guidebook("")


func _settings_label(text: String) -> Label:
	var label:=Label.new(); label.text=text; label.custom_minimum_size.x=150; label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label


func _binding_names(events: Array) -> Array[String]:
	var names: Array[String]=[]
	for event: InputEvent in events:
		var text: String=_control_catalog.describe_event(event)
		if not names.has(text): names.append(text)
	return names


func _refresh_guidebook(query: String) -> void:
	if not is_instance_valid(_guide_list): return
	for child: Node in _guide_list.get_children(): child.queue_free()
	for entry: Dictionary in TutorialEngine.guide_entries(query):
		var card:=UiTheme.make_card(UiTheme.BORDER_MUTED)
		_guide_list.add_child(card)
		var content:=VBoxContainer.new(); card.add_child(content)
		var title:=Label.new(); title.text=str(entry.title); title.add_theme_font_override("font",UiTheme.get_bold_font()); title.add_theme_color_override("font_color",UiTheme.ACCENT_AMBER); content.add_child(title)
		var body:=Label.new(); body.text=str(entry.body); body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; content.add_child(body)
	if _guide_list.get_child_count()==0:
		var empty:=Label.new(); empty.text="No matching guide entry."; _guide_list.add_child(empty)


func _build_field_command_view() -> void:
	var job := ContractBoard.tracked()
	if not job.is_empty():
		_contract_label(_tab_content,ContractBoard.ticker()+" • "+ContractBoard.HINTS.get(job.type,"")+("" if job.type == "splints" else " Field progress requires extraction."),UiTheme.ACCENT_AMBER)
	var mode_spec: Dictionary = GameState.get_active_raid_mode_spec()
	var bdata: Dictionary = Registry.get_biome(GameState.get_active_biome_id())
	var rl: RaidLoop = _world.get("raid_loop") if is_instance_valid(_world) else null
	var rem_storm: float = maxf(0.0, rl.storm_duration - rl.elapsed) if rl != null else 0.0

	var banner: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_AMBER, UiTheme.BG_CARD_ALT, 12, 10, 3)
	_tab_content.add_child(banner)
	var bv: VBoxContainer = VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	banner.add_child(bv)

	var title_l: Label = Label.new()
	title_l.text = "FIELD COMMAND — %s · %s (%s)" % [
		str(bdata["name"]).to_upper(),
		str(mode_spec.get("name", "Tactical Extraction")).to_upper(),
		GameState.get_active_difficulty().to_upper(),
	]
	title_l.add_theme_font_override("font", UiTheme.get_bold_font())
	title_l.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
	bv.add_child(title_l)

	var warn_l: Label = Label.new()
	warn_l.text = "LIVE • Ring reaches 36 m in %.0fs and stays there.\nCitadel Market, Armory, Insurance, Import & Gameplay Sliders are locked until extraction." % rem_storm
	if GameState.settings.get("disable_storm_damage",false): warn_l.text += " Ring damage disabled."
	warn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_l.add_theme_font_size_override("font_size", 12)
	warn_l.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	bv.add_child(warn_l)

	# Field quick navigation
	var nav: HFlowContainer = HFlowContainer.new()
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_theme_constant_override("h_separation", 8)
	nav.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(nav)

	var ret_btn: Button = Button.new()
	ret_btn.text = "RETURN TO RAID [ESC]"
	UiTheme.style_button_accent(ret_btn, UiTheme.ACCENT_GREEN, true)
	ret_btn.pressed.connect(func() -> void: close_requested.emit())
	nav.add_child(ret_btn)

	for pair: Array in [
		["INVENTORY [TAB]", "InventoryModal", UiTheme.ACCENT_AMBER],
		["TACTICAL MAP [M]", "TacticalMapModal", UiTheme.ACCENT_TEAL],
		["FIELD CRAFT (2x2)", "field_craft", UiTheme.ACCENT_GREEN],
		["PROJECTS & CODEX [J]", "codex", UiTheme.BORDER_CYAN],
	]:
		var nb: Button = Button.new()
		nb.text = str(pair[0])
		UiTheme.style_button_accent(nb, pair[2], false)
		var target: String = str(pair[1])
		nb.pressed.connect(func() -> void: open_other_modal.emit(target))
		nav.add_child(nb)

	# Exfils summary
	if is_instance_valid(_world) and _world.has_method("get_extraction_status_list"):
		_tab_content.add_child(UiTheme.make_section_header("Extraction Points", UiTheme.ACCENT_GREEN))
		var exs: Array = _world.call("get_extraction_status_list")
		for ex_v: Variant in exs:
			var ex: Dictionary = ex_v as Dictionary
			var el: Label = Label.new()
			el.text = " • %s [%.0fm] — %s (%s)" % [str(ex["name"]), float(ex["dist"]), str(ex["status"]), str(ex["req_text"])]
			el.add_theme_font_size_override("font_size", 12)
			el.add_theme_color_override("font_color", Color.html(str(ex.get("color_hex", "#4ade80"))))
			_tab_content.add_child(el)

	# Accessible Audiovisual Controls (live during ACTIVE)
	_tab_content.add_child(UiTheme.make_section_header("Audiovisual Preferences (Live)", UiTheme.BORDER_CYAN))
	_add_slider("Field of View", "fov", 55.0, 105.0, 1.0)
	_add_slider("Master Volume", "master_vol", 0.0, 1.0, 0.05)
	_add_slider("SFX Volume", "sfx_vol", 0.0, 1.0, 0.05)
	_add_slider("Music Volume", "music_vol", 0.0, 1.0, 0.05)

	# Two-Step Abandon Confirmation
	_tab_content.add_child(UiTheme.make_section_header("Emergency Abandonment", UiTheme.ACCENT_RED))
	if not _abandon_confirm_open:
		var ab_btn: Button = Button.new()
		ab_btn.text = "ABANDON RAID..."
		UiTheme.style_button_accent(ab_btn, UiTheme.ACCENT_RED, false)
		ab_btn.pressed.connect(func() -> void:
			if not GameState.session.is_active():
				return
			_abandon_confirm_open = true
			_abandon_confirm_run_id = GameState.session.active_run_id
			refresh_ui()
		)
		_tab_content.add_child(ab_btn)
	else:
		var ccard: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_RED, UiTheme.BG_CARD_ALT, 12, 10, 3)
		_tab_content.add_child(ccard)
		var cv: VBoxContainer = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		ccard.add_child(cv)

		var risk: Dictionary = GameState.compute_risked_loadout()
		var keep_parts: Array[String] = ["Starters (Vanguard AR, Chrono Multitool)"]
		if not GameState.safe_pocket.is_empty():
			keep_parts.append("Safe Pocket (%d stacks, FiR stripped)" % GameState.safe_pocket.size())
		if GameState.is_gear_insured():
			keep_parts.append("Insured Gear (recovered with wear)")
		var lose_parts: Array[String] = []
		if not GameState.raid_bag.is_empty():
			lose_parts.append("Backpack (%d stacks)" % GameState.raid_bag.size())
		if not GameState.tactical_rig.is_empty():
			lose_parts.append("Tactical Rig (%d stacks)" % GameState.tactical_rig.size())
		if not GameState.material_pouch.is_empty():
			lose_parts.append("Material Pouch (%d stacks)" % GameState.material_pouch.size())
		if not GameState.is_gear_insured():
			var rw_n: Array = risk["weapons"]
			var ra_n: Array = risk["armor"]
			if not rw_n.is_empty() or not ra_n.is_empty():
				lose_parts.append("Uninsured Gear (%d weapons, %d armor)" % [rw_n.size(), ra_n.size()])

		var clbl: Label = Label.new()
		clbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		clbl.text = "CONFIRM ABANDON RAID? (World remains live!)\nKEEP: %s\nLOSE: %s\nNo extraction payout, no clean-extract credit, no KIA XP." % [
			", ".join(keep_parts),
			", ".join(lose_parts) if not lose_parts.is_empty() else "None",
		]
		clbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
		cv.add_child(clbl)

		var crow: HFlowContainer = HFlowContainer.new()
		crow.add_theme_constant_override("h_separation", 8)
		cv.add_child(crow)
		var cancel_ab: Button = Button.new()
		cancel_ab.text = "CANCEL — STAY IN RAID"
		UiTheme.style_button_accent(cancel_ab, UiTheme.BORDER_CYAN, false)
		cancel_ab.pressed.connect(func() -> void:
			_abandon_confirm_open = false
			refresh_ui()
		)
		crow.add_child(cancel_ab)

		var confirm_ab: Button = Button.new()
		confirm_ab.text = "CONFIRM ABANDON (RESOLVE LOSS)"
		UiTheme.style_button_accent(confirm_ab, UiTheme.ACCENT_RED, true)
		confirm_ab.pressed.connect(func() -> void:
			if not GameState.session.is_run_current(_abandon_confirm_run_id):
				_abandon_confirm_open = false
				close_requested.emit()
				return
			_abandon_confirm_open = false
			return_citadel_requested.emit()
		)
		crow.add_child(confirm_ab)


func _build_deploy_tab() -> void:
	var mode_spec: Dictionary = RaidDirector.get_raid_mode(GameState.selected_raid_mode)
	var bdata: Dictionary = Registry.get_biome(GameState.selected_biome)
	var cw: Dictionary = GameState.get_carry_weight_info()
	var risk: Dictionary = GameState.compute_risked_loadout()
	var is_ins: bool = GameState.is_gear_insured()
	var has_meds: bool = (
		int(GameState.tactical_rig.get("Field Medkit", 0)) > 0
		or int(GameState.tactical_rig.get("Bandage Roll", 0)) > 0
		or int(GameState.tactical_rig.get("Field Splint", 0)) > 0
		or int(GameState.tactical_rig.get("Nano-Shield Cell", 0)) > 0
		or int(GameState.raid_bag.get("Field Medkit", 0)) > 0
		or int(GameState.raid_bag.get("Bandage Roll", 0)) > 0
		or int(GameState.raid_bag.get("Field Splint", 0)) > 0
		or int(GameState.raid_bag.get("Nano-Shield Cell", 0)) > 0
	)

	# Primary Expedition Decision Card (visible first — not buried under shop cards!)
	var brief_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_GREEN if is_ins else UiTheme.ACCENT_AMBER, UiTheme.BG_CARD_ALT, 12, 10, 3)
	_tab_content.add_child(brief_card)
	var bv: VBoxContainer = VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	brief_card.add_child(bv)

	var b_hdr: Label = Label.new()
	b_hdr.text = "EXPEDITION BRIEF  •  %s  •  %s  •  %s" % [
		str(bdata["name"]).to_upper(),
		str(mode_spec.get("name", "Tactical Extraction")).to_upper(),
		GameState.selected_difficulty.to_upper(),
	]
	b_hdr.add_theme_font_override("font", UiTheme.get_bold_font())
	b_hdr.add_theme_color_override("font_color", UiTheme.BORDER_CYAN)
	bv.add_child(b_hdr)
	var feature := SectorLayout.feature(bdata.id)
	_contract_label(bv,"%s • %s • %s patrol • %s" % [feature.name,LootEngine.get_container_title(feature.cache),feature.faction,bdata.weather],UiTheme.ACCENT_AMBER)

	var mut_s: String = ", ".join(GameState.selected_mutators) if not GameState.selected_mutators.is_empty() else "None"
	var challenge_preview: Dictionary = ProgressionEngine.validate_challenge(GameState, GameState.selected_difficulty, GameState.selected_mutators)
	var challenge_text := "Challenge: %s" % ("READY • risk %d/ %d" % [int(challenge_preview.get("risk_points", 0)), int(challenge_preview.get("cap", 0))] if bool(challenge_preview.get("ok", false)) else str(challenge_preview.get("error", "Review difficulty and mutators.")))
	var packed_summary: String = "Rig %d/%d · Bag %d/%d · Safe %d/%d · Pouch %d/%d" % [
		PackGrid.cells(GameState.tactical_rig), GameState.get_tactical_rig_capacity(),
		PackGrid.cells(GameState.raid_bag), GameState.get_backpack_capacity(),
		PackGrid.cells(GameState.safe_pocket), GameState.get_safe_pocket_capacity(),
		PackGrid.cells(GameState.material_pouch), GameState.get_material_pouch_capacity(),
	]
	var rw_names: Array[String] = []
	for wid_r: String in risk["weapons"]:
		rw_names.append(PackGrid.label("gun:" + wid_r))
	var prot_names: Array[String] = []
	for wid_p: String in risk.get("protected_weapons", []):
		prot_names.append(PackGrid.label("gun:" + wid_p))
	var ra_names: Array = risk["armor"]

	var ins_status_s: String = ""
	if is_ins:
		var paid_p: int = int(GameState.insurance_record.get("premium_paid", 0))
		ins_status_s = "PAID (%d cr) — Covered: %s" % [paid_p, ", ".join(rw_names + ra_names) if not (rw_names.is_empty() and ra_names.is_empty()) else "Policy Active"]
	elif bool(risk["has_eligible_gear"]):
		ins_status_s = "%d cr replacement • %d cr premium (%d%% off) • rig uninsured" % [risk.eligible_value,risk.insurance_cost,risk.insurance_discount_pct]
	else:
		ins_status_s = "NO ELIGIBLE GEAR AT RISK (Starters / Soulbound protected)"

	var det_lbl: Label = Label.new()
	det_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det_lbl.add_theme_font_size_override("font_size", 11)
	det_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	var readiness := "READY" if has_meds else "NO MEDICAL CARE PACKED"
	det_lbl.text = "Mutators: %s  |  Weight: %.1f/%.1f kg (%s)\nPacked Supplies: %s\nSurvival Care: %s\nGear At Risk: Weapons [%s] · Armor [%s]\nInsurance: %s\nProtected Always: %s & Safe Pocket (%d slots)\nExtraction Payout: Success fee = round((80 + 15×min(kills,10) + 100 boss) × route × mode); extracted goods keep reference value until sold." % [
		mut_s, float(cw["weight_kg"]), float(cw["max_kg"]), str(cw["state"]),
		packed_summary,
		readiness,
		", ".join(rw_names) if not rw_names.is_empty() else "None",
		", ".join(ra_names) if not ra_names.is_empty() else "None",
		ins_status_s,
		", ".join(prot_names) if not prot_names.is_empty() else "Starters",
		GameState.get_safe_pocket_capacity(),
	]
	bv.add_child(det_lbl)
	_contract_label(bv, challenge_text, UiTheme.ACCENT_GREEN if bool(challenge_preview.get("ok", false)) else UiTheme.ACCENT_RED)
	var plan := HFlowContainer.new()
	bv.add_child(plan)
	var speed: float = GameplayHooks.compute_effective_stats({"actor":"player","action":"extract"}).extract_speed_mult
	var heading := Label.new()
	heading.text = "PLAN EXIT  /  tracking only"
	bv.add_child(heading)
	bv.move_child(heading,plan.get_index())
	for route: String in RaidLoop.ROUTES:
		var option := Button.new()
		option.name = "Plan"+route
		var selected := GameState.session.planned_route == route
		var spec: Dictionary = Registry.EXTRACTION_TYPES[route]
		option.text = "%s%s • %.2fs • %.2fx\n%s" % ["> " if selected else "",route,RaidLoop.hold_duration(route,speed),1.0+spec.bonus,RaidLoop.TERMS[route]]
		option.add_theme_font_size_override("font_size",12)
		UiTheme.style_button_accent(option,UiTheme.ACCENT_AMBER if selected else UiTheme.BORDER_CYAN,selected)
		option.pressed.connect(func():
			GameState.session.planned_route = "" if selected else route
			refresh_ui()
		)
		plan.add_child(option)
	var reserves: Array[String] = []
	for uid: String in GameState.hotbar_weapons:
		if uid == "": continue
		var family := GameState.get_ammo_class_for_weapon(uid)
		if family.is_empty(): continue
		var count := GameState.kit.spare(family)
		var suffix := ""
		if count == 0: suffix = " · no spare rounds"
		if count == 0 and GameState.kit.remaining(uid) == 0: suffix = " · emergency magazine" if uid == "ar_vanguard" else " · EMPTY"
		var capacity: int = GameState.kit.mag_capacity(uid)
		reserves.append("%s: MAG %d/%d · RESERVE %d %s%s" % [PackGrid.label("gun:"+uid),GameState.kit.remaining(uid),capacity,count,family,suffix])
	var ammo := Label.new()
	ammo.text = "\n".join(reserves)
	ammo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ammo.add_theme_color_override("font_color",UiTheme.ACCENT_AMBER)
	bv.add_child(ammo)

	if not has_meds:
		var med_warn: Label = Label.new()
		med_warn.text = "⚠ No medical supplies packed (Warning only — deployment still allowed)."
		med_warn.add_theme_font_override("font", UiTheme.get_bold_font())
		med_warn.add_theme_font_size_override("font_size", 11)
		med_warn.add_theme_color_override("font_color", UiTheme.ACCENT_AMBER)
		bv.add_child(med_warn)

	var action_flow: HFlowContainer = HFlowContainer.new()
	action_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_flow.add_theme_constant_override("h_separation", 8)
	action_flow.add_theme_constant_override("v_separation", 6)
	bv.add_child(action_flow)

	var dep_btn: Button = Button.new()
	dep_btn.text = "DEPLOY NOW"
	dep_btn.disabled = SaveManager.cloud_hydration_pending
	UiTheme.style_button_accent(dep_btn, UiTheme.ACCENT_GREEN, true)
	dep_btn.pressed.connect(func() -> void: deploy_raid_requested.emit())
	action_flow.add_child(dep_btn)

	var pack_btn: Button = Button.new()
	pack_btn.text = "PACK SUPPLIES [TAB]"
	UiTheme.style_button_accent(pack_btn, UiTheme.BORDER_CYAN, false)
	pack_btn.pressed.connect(func() -> void: open_other_modal.emit("InventoryModal"))
	action_flow.add_child(pack_btn)

	var ins_btn: Button = Button.new()
	if is_ins:
		var policy := GameState.insurance_record.duplicate(true)
		var paid_amt: int = int(GameState.insurance_record.get("premium_paid", 0))
		ins_btn.text = "CANCEL INSURANCE (REFUND %d cr)" % paid_amt
		UiTheme.style_button_accent(ins_btn, UiTheme.ACCENT_AMBER, true)
		ins_btn.pressed.connect(func() -> void:
			var cres: Dictionary = GameState.cancel_insurance(policy)
			if bool(cres.get("ok", false)):
				EventBus.notification_pushed.emit("Insurance cancelled (+%d cr refunded)." % int(cres["refund"]), "#4ade80")
			else:
				EventBus.notification_pushed.emit(str(cres.get("error", "Cannot cancel")), "#fb7185")
			refresh_ui()
		)
	else:
		var ins_cost: int = int(risk["insurance_cost"])
		var has_elig: bool = bool(risk["has_eligible_gear"])
		ins_btn.text = ("INSURE GEAR (%d cr)" % ins_cost) if has_elig else "NO INSURABLE GEAR"
		ins_btn.disabled = (not has_elig) or GameState.credits < ins_cost
		UiTheme.style_button_accent(ins_btn, UiTheme.ACCENT_AMBER, false)
		ins_btn.pressed.connect(func() -> void:
			var pres: Dictionary = GameState.purchase_insurance(risk)
			if bool(pres.get("ok", false)):
				EventBus.notification_pushed.emit("Loadout insured (-%d cr). Policy covers eligible weapons & armor." % int(pres["premium_paid"]), "#4ade80")
			else:
				EventBus.notification_pushed.emit(str(pres.get("error", "Cannot insure")), "#fb7185")
			refresh_ui()
		)
	action_flow.add_child(ins_btn)

	var arm_avg: float = GameState.get_average_armor_durability()
	var armor_quote := GameState.equipped_repair_quote()
	var arm_cost: int = armor_quote.cost
	var arm_rep_btn: Button = Button.new()
	arm_rep_btn.text = "REPAIR ARMOR (%.0f%% -> %d cr)" % [arm_avg, arm_cost] if arm_cost > 0 else "ARMOR 100%%"
	arm_rep_btn.disabled = arm_cost <= 0 or GameState.credits < arm_cost
	UiTheme.style_button_accent(arm_rep_btn, UiTheme.ACCENT_TEAL, false)
	arm_rep_btn.pressed.connect(func() -> void:
		var paid := GameState.repair_all_armor(armor_quote)
		if paid > 0: AudioManager.play_sfx("anvil_strike")
		refresh_ui()
	)
	action_flow.add_child(arm_rep_btn)

	# Pluggable Raid Mode Selector (RaidDirector)
	_tab_content.add_child(UiTheme.make_section_header("Raid Mode (Pluggable RaidDirector)", UiTheme.ACCENT_AMBER))
	var rm_grid: GridContainer = GridContainer.new()
	rm_grid.columns = UiTheme.responsive_columns(self, 2, 2, 1)
	rm_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rm_grid.add_theme_constant_override("h_separation", 8)
	rm_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(rm_grid)
	var all_modes: Dictionary = RaidDirector.get_raid_modes()
	for mid_v: Variant in all_modes.keys():
		var mid: String = str(mid_v)
		var ms: Dictionary = all_modes[mid]
		var is_msel: bool = GameState.selected_raid_mode == mid
		var mbtn: Button = Button.new()
		mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbtn.text = "%s%s\n%s" % [
			str(ms.get("name", mid)).to_upper(),
			"  ★ ACTIVE" if is_msel else "",
			str(ms.get("subtitle", "")),
		]
		UiTheme.style_button_accent(mbtn, Color.html(str(ms.get("color", "#38bdf8"))), is_msel)
		var mode_key: String = mid
		mbtn.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			GameState.selected_raid_mode = mode_key
			SaveManager.save_game()
			refresh_ui()
		)
		rm_grid.add_child(mbtn)

	# Difficulty Tier selector
	_tab_content.add_child(UiTheme.make_section_header("Difficulty Tier", UiTheme.BORDER_CYAN))
	var d_flow: HFlowContainer = HFlowContainer.new()
	d_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_flow.add_theme_constant_override("h_separation", 6)
	d_flow.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(d_flow)
	for dname: String in ["Standard", "Veteran", "Nightmare", "Chaos"]:
		var d: Dictionary = Registry.DIFFICULTIES[dname]
		var db: Button = Button.new()
		var is_sel: bool = GameState.selected_difficulty == dname
		db.text = "%s  (%.2fx Loot)" % [dname.to_upper(), float(d["loot_mult"])]
		UiTheme.style_button_accent(db, Color(str(d["color"])), is_sel)
		var dn: String = dname
		db.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			var result: Dictionary = GameState.select_challenge(dn, GameState.selected_mutators, GameState.selected_raid_mode)
			if not bool(result.get("ok", false)):
				EventBus.notification_pushed.emit(str(result.get("error", "Challenge is locked.")), "#fbbf24")
			refresh_ui()
		)
		d_flow.add_child(db)

	# 7 Stackable Mutators
	_tab_content.add_child(UiTheme.make_section_header("Raid Mutators (Stackable)", UiTheme.ACCENT_PURPLE))
	var m_grid: GridContainer = GridContainer.new()
	m_grid.columns = UiTheme.responsive_columns(self, 4, 2, 1)
	m_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_grid.add_theme_constant_override("h_separation", 6)
	m_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(m_grid)
	for mname: String in Registry.MUTATORS.keys():
		var m: Dictionary = Registry.MUTATORS[mname]
		var mb: Button = Button.new()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var on: bool = GameState.selected_mutators.has(mname)
		mb.text = "%s %s (%.2fx)\n%s" % ["[ON]" if on else "[OFF]", mname, float(m["loot_mult"]), str(m.get("desc", ""))]
		UiTheme.style_button_accent(mb, UiTheme.ACCENT_PURPLE, on)
		var mn: String = mname
		mb.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			var proposed: Array[String] = GameState.selected_mutators.duplicate()
			if proposed.has(mn):
				proposed.erase(mn)
			else:
				proposed.append(mn)
			var result: Dictionary = GameState.select_challenge(GameState.selected_difficulty, proposed, GameState.selected_raid_mode)
			if not bool(result.get("ok", false)):
				EventBus.notification_pushed.emit(str(result.get("error", "Mutator combination is locked.")), "#fbbf24")
			refresh_ui()
		)
		m_grid.add_child(mb)

	# 12 Biomes Grid
	_tab_content.add_child(UiTheme.make_section_header("Raid Sectors (12 Biomes & Apex Bosses)", UiTheme.ACCENT_AMBER))
	var b_grid: GridContainer = GridContainer.new()
	b_grid.columns = UiTheme.responsive_columns(self, 3, 2, 1)
	b_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_grid.add_theme_constant_override("h_separation", 8)
	b_grid.add_theme_constant_override("v_separation", 8)
	_tab_content.add_child(b_grid)
	for b: Dictionary in Registry.BIOMES:
		var bid: String = str(b["id"])
		var boss: Dictionary = b["boss"]
		var sel: bool = GameState.selected_biome == bid
		var acc: Color = Color(str(b.get("accent_color", "#38bdf8")))
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s%s\n%s\nBoss: %s [%s]" % [
			str(b["name"]).to_upper(),
			"  ★ SELECTED" if sel else "",
			str(b.get("subtitle", "")),
			str(boss["name"]),
			str(boss["element"]),
		]
		UiTheme.style_button_accent(btn, acc, sel)
		btn.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			var previous := GameState.selected_biome
			GameState.selected_biome = bid
			if not SaveManager.save_game():
				GameState.selected_biome = previous
				EventBus.notification_pushed.emit("Save failed. Sector selection restored.","#fb7185")
			refresh_ui()
		)
		b_grid.add_child(btn)


func _build_armory_tab() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Weapon slots · 3 is reserved for the multitool · 4–9 quick use", UiTheme.ACCENT_AMBER))
	var hb_flow: HFlowContainer = HFlowContainer.new()
	hb_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb_flow.add_theme_constant_override("h_separation", 6)
	hb_flow.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(hb_flow)
	for si: int in range(2):
		var swid: String = GameState.hotbar_weapons[si] if si < GameState.hotbar_weapons.size() else ""
		var sname: String = PackGrid.label("gun:" + swid) if not swid.is_empty() else "[Empty]"
		var sb: Button = Button.new()
		sb.text = "[%d] %s" % [si + 1, sname]
		UiTheme.style_button_accent(sb, UiTheme.ACCENT_AMBER, _selected_hotbar_slot == si)
		var cap_si: int = si
		sb.pressed.connect(func() -> void:
			_selected_hotbar_slot = cap_si
			refresh_ui()
		)
		hb_flow.add_child(sb)

	var storage := Button.new()
	storage.text = "MANAGE STASH [Tab]"
	storage.pressed.connect(func() -> void: open_other_modal.emit("InventoryModal"))
	hb_flow.add_child(storage)
	var slot := _selected_hotbar_slot
	var selected: String = GameState.hotbar_weapons[slot]
	var weight := GameState.get_carry_weight_info()
	var loadout_row := HFlowContainer.new()
	_tab_content.add_child(loadout_row)
	loadout_row.add_child(UiTheme.make_stat_pill("Load", "%.1f / %.1f kg · %s" % [weight.weight_kg, weight.max_kg, weight.state], UiTheme.ACCENT_AMBER))
	if not selected.is_empty():
		var fittings: Dictionary = GameState.weapon_attachments.get(selected, {})
		var level := int(GameState.weapon_temper.get(selected, 0))
		var max_d := DurabilityEngine.get_max_durability(selected, level)
		var durability := float(GameState.weapon_durability.get(selected, max_d))
		var stats := CombatPipeline.compute_weapon_stats(selected, fittings, level, durability / max_d)
		loadout_row.add_child(UiTheme.make_stat_pill("Slot %d" % (slot + 1), "%s · %.1f kg" % [stats.name, InventoryEngine.weapon_weight(selected, fittings)], UiTheme.BORDER_CYAN))
		loadout_row.add_child(UiTheme.make_stat_pill("Condition", DurabilityEngine.get_condition(durability, max_d), UiTheme.ACCENT_GREEN))
		if selected != "tool_chrono":
			var store := Button.new()
			store.text = "STORE AT HOME"
			store.disabled = GameState.is_gear_insured()
			store.pressed.connect(func() -> void:
				if GameState.hotbar_weapons[slot] == selected:
					_equip_and_save("", slot)
			)
			loadout_row.add_child(store)
		if not stats.is_melee:
			var detail := Label.new()
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.text = "Fitted stats   ·   %.1f damage × %d   ·   %s   ·   %d %s   ·   %.0f m   ·   %.2f s reload" % [stats.dmg, stats.pellets, stats.element, stats.mag, GameState.get_ammo_class_for_weapon(selected), stats.range, stats.reload]
			_tab_content.add_child(detail)
			_build_fittings(slot, selected)
	if GameState.is_gear_insured():
		_tab_content.add_child(UiTheme.make_section_header("Insured kit locked · Purchases stay at home", UiTheme.ACCENT_AMBER))
	_tab_content.add_child(UiTheme.make_section_header("Reserve ammunition · Buy for stash",UiTheme.ACCENT_AMBER))
	var supplies := HFlowContainer.new()
	_tab_content.add_child(supplies)
	for family: String in PackGrid.ROUNDS:
		var q := CitadelMarket.quote(family)
		var buy := Button.new()
		buy.text = "%s ×%d · %d cr" % [family,q.qty,q.cost]
		buy.disabled = q.error != ""
		buy.pressed.connect(_purchase.bind(q,buy))
		supplies.add_child(buy)
	_tab_content.add_child(UiTheme.make_section_header("Armory · Destination: slot %d" % (slot + 1), UiTheme.BORDER_CYAN))
	var w_grid: GridContainer = GridContainer.new()
	w_grid.columns = UiTheme.responsive_columns(self, 3, 2, 1)
	w_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_grid.add_theme_constant_override("h_separation", 8)
	w_grid.add_theme_constant_override("v_separation", 8)
	_tab_content.add_child(w_grid)

	var offers: Array = GameState.unlocked_weapons.duplicate()
	for model: String in Registry.WEAPONS:
		if Registry.WEAPONS[model].cost > 0: offers.append("buy:" + model)
	for offer: String in offers:
		if offer == "tool_chrono": continue
		var wid := offer.trim_prefix("buy:")
		var w: Dictionary = Registry.get_weapon(wid)
		var owned := not offer.begins_with("buy:")
		var eq_slot: int = GameState.hotbar_weapons.find(wid) if owned else -1
		var rar_col: Color = UiTheme.get_rarity_color(str(w["rarity"]))
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action_s := "EQUIP → %d" % (slot + 1)
		if not owned:
			var destination := "HOME" if GameState.is_gear_insured() or not selected.is_empty() else "SLOT %d" % (slot + 1)
			action_s = "BUY %d cr → %s" % [w.cost, destination]
		elif eq_slot == slot:
			action_s = "EQUIPPED"
		elif eq_slot >= 0:
			action_s = "MOVE %d → %d" % [eq_slot + 1, slot + 1]
		btn.disabled = owned and (eq_slot == slot or GameState.is_gear_insured())
		btn.text = "%s  [%s]\n%s • %s • DMG %.0f\n%s" % [PackGrid.label("gun:" + wid), str(w["rarity"]), str(w["class"]), str(w["element"]), float(w["dmg"]), action_s]
		UiTheme.style_button_accent(btn, rar_col, eq_slot >= 0)
		var w_id: String = wid
		btn.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			if owned:
				_equip_and_save(w_id, slot)
				return
			elif GameState.credits >= int(w["cost"]):
				var prev := GameState.serialize()
				if GameState.is_gear_insured() or not GameState.hotbar_weapons[slot].is_empty():
					var stock := GameState.kit.stock("stash")
					stock["gun:" + w_id + "~pending"] = 1
					if not GameState.kit.can_fit("stash",stock):
						EventBus.notification_pushed.emit("No room for this weapon. Sort your stash or choose an empty slot.","#fbbf24")
						return
				GameState.credits -= int(w["cost"])
				var copy := GameState.kit.issue_weapon(w_id, "Purchased")
				if not GameState.is_gear_insured() and GameState.hotbar_weapons[slot].is_empty():
					GameState.equip_weapon_to_slot(copy, slot)
				_save_loadout(prev)
			else:
				EventBus.notification_pushed.emit("Need %d cr to buy %s." % [int(w["cost"]), str(w["name"])], "#fb7185")
			refresh_ui()
		)
		w_grid.add_child(btn)


func _save_loadout(previous: Dictionary) -> void:
	if not SaveManager.save_game():
		GameState.hydrate(previous)
		EventBus.active_weapon_changed.emit(GameState.active_hotbar_slot, GameState.get_active_weapon_id())
		EventBus.notification_pushed.emit("Save failed. Loadout restored.", "#fb7185")


func _equip_and_save(wid: String, slot: int) -> void:
	var previous := GameState.serialize()
	var result := GameState.equip_weapon_to_slot(wid, slot)
	if result.ok:
		_save_loadout(previous)
	else:
		EventBus.notification_pushed.emit(result.error, "#fbbf24")
	refresh_ui()


func _build_fittings(slot: int, active_w: String) -> void:
	_tab_content.add_child(UiTheme.make_section_header("Attachments · Slot %d" % (slot + 1), UiTheme.ACCENT_TEAL))
	var a_grid: GridContainer = GridContainer.new()
	a_grid.columns = UiTheme.responsive_columns(self, 5, 3, 2)
	a_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_grid.add_theme_constant_override("h_separation", 6)
	a_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(a_grid)

	var cur_atts: Dictionary = GameState.weapon_attachments.get(active_w, {})
	for aid: String in Registry.ATTACHMENTS.keys():
		if not CombatPipeline.accepts_attachment(active_w, aid):
			continue
		var att: Dictionary = Registry.ATTACHMENTS[aid]
		var owned_a: bool = GameState.unlocked_attachments.has(aid)
		var installed: bool = str(cur_atts.get(str(att["slot"]), "")) == aid
		var ab: Button = Button.new()
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.text = "%s\n%s · %s" % [att.name, att.slot, "REMOVE" if installed else ("FIT" if owned_a else "%d cr" % att.cost)]
		ab.disabled = GameState.is_gear_insured()
		UiTheme.style_button_accent(ab, UiTheme.ACCENT_TEAL, installed)
		var a_id: String = aid
		ab.pressed.connect(func() -> void:
			var error := GameState.change_attachment(slot, active_w, a_id)
			if not error.is_empty():
				EventBus.notification_pushed.emit(error, "#fbbf24")
			refresh_ui()
		)
		a_grid.add_child(ab)


func _build_abilities_tab() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Combat Companions (6)", UiTheme.ACCENT_TEAL))
	var c_grid: GridContainer = GridContainer.new()
	c_grid.columns = UiTheme.responsive_columns(self, 6, 3, 2)
	c_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_grid.add_theme_constant_override("h_separation", 6)
	c_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(c_grid)
	for cid: String in Registry.COMPANIONS.keys():
		var c: Dictionary = Registry.COMPANIONS[cid]
		var owned: bool = GameState.unlocked_companions.has(cid)
		var active_c: bool = GameState.equipped_companion == cid
		var cb: Button = Button.new()
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.text = "%s\n%s" % [str(c["name"]), "ACTIVE" if active_c else ("EQUIP" if owned else "%d cr" % int(c["cost"]))]
		UiTheme.style_button_accent(cb, UiTheme.ACCENT_TEAL, active_c)
		var c_id: String = cid
		cb.pressed.connect(func() -> void:
			if not cb.is_queued_for_deletion(): _trade_feedback(CitadelMarket.recruit(c_id,false,owned)))
		c_grid.add_child(cb)

	_tab_content.add_child(UiTheme.make_section_header("Ability Build Presets", UiTheme.ACCENT_PURPLE))
	var preset_grid: GridContainer = GridContainer.new()
	preset_grid.columns = UiTheme.responsive_columns(self, 3, 3, 1)
	preset_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_grid.add_theme_constant_override("h_separation", 6)
	preset_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(preset_grid)
	for preset_name: String in GameState.ability_presets.keys():
		var preset_btn: Button = Button.new()
		preset_btn.text = "%s\n%s" % [preset_name, "ACTIVE" if GameState.active_ability_preset == preset_name else "LOAD"]
		preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiTheme.style_button_accent(preset_btn, UiTheme.ACCENT_PURPLE, GameState.active_ability_preset == preset_name)
		var captured_name := preset_name
		preset_btn.pressed.connect(func() -> void:
			var result: Dictionary = GameState.load_ability_preset(captured_name)
			if result.ok:
				EventBus.notification_pushed.emit("Loaded ability preset: %s" % captured_name, "#c084fc")
			else:
				EventBus.notification_pushed.emit(str(result.get("error", "Preset load failed.")), "#fbbf24")
			refresh_ui()
		)
		preset_grid.add_child(preset_btn)
	var save_preset: Button = Button.new()
	save_preset.text = "SAVE ACTIVE BUILD → CUSTOM"
	save_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button_accent(save_preset, UiTheme.BORDER_CYAN, false)
	save_preset.pressed.connect(func() -> void:
		var result: Dictionary = GameState.save_ability_preset("Custom")
		if result.ok:
			EventBus.notification_pushed.emit("Saved active build as Custom.", "#4ade80")
		else:
			EventBus.notification_pushed.emit(str(result.get("error", "Preset save failed.")), "#fbbf24")
		refresh_ui()
	)
	preset_grid.add_child(save_preset)

	_tab_content.add_child(UiTheme.make_section_header("Active Abilities (31 — Movement Z / Tactical Q / Utility F / Ultimate G)", UiTheme.BORDER_CYAN))
	var ab_grid: GridContainer = GridContainer.new()
	ab_grid.columns = UiTheme.responsive_columns(self, 4, 2, 1)
	ab_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab_grid.add_theme_constant_override("h_separation", 6)
	ab_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(ab_grid)
	for abid: String in Registry.ABILITIES.keys():
		var ab: Dictionary = Registry.ABILITIES[abid]
		var owned: bool = GameState.unlocked_abilities.has(abid)
		var equipped: bool = str(GameState.equipped_abilities.get(str(ab["slot"]), "")) == abid
		var ecol: Color = UiTheme.get_element_color(str(ab.get("element", "Kinetic")))
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s [%s]\n%s • %.1fs CD • E%d\n%s" % [
			str(ab["name"]),
			str(ab["slot"]),
			str(ab.get("element", "Kinetic")),
			float(ab.get("cd", 6.0)),
			AbilityEngine.energy_cost(abid),
			"EQUIPPED" if equipped else ("EQUIP" if owned else "%d cr" % int(ab["cost"])),
		]
		UiTheme.style_button_accent(btn, ecol, equipped)
		var a_id: String = abid
		btn.pressed.connect(func() -> void:
			if not btn.is_queued_for_deletion(): _trade_feedback(CitadelMarket.recruit(a_id,true,owned)))
		ab_grid.add_child(btn)


func _build_upgrades_tab() -> void:
	_build_progression_panel()
	_tab_content.add_child(UiTheme.make_section_header("Citadel & Rig Tier Upgrades", UiTheme.ACCENT_AMBER))
	_add_tier_upgrade("Backpack", GameState.backpack_level, Registry.BACKPACK_TIERS, "backpack_level")
	_add_tier_upgrade("Safe Pocket", GameState.safe_pocket_level, Registry.SAFE_POCKET_TIERS, "safe_pocket_level")
	_add_tier_upgrade("Citadel Stash", GameState.stash_level, Registry.STASH_TIERS, "stash_level")
	_add_tier_upgrade("Queue Speed", GameState.queue_speed_level, Registry.QUEUE_SPEED_TIERS, "queue_speed_level")
	_add_tier_upgrade("Hydroponics Bay", GameState.hydroponics_level, Registry.HYDROPONICS_TIERS, "hydroponics_level")
	_add_tier_upgrade("Multitool Tier", GameState.multitool_tier, Registry.MULTITOOLS, "multitool_tier")


func _build_progression_panel() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Character Progression & Specialization", UiTheme.BORDER_CYAN))
	var snapshot: Dictionary = GameState.get_progression_snapshot()
	var summary := HFlowContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_constant_override("h_separation", 8)
	summary.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(summary)
	summary.add_child(UiTheme.make_stat_pill("Account", "Lv.%d" % int(snapshot.level), UiTheme.BORDER_CYAN))
	summary.add_child(UiTheme.make_stat_pill("XP", "%d / %d" % [int(snapshot.xp), int(snapshot.next_xp)], UiTheme.ACCENT_GREEN))
	summary.add_child(UiTheme.make_stat_pill("Total XP", "%d" % int(snapshot.total_xp), UiTheme.ACCENT_PURPLE))
	summary.add_child(UiTheme.make_stat_pill("Failures", "%d" % int(snapshot.recovery_streak), UiTheme.ACCENT_AMBER))

	var goal: Dictionary = ProgressionEngine.get_next_goal(GameState)
	_contract_label(_tab_content, "NEXT: %s • %s • %s" % [str(goal.get("title", "Explore")), str(goal.get("progress", "")), str(goal.get("detail", ""))], UiTheme.ACCENT_AMBER)

	var skills: GridContainer = GridContainer.new()
	skills.columns = UiTheme.responsive_columns(self, 3, 2, 1)
	skills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills.add_theme_constant_override("h_separation", 6)
	skills.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(skills)
	for skill: String in ProgressionEngine.SKILLS:
		var record: Dictionary = snapshot.skills.get(skill, {})
		var skill_card := UiTheme.make_card(UiTheme.BORDER_MUTED)
		skill_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var skill_body := VBoxContainer.new()
		skill_card.add_child(skill_body)
		var skill_title := Label.new()
		skill_title.text = "%s  •  Lv.%d" % [skill.to_upper(), int(record.get("level", 0))]
		skill_title.add_theme_font_override("font", UiTheme.get_bold_font())
		skill_title.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
		skill_body.add_child(skill_title)
		_contract_label(skill_body, "%d / %d XP • %s" % [int(record.get("xp", 0)), int(record.get("cap", 20)) * 150, ProgressionEngine.SOURCES.get(skill, "")], UiTheme.TEXT_SECONDARY)
		skills.add_child(skill_card)

	var disciplines := GridContainer.new()
	disciplines.columns = UiTheme.responsive_columns(self, 3, 3, 1)
	disciplines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disciplines.add_theme_constant_override("h_separation", 6)
	disciplines.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(disciplines)
	for discipline: String in ProgressionEngine.SPECIALIZATIONS.keys():
		var discipline_button := Button.new()
		discipline_button.name = "Specialization_" + discipline
		discipline_button.text = "%s\n%s%s" % [discipline.to_upper(), str(ProgressionEngine.SPECIALIZATIONS[discipline].desc), "\nACTIVE" if snapshot.selected_specialization == discipline else ""]
		discipline_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		discipline_button.disabled = not snapshot.selected_specialization.is_empty() or not ProgressionEngine.can_specialize(GameState)
		UiTheme.style_button_accent(discipline_button, UiTheme.ACCENT_PURPLE, snapshot.selected_specialization == discipline)
		_size_trade_button(discipline_button)
		var chosen := discipline
		discipline_button.pressed.connect(func() -> void:
			var result := GameState.select_specialization(chosen)
			_trade_feedback(str(result.get("error", "")), "Specialization selected: " + chosen)
		)
		disciplines.add_child(discipline_button)

	var node_grid := GridContainer.new()
	node_grid.columns = UiTheme.responsive_columns(self, 3, 2, 1)
	node_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_grid.add_theme_constant_override("h_separation", 6)
	node_grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(node_grid)
	for node_id: String in ProgressionEngine.SPECIALIZATION_NODES.keys():
		var node: Dictionary = ProgressionEngine.SPECIALIZATION_NODES[node_id]
		if not snapshot.selected_specialization.is_empty() and str(node.discipline) != snapshot.selected_specialization:
			continue
		var node_button := Button.new()
		node_button.name = "Node_" + node_id
		var ready: bool = ProgressionEngine.node_ready(GameState, node) and snapshot.selected_specialization == str(node.discipline)
		var equipped: bool = snapshot.equipped_nodes.has(node_id)
		node_button.text = "%s\n%s • Lv.%d\n%s" % [str(node.name), str(ProgressionEngine.STAT_LABELS.get(str(node.stat), node.stat)), int(node.level), "EQUIPPED" if equipped else ("EQUIP" if ready else "LOCKED")]
		node_button.disabled = not ready or equipped
		node_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiTheme.style_button_accent(node_button, UiTheme.ACCENT_GREEN if equipped else UiTheme.BORDER_CYAN, equipped)
		_size_trade_button(node_button)
		var chosen_node := node_id
		node_button.pressed.connect(func() -> void:
			var result := GameState.equip_specialization_node(chosen_node)
			_trade_feedback(str(result.get("error", "")), "Specialization node equipped.")
		)
		node_grid.add_child(node_button)

	var actions := HFlowContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_child(actions)
	var respec := Button.new()
	respec.name = "RespecSpecialization"
	respec.text = "RESET DISCIPLINE (25 ESSENCE)"
	respec.disabled = snapshot.selected_specialization.is_empty()
	UiTheme.style_button_accent(respec, UiTheme.ACCENT_AMBER, false)
	_size_trade_button(respec)
	respec.pressed.connect(func() -> void:
		var result := GameState.respec_specialization()
		_trade_feedback(str(result.get("error", "")), "Discipline reset.")
	)
	actions.add_child(respec)
	var cache: Dictionary = snapshot.recovery_cache
	if bool(cache.get("available", false)):
		var recovery := Button.new()
		recovery.name = "ClaimRecoveryCache"
		recovery.text = "CLAIM RECOVERY CACHE"
		UiTheme.style_button_accent(recovery, UiTheme.ACCENT_GREEN, true)
		_size_trade_button(recovery)
		recovery.pressed.connect(func() -> void:
			var result := GameState.claim_recovery_cache()
			_trade_feedback(str(result.get("error", "")), "Recovery Cache claimed.")
		)
		actions.add_child(recovery)


func _build_crew_tab() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Citadel Crew • Founding Charter & Optional Duties", UiTheme.ACCENT_PURPLE))
	_contract_label(_tab_content, "All eight founding residents keep their existing passive benefits. Duty Orders improve one existing home service; commissioning never adds free items or changes raid settlement.", UiTheme.TEXT_SECONDARY)
	var roster: Array[Dictionary]=GameState.get_crew_roster()
	for resident: Dictionary in roster:
		var card:=UiTheme.make_card(UiTheme.BORDER_MUTED)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_tab_content.add_child(card)
		var body:=VBoxContainer.new()
		body.add_theme_constant_override("separation",5)
		card.add_child(body)
		_contract_label(body, "%s • %s" % [str(resident.name).to_upper(),str(resident.role)], UiTheme.ACCENT_AMBER)
		_contract_label(body, "%s • %s" % [str(resident.station).replace("_"," ").capitalize(),str(resident.description)], UiTheme.TEXT_SECONDARY)
		var active: Dictionary=resident.get("duty",{})
		_contract_label(body, "FOUNDING CHARTER • ACTIVE" if resident.get("charter_active",false) else "Charter unavailable", UiTheme.ACCENT_GREEN if resident.get("charter_active",false) else UiTheme.ACCENT_RED)
		if not active.is_empty():
			_contract_label(body, "DUTY • %s • %s" % [str(active.name),str(active.detail)], UiTheme.ACCENT_TEAL)
			var clear_quote: Dictionary=GameState.preview_clear_crew_duty(str(active.slot))
			var clear:=Button.new()
			clear.text="CLEAR DUTY • NO REFUND"
			clear.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			UiTheme.style_button_accent(clear,UiTheme.ACCENT_AMBER,false)
			_size_trade_button(clear)
			var clear_slot:=str(active.slot)
			clear.pressed.connect(func() -> void:
				var result: Dictionary=GameState.clear_crew_duty(clear_slot,clear_quote)
				_trade_feedback(str(result.get("error","")),"Crew duty cleared.")
			)
			body.add_child(clear)
		else:
			for duty_id: String in CrewEngine.DUTIES.keys():
				var duty: Dictionary=CrewEngine.DUTIES[duty_id]
				if str(duty.npc_id)!=str(resident.npc_id): continue
				var quote: Dictionary=GameState.preview_crew_duty(duty_id)
				var btn:=Button.new()
				btn.name="CrewDuty_"+duty_id
				btn.text="COMMISSION %s • %d cr + %s\n%s" % [str(duty.name),int(duty.cost),UiTheme.format_mats(duty.mats),str(duty.detail)]
				btn.disabled=not bool(quote.get("ok",false)) or GameState.credits<int(duty.cost) or not GameState.has_materials(duty.mats)
				btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				UiTheme.style_button_accent(btn,UiTheme.BORDER_CYAN,bool(quote.get("ok",false)))
				_size_trade_button(btn)
				var chosen_duty:=duty_id
				btn.pressed.connect(func() -> void:
					var result: Dictionary=GameState.commission_crew_duty(chosen_duty,quote)
					_trade_feedback(str(result.get("error","")),"Duty commissioned for "+str(resident.name)+".")
				)
				body.add_child(btn)

	_tab_content.add_child(UiTheme.make_section_header("Trophy Record • Global Bonuses Stay Active", UiTheme.BORDER_CYAN))
	var record: Dictionary=GameState.get_trophy_record()
	_contract_label(_tab_content,"%d / %d distinct trophies • displayed mounts are cosmetic" % [int(record.earned),int(record.total)],UiTheme.ACCENT_GREEN)
	var perks: Dictionary=record.perks
	_contract_label(_tab_content,"Shield %.0f%% • Crit %.0f%% • Weapon %.0f%% • Move %.0f%% • Loot %.0f%% • Extract XP %.0f%%" % [(float(perks.max_shield_mult)-1.0)*100.0,float(perks.crit_bonus)*100.0,(float(perks.weapon_dmg_mult)-1.0)*100.0,(float(perks.move_speed_mult)-1.0)*100.0,(float(perks.loot_value_mult)-1.0)*100.0,(float(perks.extract_xp_mult)-1.0)*100.0],UiTheme.TEXT_SECONDARY)
	if not GameState.get_crew_duty("arcane_table").is_empty():
		for trophy: Dictionary in record.rows:
			_contract_label(_tab_content,"%s • %s • %s" % ["OWNED" if trophy.earned else "LOCKED",trophy.name,trophy.perk],UiTheme.ACCENT_GREEN if trophy.earned else UiTheme.TEXT_MUTED)

	_tab_content.add_child(UiTheme.make_section_header("Estate Mastery",UiTheme.ACCENT_AMBER))
	var level:=clampi(GameState.estate.level,1,EstateData.LEVELS.size())
	var current: Dictionary=EstateData.LEVELS[level-1]
	_contract_label(_tab_content,"%s • Tier %d/5 • %d successful raids" % [str(current.name),level,GameState.raids_completed],UiTheme.TEXT_PRIMARY)
	if level<EstateData.LEVELS.size():
		var next: Dictionary=EstateData.LEVELS[level]
		var mats: Dictionary=next.mats
		var gaps: Array[String]=[]
		for item: String in mats:
			var missing:=maxi(0,int(mats[item])-int(GameState.stash.get(item,0)))
			if missing>0: gaps.append("%s %d" % [item,missing])
		_contract_label(_tab_content,"NEXT %s • raids %d/%d • credits %d/%d • missing %s" % [str(next.name),mini(GameState.raids_completed,int(next.raids)),int(next.raids),min(GameState.credits,int(next.cost)),int(next.cost),", ".join(gaps) if not gaps.is_empty() else "None"],UiTheme.ACCENT_TEAL)
	else:
		_contract_label(_tab_content,"All four estate wings are open. Continue with existing contracts, trophies and pinned workshop projects.",UiTheme.ACCENT_GREEN)
	var goal: Dictionary=CrewEngine.endgame_goal(GameState)
	_contract_label(_tab_content,"NEXT HOME GOAL • %s • %s • %s" % [str(goal.get("title","Citadel operations")),str(goal.get("progress","")),str(goal.get("detail",""))],UiTheme.ACCENT_PURPLE)
	var room_names: Array[String]=[]
	for room: Dictionary in GameState.estate_rooms.get("rooms",[]):
		if room.enclosed and str(room.name)!="Enclosed room": room_names.append("%s • %s" % [room.name,room.effect])
	_contract_label(_tab_content,"ACTIVE ROOMS • %s" % ("; ".join(room_names) if not room_names.is_empty() else "No specialist rooms commissioned"),UiTheme.TEXT_SECONDARY)


func _add_tier_upgrade(label_txt: String, cur_lv: int, tiers: Array[Dictionary], level_key: String) -> void:
	var card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
	_tab_content.add_child(card)
	var row: HFlowContainer = HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 6)
	card.add_child(row)

	var cur_idx: int = clampi(cur_lv - 1, 0, tiers.size() - 1)
	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.text = "%s — Lv.%d / %d (%s)" % [label_txt, cur_lv, tiers.size(), str(tiers[cur_idx]["name"])]
	lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	row.add_child(lbl)

	if cur_lv < tiers.size():
		var nxt: Dictionary = tiers[cur_lv]
		var can_pay: bool = GameState.credits >= int(nxt["cost"]) and GameState.has_materials(nxt.get("mats", {}))
		var btn: Button = Button.new()
		var mat_s: String = UiTheme.format_mats(nxt.get("mats", {}))
		btn.text = "UPGRADE -> %s (%d cr%s)" % [str(nxt["name"]), int(nxt["cost"]), (" + " + mat_s) if mat_s != "None" else ""]
		btn.disabled = not can_pay
		UiTheme.style_button_accent(btn, UiTheme.ACCENT_GREEN, can_pay)
		btn.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			if label_txt == "Backpack":
				var result := GameState.workshop.craft("loom_tailor","pack_" + str(cur_lv))
				if not result.ok: EventBus.notification_pushed.emit(result.error,"#fb7185")
				refresh_ui()
				return
			_trade_feedback(CitadelMarket.upgrade(level_key,cur_lv))
		)
		row.add_child(btn)
	else:
		row.add_child(UiTheme.make_badge("MAX TIER", UiTheme.ACCENT_AMBER, 11))


func _trade_feedback(error: String, message := "Saved.") -> void:
	if error.is_empty(): AudioManager.play_sfx("arcane_chime")
	EventBus.notification_pushed.emit(message if error.is_empty() else error,"#4ade80" if error.is_empty() else "#fbbf24")
	refresh_ui()


func _purchase(q: Dictionary, source: Button) -> void:
	if not visible or not GameState.session.can_edit_home() or source.is_queued_for_deletion(): return
	var result := CitadelMarket.purchase(q)
	_trade_feedback(result.error,result.get("message",""))


func _size_trade_button(btn: Button) -> void:
	var scale_y := get_viewport().get_final_transform().get_scale().y
	btn.custom_minimum_size.y = ceilf(44.0/scale_y)
	btn.add_theme_font_size_override("font_size",clampi(ceili(12.0/scale_y),14,44))
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _offer(parent: Control, id: String, title: String) -> void:
	var q := CitadelMarket.quote(id)
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var payment := "%d cr" % q.cost if q.bill.is_empty() else UiTheme.format_mats(q.bill)
	btn.text = title + " • " + payment
	if id != "crate": btn.text += "\nReceive %d × %s" % [q.qty,q.mat]
	else: btn.text += "\nRandom materials + 30–120 cr"
	if q.error != "": btn.text += "\n" + q.error
	btn.disabled = q.error != ""
	UiTheme.style_button_accent(btn,UiTheme.ACCENT_TEAL if not q.bill.is_empty() else UiTheme.BORDER_CYAN,false)
	_size_trade_button(btn)
	btn.pressed.connect(_purchase.bind(q,btn))
	parent.add_child(btn)


func _build_market_tab() -> void:
	# --- CONTRABAND & TRADER EXCHANGE ---
	var fperks: Dictionary = GameState.get_faction_trade_perks()
	var eff_trade: Dictionary = GameplayHooks.compute_effective_stats({"actor": "player", "action": "trade"})
	var val_mult: float = float(eff_trade.get("contraband_value_mult", 1.0))
	var stash_contra: Array[Dictionary] = GameState.get_stash_contraband_and_intel()

	_tab_content.add_child(UiTheme.make_section_header("Contraband & Trader Exchange (FiR +35%% · Trade rate %.2fx)" % val_mult, UiTheme.ACCENT_AMBER))

	var perk_flow: HFlowContainer = HFlowContainer.new()
	perk_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	perk_flow.add_theme_constant_override("h_separation", 8)
	perk_flow.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(perk_flow)
	perk_flow.add_child(UiTheme.make_stat_pill("Contraband Mult", "%.2fx" % val_mult, UiTheme.ACCENT_AMBER))
	perk_flow.add_child(UiTheme.make_stat_pill("Insurance Disc.", "-%d%%" % int(round(float(fperks.get("insurance_discount", 0.0)) * 100.0)), UiTheme.ACCENT_GREEN))
	perk_flow.add_child(UiTheme.make_stat_pill("Shop Discount", "-%d%%" % int(round(float(fperks.get("shop_discount", 0.0)) * 100.0)), UiTheme.BORDER_CYAN))
	perk_flow.add_child(UiTheme.make_stat_pill("Faction Stock", "ELITE" if bool(fperks.get("elite_stock_unlocked", false)) else ("BONUS" if bool(fperks.get("bonus_stock_unlocked", false)) else "STANDARD"), UiTheme.ACCENT_PURPLE))

	var ex_card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_AMBER, UiTheme.BG_CARD, 12, 10, 3)
	_tab_content.add_child(ex_card)
	var ex_v: VBoxContainer = VBoxContainer.new()
	ex_v.add_theme_constant_override("separation", 8)
	ex_card.add_child(ex_v)

	var total_sell_cr: int = 0
	var total_fir_cr: int = 0
	var total_rep_val: int = 0
	if stash_contra.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "No Contraband, Intel, or Enemy Dogtags in Citadel Stash. Extract high-value loot from Raids to sell for Credits (+35% FiR bonus) or donate for Faction Reputation."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
		ex_v.add_child(empty_lbl)
	else:
		var item_list: VBoxContainer = VBoxContainer.new()
		item_list.add_theme_constant_override("separation", 4)
		ex_v.add_child(item_list)
		for entry: Dictionary in stash_contra:
			var qty: int = int(entry["qty"])
			var fir_q: int = int(entry["fir_qty"])
			var ordinary: int = qty - fir_q
			var tot_p: int = int(entry["total_sell_price"])
			var rep_v: int = int(entry["rep_value"])
			total_sell_cr += tot_p
			total_fir_cr += int(entry["fir_bonus_cr"])
			total_rep_val += rep_v

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			item_list.add_child(row)
			var nlbl: Label = Label.new()
			nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nlbl.text = "%s • %d ordinary + %d FiR → %d cr or %d rep" % [entry.name,ordinary,fir_q,tot_p,rep_v]
			nlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nlbl.add_theme_font_override("font", UiTheme.get_bold_font())
			nlbl.add_theme_font_size_override("font_size", 12)
			nlbl.add_theme_color_override("font_color", UiTheme.get_rarity_color(str(entry["rarity"])))
			row.add_child(nlbl)
			row.add_child(UiTheme.make_badge(str(entry["category"]).to_upper(), UiTheme.BORDER_CYAN if str(entry["category"]) == "intel" else UiTheme.ACCENT_AMBER, 10))
			if fir_q > 0:
				row.add_child(UiTheme.make_badge("FiR x%d (+35%%)" % fir_q, UiTheme.ACCENT_GREEN, 10))

	# Faction Selector for Donate to Faction (5 Factions)
	var fac_lbl: Label = Label.new()
	fac_lbl.text = "SELECT RECIPIENT FACTION FOR CONTRABAND & DOGTAG DONATION:"
	fac_lbl.add_theme_font_override("font", UiTheme.get_bold_font())
	fac_lbl.add_theme_font_size_override("font_size", 11)
	fac_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	ex_v.add_child(fac_lbl)

	var fac_flow := GridContainer.new()
	fac_flow.columns = 2 if size.y > size.x else 5
	fac_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fac_flow.add_theme_constant_override("h_separation", 6)
	fac_flow.add_theme_constant_override("v_separation", 6)
	ex_v.add_child(fac_flow)
	for fac: Dictionary in Registry.FACTIONS:
		var fid: String = str(fac["id"])
		var rep_now: int = int(GameState.faction_rep.get(fid, 0))
		var rank_s: String = ProgressionEngine.get_faction_rank(rep_now)
		var is_fsel: bool = GameState.selected_trade_faction == fid
		var fbtn: Button = Button.new()
		var rank := ProgressionEngine.rank_index(rep_now)
		var next_rank := "" if rank+1 >= ProgressionEngine.RANKS.size() else " • %d to %s" % [ProgressionEngine.THRESHOLDS[rank+1]-rep_now,ProgressionEngine.RANKS[rank+1]]
		fbtn.text = "%s\n%s (%d Rep)%s" % [str(fac["name"]).to_upper(), rank_s, rep_now,next_rank]
		UiTheme.style_button_accent(fbtn, Color.html(str(fac["color"])), is_fsel)
		var fac_key: String = fid
		_size_trade_button(fbtn)
		fbtn.pressed.connect(func() -> void:
			if not GameState.session.can_edit_home():
				return
			GameState.selected_trade_faction = fac_key
			refresh_ui()
		)
		fac_flow.add_child(fbtn)

	# Sell All & Donate to Faction action buttons
	var ex_btns := GridContainer.new()
	ex_btns.columns = 1 if size.y > size.x else 2
	ex_btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ex_btns.add_theme_constant_override("h_separation", 8)
	ex_btns.add_theme_constant_override("v_separation", 6)
	ex_v.add_child(ex_btns)

	var sell_btn: Button = Button.new()
	sell_btn.text = "SELL ALL CONTRABAND + INTEL (+%d cr%s)" % [total_sell_cr, (" incl. +%d FiR" % total_fir_cr) if total_fir_cr > 0 else ""]
	sell_btn.disabled = stash_contra.is_empty()
	UiTheme.style_button_accent(sell_btn, UiTheme.ACCENT_GREEN, not stash_contra.is_empty())
	_size_trade_button(sell_btn)
	sell_btn.pressed.connect(func() -> void:
		if not GameState.session.can_edit_home():
			return
		if stash_contra.is_empty(): return
		var res := GameState.commit_stash_sale({},total_sell_cr,true,stash_contra)
		if res.ok: _trade_feedback("","Sold %d goods • +%d cr (FiR +%d)" % [res.items_sold,res.credits_earned,res.fir_bonus])
		else: _trade_feedback(res.get("error","Stock or price changed. Review the sale."))
	)
	ex_btns.add_child(sell_btn)

	var sel_fac_name: String = GameState.selected_trade_faction.replace("_", " ").capitalize()
	for fac2: Dictionary in Registry.FACTIONS:
		if str(fac2["id"]) == GameState.selected_trade_faction:
			sel_fac_name = str(fac2["name"])
			break
	var recipient := GameState.selected_trade_faction
	var don_btn: Button = Button.new()
	don_btn.text = "DONATE TO %s (+%d REP)" % [sel_fac_name.to_upper(), total_rep_val]
	don_btn.disabled = stash_contra.is_empty()
	UiTheme.style_button_accent(don_btn, UiTheme.ACCENT_PURPLE, not stash_contra.is_empty())
	_size_trade_button(don_btn)
	don_btn.pressed.connect(func() -> void:
		if not GameState.session.can_edit_home():
			return
		if stash_contra.is_empty(): return
		var res := GameState.donate_contraband_to_faction(recipient,stash_contra)
		if res.items_donated == 0: _trade_feedback(res.get("error","Donation changed."))
		else: _trade_feedback("","%s • +%d rep • %s (%d)" % [sel_fac_name,res.rep_gained,res.new_rank,res.new_rep])
	)
	ex_btns.add_child(don_btn)

	_tab_content.add_child(UiTheme.make_section_header("Nyx • Mystery crate • 15% off, then faction discount",UiTheme.ACCENT_AMBER))
	_offer(_tab_content,"crate","OPEN MYSTERY CRATE")
	for barter in [false,true]:
		var title := "Barter • Stash materials only" if barter else "Daily requisitions • One each • Reset 00:00 UTC"
		_tab_content.add_child(UiTheme.make_section_header(title,UiTheme.ACCENT_AMBER))
		var grid := GridContainer.new()
		grid.columns = 1 if size.y > size.x else (2 if barter else 3)
		grid.add_theme_constant_override("h_separation",8)
		grid.add_theme_constant_override("v_separation",8)
		_tab_content.add_child(grid)
		for spec: Dictionary in CitadelMarket.catalog().values():
			if spec.has("bill") == barter: _offer(grid,spec.id,spec.name)

	_build_contracts()


func _contract_label(parent: Control, message: String, color: Color) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",clampi(ceili(12.0/get_viewport().get_final_transform().get_scale().y),14,44))
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)


var _contract_buttons := {}

func _choose_job(id: String, previous: String) -> void:
	if not visible or not GameState.session.can_edit_home() or GameState.pinned_contract != previous: return
	var error := GameState.pin_contract("" if id == previous else id)
	_trade_feedback(error,"Automatic guidance" if id == previous else "Tracking: "+str(ContractBoard.by_id[id].name))
	var next := _contract_buttons.get(id) as Button
	if is_instance_valid(next): next.grab_focus.call_deferred()


func _build_contracts() -> void:
	_contract_buttons.clear()
	ContractBoard.prepare()
	_contract_label(_tab_content,"FACTION CONTRACTS • Pin one for guidance. All available jobs count. Extract to keep field progress. JOB marks known map targets.",UiTheme.BORDER_CYAN)
	var grid := GridContainer.new()
	grid.columns = 1 if size.y > size.x else 2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	_tab_content.add_child(grid)
	for job: Dictionary in Registry.CONTRACTS:
		var paid := GameState.completed_contracts.has(job.id)
		var available := ContractBoard.eligible(job)
		var pinned: bool = GameState.pinned_contract == job.id
		var card := UiTheme.make_card(UiTheme.ACCENT_GREEN if paid else (UiTheme.ACCENT_AMBER if pinned else UiTheme.BORDER_MUTED))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var body := VBoxContainer.new()
		card.add_child(body)
		var button := Button.new()
		button.name = "Contract_"+job.id
		_contract_buttons[job.id] = button
		var action := "Paid" if paid else ("Locked" if not available else ("Unpin" if pinned else "Pin"))
		button.text = "%s • %s" % [action,job.name]
		button.disabled = not available
		UiTheme.style_button_accent(button,UiTheme.ACCENT_AMBER if pinned else UiTheme.BORDER_CYAN,pinned)
		_size_trade_button(button)
		button.pressed.connect(_choose_job.bind(job.id,GameState.pinned_contract))
		body.add_child(button)
		var faction := ContractBoard.sponsor_name(job.faction)
		var progress: int = job.target if paid else ContractBoard.progress(job)
		_contract_label(body,"%s • %d/%d • %d cr • %d base XP • +%d rep" % [faction,progress,job.target,job.credits,job.xp,job.rep],UiTheme.TEXT_PRIMARY)
		if not paid:
			var tip: String = ContractBoard.HINTS.get(job.type,"") if available else "First: "+str(ContractBoard.by_id[job.requires].name)
			_contract_label(body,tip,UiTheme.TEXT_SECONDARY)
		var stock: Dictionary = CitadelMarket.catalog().get("sponsor_"+job.faction,{})
		if stock.get("job") == job.id:
			_contract_label(body,"Friendly + completion • "+stock.name,UiTheme.ACCENT_TEAL)


func _build_settings_tab() -> void:
	_tab_content.add_child(UiTheme.make_section_header("Gameplay, Combat & Audio Tuning", UiTheme.BORDER_CYAN))
	_add_slider("Field of View", "fov", 55.0, 105.0, 1.0, false)
	_add_slider("Move Speed", "move_speed", 5.0, 14.0, 0.5, true)
	_add_slider("Jump Force", "jump_force", 6.0, 16.0, 0.2, true)
	_add_slider("Max Health", "max_health", 60.0, 300.0, 10.0, true)
	_add_slider("Max Shield", "max_shield", 0.0, 240.0, 10.0, true)
	_add_slider("Storm Collapse Duration (s)", "storm_duration", 120.0, 600.0, 30.0, true)
	_add_slider("Extraction scale (12s = default)", "extract_hold", 6.0, 35.0, 1.0, true)
	var hold_note := Label.new()
	hold_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hold_note.text = "Previously inactive. Applies at deployment to every route before armor and mutator bonuses. At 35 s a Loud hold can take 93.33 s."
	_tab_content.add_child(hold_note)
	_add_slider("Master Volume", "master_vol", 0.0, 1.0, 0.05, false)
	_add_slider("SFX Volume", "sfx_vol", 0.0, 1.0, 0.05, false)
	_add_slider("Music Volume", "music_vol", 0.0, 1.0, 0.05, false)

	var toggles: HFlowContainer = HFlowContainer.new()
	toggles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggles.add_theme_constant_override("h_separation", 8)
	toggles.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(toggles)

	var dj: CheckButton = CheckButton.new()
	dj.text = "Exo Double Jump"
	dj.focus_mode = Control.FOCUS_NONE
	dj.button_pressed = bool(GameState.settings.get("double_jump", true))
	dj.disabled = not GameState.session.can_edit_home()
	dj.toggled.connect(func(v: bool) -> void:
		if not GameState.session.can_edit_home():
			return
		GameState.settings["double_jump"] = v
		EventBus.settings_changed.emit()
		SaveManager.save_game()
	)
	toggles.add_child(dj)

	var touch_sprint: CheckButton = CheckButton.new()
	touch_sprint.text = "Touch Auto Sprint"
	touch_sprint.tooltip_text = "A full movement stick automatically sprints. Hold the touch Sprint action for manual control."
	touch_sprint.focus_mode = Control.FOCUS_NONE
	touch_sprint.button_pressed = bool(GameState.settings.get("touch_auto_sprint", true))
	touch_sprint.disabled = not GameState.session.can_edit_home()
	touch_sprint.toggled.connect(func(v: bool) -> void:
		if not GameState.session.can_edit_home(): return
		GameState.settings["touch_auto_sprint"] = v
		EventBus.settings_changed.emit()
		SaveManager.save_game()
	)
	toggles.add_child(touch_sprint)

	var toggle_sprint: CheckButton = CheckButton.new()
	toggle_sprint.text = "Toggle Sprint"
	toggle_sprint.tooltip_text = "Press Sprint once to start and once to stop. Hold mode remains the default."
	toggle_sprint.focus_mode = Control.FOCUS_NONE
	toggle_sprint.button_pressed = bool(GameState.settings.get("toggle_sprint", false))
	toggle_sprint.disabled = not GameState.session.can_edit_home()
	toggle_sprint.toggled.connect(func(v: bool) -> void:
		if not GameState.session.can_edit_home(): return
		GameState.settings["toggle_sprint"] = v
		EventBus.settings_changed.emit()
		SaveManager.save_game()
	)
	toggles.add_child(toggle_sprint)

	var storm_damage_toggle: CheckButton = CheckButton.new()
	storm_damage_toggle.name = "DisableStormDamage"
	storm_damage_toggle.text = "Disable Rift Storm Zone Damage"
	storm_damage_toggle.tooltip_text = "The collapsing Rift Storm no longer drains health or shields. Weather hazards and enemy damage still apply."
	storm_damage_toggle.button_pressed = bool(GameState.settings.get("disable_storm_damage", false))
	storm_damage_toggle.disabled = not GameState.session.can_edit_home()
	storm_damage_toggle.toggled.connect(func(disabled: bool) -> void:
		if not GameState.session.can_edit_home():
			return
		GameState.settings["disable_storm_damage"] = disabled
		EventBus.settings_changed.emit()
		SaveManager.save_game()
	)
	toggles.add_child(storm_damage_toggle)

	for tier_name: String in ["mobile", "max_fps", "balanced", "ultra"]:
		var pb: Button = Button.new()
		var is_on: bool = str(GameState.settings.get("perf_tier", "balanced")) == tier_name
		pb.text = "PERF: %s" % tier_name.to_upper()
		if tier_name == "mobile":
			pb.tooltip_text = "Lower GPU and decorative effect cost: disables bloom and sun shadows. Enemy simulation range stays at Balanced."
		elif tier_name == "max_fps":
			pb.tooltip_text = "Lowest visual effects and shorter enemy simulation distances. Use this when F9 reports sustained frame times above budget."
		else:
			pb.tooltip_text = "Balanced simulation distances with the full environment lighting preset."
		UiTheme.style_button_accent(pb, UiTheme.BORDER_CYAN, is_on)
		var tn: String = tier_name
		pb.pressed.connect(func() -> void:
			GameState.settings["perf_tier"] = tn
			EventBus.settings_changed.emit()
			SaveManager.save_game()
			refresh_ui()
		)
		toggles.add_child(pb)
	var perf_note:=Label.new()
	perf_note.text="Mobile lowers visual and decorative effect cost. Max FPS also reduces distant enemy update frequency; nearby gameplay remains full rate."
	perf_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_tab_content.add_child(perf_note)

	_tab_content.add_child(UiTheme.make_section_header("Checkpoint Policy & Save Data (Schema v2)", UiTheme.ACCENT_PURPLE))
	var policy_card: PanelContainer = UiTheme.make_card(UiTheme.BORDER_MUTED)
	_tab_content.add_child(policy_card)
	var pol_v: VBoxContainer = VBoxContainer.new()
	pol_v.add_theme_constant_override("separation", 4)
	policy_card.add_child(pol_v)
	var pol_lbl: Label = Label.new()
	pol_lbl.text = "Interruption Policy (R1): Closing or disconnecting during an active expedition rolls back to the last verified departure checkpoint (restoring your prepared kit and paid insurance, with no in-progress loot, field crafting, or field XP). Explicitly clicking Abandon Raid resolves full loss rules."
	pol_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pol_lbl.add_theme_font_size_override("font_size", 12)
	pol_lbl.add_theme_color_override("font_color", UiTheme.TEXT_SECONDARY)
	pol_v.add_child(pol_lbl)
	var st_lbl: Label = Label.new()
	st_lbl.text = "Local Storage: %s  |  Cloud Bridge: %s" % [
		"OK" if SaveManager.last_local_ok else ("FAILED (" + SaveManager.last_error + ")"),
		SaveManager.last_cloud_status.to_upper(),
	]
	st_lbl.add_theme_font_size_override("font_size", 11)
	st_lbl.add_theme_color_override("font_color", UiTheme.ACCENT_GREEN if SaveManager.last_local_ok else UiTheme.ACCENT_RED)
	pol_v.add_child(st_lbl)

	var text_edit: TextEdit = TextEdit.new()
	text_edit.custom_minimum_size = Vector2(0, 110)
	_tab_content.add_child(text_edit)

	var io_row: HFlowContainer = HFlowContainer.new()
	io_row.add_theme_constant_override("h_separation", 8)
	_tab_content.add_child(io_row)
	var exp_btn: Button = Button.new()
	exp_btn.text = "EXPORT JSON"
	UiTheme.style_button_accent(exp_btn, UiTheme.BORDER_CYAN, false)
	exp_btn.pressed.connect(func() -> void: text_edit.text = SaveManager.export_save_json())
	io_row.add_child(exp_btn)
	var imp_btn: Button = Button.new()
	imp_btn.text = "IMPORT JSON"
	imp_btn.disabled = not GameState.session.can_import_save()
	UiTheme.style_button_accent(imp_btn, UiTheme.ACCENT_GREEN, false)
	imp_btn.pressed.connect(func() -> void:
		if not GameState.session.can_import_save():
			EventBus.notification_pushed.emit("Save import is only available in the Citadel.", "#fb7185")
			return
		var r: Dictionary = SaveManager.import_save_json(text_edit.text)
		EventBus.notification_pushed.emit("Save Imported!" if bool(r["ok"]) else ("Import Failed: " + str(r["error"])), "#4ade80" if bool(r["ok"]) else "#fb7185")
		refresh_ui()
	)
	io_row.add_child(imp_btn)


func _add_slider(label_txt: String, key: String, min_v: float, max_v: float, step_v: float, home_only: bool = false) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_tab_content.add_child(row)
	var val: float = float(GameState.settings.get(key, min_v))
	var lbl: Label = Label.new()
	lbl.custom_minimum_size = Vector2(210, 0)
	lbl.text = "%s: %.2f" % [label_txt, val] if step_v < 0.2 else "%s: %.1f" % [label_txt, val]
	row.add_child(lbl)
	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = val
	sl.editable = (not home_only) or GameState.session.can_edit_home()
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(func(nv: float) -> void:
		if home_only and not GameState.session.can_edit_home():
			return
		GameState.settings[key] = nv
		lbl.text = "%s: %.2f" % [label_txt, nv] if step_v < 0.2 else "%s: %.1f" % [label_txt, nv]
		EventBus.settings_changed.emit()
	)
	row.add_child(sl)

