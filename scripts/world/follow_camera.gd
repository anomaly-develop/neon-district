extends Camera2D

## Smooth follow camera with world bounds and an optional mouse lead.
##
## Smoothing is left to Camera2D itself (position_smoothing_enabled) instead of
## lerping by hand: the engine smooths the drawn camera position, which avoids
## the stutter you get when you lerp the node and render at a different rate.

@export var target: Node2D
@export var smoothing := 8.0

const UNBOUNDED := 1000000

## Trauma-style shake: `add_shake` sets a strength that decays linearly over the
## duration. Shake is applied to `offset` so it never fights the follow position
## (and therefore never fights position_smoothing_enabled).
var _shake_strength := 0.0
var _shake_left := 0.0
var _shake_total := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	position_smoothing_enabled = smoothing > 0.0
	position_smoothing_speed = smoothing


func _process(delta: float) -> void:
	_follow()
	_update_shake(delta)


func _follow() -> void:
	if target == null or not is_instance_valid(target):
		return
	var goal := target.global_position
	var lead := clampf(Settings.camera_lead, 0.0, 0.5)
	if lead > 0.0:
		goal += (get_global_mouse_position() - goal) * lead
	global_position = goal


func _update_shake(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	var weight := clampf(_shake_left / maxf(_shake_total, 0.001), 0.0, 1.0)
	offset = Vector2(
		_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)
	) * _shake_strength * weight
	if _shake_left <= 0.0:
		offset = Vector2.ZERO
		_shake_strength = 0.0
		_shake_total = 0.0


## Call on a shot, a hit or an explosion. Bigger strength for bigger events.
func add_shake(strength: float, duration := 0.22) -> void:
	if strength <= 0.0 or not Settings.screen_shake:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_left = maxf(_shake_left, duration)
	_shake_total = maxf(_shake_total, duration)


func shake_strength() -> float:
	return _shake_strength


## A map smaller than the viewport cannot be bounded without pinning the camera
## to a corner, so limits are only enabled when the level actually scrolls.
func apply_world_bounds(bounds: Rect2) -> void:
	var visible_size := get_viewport().get_visible_rect().size / zoom
	var scrolls := bounds.size.x > visible_size.x and bounds.size.y > visible_size.y
	if not scrolls:
		limit_left = -UNBOUNDED
		limit_top = -UNBOUNDED
		limit_right = UNBOUNDED
		limit_bottom = UNBOUNDED
		return
	limit_left = int(bounds.position.x)
	limit_top = int(bounds.position.y)
	limit_right = int(bounds.end.x)
	limit_bottom = int(bounds.end.y)
