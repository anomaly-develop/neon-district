class_name Enemy
extends CharacterBody2D

## Data-driven enemy with a nine-state FSM.
##
## WHY ONE SCRIPT, NOT NINE STATE CLASSES
## --------------------------------------
## The archetypes differ only by numbers (EnemyData) and the states are short and
## tightly coupled - chasing needs the same perception and movement helpers that
## searching and attacking use. Splitting them into classes would spread one
## behaviour across nine files with no reuse, so the FSM is an enum plus one
## handler per state, and extensibility comes from EnemyData.
##
## NAVIGATION
## ----------
## Movement is always along NavGrid paths, never straight-line steering, so an
## enemy cannot walk into a wall even when it loses sight of the player.

signal died(enemy: Enemy)
signal state_changed(state: int)

enum State { IDLE, PATROL, SUSPICIOUS, ALERT, CHASE, ATTACK, RELOAD, SEARCH, DEAD }

const STATE_NAMES := [
	"IDLE", "PATROL", "SUSPICIOUS", "ALERT", "CHASE", "ATTACK", "RELOAD", "SEARCH", "DEAD",
]
const WAYPOINT_REACHED := 9.0
const REPATH_INTERVAL := 0.4
const PERCEPTION_INTERVAL := 0.1
const LAYER_WORLD := 1

## Local avoidance. Agents do not collide with each other (both mask only the
## world layer), so without a steering push they stack on the same cell. The push
## is added to velocity *before* move_and_slide, which still resolves against
## walls - separation can never push an enemy through geometry.
const SEPARATION_RADIUS := 26.0
const SEPARATION_WEIGHT := 115.0
const SEPARATION_INTERVAL := 0.12

@export var data: EnemyData
## Patrol waypoints as cells. Empty means the enemy holds position until it
## notices something.
@export var patrol_route: Array[Vector2i] = []

var state := State.IDLE
var health := 1
var facing := Vector2.DOWN
var last_known_player_position := Vector2.ZERO
var player_seen := false

var _player: Node2D
var _nav: NavGrid
var _handler: WeaponHandler
var _sprite: AnimatedSprite2D

var _path := PackedVector2Array()
var _path_index := 0
var _repath_left := 0.0
var _state_time := 0.0
var _perception_left := 0.0
var _patrol_index := 0
var _wait_left := 0.0
var _knockback := Vector2.ZERO
var _separation := Vector2.ZERO
var _separation_left := 0.0
var _action_left := 0.0
var _alert_voice: AudioStreamPlayer


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("damageable")
	if data == null:
		data = EnemyData.new()
	health = data.max_health

	_sprite = $Sprite
	_sprite.sprite_frames = load("res://resources/sprites/%s_frames.tres" % String(data.id))
	_sprite.scale = Vector2.ONE * data.sprite_scale

	_handler = $WeaponPivot/WeaponVisual/WeaponHandler
	_handler.setup(self, WeaponHandler.TEAM_ENEMY)
	_handler.equip(load("res://resources/weapons/%s.tres" % String(data.weapon_id)))

	_player = get_tree().get_first_node_in_group("player")
	_nav = get_tree().get_first_node_in_group("nav_grid") as NavGrid
	Events.noise_emitted.connect(_on_noise)
	_alert_voice = AudioStreamPlayer.new()
	_alert_voice.stream = load("res://assets/audio/sfx/alert.wav")
	_alert_voice.bus = "SFX"
	_alert_voice.volume_db = -10.0
	add_child(_alert_voice)
	last_known_player_position = global_position
	_change_state(State.PATROL if not patrol_route.is_empty() else State.IDLE)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	_handler.tick(delta)
	_knockback = _knockback.move_toward(Vector2.ZERO, 700.0 * delta)
	_tick_perception(delta)
	_state_time += delta

	match state:
		State.IDLE:
			_tick_idle(delta)
		State.PATROL:
			_tick_patrol(delta)
		State.SUSPICIOUS:
			_tick_suspicious(delta)
		State.ALERT:
			_tick_alert(delta)
		State.CHASE:
			_tick_chase(delta)
		State.ATTACK:
			_tick_attack(delta)
		State.RELOAD:
			_tick_reload(delta)
		State.SEARCH:
			_tick_search(delta)

	_tick_separation(delta)
	velocity += _separation
	move_and_slide()
	_animate()


