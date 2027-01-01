extends RefCounted
## Applies presentation-only text scale and contrast preferences to an existing UI tree.


func apply(root: Node,settings: Dictionary) -> void:
	var stack: Array[Node]=[root]
	var scale: float=clampf(float(settings.get("text_scale",1.0)),0.85,1.5)
	var high_contrast: bool=bool(settings.get("high_contrast",false))
	while not stack.is_empty():
		var current: Node=stack.pop_back()
		if current is Control:
			var control:=current as Control
			if not control.has_meta("riftbound_base_font_size"):
				var base: int=control.get_theme_font_size("font_size")
				if base>0: control.set_meta("riftbound_base_font_size",base)
			if not control.has_meta("riftbound_base_font_color") and control.has_theme_color_override("font_color"):
				control.set_meta("riftbound_base_font_color",control.get_theme_color("font_color"))
			if not control.has_meta("riftbound_had_font_override"):
				control.set_meta("riftbound_had_font_override",control.has_theme_color_override("font_color"))
			if control is RichTextLabel and not control.has_meta("riftbound_base_rich_color"):
				control.set_meta("riftbound_base_rich_color",control.get_theme_color("default_color"))
			if control.has_meta("riftbound_base_font_size"):
				control.add_theme_font_size_override("font_size",maxi(8,roundi(float(control.get_meta("riftbound_base_font_size"))*scale)))
			if high_contrast and (control is Label or control is Button): control.add_theme_color_override("font_color",Color.WHITE)
			if high_contrast and control is RichTextLabel: control.add_theme_color_override("default_color",Color.WHITE)
			if high_contrast and control is Button:
				for state: String in ["normal","hover","pressed","focus"]:
					var meta_key: String="riftbound_base_style_"+state
					if not control.has_meta(meta_key): control.set_meta(meta_key,control.get_theme_stylebox(state).duplicate())
					var style: StyleBox=control.get_meta(meta_key)
					if style is StyleBoxFlat:
						var stronger: StyleBoxFlat=(style as StyleBoxFlat).duplicate()
						stronger.border_width_left=maxi(2,stronger.border_width_left)
						stronger.border_width_right=maxi(2,stronger.border_width_right)
						stronger.border_width_top=maxi(2,stronger.border_width_top)
						stronger.border_width_bottom=maxi(2,stronger.border_width_bottom)
						control.add_theme_stylebox_override(state,stronger)
			if not high_contrast:
				if control is RichTextLabel and control.has_meta("riftbound_base_rich_color"):
					control.add_theme_color_override("default_color",control.get_meta("riftbound_base_rich_color"))
				if bool(control.get_meta("riftbound_had_font_override",false)):
					if control.has_meta("riftbound_base_font_color"): control.add_theme_color_override("font_color",control.get_meta("riftbound_base_font_color"))
				elif control.has_theme_color_override("font_color"):
					control.remove_theme_color_override("font_color")
				if control is Button:
					for state: String in ["normal","hover","pressed","focus"]:
						var meta_key: String="riftbound_base_style_"+state
						if control.has_meta(meta_key): control.add_theme_stylebox_override(state,control.get_meta(meta_key))
		for child: Node in current.get_children(): stack.append(child)
