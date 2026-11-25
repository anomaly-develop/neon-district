class_name UiTheme
extends RefCounted

## The whole interface style in one place: a dark panel with a neon hairline, a
## cyan idle border that turns magenta on hover, and letter-spaced type. Built in
## code so every screen shares one definition and no hand-authored Theme .tres can
## drift out of sync.

const CYAN := Color(0.21, 0.9, 1.0)
const MAGENTA := Color(1.0, 0.24, 0.65)
const DEEP := Color(0.02, 0.03, 0.08)
const TEXT := Color(0.74, 0.87, 1.0)
const MUTED := Color(0.45, 0.55, 0.7)

static var _cached: Theme


static func shared() -> Theme:
	if _cached == null:
		_cached = _build()
	return _cached


static func _build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 20

	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = 2
	theme.default_font = font

	theme.set_stylebox("normal", "Button", box(Color(0.05, 0.07, 0.14, 0.92), Color(CYAN, 0.4)))
	theme.set_stylebox("hover", "Button", box(Color(0.12, 0.09, 0.19, 0.96), MAGENTA))
	theme.set_stylebox("pressed", "Button", box(Color(0.16, 0.22, 0.3, 1.0), CYAN))
	theme.set_stylebox("disabled", "Button", box(Color(0.05, 0.05, 0.08, 0.6), Color(MUTED, 0.3)))
	theme.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), CYAN, 2))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color(1, 1, 1))
	theme.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	theme.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	theme.set_font_size("font_size", "Button", 22)

	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", box(Color(0.03, 0.04, 0.09, 0.94), Color(CYAN, 0.3)))

	theme.set_stylebox("slider", "HSlider", box(Color(0.08, 0.1, 0.16, 1.0), Color(CYAN, 0.25), 1))
	theme.set_stylebox("grabber_area", "HSlider", box(Color(CYAN, 0.35), Color(CYAN, 0.6), 1))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(Color(MAGENTA, 0.45), MAGENTA, 1))

	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_pressed_color", "CheckButton", CYAN)
	theme.set_color("font_hover_color", "CheckButton", Color(1, 1, 1))

	theme.set_stylebox("panel", "TabContainer", box(Color(0.03, 0.04, 0.09, 0.94), Color(CYAN, 0.3)))
	theme.set_color("font_selected_color", "TabBar", CYAN)
	theme.set_color("font_unselected_color", "TabBar", MUTED)
	return theme


static func box(fill: Color, border: Color, width := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(2)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


static func title(text: String, size := 64, colour := MAGENTA) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", maxi(6, size / 8))
	return label


static func caption(text: String, size := 18, colour := MUTED) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	return label


static func menu_button(text: String, width := 320) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 54)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_entered.connect(func() -> void:
		AudioTools.play_one_shot(button, "res://assets/audio/sfx/ui_hover.wav", -18.0, "SFX")
	)
	button.pressed.connect(func() -> void:
		AudioTools.play_one_shot(button, "res://assets/audio/sfx/ui_click.wav", -8.0, "SFX")
	)
	return button
