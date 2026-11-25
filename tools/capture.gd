extends Node

## Development-only visual capture harness.
##
## Runs the real game windowed, walks it through menu -> mission -> combat ->
## pause -> results, and saves a PNG of each state. This is the only way to
## verify rendering, because headless runs have no renderer.
##
## Run: godot --path . res://tools/capture.tscn --quit-after 1200
## Output: D:/tmp/opencode/shots/*.png

const OUT_DIR := "D:/tmp/opencode/shots"

var _game: Node
var _step := 0
var _wait := 0


func _ready() -> void:
	# Must keep running while the game is paused, to capture the pause screen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_game = load("res://scenes/main/main.tscn").instantiate()
	add_child(_game)


func _process(_delta: float) -> void:
	_wait += 1
	match _step:
		0:
			if _wait > 100:
				_capture("01_menu")
				_advance()
		1:
			if _wait > 20:
				_game.call("_start_mission")
				_advance()
		2:
			if _game.call("current_kind") == 3 and not _game.call("is_busy") and _wait > 160:
				_capture("02_mission")
				_advance()
		3:
			if _wait > 40:
				_fire_once()
			if _wait > 46:
				_capture("03_combat")
				_advance()
		4:
			if _wait > 20:
				_game.call("_pause")
			if _wait > 40:
				_capture("04_pause")
				_game.call("_resume")
				_advance()
		5:
			if _wait > 20:
				var mission = _game.call("current_screen")
				if mission != null and mission.has_method("_finish"):
					mission.call("_finish", true)
			if _wait > 140:
				_capture("05_results")
				_advance()
		_:
			if _wait > 10:
				get_tree().quit()


func _advance() -> void:
	_step += 1
	_wait = 0


func _fire_once() -> void:
	var mission = _game.call("current_screen")
	if mission == null or mission.player == null:
		return
	var player = mission.player
	player.set_aim_target(player.global_position + Vector2(180, 20))
	player.call("_update_weapon_rotation")
	player.weapon_handler.equip(load("res://resources/weapons/pistol.tres"))
	player.weapon_handler.try_attack(Vector2(1, 0.1).normalized())


func _capture(name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, name]
	var error := image.save_png(path)
	print("capture %-12s %dx%d  %s" % [
		name, image.get_width(), image.get_height(),
		"ok" if error == OK else error_string(error),
	])
