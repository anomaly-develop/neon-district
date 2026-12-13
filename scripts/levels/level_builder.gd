class_name LevelBuilder
extends Node2D

## Builds a playable level out of an ASCII map.
##
## WHY ASCII
## ---------
## Level layout as text is readable, diffable in git, and needs no binary
## TileMapLayer data. A designer can sketch a room in the scene inspector:
##
##     "########",
##     "#..P...#",
##     "########",
##
## Each character is resolved through the tables below into a floor tile, a wall
## tile, a prop, or the player spawn point. Adding a new level means writing a
## new script that extends LevelBuilder and filling in `ascii_rows` - no gameplay
## script has to change.
##
## NODE CONTRACT (set in the .tscn)
##   floor_layer  : TileMapLayer for floors (drawn below everything)
##   wall_layer   : TileMapLayer for walls (Y-sorted against actors)
##   props_root   : Node2D parent for free-standing props
##   actors_root  : Node2D parent for player/enemies
##   spawn_actor  : node that gets moved onto the 'P' cell

signal level_built(stats: Dictionary)

const FLOOR_CHARS := {
	".": "floor_concrete_a",
	",": "floor_concrete_b",
	"=": "floor_paving",
	"~": "floor_wet",
	"*": "floor_neon",
	"d": "floor_drain",
}

const WALL_CHARS := {
	"#": "wall_block",
	"n": "wall_neon",
	"w": "wall_window",
	"T": "wall_tall",
}

const PROP_CHARS := {
	"c": "crate",
	"b": "barrel",
	"v": "vending",
	"t": "table",
	"r": "trash",
	"s": "sign",
}

## Spawn markers: digits for enemies keep map rows narrow, uppercase letters for
## weapons keep them distinct from the lowercase furniture chars.
const ENEMY_CHARS := {
	"1": "guard",
	"2": "shooter",
	"3": "heavy",
	"4": "aggressive",
	"5": "elite",
}

const WEAPON_CHARS := {
	"K": "knife",
	"J": "katana",
	"B": "bat",
	"M": "pipe",
	"X": "axe",
	"G": "pistol",
	"V": "revolver",
	"H": "shotgun",
	"S": "smg",
	"F": "rifle",
}

const DOOR_CHAR := "D"
const EXIT_CHAR := "E"

const SPAWN_CHAR := "P"
const EMPTY_CHAR := " "

## Props are still created in code for Phase 1. They become proper scenes plus
## Resource files in the level-system phase; see documentation/phase-01-report.md.
const PROP_DEFS := {
	"crate": {"texture": "res://assets/environment/prop_crate.png", "radius": 13.0, "base": 10.0},
	"barrel": {"texture": "res://assets/environment/prop_barrel.png", "radius": 10.0, "base": 8.0},
	"vending": {"texture": "res://assets/environment/prop_vending.png", "radius": 12.0, "base": 14.0},
	"table": {"texture": "res://assets/environment/prop_table.png", "radius": 18.0, "base": 10.0},
	"trash": {"texture": "res://assets/environment/prop_trash.png", "radius": 9.0, "base": 6.0},
	"sign": {"texture": "res://assets/environment/prop_neon_sign.png", "radius": 0.0, "base": 6.0},
}

const DEFAULT_FLOOR := "floor_paving"

## Loaded by path rather than by class_name so the level does not depend on the
## global class cache being current (a stale cache would be a parse error).
const NEON_FLICKER := preload("res://scripts/effects/neon_flicker.gd")

@export var ascii_rows: PackedStringArray = PackedStringArray()
@export var floor_layer: TileMapLayer
@export var wall_layer: TileMapLayer
@export var props_root: Node2D
@export var actors_root: Node2D
@export var spawn_actor: Node2D

var player_spawn_position := Vector2.ZERO
var stats := {"floors": 0, "walls": 0, "props": 0, "columns": 0, "rows": 0}

