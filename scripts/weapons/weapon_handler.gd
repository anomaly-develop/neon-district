class_name WeaponHandler
extends Node2D

## The combat component shared by the player and every enemy.
##
## WHY A COMPONENT
## ---------------
## Player and AI must use *the same* combat rules or the game stops being fair.
## This node owns one weapon slot: cooldown, ammo, reload, swing, bullets,
## throwing, dropping. The owner only decides *when* to call `try_attack` and in
## which direction - input for the player, AI decisions for enemies.
##
## The node is expected to be a child of the aiming pivot, so its rotation and
## its sprite already follow the aim direction.

signal weapon_changed(data: WeaponData, ammo: int)
signal ammo_changed(ammo: int, capacity: int)
signal fired(data: WeaponData)
signal reload_started(duration: float)
signal reload_finished
signal dry_fire

const BULLET_SCENE := preload("res://scenes/projectiles/bullet.tscn")
const PICKUP_SCENE := preload("res://scenes/weapons/weapon_pickup.tscn")
const FISTS := preload("res://resources/weapons/fists.tres")
const RELOAD_SOUND := preload("res://assets/audio/sfx/reload.wav")
const DRY_SOUND := preload("res://assets/audio/sfx/dry.wav")

const TEAM_PLAYER := 0
const TEAM_ENEMY := 1
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4

## Overlapping shots need overlapping voices; one player would cut itself off.
const AUDIO_VOICES := 3
const GUNSHOT_NOISE := 800.0
const MELEE_NOISE := 200.0

var team := TEAM_PLAYER
var holder: Node2D
var data: WeaponData
var ammo := 0
var is_reloading := false

var _cooldown := 0.0
var _reload_left := 0.0
var _sprite: Sprite2D
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0
var _holstered: WeaponData
var _holstered_ammo := 0


func setup(p_holder: Node2D, p_team := TEAM_PLAYER) -> void:
	holder = p_holder
	team = p_team
	_ensure_nodes()


# ---------------------------------------------------------------------------
# Inventory
# ---------------------------------------------------------------------------

## Returns the previously equipped weapon so the caller can drop it.
func equip(new_data: WeaponData, starting_ammo := -1) -> WeaponData:
	_ensure_nodes()
	var previous := data
	data = new_data
	if data != null:
		ammo = data.ammo_capacity if starting_ammo < 0 else clampi(starting_ammo, 0, data.ammo_capacity)
		_refresh_visual()
	else:
		ammo = 0
		_sprite.visible = false
	is_reloading = false
	_reload_left = 0.0
	_cooldown = 0.0
	weapon_changed.emit(data, ammo)
	ammo_changed.emit(ammo, capacity())
	return previous


func unequip() -> WeaponData:
	var previous := data
	data = null
	ammo = 0
	is_reloading = false
	_reload_left = 0.0
	if _sprite != null:
		_sprite.visible = false
	weapon_changed.emit(null, 0)
	ammo_changed.emit(0, 0)
	return previous


func has_weapon() -> bool:
	return data != null


func capacity() -> int:
	return data.ammo_capacity if data != null else 0


func ammo_text() -> String:
	if data == null:
		return "FISTS"
	if not data.is_firearm():
		return data.label()
	return "%s %d/%d" % [data.label(), ammo, data.ammo_capacity]


## Q / mouse wheel: swap between the carried weapon and bare fists.
func toggle_holster() -> void:
	if data != null:
		_holstered = data
		_holstered_ammo = ammo
		unequip()
		return
	if _holstered != null:
		var restored := _holstered
		var restored_ammo := _holstered_ammo
		_holstered = null
		_holstered_ammo = 0
		equip(restored, restored_ammo)


# ---------------------------------------------------------------------------
# Tick
# ---------------------------------------------------------------------------