func _tick_separation(delta: float) -> void:
	_separation_left -= delta
	if _separation_left > 0.0:
		return
	_separation_left = SEPARATION_INTERVAL
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("enemy"):
		if other == self:
			continue
		var offset: Vector2 = global_position - other.global_position
		var distance := offset.length()
		if distance <= 0.001:
			# Exactly co-located agents have no direction to push along. Without a
			# deterministic fallback they would stay stacked forever, which is the
			# case that matters when two spawns share a cell.
			var fallback_angle := float(get_instance_id() % 628) * 0.01
			push += Vector2.RIGHT.rotated(fallback_angle)
		elif distance < SEPARATION_RADIUS:
			push += offset.normalized() * (1.0 - distance / SEPARATION_RADIUS)
	_separation = push.limit_length(1.0) * SEPARATION_WEIGHT


# ---------------------------------------------------------------------------
# Perception
# ---------------------------------------------------------------------------

func _tick_perception(delta: float) -> void:
	_perception_left -= delta
	if _perception_left > 0.0:
		return
	_perception_left = PERCEPTION_INTERVAL
	player_seen = _can_see_player()
	if not player_seen:
		return
	last_known_player_position = _player.global_position
	if state in [State.IDLE, State.PATROL, State.SUSPICIOUS, State.SEARCH]:
		_change_state(State.ALERT)


func _can_see_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	if _player.has_method("is_alive") and not _player.is_alive():
		return false
	var to_player := _player.global_position - global_position
	if to_player.length() > data.vision_range:
		return false
	if absf(facing.angle_to(to_player)) > deg_to_rad(data.vision_angle_deg * 0.5):
		return false
	return _line_clear(global_position, _player.global_position)


## Walls and props occlude sight; actors do not. Mask 1 is the world layer.
func _line_clear(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, LAYER_WORLD)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _on_noise(origin: Vector2, loudness: float, source: Node) -> void:
	if state == State.DEAD or source == self:
		return
	var radius := minf(loudness, data.hearing_range)
	if global_position.distance_to(origin) > radius:
		return
	last_known_player_position = origin
	if state in [State.IDLE, State.PATROL]:
		_change_state(State.SUSPICIOUS)


# ---------------------------------------------------------------------------
# States
# ---------------------------------------------------------------------------

func _tick_idle(_delta: float) -> void:
	_stop()
	facing = Vector2.from_angle(sin(_state_time * 0.7) * 0.9 + PI * 0.5)
	if not patrol_route.is_empty() and _state_time > 1.0:
		_change_state(State.PATROL)


func _tick_patrol(delta: float) -> void:
	if patrol_route.is_empty():
		_change_state(State.IDLE)
		return
	if _wait_left > 0.0:
		_wait_left -= delta
		_stop()
		return
	var target := Iso.cell_to_local(patrol_route[_patrol_index])
	if global_position.distance_to(target) < WAYPOINT_REACHED:
		_patrol_index = (_patrol_index + 1) % patrol_route.size()
		_wait_left = data.patrol_wait
		_stop()
		return
	_move_toward_point(target, data.move_speed, delta)


func _tick_suspicious(delta: float) -> void:
	if global_position.distance_to(last_known_player_position) < WAYPOINT_REACHED + 8.0:
		_change_state(State.SEARCH)
		return
	_move_toward_point(last_known_player_position, data.move_speed * 1.15, delta)
	if _state_time > 6.0:
		_change_state(State.SEARCH)


func _tick_alert(_delta: float) -> void:
	_stop()
	_face(last_known_player_position)
	if _state_time >= data.reaction_time:
		_change_state(State.CHASE)


func _tick_chase(delta: float) -> void:
	var target := last_known_player_position
	if player_seen:
		target = _player.global_position
		last_known_player_position = target
		if global_position.distance_to(target) <= data.attack_range:
			_change_state(State.ATTACK)
			return
	_move_toward_point(target, data.chase_speed, delta)
	if not player_seen and global_position.distance_to(last_known_player_position) < WAYPOINT_REACHED + 8.0:
		_change_state(State.SEARCH)


func _tick_attack(delta: float) -> void:
	_stop()
	if not player_seen:
		_change_state(State.CHASE)
		return
	var to_player := _player.global_position - global_position
	var distance := to_player.length()
	facing = to_player.normalized()

	if _handler.has_weapon() and _handler.data.is_firearm() and _handler.ammo <= 0:
		_change_state(State.RELOAD)
		return
	if distance > data.attack_range * 1.25:
		_change_state(State.CHASE)
		return

	_handler.try_attack(facing)
	if _handler.has_weapon() and _handler.data.is_firearm():
		_play_action(&"shoot", 0.12)
	else:
		_play_action(&"melee", 0.14)
	if data.retreats and distance < data.preferred_distance * 0.75:
		_move_toward_point(global_position - facing * 60.0, data.move_speed, delta)


