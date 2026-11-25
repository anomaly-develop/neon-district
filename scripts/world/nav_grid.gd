class_name NavGrid
extends Node

## Cell-grid navigation for the isometric level.
##
## WHY AStarGrid2D INSTEAD OF NavigationAgent2D
## --------------------------------------------
## The level is already a tile grid, and every walkable cell is a diamond whose
## centre is a legal standing position. A* on that grid is exact: a path can only
## contain cells that LevelBuilder marked walkable, so "never walk through a wall"
## is true by construction instead of by baking a polygon and hoping.
##
## It is also deterministic and headless-testable: the suite can assert that
## every cell of every path is walkable, which is impossible to verify for a
## baked navigation mesh in a test.
##
## Coordinates: this assumes the level's TileMapLayers sit at the world origin
## (the LevelBuilder contract), so cell-local and world coordinates coincide.

const NO_CELL := Vector2i(-2147483648, -2147483648)
const SNAP_RADIUS := 4

var astar := AStarGrid2D.new()

var _walkable: Dictionary = {}


func build(cells: Array) -> void:
	_walkable.clear()
	for cell in cells:
		_walkable[cell] = true
	if _walkable.is_empty():
		push_error("NavGrid: no walkable cells to build from")
		return

	var min_cell := Vector2i(2147483647, 2147483647)
	var max_cell := NO_CELL
	for cell in _walkable:
		min_cell.x = mini(min_cell.x, cell.x)
		min_cell.y = mini(min_cell.y, cell.y)
		max_cell.x = maxi(max_cell.x, cell.x)
		max_cell.y = maxi(max_cell.y, cell.y)

	astar.region = Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)
	astar.cell_size = Vector2(Iso.TILE_SIZE)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			astar.set_point_solid(cell, not _walkable.has(cell))
	add_to_group("nav_grid")


func is_walkable(cell: Vector2i) -> bool:
	return _walkable.has(cell)


func walkable_count() -> int:
	return _walkable.size()


## Nearest walkable cell, searched in rings so the result is stable. Used when a
## target stands on a prop or a door cell.
func nearest_walkable(cell: Vector2i) -> Vector2i:
	if _walkable.has(cell):
		return cell
	for radius in range(1, SNAP_RADIUS + 1):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var candidate := cell + Vector2i(dx, dy)
				if _walkable.has(candidate):
					return candidate
	return NO_CELL


func find_cell_path(from_world: Vector2, to_world: Vector2) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var from_cell := nearest_walkable(Iso.local_to_cell(from_world))
	var to_cell := nearest_walkable(Iso.local_to_cell(to_world))
	if from_cell == NO_CELL or to_cell == NO_CELL:
		return path
	if from_cell == to_cell:
		path.append(to_cell)
		return path
	for cell in astar.get_id_path(from_cell, to_cell):
		path.append(cell)
	return path


func find_world_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for cell in find_cell_path(from_world, to_world):
		points.append(Iso.cell_to_local(cell))
	return points


func has_path(from_world: Vector2, to_world: Vector2) -> bool:
	return not find_cell_path(from_world, to_world).is_empty()