## Filled by build(); read by the level script to spawn actors and to build the
## NavGrid. Doors are recorded but stay non-walkable until they are opened.
var walkable_cells: Array[Vector2i] = []
var enemy_spawns: Array[Dictionary] = []
var weapon_spawns: Array[Dictionary] = []
var door_cells: Array[Vector2i] = []
var exit_position := Vector2.ZERO
var has_exit := false

var _source_ids: Dictionary = {}


func _ready() -> void:
	_resolve_scene_links()
	build()


## The .tscn is the source of truth for node names; the @export fields exist for
## the inspector and for scenes that wire things differently. Serialising a
## NodePath into an exported object property does not survive instantiation, so
## the links are resolved here instead.
func _resolve_scene_links() -> void:
	if floor_layer == null:
		floor_layer = get_node_or_null("World/FloorLayer")
	if wall_layer == null:
		wall_layer = get_node_or_null("World/WallLayer")
	if props_root == null:
		props_root = get_node_or_null("World/Props")
	if actors_root == null:
		actors_root = get_node_or_null("World/Actors")
	if spawn_actor == null and actors_root != null:
		spawn_actor = actors_root.get_node_or_null("DebugMover")
		if spawn_actor == null:
			for child in actors_root.get_children():
				if child is CharacterBody2D:
					spawn_actor = child
					break


func build() -> void:
	if not _validate_setup():
		return
	_source_ids = _build_source_index(floor_layer.tile_set)
	_reset()
	for row_index in ascii_rows.size():
		var row: String = ascii_rows[row_index]
		stats["columns"] = maxi(stats["columns"], row.length())
		for column_index in row.length():
			_place_char(row[column_index], Vector2i(column_index, row_index))
	stats["rows"] = ascii_rows.size()
	emit_signal("level_built", stats)


func world_bounds() -> Rect2:
	var cells: Array[Vector2i] = []
	cells.append_array(floor_layer.get_used_cells())
	cells.append_array(wall_layer.get_used_cells())
	if cells.is_empty():
		return Rect2()
	var bounds := Rect2(floor_layer.map_to_local(cells[0]), Vector2.ZERO)
	for cell in cells:
		bounds = bounds.expand(floor_layer.map_to_local(cell))
	return bounds.grow_individual(Iso.TILE_HALF.x, Iso.TILE_HALF.y, Iso.TILE_HALF.x, Iso.TILE_HALF.y)


func cell_center(cell: Vector2i) -> Vector2:
	return floor_layer.to_global(floor_layer.map_to_local(cell))


func _validate_setup() -> bool:
	var missing: Array[String] = []
	if floor_layer == null or floor_layer.tile_set == null:
		missing.append("floor_layer with a TileSet")
	if wall_layer == null or wall_layer.tile_set == null:
		missing.append("wall_layer with a TileSet")
	if props_root == null:
		missing.append("props_root")
	if ascii_rows.is_empty():
		missing.append("ascii_rows")
	if missing.is_empty():
		return true
	push_error("LevelBuilder on '%s' is missing: %s" % [name, ", ".join(missing)])
	return false


func _build_source_index(tileset: TileSet) -> Dictionary:
	var index := {}
	for i in tileset.get_source_count():
		var source_id := tileset.get_source_id(i)
		var source := tileset.get_source(source_id)
		if source is TileSetAtlasSource:
			index[source.resource_name] = source_id
	return index


func _reset() -> void:
	floor_layer.clear()
	wall_layer.clear()
	for child in props_root.get_children():
		child.queue_free()
	stats = {
		"floors": 0, "walls": 0, "props": 0,
		"enemies": 0, "weapons": 0, "doors": 0,
		"columns": 0, "rows": 0,
	}
	player_spawn_position = Vector2.ZERO
	walkable_cells.clear()
	enemy_spawns.clear()
	weapon_spawns.clear()
	door_cells.clear()
	exit_position = Vector2.ZERO
	has_exit = false


