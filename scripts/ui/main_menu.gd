class_name MainMenu
extends CanvasLayer

## Title screen. The layout is built in code so every screen shares one visual
## language (UiTheme) and the animated background stays in one place.

signal new_game_requested
signal settings_requested
signal credits_requested
signal quit_requested


func _ready() -> void:
	_build()


func _build() -> void:
	var root := Control.new()
	root.theme = UiTheme.shared()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.color = UiTheme.DEEP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(backdrop)

	_add_streaks(root)
	_add_dust(root)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_child(column)

	var logo := UiTheme.title("NEON DISTRICT", 96, UiTheme.MAGENTA)
	logo.pivot_offset = Vector2(400, 50)
	column.add_child(logo)
	column.add_child(UiTheme.caption("ISOMETRIC ARCADE  //  NIGHT CITY SECTOR 7", 20, UiTheme.CYAN))

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 28)
	column.add_child(spacer)

	_add_button(column, "NEW GAME", func() -> void: new_game_requested.emit())
	_add_button(column, "SETTINGS", func() -> void: settings_requested.emit())
	_add_button(column, "CREDITS", func() -> void: credits_requested.emit())
	_add_button(column, "QUIT", func() -> void: quit_requested.emit())

	var best := _best_score_text()
	if best != "":
		var footer_spacer := Control.new()
		footer_spacer.custom_minimum_size = Vector2(0, 22)
		column.add_child(footer_spacer)
		column.add_child(UiTheme.caption(best, 18, UiTheme.MUTED))

	var hint := UiTheme.caption("v1.0  ·  Godot 4.7.2  ·  WASD + mouse", 15, Color(UiTheme.MUTED, 0.7))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -40
	hint.offset_bottom = -14
	root.add_child(hint)

	_pulse(logo)


func _add_button(column: VBoxContainer, text: String, action: Callable) -> void:
	var button := UiTheme.menu_button(text)
	button.pressed.connect(action)
	column.add_child(button)


func _pulse(node: Control) -> void:
	var tween := create_tween().set_loops()
	tween.tween_property(node, "modulate:a", 0.82, 1.6).set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "modulate:a", 1.0, 1.6).set_trans(Tween.TRANS_SINE)


## Slow neon streaks crossing the backdrop: cheap, and enough motion to read as a
## living city instead of a static title card.
func _add_streaks(root: Control) -> void:
	var colours := [UiTheme.MAGENTA, UiTheme.CYAN, Color(0.55, 0.35, 1.0)]
	for index in colours.size():
		var streak := ColorRect.new()
		streak.color = Color(colours[index], 0.22)
		streak.size = Vector2(420, 2 + index)
		streak.position = Vector2(-420, 180 + index * 260)
		streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(streak)
		var tween := create_tween().set_loops()
		tween.tween_property(streak, "position:x", 1980.0, 7.0 + index * 1.8)
		tween.tween_callback(func() -> void: streak.position.x = -420.0)


func _add_dust(root: Control) -> void:
	var dust := CPUParticles2D.new()
	dust.amount = 48
	dust.lifetime = 6.0
	dust.preprocess = 6.0
	dust.texture = load("res://assets/effects/light_radial.png")
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(960, 540)
	dust.direction = Vector2(0, -1)
	dust.spread = 30.0
	dust.gravity = Vector2(0, -6)
	dust.initial_velocity_min = 4.0
	dust.initial_velocity_max = 16.0
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.16
	dust.color = Color(0.35, 0.75, 1.0, 0.22)
	dust.position = Vector2(960, 540)
	root.add_child(dust)


func _best_score_text() -> String:
	var scores := ScoreSystem.read_scores()
	if scores.is_empty():
		return ""
	return "BEST  %d   ·   RANK %s" % [int(scores[0].get("score", 0)), String(scores[0].get("rank", "D"))]
