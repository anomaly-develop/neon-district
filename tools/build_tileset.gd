extends SceneTree

## Builds resources/tilesets/iso_tileset.tres with the engine itself.
##
## WHY GENERATED
## -------------
## A TileSet stores per-tile data (collision polygons, Y-sort origins, texture
## regions) in a format that is painful to hand-write and silently breakable. A
## tool script creates it through the real API, so the saved .tres is always
## valid, and regenerating after an art change is one command.
##
## ONE SOURCE PER PNG
## ------------------
## Each tile PNG gets its own TileSetAtlasSource named after the file. That means
## a single 64x96 wall texture is one tile (no atlas slicing maths), and
## LevelBuilder can look sources up by name instead of hard-coded ids.
##
## Run:  godot --headless --path . --script tools/build_tileset.gd

const OUTPUT_PATH := "res://resources/tilesets/iso_tileset.tres"
const TILE_SIZE := Vector2i(64, 32)

const TILES := [
	{"name": "floor_concrete_a", "path": "res://assets/tilesets/floor_concrete_a.png"},
	{"name": "floor_concrete_b", "path": "res://assets/tilesets/floor_concrete_b.png"},
	{"name": "floor_paving", "path": "res://assets/tilesets/floor_paving.png"},
	{"name": "floor_wet", "path": "res://assets/tilesets/floor_wet.png"},
	{"name": "floor_neon", "path": "res://assets/tilesets/floor_neon.png"},
	{"name": "floor_drain", "path": "res://assets/tilesets/floor_drain.png"},
	{"name": "wall_block", "path": "res://assets/tilesets/wall_block.png", "solid": true, "y_sort": 16},
	{"name": "wall_neon", "path": "res://assets/tilesets/wall_neon.png", "solid": true, "y_sort": 16},
	{"name": "wall_window", "path": "res://assets/tilesets/wall_window.png", "solid": true, "y_sort": 16},
	{"name": "wall_tall", "path": "res://assets/tilesets/wall_tall.png", "solid": true, "y_sort": 16},
]


func _initialize() -> void:
	var tileset := TileSet.new()
	tileset.tile_size = TILE_SIZE
	tileset.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tileset.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tileset.add_physics_layer()
	tileset.set_physics_layer_collision_layer(0, 1)
	tileset.set_physics_layer_collision_mask(0, 1)

	var failures := 0
	for index in TILES.size():
		if not _add_tile(tileset, TILES[index], index):
			failures += 1

	var save_error := ResourceSaver.save(tileset, OUTPUT_PATH)
	if save_error != OK:
		printerr("Could not save tileset: %s" % error_string(save_error))
		quit(1)
		return
	print("Saved %s with %d / %d tiles" % [OUTPUT_PATH, TILES.size() - failures, TILES.size()])
	quit(1 if failures > 0 else 0)


func _add_tile(tileset: TileSet, definition: Dictionary, source_id: int) -> bool:
	var texture: Texture2D = load(definition["path"])
	if texture == null:
		printerr("Missing tile texture: %s" % definition["path"])
		return false

	var source := TileSetAtlasSource.new()
	source.resource_name = definition["name"]
	source.texture = texture
	source.texture_region_size = Vector2i(texture.get_width(), texture.get_height())
	source.create_tile(Vector2i.ZERO)
	# A tile source only receives the TileSet's physics layers once it is added,
	# so collision data has to be written after this call.
	tileset.add_source(source, source_id)

	if definition.get("solid", false):
		var data := source.get_tile_data(Vector2i.ZERO, 0)
		data.set_collision_polygons_count(0, 1)
		data.set_collision_polygon_points(0, 0, _footprint_diamond())
		data.y_sort_origin = int(definition.get("y_sort", 0))
	return true


## Collision footprint of one isometric cell, in tile-local space centred on the
## tile origin (the same convention the TileSet editor uses).
func _footprint_diamond() -> PackedVector2Array:
	var half_width := TILE_SIZE.x * 0.5
	var half_height := TILE_SIZE.y * 0.5
	return PackedVector2Array([
		Vector2(-half_width, 0.0),
		Vector2(0.0, -half_height),
		Vector2(half_width, 0.0),
		Vector2(0.0, half_height),
	])