func _place_char(character: String, cell: Vector2i) -> void:
	if character == EMPTY_CHAR:
		return

	if WALL_CHARS.has(character):
		_paint(wall_layer, cell, WALL_CHARS[character])
		stats["walls"] += 1
		return

	if FLOOR_CHARS.has(character):
		_paint(floor_layer, cell, FLOOR_CHARS[character])
		stats["floors"] += 1
		_mark_walkable(cell)
		return

	if PROP_CHARS.has(character):
		_paint(floor_layer, cell, DEFAULT_FLOOR)
		stats["floors"] += 1
		_spawn_prop(PROP_CHARS[character], cell)
		stats["props"] += 1
		if float(PROP_DEFS[PROP_CHARS[character]]["radius"]) <= 0.0:
			_mark_walkable(cell)
		return

	if character == SPAWN_CHAR:
		_place_marker(cell)
		player_spawn_position = cell_center(cell)
		if spawn_actor != null:
			spawn_actor.global_position = player_spawn_position
		return

	if ENEMY_CHARS.has(character):
		_place_marker(cell)
		enemy_spawns.append({"archetype": ENEMY_CHARS[character], "cell": cell})
		stats["enemies"] += 1
		return

	if WEAPON_CHARS.has(character):
		_place_marker(cell)
		weapon_spawns.append({"weapon": WEAPON_CHARS[character], "cell": cell})
		stats["weapons"] += 1
		return

	if character == DOOR_CHAR:
		# A closed door is floor you cannot stand on yet, so it gets tiles but is
		# deliberately left out of the walkable set until the door is opened.
		_paint(floor_layer, cell, DEFAULT_FLOOR)
		stats["floors"] += 1
		door_cells.append(cell)
		stats["doors"] += 1
		return

	if character == EXIT_CHAR:
		_place_marker(cell)
		exit_position = cell_center(cell)
		has_exit = true
		return

	push_warning("LevelBuilder: unknown map character '%s' at %s" % [character, cell])


func _mark_walkable(cell: Vector2i) -> void:
	if not walkable_cells.has(cell):
		walkable_cells.append(cell)


## A marker char still needs floor under it, and the cell is walkable.
func _place_marker(cell: Vector2i) -> void:
	_paint(floor_layer, cell, DEFAULT_FLOOR)
	stats["floors"] += 1
	_mark_walkable(cell)


func is_walkable(cell: Vector2i) -> bool:
	return walkable_cells.has(cell)


## Called by the level script after build(). Returns the grid so the caller can
## keep a reference for door toggles that need a rebuild.
func build_navigation() -> NavGrid:
	var grid := NavGrid.new()
	grid.name = "NavGrid"
	add_child(grid)
	grid.build(walkable_cells)
	return grid


func _paint(layer: TileMapLayer, cell: Vector2i, tile_name: String) -> void:
	var source_id: int = _source_ids.get(tile_name, -1)
	if source_id < 0:
		push_error("LevelBuilder: tile '%s' is not in the TileSet" % tile_name)
		return
	layer.set_cell(cell, source_id, Vector2i.ZERO)


func _spawn_prop(kind: String, cell: Vector2i) -> void:
	var def: Dictionary = PROP_DEFS[kind]
	var texture: Texture2D = load(def["texture"])
	if texture == null:
		push_error("LevelBuilder: missing prop texture %s" % def["texture"])
		return

	var body := StaticBody2D.new()
	body.name = "%s_%s_%s" % [kind, cell.x, cell.y]
	body.position = cell_center(cell)

	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	var base_offset: float = def["base"]
	sprite.position = Vector2(-texture.get_width() * 0.5, -texture.get_height() + base_offset)
	body.add_child(sprite)

	var radius: float = def["radius"]
	if radius > 0.0:
		var collision := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = radius
		collision.shape = circle
		body.add_child(collision)

	# Neon signs light their own pool of street. One light per sign is cheap and
	# gives the level its colour without hand-placing lights in every scene.
	if kind == "sign":
		var light = NEON_FLICKER.new()
		light.texture = load("res://assets/effects/light_radial.png")
		light.color = Color(1.0, 0.35, 0.75)
		light.base_energy = 1.15
		light.texture_scale = 2.6
		light.position = Vector2(0, -14)
		body.add_child(light)

	props_root.add_child(body)
