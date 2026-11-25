class_name Door
extends StaticBody2D

## A blocking doorway that the player opens with the interact key.
##
## The level owns navigation, so the door only reports its state: on open, the
## level adds the cell to its walkable set and rebuilds the NavGrid, which is why
## enemies can only chase through a doorway after it has been opened.

signal state_changed(is_open: bool)

var cell := Vector2i.ZERO
var is_open := false

@onready var _visual: Node2D = $Visual
@onready var _shape: CollisionShape2D = $CollisionShape2D


func setup(p_cell: Vector2i) -> void:
	cell = p_cell


func open_door() -> void:
	if is_open:
		return
	is_open = true
	_shape.set_deferred("disabled", true)
	_visual.modulate = Color(0.45, 0.95, 1.0, 0.35)
	state_changed.emit(true)
