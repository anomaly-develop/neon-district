class_name Bullet
extends Node2D

## Hitscan-per-frame projectile.
##
## WHY NOT AN Area2D
## -----------------
## A 1100 px/s bullet moves ~18 px per 60 Hz frame, which is wider than an
## enemy's 9 px hurtbox: an Area2D would tunnel through targets at close range.
## This moves by raycast instead, so a hit is impossible to skip and the impact
## point is exact.
##
## Collision masks encode the faction rule: a player bullet hits world + enemy,
## an enemy bullet hits world + player. Nobody can shoot themselves.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4

var direction := Vector2.RIGHT
var speed := 1000.0
var damage := 1
var team := 0
var max_distance := 500.0
var knockback := 100.0
var shooter_rid := RID()
## Carried through to the kill event so scoring can award a weapon-specific bonus.
var weapon_id: StringName = &""

var _travelled := 0.0


func _ready() -> void:
	z_index = 7
	add_to_group("bullet")
	var tracer := Line2D.new()
	tracer.points = PackedVector2Array([Vector2(-8, 0), Vector2(6, 0)])
	tracer.width = 2.5
	tracer.antialiased = false
	tracer.default_color = Color(1.0, 0.97, 0.72) if team == 0 else Color(1.0, 0.42, 0.58)
	add_child(tracer)
	rotation = direction.angle()


## Call before adding to the tree so `_ready` can pick the tracer colour.
func launch(
	origin: Vector2,
	dir: Vector2,
	p_speed: float,
	p_damage: int,
	p_team: int,
	p_range: float,
	p_knockback: float,
	p_shooter_rid := RID(),
	p_weapon_id := &""
) -> void:
	global_position = origin
	direction = dir.normalized()
	speed = p_speed
	damage = p_damage
	team = p_team
	max_distance = p_range
	knockback = p_knockback
	shooter_rid = p_shooter_rid
	weapon_id = p_weapon_id


func _physics_process(delta: float) -> void:
	if direction == Vector2.ZERO:
		queue_free()
		return
	var step := speed * delta
	var from := global_position
	var to := from + direction * step
	var query := PhysicsRayQueryParameters2D.create(from, to, _mask())
	# A fast projectile can already be overlapping its target when the step
	# starts; without this the ray reports nothing and the bullet passes through.
	query.hit_from_inside = true
	if shooter_rid.is_valid():
		query.exclude = [shooter_rid]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_resolve_hit(hit)
		return
	global_position = to
	_travelled += step
	if _travelled >= max_distance:
		queue_free()


func _mask() -> int:
	return LAYER_WORLD | (LAYER_ENEMY if team == 0 else LAYER_PLAYER)


func _resolve_hit(hit: Dictionary) -> void:
	var collider = hit.get("collider")
	if collider != null and collider.has_method("take_damage"):
		collider.take_damage(damage, global_position, knockback, weapon_id)
	var parent := get_parent()
	if parent != null:
		Effects.impact(parent, hit.get("position", global_position), direction.angle())
	queue_free()
