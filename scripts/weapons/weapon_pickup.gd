class_name WeaponPickup
extends Area2D

## A weapon lying on the ground, or flying through the air after being thrown.
##
## The same node covers both cases: `launch_throw` switches it into a thrown
## state that damages the first actor it hits, then it settles back into a normal
## pickup. That is why throwing costs the weapon - the arcade risk/reward loop.
##
## Pickup is automatic on touch (as in the reference game). The player interface
## is duck-typed: any body with `pick_up_weapon(data, ammo)` can collect.

signal collected(by: Node)

const ARM_TIME := 0.35
const THROW_SPEED := 560.0
const THROW_RANGE := 260.0
const THROW_DAMAGE := 2
const THROW_FORCE := 320.0

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4
const LAYER_PICKUP := 32

var data: WeaponData
var ammo := 0
var thrown := false
## Set by whoever dropped the weapon so it cannot instantly re-arm into their
## hands; cleared once they step off it.
var ignored_body: Node

var _velocity := Vector2.ZERO
var _arm := ARM_TIME
var _thrown_travel := 0.0
var _throw_mask := LAYER_ENEMY
var _sprite: Sprite2D


func _ready() -> void:
	collision_layer = LAYER_PICKUP
	collision_mask = LAYER_PLAYER
	monitoring = true
	monitorable = true
	add_to_group("pickup")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_sprite = $Sprite
	_refresh()


func setup(new_data: WeaponData, new_ammo := 0) -> void:
	data = new_data
	ammo = new_ammo
	if is_node_ready():
		_refresh()


func launch_throw(direction: Vector2, thrower: Node) -> void:
	thrown = true
	ignored_body = thrower
	_velocity = direction.normalized() * THROW_SPEED
	_arm = ARM_TIME
	_thrown_travel = 0.0
	var thrower_is_player := thrower != null and thrower.is_in_group("player")
	_throw_mask = LAYER_ENEMY if thrower_is_player else LAYER_PLAYER
	# Not collectable while in flight.
	collision_mask = 0


func _physics_process(delta: float) -> void:
	if _arm > 0.0:
		_arm -= delta
	if not thrown:
		# Poll while armed: a body that is already overlapping when the arm timer
		# expires never emits body_entered again, which would make a weapon
		# dropped under the player permanently uncollectable.
		if _arm <= 0.0:
			for body in get_overlapping_bodies():
				if _try_collect(body):
					return
		return

	var step := _velocity * delta
	var from := global_position
	var to := from + step
	var query := PhysicsRayQueryParameters2D.create(from, to, _throw_mask | LAYER_WORLD)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider = hit.get("collider")
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(THROW_DAMAGE, from, THROW_FORCE)
		_land()
		return

	global_position = to
	_thrown_travel += step.length()
	if _sprite != null:
		_sprite.rotation += 16.0 * delta
	_velocity = _velocity.move_toward(Vector2.ZERO, 1100.0 * delta)
	if _thrown_travel >= THROW_RANGE or _velocity.length() < 60.0:
		_land()


func _land() -> void:
	thrown = false
	_velocity = Vector2.ZERO
	collision_mask = LAYER_PLAYER
	_arm = 0.2
	if _sprite != null:
		_sprite.rotation = 0.0


func _refresh() -> void:
	if data == null:
		return
	if _sprite == null:
		_sprite = $Sprite
	if data.sprite_path == "":
		return
	var texture := load(data.sprite_path) as Texture2D
	if texture == null:
		return
	_sprite.texture = texture
	# Grip-at-left art: shift the sprite so the grip sits on the node origin.
	_sprite.offset = Vector2(-texture.get_width() * 0.5, 0.0)


func _on_body_entered(body: Node) -> void:
	_try_collect(body)


func _try_collect(body: Node) -> bool:
	if thrown or _arm > 0.0 or data == null:
		return false
	if body == ignored_body:
		return false
	if not body.has_method("pick_up_weapon"):
		return false
	body.pick_up_weapon(data, ammo)
	collected.emit(body)
	queue_free()
	return true


func _on_body_exited(body: Node) -> void:
	if body == ignored_body:
		ignored_body = null
