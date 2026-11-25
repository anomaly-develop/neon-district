extends SceneTree

## Writes the parts of project.godot that are painful and error-prone to hand
## author: the InputMap events, the audio bus layout, the 2D physics layer names
## and the autoloads.
##
## Godot serialises all of these itself, so the resulting project.godot is
## guaranteed to be in the engine's canonical format (the Object(InputEventKey,
## ...) syntax is easy to get subtly wrong by hand).
##
## Run:  godot --headless --path . --script tools/setup_project.gd

const KEY_ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E],
	"melee": [KEY_SPACE],
	"reload": [KEY_R],
	"switch_weapon": [KEY_Q],
	"drop_weapon": [KEY_G],
	"pause": [KEY_ESCAPE],
	"toggle_debug": [KEY_F1],
	"restart": [KEY_F5],
}

const MOUSE_ACTIONS := {
	"fire": [MOUSE_BUTTON_LEFT],
	"alt_fire": [MOUSE_BUTTON_RIGHT],
	"weapon_next": [MOUSE_BUTTON_WHEEL_DOWN],
	"weapon_prev": [MOUSE_BUTTON_WHEEL_UP],
}

const BUS_NAMES := ["Master", "Music", "SFX", "Ambience"]
const BUS_LAYOUT_PATH := "res://resources/audio/default_bus_layout.tres"

## Layer bit -> name. Kept tight on purpose: a bullet's mask is just a sum of
## these, so the numbers below are the collision contract of the whole game.
##   1 world        2 player       3 enemy
##   4 player_shot  5 enemy_shot   6 pickup    7 interactable
const LAYER_NAMES := {
	1: "world",
	2: "player",
	3: "enemy",
	4: "player_shot",
	5: "enemy_shot",
	6: "pickup",
	7: "interactable",
}

const AUTOLOADS := {
	"Settings": "res://scripts/core/settings.gd",
	"Events": "res://scripts/core/events.gd",
}

const ICON_PATH := "res://assets/ui/icon.png"


func _initialize() -> void:
	_configure_input()
	var bus_ok := _configure_audio_buses()
	_configure_layers()
	_configure_autoloads()
	_configure_metadata()
	var save_error := ProjectSettings.save()
	if save_error != OK:
		printerr("Could not save project.godot: %s" % error_string(save_error))
	print("Input actions configured: %d keyboard, %d mouse" % [KEY_ACTIONS.size(), MOUSE_ACTIONS.size()])
	print("Audio buses configured: %s (layout saved: %s)" % [", ".join(BUS_NAMES), bus_ok])
	print("Physics layers named: %d" % LAYER_NAMES.size())
	print("Autoloads registered: %s" % ", ".join(AUTOLOADS.keys()))
	quit(0 if save_error == OK and bus_ok else 1)


func _configure_input() -> void:
	for action in KEY_ACTIONS:
		ProjectSettings.set_setting("input/%s" % action, {
			"deadzone": 0.2,
			"events": _key_events(KEY_ACTIONS[action]),
		})
	for action in MOUSE_ACTIONS:
		ProjectSettings.set_setting("input/%s" % action, {
			"deadzone": 0.2,
			"events": _mouse_events(MOUSE_ACTIONS[action]),
		})


## Physical key codes are used on purpose: WASD then works on AZERTY and other
## layouts, and the arrow keys still work as an alternative.
func _key_events(keycodes: Array) -> Array:
	var events := []
	for keycode in keycodes:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		events.append(event)
	return events


func _mouse_events(buttons: Array) -> Array:
	var events := []
	for button in buttons:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = true
		events.append(event)
	return events


func _configure_layers() -> void:
	for layer in LAYER_NAMES:
		ProjectSettings.set_setting(
			"layer_names/2d_physics/layer_%d" % layer, LAYER_NAMES[layer]
		)


## `*` means "enable the autoload as a singleton".
func _configure_autoloads() -> void:
	for name in AUTOLOADS:
		ProjectSettings.set_setting("autoload/%s" % name, "*" + AUTOLOADS[name])


func _configure_metadata() -> void:
	ProjectSettings.set_setting("application/config/name", "NEON DISTRICT")
	ProjectSettings.set_setting("application/config/icon", ICON_PATH)
	ProjectSettings.set_setting("application/config/description",
		"Isometric cyberpunk arcade shooter.")
	print("Application metadata: name, icon, description")


func _configure_audio_buses() -> bool:
	while AudioServer.bus_count < BUS_NAMES.size():
		AudioServer.add_bus(AudioServer.bus_count)
	for i in BUS_NAMES.size():
		AudioServer.set_bus_name(i, BUS_NAMES[i])
		AudioServer.set_bus_volume_db(i, 0.0)
		if i > 0:
			AudioServer.set_bus_send(i, "Master")
	var layout := AudioServer.generate_bus_layout()
	var save_error := ResourceSaver.save(layout, BUS_LAYOUT_PATH)
	if save_error != OK:
		printerr("Could not save bus layout: %s" % error_string(save_error))
		return false
	ProjectSettings.set_setting("audio/buses/default_bus_layout", BUS_LAYOUT_PATH)
	return true
