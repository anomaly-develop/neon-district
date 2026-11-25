class_name Effects
extends RefCounted

## Fire-and-forget visual effects.
##
## WHY STATIC HELPERS
## ------------------
## Muzzle flashes and impacts are spawned dozens of times per second and must
## outlive the object that caused them (a bullet frees itself immediately after
## an impact). Static functions that parent the effect to the *level* avoid
## both a singleton holding state and effects dying with their owner.

const FLASH_TEXTURE := preload("res://assets/effects/muzzle_flash.png")
const SPARK_TEXTURE := preload("res://assets/effects/impact_spark.png")
const IMPACT_SOUND := preload("res://assets/audio/sfx/impact.wav")


static func muzzle_flash(parent: Node, at: Vector2, angle: float) -> void:
	if parent == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = FLASH_TEXTURE
	sprite.z_index = 8
	parent.add_child(sprite)
	sprite.global_position = at
	sprite.global_rotation = angle
	_fade(sprite, 0.07, 1.0, 1.6)


static func spark(parent: Node, at: Vector2, angle: float) -> void:
	if parent == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = SPARK_TEXTURE
	sprite.z_index = 8
	parent.add_child(sprite)
	sprite.global_position = at
	sprite.global_rotation = angle
	_fade(sprite, 0.12, 1.0, 0.4)


## Bullet impact: spark plus a positional tick, so fights sound like they are
## happening where they are drawn.
static func impact(parent: Node, at: Vector2, angle: float) -> void:
	spark(parent, at, angle)
	if parent == null or not parent.is_inside_tree():
		return
	var audio := AudioStreamPlayer2D.new()
	audio.stream = IMPACT_SOUND
	audio.bus = "SFX"
	audio.max_distance = 700.0
	parent.add_child(audio)
	audio.global_position = at
	audio.finished.connect(audio.queue_free)
	audio.play()


## Small red burst where an enemy dies. Reuses the spark texture tinted red so
## blood needs no extra art and stays pixel-crisp.
static func blood(parent: Node, at: Vector2) -> void:
	if parent == null:
		return
	for _i in 6:
		var sprite := Sprite2D.new()
		sprite.texture = SPARK_TEXTURE
		sprite.modulate = Color(0.92, 0.12, 0.24, 0.95)
		sprite.z_index = 7
		parent.add_child(sprite)
		sprite.global_position = at
		var target := at + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(10.0, 30.0)
		var tween := sprite.create_tween()
		tween.tween_property(sprite, "global_position", target, 0.38)
		tween.parallel().tween_property(sprite, "modulate:a", 0.0, 0.38)
		tween.tween_callback(sprite.queue_free)


static func _fade(sprite: Sprite2D, lifetime: float, from_scale: float, to_scale: float) -> void:
	if not sprite.is_inside_tree():
		return
	sprite.scale = Vector2.ONE * from_scale
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "scale", Vector2.ONE * to_scale, lifetime)
	tween.parallel().tween_property(sprite, "modulate:a", 0.0, lifetime)
	tween.tween_callback(sprite.queue_free)
