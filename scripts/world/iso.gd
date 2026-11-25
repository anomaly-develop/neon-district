extends Node

## Isometric coordinate helpers.
##
## COORDINATE MODEL
## ----------------
## A cell's world position is the *screen-space centre of its diamond*, which is
## exactly what TileMapLayer.map_to_local() returns. So world space here is
## already projected: +X is right on screen, +Y is down on screen.
##
## That single decision is what makes the rest of the game simple:
##   * Input can stay in screen axes (W = up the screen, normalized) and still
##     read correctly on an isometric floor.
##   * Aiming and projectiles are plain screen-space vectors toward the mouse.
##   * Only tile art, tile shapes and collision polygons need to care about the
##     2:1 isometric projection - the engine applies those offsets for us.
##
## The formulas below carry the same half-cell offset the engine uses, and the
## suite in tools/smoke_test.gd asserts cell_to_local() equals
## TileMapLayer.map_to_local() so this module can never silently drift from the
## engine's own projection. That equality depends on the TileSet using
## TILE_SHAPE_ISOMETRIC with TILE_LAYOUT_DIAMOND_DOWN (the interlocking diamond
## grid); see tools/build_tileset.gd.

const TILE_SIZE := Vector2i(64, 32)
const TILE_HALF := Vector2(32.0, 16.0)


func cell_to_local(cell: Vector2i) -> Vector2:
	return Vector2(
		float(cell.x - cell.y) * TILE_HALF.x + TILE_HALF.x,
		float(cell.x + cell.y) * TILE_HALF.y + TILE_HALF.y
	)


func local_to_cell(local: Vector2) -> Vector2i:
	var diagonal_x := (local.x - TILE_HALF.x) / TILE_HALF.x
	var diagonal_y := (local.y - TILE_HALF.y) / TILE_HALF.y
	return Vector2i(floori((diagonal_y + diagonal_x) * 0.5), floori((diagonal_y - diagonal_x) * 0.5))


## Converts a mouse/world position into the cell of a specific layer, going
## through the layer's own transform so moving or scaling a level keeps working.
func world_to_cell(world_position: Vector2, layer: Node2D) -> Vector2i:
	return layer.local_to_map(layer.to_local(world_position))


func cell_to_world(cell: Vector2i, layer: Node2D) -> Vector2:
	return layer.to_global(layer.map_to_local(cell))


## Snaps an arbitrary world position to the centre of the cell it sits on.
func snap_to_cell(world_position: Vector2, layer: Node2D) -> Vector2:
	return cell_to_world(world_to_cell(world_position, layer), layer)


## Returns the direction from one cell to another in world space, normalized.
func cell_direction(from_cell: Vector2i, to_cell: Vector2i) -> Vector2:
	return (cell_to_local(to_cell) - cell_to_local(from_cell)).normalized()
