class_name Player
extends CharacterBody2D

## Phase 2 player controller.
##
## MOVEMENT MODEL
## --------------
## Input is read in *screen* axes (WASD moves up/down/left/right on screen, not
## along the isometric axes). Velocity is set directly every physics frame: no
## acceleration ramp, because the reference game is arcade-snappy and a ramp
## makes aiming feel sluggish. `move_and_slide` then resolves the diamond wall
## colliders built by LevelBuilder.
##
## Collision: the body is on layer `player` and only masks `world`. Actors do not
## physically push each other; contact damage comes from bullets and melee
## queries, which keeps movement predictable when enemies crowd the player.
##
## Everything that other systems need (health, aim, death) is exposed as a small
## API plus signals; nothing here references AI, scoring or the HUD.

signal died
signal health_changed(current: int, maximum: int)

enum AimSource { MOUSE, MANUAL }

## Player-facing tuning. Kept as exports so the values are visible in the
## inspector instead of buried in the script.
@export var max_health := 3
@export var move_speed := 155.0
@export var acceleration := 1500.0
@export var deceleration := 2100.0
@export var invulnerable_time := 0.65
@export var knockback_resistance := 900.0
@export var footstep_interval := 0.28

## Set to MANUAL (tests, cutscenes, twin-stick input) to stop reading the mouse.
var aim_source := AimSource.MOUSE
var aim_target := Vector2.ZERO

var health: int
var is_dead := false

var _invulnerable := 0.0
var _knockback := Vector2.ZERO
var _move_velocity := Vector2.ZERO
var _footstep_left := 0.0
var _action_left := 0.0
var _facing_left := false

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var weapon_visual: Node2D = $WeaponPivot/WeaponVisual
@onready var weapon_handler: WeaponHandler = $WeaponPivot/WeaponVisual/WeaponHandler
@onready var _body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	health = max_health
	add_to_group("player")
	add_to_group("damageable")
	aim_target = global_position + Vector2.RIGHT
	if not sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.connect(_on_animation_finished)
	weapon_handler.setup(self, WeaponHandler.TEAM_PLAYER)
	health_changed.emit(health, max_health)


func _process(_delta: float) -> void:
	if aim_source == AimSource.MOUSE and not is_dead:
		aim_target = get_global_mouse_position()
	_update_weapon_rotation()


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector2.ZERO
		return

	_tick_invulnerability(delta)
	_apply_movement(delta)
	_handle_combat()
	weapon_handler.tick(delta)
	_animate(delta)


## Input -> WeaponHandler. All combat rules live in the handler, so an enemy can
## make exactly the same calls from its AI.
func _handle_combat() -> void:
	var aim := aim_direction()
	if Input.is_action_pressed("fire"):
		if weapon_handler.try_attack(aim):
			var holding_gun := weapon_handler.data != null and weapon_handler.data.is_firearm()
			play_action(&"shoot" if holding_gun else &"melee", 0.12)
	if Input.is_action_just_pressed("melee"):
		if weapon_handler.punch(aim):
			play_action(&"melee", 0.14)
	if Input.is_action_just_pressed("reload"):
		if weapon_handler.start_reload():
			play_action(&"reload", 0.35)
	if Input.is_action_just_pressed("drop_weapon"):
		weapon_handler.drop_current(aim)
	if Input.is_action_just_pressed("alt_fire"):
		weapon_handler.throw_current(aim)
	if (
		Input.is_action_just_pressed("switch_weapon")
		or Input.is_action_just_pressed("weapon_next")
		or Input.is_action_just_pressed("weapon_prev")
	):
		weapon_handler.toggle_holster()


# ---------------------------------------------------------------------------
# Movement and aiming
# ---------------------------------------------------------------------------

