extends CharacterBody2D

## Phase 1 test actor.
##
## This is NOT the player controller. It exists only to prove the isometric
## foundation works: screen-axis movement that stays normalized, mouse aiming in
## projected world space, collision against isometric tile shapes, Y-sorting
## against walls, and camera following. The real player controller replaces it in
## the player-prototype phase.

@export var max_speed := 240.0
@export var acceleration := 2400.0
@export var deceleration := 3000.0
@export var aim_line_length := 46.0

var facing := Vector2.DOWN
var aim_direction := Vector2.RIGHT

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_anchor_sprite_to_feet()


## The node origin is the character's ground contact point, because that is what
## Y-sorting and isometric collision care about. The sprite is pushed up so its
## feet sit on that origin.
func _anchor_sprite_to_feet() -> void:
	if sprite == null or sprite.texture == null:
		return
	sprite.centered = true
	sprite.offset = Vector2(0.0, -sprite.texture.get_height() * 0.5 + 4.0)


func _physics_process(delta: float) -> void:
	var input_vector := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var desired_velocity := input_vector * max_speed
	var rate := acceleration if input_vector != Vector2.ZERO else deceleration
	velocity = velocity.move_toward(desired_velocity, rate * delta)
	move_and_slide()
	if input_vector.length_squared() > 0.0001:
		facing = input_vector.normalized()


func _process(_delta: float) -> void:
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length_squared() > 1.0:
		aim_direction = to_mouse.normalized()
	queue_redraw()


func _draw() -> void:
	var shoulder := Vector2(0.0, -14.0)
	var muzzle := shoulder + aim_direction * aim_line_length
	draw_line(shoulder, muzzle, Color(0.13, 0.88, 1.0, 0.85), 1.0)
	draw_circle(muzzle, 2.5, Color(1.0, 0.18, 0.59, 1.0))
	draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 16, Color(0.13, 0.88, 1.0, 0.35), 1.0)
	draw_line(Vector2.ZERO, facing * 12.0, Color(1.0, 0.18, 0.59, 0.9), 1.0)
