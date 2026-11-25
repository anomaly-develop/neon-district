class_name SettingsMenu
extends Control

## Every control is wired to a value that the game actually reads. Changes apply
## immediately (so audio can be tuned by ear while dragging) and are written to
## user://settings.cfg on each change.

signal closed

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]

var _master: HSlider
var _music: HSlider
var _sfx: HSlider
var _ambience: HSlider
var _fullscreen: CheckButton
var _vsync: CheckButton
var _resolution: OptionButton
var _lead: HSlider
var _shake: CheckButton
var _effects: CheckButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	theme = UiTheme.shared()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


func open() -> void:
	_sync()
	visible = true


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 0)
	centre.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(UiTheme.title("SETTINGS", 44, UiTheme.CYAN))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(740, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(720, 0)
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	var audio := _section(body, "AUDIO")
	_master = _slider_row(audio, "Master", Settings.master_volume, func(v: float) -> void: Settings.master_volume = v)
	_music = _slider_row(audio, "Music", Settings.music_volume, func(v: float) -> void: Settings.music_volume = v)
	_sfx = _slider_row(audio, "SFX", Settings.sfx_volume, func(v: float) -> void: Settings.sfx_volume = v)
	_ambience = _slider_row(audio, "Ambience", Settings.ambience_volume, func(v: float) -> void: Settings.ambience_volume = v)

	var video := _section(body, "GRAPHICS")
	_fullscreen = _check_row(video, "Fullscreen", Settings.fullscreen, func(on: bool) -> void: Settings.fullscreen = on)
	_vsync = _check_row(video, "VSync", Settings.vsync, func(on: bool) -> void: Settings.vsync = on)
	_resolution = _resolution_row(video)

	var gameplay := _section(body, "GAMEPLAY")
	_lead = _slider_row(gameplay, "Camera look-ahead", Settings.camera_lead, func(v: float) -> void: Settings.camera_lead = v)
	_shake = _check_row(gameplay, "Screen shake", Settings.screen_shake, func(on: bool) -> void: Settings.screen_shake = on)
	_effects = _check_row(gameplay, "Visual effects", Settings.visual_effects, func(on: bool) -> void: Settings.visual_effects = on)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	column.add_child(buttons)

	var back := UiTheme.menu_button("BACK", 220)
	back.pressed.connect(_on_back)
	buttons.add_child(back)

	var reset := UiTheme.menu_button("RESET DEFAULTS", 260)
	reset.pressed.connect(_on_reset)
	buttons.add_child(reset)


func _section(parent: VBoxContainer, heading: String) -> VBoxContainer:
	var header := Label.new()
	header.text = heading
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", UiTheme.CYAN)
	parent.add_child(header)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	parent.add_child(body)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	parent.add_child(spacer)
	return body


func _slider_row(parent: VBoxContainer, text: String, value: float, setter: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(190, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(360, 22)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var readout := Label.new()
	readout.text = "%d%%" % int(round(value * 100.0))
	readout.custom_minimum_size = Vector2(70, 0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(readout)
	slider.value_changed.connect(func(changed: float) -> void:
		readout.text = "%d%%" % int(round(changed * 100.0))
		setter.call(changed)
		Settings.set_and_save()
	)
	parent.add_child(row)
	return slider


func _check_row(parent: VBoxContainer, text: String, value: bool, setter: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var check := CheckButton.new()
	check.button_pressed = value
	check.toggled.connect(func(on: bool) -> void:
		setter.call(on)
		Settings.set_and_save()
	)
	row.add_child(check)
	parent.add_child(row)
	return check


func _resolution_row(parent: VBoxContainer) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Resolution"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	for resolution in RESOLUTIONS:
		option.add_item("%d x %d" % [resolution.x, resolution.y])
	option.selected = maxi(0, RESOLUTIONS.find(Settings.resolution))
	option.item_selected.connect(func(index: int) -> void:
		Settings.resolution = RESOLUTIONS[index]
		Settings.set_and_save()
	)
	row.add_child(option)
	parent.add_child(row)
	return option


func _sync() -> void:
	_master.set_value_no_signal(Settings.master_volume)
	_music.set_value_no_signal(Settings.music_volume)
	_sfx.set_value_no_signal(Settings.sfx_volume)
	_ambience.set_value_no_signal(Settings.ambience_volume)
	_lead.set_value_no_signal(Settings.camera_lead)
	_fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_vsync.set_pressed_no_signal(Settings.vsync)
	_shake.set_pressed_no_signal(Settings.screen_shake)
	_effects.set_pressed_no_signal(Settings.visual_effects)
	_resolution.select(maxi(0, RESOLUTIONS.find(Settings.resolution)))


func _on_back() -> void:
	Settings.save_settings()
	visible = false
	closed.emit()


func _on_reset() -> void:
	Settings.reset_defaults()
	Settings.save_settings()
	_sync()
