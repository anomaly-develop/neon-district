class_name GameRoot
extends Node

## Screen manager and flow owner: menu -> briefing -> mission -> results.
##
## PROCESS MODES
## -------------
## This node runs ALWAYS so it can still receive the pause key while the tree is
## paused. Its `Screen` child is PAUSABLE, so the mission and everything under it
## stops together. Overlays are ALWAYS so the pause and settings menus stay
## clickable. Getting these three wrong is how a game keeps simulating behind its
## own pause screen.

enum Kind { NONE, MENU, BRIEFING, MISSION }

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const BRIEFING_SCENE := "res://scenes/ui/mission_briefing.tscn"
const MISSION_SCENE := "res://scenes/levels/neon_market.tscn"

@onready var screen_root: Node = $Screen
@onready var pause_menu: Control = $Overlays/PauseMenu
@onready var settings_menu: Control = $Overlays/Settings
@onready var credits_panel: Control = $Overlays/Credits
@onready var fade: ColorRect = $Overlays/Fade

var _current: Node
var _kind := Kind.NONE
var _busy := false
var _menu_music: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.retry_requested.connect(_on_retry)
	Events.menu_requested.connect(_show_menu)
	Events.resume_requested.connect(_resume)
	pause_menu.resume_requested.connect(_resume)
	pause_menu.restart_requested.connect(_on_retry)
	pause_menu.settings_requested.connect(_open_settings)
	pause_menu.menu_requested.connect(_show_menu)
	settings_menu.closed.connect(_on_settings_closed)
	credits_panel.closed.connect(_on_credits_closed)
	Settings.apply_all()
	_start_menu_music()
	_show_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause") or _kind != Kind.MISSION:
		return
	if get_tree().paused:
		_resume()
	else:
		_pause()
	get_viewport().set_input_as_handled()


func _pause() -> void:
	if _kind != Kind.MISSION:
		return
	get_tree().paused = true
	pause_menu.visible = true


func _resume() -> void:
	get_tree().paused = false
	pause_menu.visible = false


func _show_menu() -> void:
	get_tree().paused = false
	pause_menu.visible = false
	settings_menu.visible = false
	credits_panel.visible = false
	_start_menu_music()
	await _swap(MENU_SCENE, Kind.MENU)


func _show_briefing() -> void:
	await _swap(BRIEFING_SCENE, Kind.BRIEFING)


func _start_mission() -> void:
	get_tree().paused = false
	pause_menu.visible = false
	settings_menu.visible = false
	credits_panel.visible = false
	_stop_menu_music()
	await _swap(MISSION_SCENE, Kind.MISSION)


func _on_retry() -> void:
	if _kind != Kind.MISSION:
		return
	await _start_mission()


func _open_settings() -> void:
	settings_menu.open()


func _on_settings_closed() -> void:
	if _kind == Kind.MISSION:
		pause_menu.visible = true


func _open_credits() -> void:
	credits_panel.visible = true


func _on_credits_closed() -> void:
	credits_panel.visible = false


func _on_quit() -> void:
	Settings.save_settings()
	get_tree().quit()


func _swap(path: String, kind: Kind) -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0)
	if _current != null and is_instance_valid(_current):
		_current.queue_free()
		await get_tree().process_frame
	var scene: PackedScene = load(path)
	if scene == null:
		push_error("GameRoot: could not load %s" % path)
		_busy = false
		return
	_current = scene.instantiate()
	screen_root.add_child(_current)
	_kind = kind
	_connect_screen(_current)
	await _fade_to(0.0)
	_busy = false


## Screens are connected by signal name so a new screen only needs to expose the
## signals it cares about.
func _connect_screen(screen: Node) -> void:
	var handlers := {
		"new_game_requested": _show_briefing,
		"begin_requested": _start_mission,
		"back_requested": _show_menu,
		"settings_requested": _open_settings,
		"credits_requested": _open_credits,
		"quit_requested": _on_quit,
	}
	for signal_name in handlers:
		if screen.has_signal(signal_name):
			screen.connect(signal_name, handlers[signal_name])


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", alpha, 0.16)
	await tween.finished


func _start_menu_music() -> void:
	if _menu_music == null:
		_menu_music = AudioTools.make_looping_player(
			self, "res://assets/audio/music/music_menu.wav", "Music", -13.0
		)
	elif not _menu_music.playing:
		_menu_music.play()


func _stop_menu_music() -> void:
	if _menu_music != null:
		_menu_music.stop()


func current_kind() -> Kind:
	return _kind


func current_screen() -> Node:
	return _current


func is_busy() -> bool:
	return _busy


## Release the looping music stream explicitly. AudioStreamPlayback objects are
## otherwise still alive when the tree tears down, which shows up as a leak
## warning on exit.
func _exit_tree() -> void:
	if _menu_music != null:
		_menu_music.stop()
		_menu_music.stream = null
		_menu_music = null