## Screen-space input, normalised so diagonal movement is not faster.
##
## Acceleration is high on purpose: full speed in ~0.1 s keeps the arcade
## snap, while a small ramp removes the "sliding on ice" feel of setting velocity
## directly. Knockback is tracked separately so a hit is not cancelled by the
## player's own movement input.
func _apply_movement(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var direction := input.normalized() if input.length() > 1.0 else input
	var target := direction * move_speed
	var rate := acceleration if direction.length_squared() > 0.0 else deceleration
	_move_velocity = _move_velocity.move_toward(target, rate * delta)
	_knockback = _knockback.move_toward(Vector2.ZERO, knockback_resistance * delta)
	velocity = _move_velocity + _knockback
	move_and_slide()
	_tick_footsteps(delta)


func _tick_footsteps(delta: float) -> void:
	if velocity.length() < 40.0:
		_footstep_left = 0.0
		return
	_footstep_left -= delta
	if _footstep_left > 0.0:
		return
	_footstep_left = footstep_interval
	AudioTools.play_one_shot(self, "res://assets/audio/sfx/footstep.wav", -14.0, "SFX", randf_range(0.92, 1.08))


func _update_weapon_rotation() -> void:
	var to_target := aim_target - weapon_pivot.global_position
	if to_target.length_squared() < 0.001:
		return
	weapon_pivot.rotation = to_target.angle()
	# Keep the gun and the character upright instead of upside-down when aiming left.
	var now_facing_left := to_target.x < 0.0
	weapon_visual.scale.y = -1.0 if now_facing_left else 1.0
	if now_facing_left != _facing_left:
		_facing_left = now_facing_left
		sprite.flip_h = _facing_left


func _animate(delta: float) -> void:
	if is_dead:
		return
	if _action_left > 0.0:
		_action_left -= delta
		return
	var moving := velocity.length() > 5.0
	var wanted := &"walk" if moving else &"idle"
	if sprite.animation != wanted:
		sprite.play(wanted)


## Plays a one-shot action animation and blocks the idle/walk switch until it
## finishes. Guarded on the frame resource so a missing animation degrades to no
## animation instead of a runtime error.
func play_action(anim: StringName, duration: float) -> void:
	if is_dead or sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(anim):
		return
	_action_left = duration
	sprite.play(anim)


# ---------------------------------------------------------------------------
# Health and death
# ---------------------------------------------------------------------------

## Returns true when the hit landed (false while invulnerable or already dead).
## `source_position` drives knockback direction; omit it for environmental damage.
func take_damage(
	amount: int,
	source_position: Vector2 = Vector2.ZERO,
	force := 0.0,
	_weapon_id := &""
) -> bool:
	if is_dead or amount <= 0 or _invulnerable > 0.0:
		return false
	health = maxi(0, health - amount)
	_invulnerable = invulnerable_time
	play_action(&"hurt", 0.18)
	if source_position != Vector2.ZERO:
		var away := (global_position - source_position).normalized()
		_knockback = away * (force if force > 0.0 else 240.0)
	health_changed.emit(health, max_health)
	Events.player_damaged.emit(amount, health)
	if health == 0:
		_die()
	return true


func heal(amount: int) -> void:
	if is_dead or amount <= 0:
		return
	health = mini(max_health, health + amount)
	health_changed.emit(health, max_health)


## Called by WeaponPickup. Duck-typed on purpose: pickups must not need a
## reference to the Player class, and enemies can expose the same method later.
func pick_up_weapon(new_data: WeaponData, new_ammo: int) -> void:
	if is_dead or new_data == null:
		return
	var previous := weapon_handler.data
	var previous_ammo := weapon_handler.ammo
	weapon_handler.equip(new_data, new_ammo)
	if previous != null:
		weapon_handler.spawn_dropped(
			previous, previous_ammo, global_position + Vector2(0, 12), self
		)


func _tick_invulnerability(delta: float) -> void:
	if _invulnerable <= 0.0:
		sprite.modulate.a = 1.0
		return
	_invulnerable -= delta
	# Blink while immune so the state is readable during a fight.
	sprite.modulate.a = 0.45 if fmod(_invulnerable, 0.16) < 0.08 else 1.0
	if _invulnerable <= 0.0:
		sprite.modulate.a = 1.0


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	velocity = Vector2.ZERO
	_knockback = Vector2.ZERO
	sprite.modulate.a = 1.0
	sprite.play(&"death")
	weapon_pivot.visible = false
	# Stop being hittable, but stay in the scene for the death animation.
	collision_layer = 0
	collision_mask = 0
	_body_shape.set_deferred("disabled", true)
	died.emit()
	Events.player_died.emit()


func _on_animation_finished() -> void:
	if is_dead:
		sprite.pause()  # hold the last death frame
		return
	_action_left = 0.0


# ---------------------------------------------------------------------------
# Queries used by HUD / scoring / AI
# ---------------------------------------------------------------------------

func health_ratio() -> float:
	return float(health) / float(maxi(max_health, 1))


func is_alive() -> bool:
	return not is_dead


## World-space aim direction, used by the weapon handler and by tests.
func aim_direction() -> Vector2:
	return (aim_target - global_position).normalized()


## Called by the camera rig so the lead follows the player without the player
## script knowing a camera exists.
func set_aim_target(world_position: Vector2) -> void:
	aim_target = world_position


func reset_for_restart(spawn_position: Vector2) -> void:
	# Used by the mission manager after a retry; avoids reloading the scene for a
	# single actor.
	is_dead = false
	health = max_health
	_invulnerable = 0.0
	_knockback = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	global_position = spawn_position
	velocity = Vector2.ZERO
	weapon_pivot.visible = true
	collision_layer = 1 << 1
	collision_mask = 1
	_body_shape.set_deferred("disabled", false)
	sprite.modulate.a = 1.0
	sprite.play(&"idle")
	weapon_handler.unequip()
	health_changed.emit(health, max_health)
