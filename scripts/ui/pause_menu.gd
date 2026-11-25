class_name PauseMenu
extends Control

## Runs with PROCESS_MODE_ALWAYS so it stays interactive while the tree is paused;
## the mission under it is PAUSABLE, so enemies, bullets, timers and the scoring
## clock all stop together.

signal resume_requested
signal restart_requested
signal settings_requested
signal menu_requested


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	theme = UiTheme.shared()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.74)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	centre.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	column.add_child(UiTheme.title("PAUSED", 48, UiTheme.CYAN))

	var entries := [
		["RESUME", func() -> void: resume_requested.emit()],
		["RESTART MISSION", func() -> void: restart_requested.emit()],
		["SETTINGS", func() -> void: settings_requested.emit()],
		["MAIN MENU", func() -> void: menu_requested.emit()],
	]
	for entry in entries:
		var button := UiTheme.menu_button(entry[0])
		button.pressed.connect(entry[1])
		column.add_child(button)
