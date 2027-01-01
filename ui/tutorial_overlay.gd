extends Control
const TutorialEngine=preload("res://systems/tutorial_engine.gd")
## Non-modal, skippable first-session guidance. It never intercepts world input.

var _main: Node
var _title: Label
var _body: Label
var _step: Label
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position=Vector2(18,82)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel=PanelContainer.new()
	_panel.name="TutorialCard"
	_panel.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	_panel.mouse_filter=Control.MOUSE_FILTER_PASS
	_panel.add_theme_stylebox_override("panel",UiTheme.make_hud_pill(UiTheme.ACCENT_AMBER,12,9,3))
	add_child(_panel)
	var content:=VBoxContainer.new()
	content.add_theme_constant_override("separation",6)
	_panel.add_child(content)
	_step=Label.new(); _step.add_theme_color_override("font_color",UiTheme.ACCENT_AMBER); content.add_child(_step)
	_title=Label.new(); _title.add_theme_font_override("font",UiTheme.get_bold_font()); _title.add_theme_font_size_override("font_size",16); _title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; content.add_child(_title)
	_body=Label.new(); _body.add_theme_font_size_override("font_size",13); _body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; content.add_child(_body)
	var actions:=HFlowContainer.new()
	actions.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_child(actions)
	var known:=_button("I KNOW THIS",UiTheme.BORDER_CYAN)
	known.pressed.connect(_complete_current)
	actions.add_child(known)
	var guide:=_button("CONTROLS & GUIDE",UiTheme.BORDER_CYAN)
	guide.pressed.connect(_open_guide)
	actions.add_child(guide)
	var pause:=_button("PAUSE",UiTheme.ACCENT_AMBER)
	pause.pressed.connect(_pause)
	actions.add_child(pause)
	var skip:=_button("SKIP GUIDE",UiTheme.ACCENT_RED)
	skip.pressed.connect(_skip)
	actions.add_child(skip)
	resized.connect(_apply_display_sizing)
	_apply_display_sizing()


func _button(label: String,accent: Color) -> Button:
	var button:=Button.new()
	button.text=label
	button.add_theme_font_size_override("font_size",13)
	UiTheme.style_button_accent(button,accent)
	return button


func _apply_display_sizing() -> void:
	if not is_instance_valid(_panel) or not is_inside_tree(): return
	var scale: Vector2=get_viewport().get_final_transform().get_scale()
	_panel.custom_minimum_size=Vector2(300.0/maxf(0.1,scale.x),0)
	for child: Node in _panel.find_children("*","Button",true,false):
		var button:=child as Button
		button.custom_minimum_size=Vector2(96.0/maxf(0.1,scale.x),48.0/maxf(0.1,scale.y))


func configure(main: Node) -> void:
	_main=main
	refresh()


func refresh() -> void:
	if not is_instance_valid(_title): return
	var state: Dictionary=GameState.get_tutorial_snapshot()
	visible=str(state.get("status",""))=="active"
	if is_instance_valid(_main):
		var active: Variant=_main.get("active_modal")
		var debrief: Variant=_main.get("post_raid_modal")
		var loot: Variant=_main.get("loot_container_modal")
		var diagnostics: Variant=_main.get("diagnostics_overlay")
		var world: Variant=_main.get("current_world")
		if is_instance_valid(active) or (is_instance_valid(debrief) and (debrief as Control).visible) or (is_instance_valid(loot) and (loot as Control).visible) or (is_instance_valid(diagnostics) and (diagnostics as Control).visible): visible=false
		if is_instance_valid(world):
			var player: Variant=world.get("player")
			if is_instance_valid(player) and (float(player.get("health"))<float(player.get("max_health"))*0.8 or bool(player.get("is_bleeding")) or bool(player.get("is_fractured"))): visible=false
	if not visible: return
	var definition: Dictionary=TutorialEngine.definition(str(state.get("step_id","")))
	_title.text=str(definition.get("title","First expedition"))
	_body.text=str(definition.get("body","Open Controls & Guide for help."))
	var defs: Array[Dictionary]=TutorialEngine.definitions()
	var number: int=1
	for i: int in defs.size():
		if str(defs[i].id)==str(state.step_id): number=i+1
	_step.text="FIRST EXPEDITION • %d / %d" % [number,defs.size()]


func _complete_current() -> void:
	var snapshot: Dictionary=GameState.get_tutorial_snapshot()
	var result: Dictionary=GameState.complete_tutorial_step(str(snapshot.get("step_id","")))
	refresh()
	_show_save_result(result)


func _pause() -> void:
	var result: Dictionary=GameState.pause_tutorial()
	refresh()
	_show_save_result(result)


func _skip() -> void:
	var result: Dictionary=GameState.skip_tutorial()
	refresh()
	_show_save_result(result)


func _show_save_result(result: Dictionary) -> void:
	if not bool(result.get("ok",false)):
		_body.text="Could not save lesson progress: "+str(result.get("error","unknown error"))+". Try again or continue playing."


func _open_guide() -> void:
	if not is_instance_valid(_main): return
	_main.open_modal("hub_command")
	if is_instance_valid(_main.active_modal):
		_main.active_modal.select_tab("Controls & Guide")