func _tick_reload(_delta: float) -> void:
	_stop()
	_face(last_known_player_position)
	if _handler.is_reloading:
		return
	if _handler.ammo < _handler.capacity() and _handler.start_reload():
		return
	_change_state(State.ATTACK if player_seen else State.CHASE)


func _tick_search(delta: float) -> void:
	if _state_time > data.search_time:
		_change_state(State.PATROL if not patrol_route.is_empty() else State.IDLE)
		return
	if global_position.distance_to(last_known_player_position) > WAYPOINT_REACHED + 8.0:
		_move_toward_point(last_known_player_position, data.move_speed, delta)
		return
	_stop()
	facing = Vector2.from_angle(_state_time * 2.4)


func _change_state(new_state: State) -> void:
	if state == new_state and _state_time > 0.0:
		return
	state = new_state
	_state_time = 0.0
	_path = PackedVector2Array()
	_path_index = 0
	_repath_left = 0.0
	if new_state == State.ALERT:
		_face(last_known_player_position)
		if _alert_voice != null:
			_alert_voice.play()
	state_changed.emit(state)


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func _move_toward_point(target: Vector2, speed: float, delta: float) -> void:
	_repath_left -= delta
	if _nav == null:
		_stop()
		return
	if _path.is_empty() or _repath_left <= 0.0:
		_repath_left = REPATH_INTERVAL
		_path = _nav.find_world_path(global_position, target)
		_path_index = 0
	if _path.is_empty():
		_stop()
		return
	while _path_index < _path.size() and global_position.distance_to(_path[_path_index]) < WAYPOINT_REACHED:
		_path_index += 1
	if _path_index >= _path.size():
		_stop()
		return
	var direction := (_path[_path_index] - global_position).normalized()
	velocity = direction * speed + _knockback
	facing = direction


func _stop() -> void:
	velocity = _knockback


func _face(target: Vector2) -> void:
	var to_target := target - global_position
	if to_target.length_squared() > 0.01:
		facing = to_target.normalized()


func _animate() -> void:
	# Aim is applied before the action early-return: an enemy must keep tracking
	# the player with its weapon while it is mid-shot or mid-swing.
	var pivot: Node2D = $WeaponPivot
	pivot.rotation = facing.angle()
	$WeaponPivot/WeaponVisual.scale.y = -1.0 if facing.x < 0.0 else 1.0
	if _action_left > 0.0:
		_action_left -= get_physics_process_delta_time()
		_sprite.flip_h = facing.x < 0.0
		return
	var moving := velocity.length() > 8.0
	var wanted := &"walk" if moving else &"idle"
	if _sprite.animation != wanted:
		_sprite.play(wanted)
	_sprite.flip_h = facing.x < 0.0


## One-shot action animation, guarded on the frame resource so a missing clip is
## silent rather than a runtime error.
func _play_action(anim: StringName, duration: float) -> void:
	if _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation(anim):
		return
	_action_left = duration
	_sprite.play(anim)
	_sprite.flip_h = facing.x < 0.0


# ---------------------------------------------------------------------------
# Damage and death
# ---------------------------------------------------------------------------

func take_damage(amount: int, source_position := Vector2.ZERO, force := 0.0, weapon_id := &"") -> bool:
	if state == State.DEAD or amount <= 0:
		return false
	health -= amount
	Events.enemy_damaged.emit(self, amount, weapon_id)
	_play_action(&"hurt", 0.16)
	if source_position != Vector2.ZERO:
		var away := (global_position - source_position).normalized()
		_knockback = away * (force / maxf(0.25, data.knockback_resistance))
	if health <= 0:
		_die(weapon_id)
		return true
	last_known_player_position = source_position
	if state in [State.IDLE, State.PATROL, State.SUSPICIOUS, State.SEARCH]:
		_change_state(State.ALERT)
	return true


func _die(weapon_id: StringName) -> void:
	health = 0
	_change_state(State.DEAD)
	collision_layer = 0
	collision_mask = 0
	_sprite.play(&"death")
	_sprite.flip_h = facing.x < 0.0
	_handler.drop_current(facing)
	remove_from_group("enemy")
	Events.enemy_died.emit(self, _player, weapon_id)
	died.emit(self)
	var timer := get_tree().create_timer(2.5)
	timer.timeout.connect(queue_free)


func is_alive() -> bool:
	return state != State.DEAD