func tick(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if not is_reloading:
		return
	_reload_left -= delta
	if _reload_left <= 0.0:
		_finish_reload()


# ---------------------------------------------------------------------------
# Attacking
# ---------------------------------------------------------------------------

func can_attack() -> bool:
	return data != null and _cooldown <= 0.0 and not is_reloading


## Main entry point. `direction` is a normalised world-space aim vector.
func try_attack(direction: Vector2) -> bool:
	if holder == null or data == null:
		return false
	if _cooldown > 0.0 or is_reloading:
		return false

	if not data.is_firearm():
		_cooldown = data.cooldown()
		_play_path(data.sound_path)
		_sweep(data, direction)
		_after_attack(data, false)
		return true

	if ammo <= 0:
		_play_stream(DRY_SOUND)
		dry_fire.emit()
		return false

	ammo -= 1
	_cooldown = data.cooldown()
	_play_path(data.sound_path)
	_fire(data, direction)
	ammo_changed.emit(ammo, data.ammo_capacity)
	_after_attack(data, true)
	return true


## Space: a quick unarmed jab, usable while carrying a gun.
func punch(direction: Vector2) -> bool:
	if holder == null or _cooldown > 0.0 or is_reloading:
		return false
	_cooldown = FISTS.cooldown()
	_play_path(FISTS.sound_path)
	_sweep(FISTS, direction)
	fired.emit(FISTS)
	Events.weapon_fired.emit(holder, global_position, MELEE_NOISE)
	return true


func start_reload() -> bool:
	if data == null or not data.needs_reload():
		return false
	if is_reloading or ammo >= data.ammo_capacity:
		return false
	is_reloading = true
	_reload_left = data.reload_time
	_play_stream(RELOAD_SOUND)
	reload_started.emit(data.reload_time)
	return true


func _finish_reload() -> void:
	is_reloading = false
	_reload_left = 0.0
	if data != null:
		ammo = data.ammo_capacity
		ammo_changed.emit(ammo, data.ammo_capacity)
	reload_finished.emit()


func _after_attack(weapon: WeaponData, is_gun: bool) -> void:
	fired.emit(weapon)
	Events.weapon_fired.emit(
		holder, global_position, GUNSHOT_NOISE if is_gun else MELEE_NOISE
	)


# ---------------------------------------------------------------------------
# Dropping and throwing
# ---------------------------------------------------------------------------

## G: put the weapon down where the holder stands.
func drop_current(direction: Vector2) -> bool:
	if data == null:
		return false
	var dropped := data
	var dropped_ammo := ammo
	var drop_at := global_position + direction.normalized() * 14.0
	unequip()
	spawn_dropped(dropped, dropped_ammo, drop_at, holder)
	return true


## Right mouse: throw the weapon; it damages the first thing it hits.
func throw_current(direction: Vector2) -> bool:
	if data == null:
		return false
	var thrown_weapon := data
	var thrown_ammo := ammo
	var launch_from := global_position + direction.normalized() * 16.0
	unequip()
	var pickup := _instantiate_pickup()
	if pickup == null:
		return false
	pickup.setup(thrown_weapon, thrown_ammo)
	pickup.global_position = launch_from
	pickup.launch_throw(direction, holder)
	return true


func spawn_dropped(weapon: WeaponData, dropped_ammo: int, at: Vector2, ignore_body: Node) -> void:
	if weapon == null:
		return
	var pickup := _instantiate_pickup()
	if pickup == null:
		return
	pickup.setup(weapon, dropped_ammo)
	pickup.global_position = at
	pickup.ignored_body = ignore_body


func _instantiate_pickup() -> Node:
	var parent := _effect_parent()
	if parent == null:
		return null
	var pickup := PICKUP_SCENE.instantiate()
	parent.add_child(pickup)
	return pickup


# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _sweep(weapon: WeaponData, direction: Vector2) -> void:
	var world := holder.get_world_2d()
	if world == null:
		return
	var shape := CircleShape2D.new()
	shape.radius = maxf(6.0, weapon.reach * weapon.sweep_scale)
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, holder.global_position + direction * shape.radius)
	params.collision_mask = _target_mask()
	var holder_rid := _holder_rid()
	if holder_rid.is_valid():
		params.exclude = [holder_rid]
	for hit in world.direct_space_state.intersect_shape(params, 8):
		var collider = hit.get("collider")
		if collider == null or not collider.has_method("take_damage"):
			continue
		# A swing must not connect through a wall corner.
		if not _line_clear(holder.global_position, collider.global_position):
			continue
		collider.take_damage(weapon.damage, holder.global_position, weapon.knockback, weapon.id)


func _line_clear(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, LAYER_WORLD)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _fire(weapon: WeaponData, direction: Vector2) -> void:
	var base_angle := direction.angle()
	var spread := deg_to_rad(weapon.spread_degrees)
	for _i in maxi(1, weapon.pellets):
		var offset := randf_range(-spread, spread) if spread > 0.0 else 0.0
		_spawn_bullet(weapon, Vector2.from_angle(base_angle + offset))
	var parent := _effect_parent()
	if parent != null:
		Effects.muzzle_flash(
			parent, global_position + direction * weapon.muzzle_offset, base_angle
		)


func _spawn_bullet(weapon: WeaponData, direction: Vector2) -> void:
	var parent := _effect_parent()
	if parent == null:
		return
	var bullet := BULLET_SCENE.instantiate()
	bullet.launch(
		global_position + direction * weapon.muzzle_offset,
		direction,
		weapon.bullet_speed,
		weapon.damage,
		team,
		weapon.reach,
		weapon.knockback,
		_holder_rid(),
		weapon.id
	)
	parent.add_child(bullet)


func _target_mask() -> int:
	return LAYER_ENEMY if team == TEAM_PLAYER else LAYER_PLAYER


func _holder_rid() -> RID:
	if holder is CollisionObject2D:
		return (holder as CollisionObject2D).get_rid()
	return RID()


func _effect_parent() -> Node:
	if holder != null and holder.get_parent() != null:
		return holder.get_parent()
	return get_parent()


func _refresh_visual() -> void:
	_ensure_nodes()
	if data == null or data.sprite_path == "":
		_sprite.visible = false
		return
	var texture := load(data.sprite_path) as Texture2D
	if texture == null:
		_sprite.visible = false
		return
	_sprite.texture = texture
	_sprite.offset = Vector2(-texture.get_width() * 0.5, 0.0)
	_sprite.visible = true


func _ensure_nodes() -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.visible = false
		add_child(_sprite)
	if _voices.is_empty():
		for _i in AUDIO_VOICES:
			var voice := AudioStreamPlayer.new()
			voice.bus = "SFX"
			add_child(voice)
			_voices.append(voice)


func _play_path(path: String) -> void:
	if path == "":
		return
	_play_stream(load(path) as AudioStream)


func _play_stream(stream: AudioStream) -> void:
	if stream == null or _voices.is_empty():
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stream = stream
	voice.play()
