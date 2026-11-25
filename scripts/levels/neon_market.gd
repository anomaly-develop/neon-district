class_name NeonMarket
extends LevelBuilder

## Mission 1: NEON MARKET.
##
## Three connected areas - the street market, a shop floor and the back rooms -
## joined by two doors. LevelBuilder turns the ASCII map into tiles, props and
## spawn lists; this script turns those lists into live actors, which keeps the
## map data free of node paths and lets the same level be inspected in the editor.
##
## Mission flow: reach the exit marker (E). Dying fails the run. Both outcomes are
## broadcast on Events so the HUD and scoring can react without this script
## knowing they exist.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const PICKUP_SCENE := preload("res://scenes/weapons/weapon_pickup.tscn")
const DOOR_SCENE := preload("res://scenes/environment/door.tscn")

const ENEMY_DATA := "res://resources/enemies/%s.tres"
const WEAPON_DATA := "res://resources/weapons/%s.tres"

const DOOR_REACH := 48.0
const EXIT_REACH := 22.0

var player: Player
var nav: NavGrid
var doors: Array[Door] = []

var _finished := false
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer

@onready var camera: Camera2D = $Camera
@onready var score_system: ScoreSystem = $ScoreSystem
@onready var hud: Hud = $HUD


func _ready() -> void:
	super._ready()
	_build_actors()
	_start_audio()
	score_system.start()
	hud.bind(score_system, player)
	hud.set_objective("REACH THE EXIT")
	Events.player_died.connect(_on_player_died)
	Events.player_damaged.connect(_on_player_damaged)
	Events.weapon_fired.connect(_on_weapon_fired)
	Events.enemy_died.connect(_on_enemy_died)
	Events.mission_started.emit()


## Music sits well under gunfire: -10 dB against 0 dB SFX, and ambience is a bed
## at -15 dB. Bus volumes come from the settings menu on top of these.
func _start_audio() -> void:
	_music = AudioTools.make_looping_player(
		self, "res://assets/audio/music/music_combat.wav", "Music", -10.0
	)
	_ambience = AudioTools.make_looping_player(
		self, "res://assets/audio/music/ambience_rain.wav", "Ambience", -15.0
	)


func _fade_out_audio() -> void:
	for channel in [_music, _ambience]:
		if channel == null:
			continue
		var tween := create_tween()
		tween.tween_property(channel, "volume_db", -45.0, 0.7)
		tween.tween_callback(channel.stop)


func _on_player_damaged(_amount: int, _remaining: int) -> void:
	if camera != null:
		camera.call("add_shake", 3.2, 0.25)
	if hud != null:
		hud.flash_damage()


## Recoil kick: the shot's own recoil value plus a base impulse, so a shotgun
## thumps harder than a pistol without a per-weapon table here.
func _on_weapon_fired(shooter, _origin: Vector2, _loudness: float) -> void:
	if shooter != player or camera == null or player == null:
		return
	var recoil := 0.0
	if player.weapon_handler != null and player.weapon_handler.data != null:
		recoil = player.weapon_handler.data.recoil
	camera.call("add_shake", 1.2 + recoil, 0.1)


func _on_enemy_died(enemy, _killer, _weapon_id) -> void:
	if camera != null:
		camera.call("add_shake", 3.0, 0.2)
	if Settings.visual_effects and enemy != null and is_instance_valid(enemy):
		Effects.blood(props_root, enemy.global_position)


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		Events.retry_requested.emit()
		return
	if _finished or player == null or not is_instance_valid(player):
		return
	if Input.is_action_just_pressed("interact"):
		_try_open_nearest_door()
	if has_exit and player.global_position.distance_to(exit_position) < EXIT_REACH:
		_finish(true)


func _build_actors() -> void:
	nav = build_navigation()
	_spawn_player()
	_spawn_enemies()
	_spawn_weapons()
	_spawn_doors()
	_wire_camera()
	_apply_visual_settings()


func _apply_visual_settings() -> void:
	var rain := get_node_or_null("Camera/Rain")
	if rain != null:
		rain.visible = Settings.visual_effects


func _spawn_player() -> void:
	var spawn := player_spawn_position
	if spawn == Vector2.ZERO:
		spawn = cell_center(Vector2i(1, 1))
	player = PLAYER_SCENE.instantiate()
	actors_root.add_child(player)
	player.global_position = spawn


func _spawn_enemies() -> void:
	for entry in enemy_spawns:
		var cell: Vector2i = entry["cell"]
		var enemy = ENEMY_SCENE.instantiate()
		enemy.data = load(ENEMY_DATA % String(entry["archetype"]))
		enemy.patrol_route = _patrol_route_for(cell)
		actors_root.add_child(enemy)
		enemy.global_position = cell_center(cell)


## A short deterministic patrol: the spawn cell plus the walkable neighbours two
## cells away. Authoring a route per enemy in ASCII would bloat the map.
func _patrol_route_for(cell: Vector2i) -> Array[Vector2i]:
	var route: Array[Vector2i] = [cell]
	for offset in [Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2)]:
		var candidate: Vector2i = cell + offset
		if is_walkable(candidate) and not route.has(candidate):
			route.append(candidate)
		if route.size() >= 3:
			break
	return route


func _spawn_weapons() -> void:
	for entry in weapon_spawns:
		var weapon = load(WEAPON_DATA % String(entry["weapon"]))
		if weapon == null:
			continue
		var pickup = PICKUP_SCENE.instantiate()
		props_root.add_child(pickup)
		pickup.setup(weapon, weapon.ammo_capacity)
		pickup.global_position = cell_center(entry["cell"])


func _spawn_doors() -> void:
	for cell in door_cells:
		var door = DOOR_SCENE.instantiate()
		props_root.add_child(door)
		door.setup(cell)
		door.global_position = cell_center(cell)
		doors.append(door)


func _wire_camera() -> void:
	if camera == null or player == null:
		return
	camera.set("target", player)
	camera.call("apply_world_bounds", world_bounds())


func _try_open_nearest_door() -> bool:
	var nearest: Door = null
	var nearest_distance := DOOR_REACH
	for door in doors:
		if door.is_open:
			continue
		var distance := player.global_position.distance_to(door.global_position)
		if distance < nearest_distance:
			nearest = door
			nearest_distance = distance
	if nearest == null:
		return false
	nearest.open_door()
	if not walkable_cells.has(nearest.cell):
		walkable_cells.append(nearest.cell)
	if nav != null:
		nav.build(walkable_cells)
	return true


func _finish(success: bool) -> void:
	if _finished:
		return
	_finished = true
	if player != null and is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process(false)
	_freeze_actors()
	_fade_out_audio()
	score_system.finish(success, "exit" if success else "died")
	if success:
		Events.mission_completed.emit({"level": "neon_market"})
	else:
		Events.mission_failed.emit("You died")


func _on_player_died() -> void:
	AudioTools.play_one_shot(self, "res://assets/audio/sfx/enemy_die.wav", -3.0, "SFX", 0.7)
	_finish(false)


## Stops the world behind the results panel without pausing the tree, so the HUD
## buttons keep working while enemies, bullets and their audio settle.
func _freeze_actors() -> void:
	if actors_root == null:
		return
	for child in actors_root.get_children():
		if child == player:
			continue
		child.set_physics_process(false)
		child.set_process(false)
	for bullet in get_tree().get_nodes_in_group("bullet"):
		bullet.queue_free()


func enemy_count() -> int:
	var total := 0
	if actors_root == null:
		return total
	for child in actors_root.get_children():
		if child.is_in_group("enemy"):
			total += 1
	return total


func is_finished() -> bool:
	return _finished
