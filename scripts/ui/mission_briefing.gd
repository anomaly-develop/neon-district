class_name MissionBriefing
extends CanvasLayer

## Pre-mission briefing. Deliberately short: three paragraphs a player can read in
## ten seconds, because the arcade loop lives or dies on time-to-gameplay.

signal begin_requested
signal back_requested


func _ready() -> void:
	_build()


func _build() -> void:
	var root := Control.new()
	root.theme = UiTheme.shared()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.02, 0.05, 1.0)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 0)
	centre.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 34)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	column.add_child(UiTheme.caption("MISSION 01", 18, UiTheme.CYAN))
	column.add_child(UiTheme.title("NEON MARKET", 54, UiTheme.MAGENTA))
	column.add_child(UiTheme.caption("SECTOR 7  ·  02:40 LOCAL  ·  RAIN", 16, UiTheme.MUTED))

	column.add_child(_rule())

	column.add_child(_paragraph(
		"The market never closed. Kessler's crew moved product through the noodle "
		+ "stalls and turned the back rooms into a counting house. Nobody paid the "
		+ "district, so the district sends you."
	))

	column.add_child(_heading("OBJECTIVE"))
	column.add_child(_paragraph(
		"Reach the east service exit. Everything between you and it is armed."
	))

	column.add_child(_heading("TACTICAL"))
	column.add_child(_paragraph(
		"Two doors divide the market: shop floor first, then the back rooms. "
		+ "Weapons are scattered where the crews dropped them - take what you find. "
		+ "Gunfire carries; a fight in one room wakes the next."
	))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	column.add_child(buttons)

	var begin := UiTheme.menu_button("BEGIN", 240)
	begin.pressed.connect(func() -> void: begin_requested.emit())
	buttons.add_child(begin)

	var back := UiTheme.menu_button("BACK", 240)
	back.pressed.connect(func() -> void: back_requested.emit())
	buttons.add_child(back)


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = Color(UiTheme.CYAN, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	return line


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", UiTheme.CYAN)
	return label


func _paragraph(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(760, 0)
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", UiTheme.TEXT)
	return label
