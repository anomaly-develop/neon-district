extends LevelBuilder

## Phase 1 test arena.
##
## Reads the ASCII map authored in iso_test_arena.tscn, builds the isometric
## environment, drops the debug actor on 'P', bounds the camera to the level and
## prints a live overlay that proves the coordinate maths agree with the engine.

@export var camera: Camera2D
@export var overlay_label: Label


func _ready() -> void:
	super._ready()
	if camera == null:
		camera = get_node_or_null("Camera") as Camera2D
	if overlay_label == null:
		overlay_label = get_node_or_null("HUD/Overlay") as Label
	if camera != null:
		camera.set("target", spawn_actor)
		camera.call("apply_world_bounds", world_bounds())
	_update_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug") and overlay_label != null:
		overlay_label.visible = not overlay_label.visible
	elif event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _process(_delta: float) -> void:
	_update_overlay()


func _update_overlay() -> void:
	if overlay_label == null or spawn_actor == null:
		return
	var mouse_world := get_global_mouse_position()
	var mouse_cell := Iso.world_to_cell(mouse_world, floor_layer)
	var player_cell := Iso.world_to_cell(spawn_actor.global_position, floor_layer)

	var max_error := 0.0
	for cell in [Vector2i(0, 0), Vector2i(3, 7), Vector2i(11, 2)]:
		max_error = maxf(max_error, (Iso.cell_to_local(cell) - floor_layer.map_to_local(cell)).length())
	var iso_status := "OK" if max_error < 0.01 else "MISMATCH"

	overlay_label.text = "\n".join([
		"NEON DISTRICT | Phase 1 | isometric foundation",
		"WASD move | mouse aim | F1 overlay | Esc quit",
		"player cell %s  world (%.1f, %.1f)" % [player_cell, spawn_actor.global_position.x, spawn_actor.global_position.y],
		"mouse cell %s  world (%.1f, %.1f)" % [mouse_cell, mouse_world.x, mouse_world.y],
		"iso check: cell_to_local vs TileMapLayer = %.3f px (%s)" % [max_error, iso_status],
		"tiles: %d floors | %d walls | %d props" % [stats["floors"], stats["walls"], stats["props"]],
		"fps %d" % Engine.get_frames_per_second(),
	])
