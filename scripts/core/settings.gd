extends Node

## Persistent player settings.
##
## Everything here is actually consumed by the game: bus volumes by the mixer,
## display values by DisplayServer, `camera_lead` and `screen_shake` by the camera
## rig, `visual_effects` by the mission's weather and gore. A setting that does
## nothing is worse than no setting.
##
## Absolute mouse aiming has no sensitivity concept, so the gameplay slider is
## labelled "camera look-ahead": it scales how far the camera leads the cursor,
## which is the real, visible effect a player would tune.

signal changed

const DEFAULT_PATH := "user://settings.cfg"

var config_path := DEFAULT_PATH

var master_volume := 0.85
var music_volume := 0.65
var sfx_volume := 0.9
var ambience_volume := 0.65

var fullscreen := false
var vsync := true
var resolution := Vector2i(1280, 720)

var camera_lead := 0.12
var screen_shake := true
var visual_effects := true


func _ready() -> void:
	load_settings()
	apply_all()


func apply_all() -> void:
	_apply_audio()
	_apply_display()
	changed.emit()


func _apply_audio() -> void:
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	_set_bus("Ambience", ambience_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, clamped <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(clamped, 0.001)))


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution)


func reset_defaults() -> void:
	master_volume = 0.85
	music_volume = 0.65
	sfx_volume = 0.9
	ambience_volume = 0.65
	fullscreen = false
	vsync = true
	resolution = Vector2i(1280, 720)
	camera_lead = 0.12
	screen_shake = true
	visual_effects = true
	apply_all()


func save_settings() -> bool:
	var config := ConfigFile.new()
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("audio", "ambience", ambience_volume)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "vsync", vsync)
	config.set_value("video", "resolution", resolution)
	config.set_value("gameplay", "camera_lead", camera_lead)
	config.set_value("gameplay", "screen_shake", screen_shake)
	config.set_value("gameplay", "visual_effects", visual_effects)
	var error := config.save(config_path)
	if error != OK:
		push_warning("Settings: could not write %s (%s)" % [config_path, error_string(error)])
		return false
	return true


## A missing file is a first launch and the in-memory values are already the
## defaults. A file that exists but cannot be parsed is corruption: fall back to
## defaults explicitly rather than carrying unknown values forward.
func load_settings() -> void:
	var config := ConfigFile.new()
	var error := config.load(config_path)
	# ConfigFile accepts some junk without erroring, so a file that parses but has
	# none of our sections is treated as corrupted too.
	if error != OK or not config.has_section("audio"):
		if FileAccess.file_exists(config_path):
			push_warning("Settings: unreadable %s, restoring defaults" % config_path)
			reset_defaults()
		return
	master_volume = clampf(float(config.get_value("audio", "master", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(config.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	ambience_volume = clampf(float(config.get_value("audio", "ambience", ambience_volume)), 0.0, 1.0)
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))
	vsync = bool(config.get_value("video", "vsync", vsync))
	resolution = config.get_value("video", "resolution", resolution)
	camera_lead = clampf(float(config.get_value("gameplay", "camera_lead", camera_lead)), 0.0, 0.5)
	screen_shake = bool(config.get_value("gameplay", "screen_shake", screen_shake))
	visual_effects = bool(config.get_value("gameplay", "visual_effects", visual_effects))


func set_and_save() -> void:
	apply_all()
	save_settings()
