extends Control
## Complete Crafting & Lore Codex listing all 2x2, 3x3, Smelt, Potion, Meal, and Weapon recipes.

signal close_requested()
var _body: VBoxContainer


func _ready() -> void:
	_body = UiTheme.build_modal_shell(
		self,
		"CRAFTING & LORE CODEX",
		func() -> void: close_requested.emit(),
		"MASTER ARCHIVE OF SCHEMATICS, REFINING FORMULAS & DECODED RIFT LORE",
		UiTheme.ACCENT_PURPLE
	)


func open_with_context(_ctx: String, _world: Node3D) -> void:
	refresh_ui()


func refresh_ui() -> void:
	for c: Node in _body.get_children():
		c.queue_free()

	var card: PanelContainer = UiTheme.make_card(UiTheme.ACCENT_PURPLE)
	_body.add_child(card)
	var rt: RichTextLabel = RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	var lines: Array[String] = ["[b][color=#38bdf8]2x2 FIELD RECIPES (8)[/color][/b]"]
	for r: Dictionary in Registry.SHAPED_RECIPES_2X2:
		lines.append(" • [b]%s[/b]: %s" % [str(r["name"]), UiTheme.format_mats(ShapedCrafting.get_recipe_ingredients(r))])
	lines.append("\n[b][color=#38bdf8]3x3 WORKBENCH RECIPES (10)[/color][/b]")
	for r: Dictionary in Registry.SHAPED_RECIPES_3X3:
		lines.append(" • [b]%s[/b]: %s" % [str(r["name"]), UiTheme.format_mats(ShapedCrafting.get_recipe_ingredients(r))])
	lines.append("\n[b][color=#f97316]BLAST FURNACE SMELT RECIPES (10)[/color][/b]")
	for r: Dictionary in Registry.SMELT_RECIPES:
		lines.append(" • [b]%s[/b]%s: %s" % [str(r["name"]), " [color=#fbbf24][HIGH-TEMP][/color]" if bool(r["high_temp"]) else "", UiTheme.format_mats(r["inputs"])])
	lines.append("\n[b][color=#4ade80]BREWING LAB POTIONS (8)[/color][/b]")
	for p: Dictionary in Registry.POTIONS:
		lines.append(" • [b]%s[/b] (%.0fs): %s — %s" % [str(p["name"]), float(p["duration"]), UiTheme.format_mats(p["mats"]), str(p["desc"])])
	lines.append("\n[b][color=#c084fc]DECODED RIFT LORE (%d/12)[/color][/b]" % GameState.unlocked_lore.size())
	rt.text = "\n".join(lines)
	card.add_child(rt)
