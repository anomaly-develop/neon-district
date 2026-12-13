extends Node

## Headless acceptance test for the isometric foundation.
##
## Everything asserted here is a Phase 1 requirement: input actions exist, the
## project boots, the ASCII level becomes tiles and props, the isometric maths
## matches the engine's own projection, walls actually block movement, and open
## ground does not.
##
## Run:  godot --headless --path . res://tools/smoke_test.tscn
## Exit code 0 = all checks passed.

const REQUIRED_ACTIONS := [
	"move_up", "move_down", "move_left", "move_right",
	"fire", "alt_fire", "interact", "melee", "reload",
	"switch_weapon", "weapon_next", "weapon_prev",
	"drop_weapon", "pause", "restart", "toggle_debug",
]

## AimSource.MANUAL. Spelled as a number so the test does not depend on the
## Player global class being registered in the class cache.
const AIM_MANUAL := 1

## The AI tests build their own little arena far away from the Phase 1 level,
## which is still in the tree and would occlude sight and push actors around.
const AI_ORIGIN := Vector2i(100, 100)

const WEAPON_IDS := [
	"knife", "katana", "bat", "pipe", "axe",
	"pistol", "revolver", "shotgun", "smg", "rifle",
]


## Minimal damageable actor on the enemy physics layer. Using a real body means
## the melee sweep and the bullet raycast go through the same collision path the
## game uses, not a mocked one.
class DummyTarget:
	extends CharacterBody2D

	var damage_taken := 0
	var last_force := 0.0
	var hit_count := 0

	func take_damage(amount: int, _source := Vector2.ZERO, force := 0.0, _weapon_id := &"") -> bool:
		damage_taken += amount
		last_force = force
		hit_count += 1
		return true

## Cells used by the collision probe. Explicit cells keep the test deterministic
## and provably clear of props, which also have collision.
const PUSH_START_CELL := Vector2i(10, 1)
const PUSH_WALL_CELL := Vector2i(10, 0)
const WALK_START_CELL := Vector2i(10, 16)

const WALK_FRAMES := 30
const WALK_SPEED := 200.0
const PUSH_FRAMES := 120
const PUSH_SPEED := 320.0

var _failures: Array[String] = []
var _checks := 0
## Set only when a section reaches its end. A script error aborts a function
## silently, which would otherwise let the suite report PASS with checks skipped.
var _mission_checks_completed := false


func _ready() -> void:
	await get_tree().process_frame
	print("=== NEON DISTRICT / Phase 1 smoke test ===")
	_check_input_map()
	_check_audio_buses()
	_check_event_bus()
	_check_iso_math_against_engine()
	await _check_level_boot()
	await _check_player()
	await _check_combat()
	await _check_enemies()
	await _check_mission()
	await _check_ui()
	_expect(_mission_checks_completed, "mission checks ran to completion")
	_report()


func _check_input_map() -> void:
	print("[input]")
	for action in REQUIRED_ACTIONS:
		var exists := InputMap.has_action(action)
		var event_count := InputMap.action_get_events(action).size() if exists else 0
		_expect(exists and event_count > 0, "action '%s' has %d event(s)" % [action, event_count])


## The bus layout lives in a resource file referenced from project.godot, so this
## only passes if that file was written correctly and loaded at boot.
func _check_audio_buses() -> void:
	print("[audio]")
	var names: Array[String] = []
	for index in AudioServer.bus_count:
		names.append(AudioServer.get_bus_name(index))
	_expect(AudioServer.bus_count >= 4, "audio bus layout loaded (%d buses: %s)" % [AudioServer.bus_count, ", ".join(names)])
	for required in ["Master", "Music", "SFX", "Ambience"]:
		_expect(AudioServer.get_bus_index(required) >= 0, "bus '%s' exists" % required)


func _check_iso_math_against_engine() -> void:
	print("[iso maths]")
	var layer := TileMapLayer.new()
	var tileset := TileSet.new()
	tileset.tile_size = Iso.TILE_SIZE
	tileset.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tileset.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	layer.tile_set = tileset
	add_child(layer)

	var worst_error := 0.0
	for cell in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(5, 9), Vector2i(-3, 7), Vector2i(21, 17)]:
		worst_error = maxf(worst_error, (Iso.cell_to_local(cell) - layer.map_to_local(cell)).length())
	_expect(worst_error < 0.01, "cell_to_local matches TileMapLayer.map_to_local (max error %.4f px)" % worst_error)

	var round_trip_ok := true
	for cell in [Vector2i(0, 0), Vector2i(4, 2), Vector2i(9, 13), Vector2i(-2, 6)]:
		var back := Iso.local_to_cell(Iso.cell_to_local(cell))
		if back != cell:
			round_trip_ok = false
			printerr("  round trip failed for %s -> %s" % [cell, back])
	_expect(round_trip_ok, "local_to_cell(cell_to_local(cell)) round-trips exactly")
	layer.queue_free()


func _check_level_boot() -> void:
	print("[level]")
	var main_scene: PackedScene = load("res://scenes/main/main.tscn")
	_expect(main_scene != null, "main scene loads (res://scenes/main/main.tscn)")

	var arena_scene: PackedScene = load("res://scenes/levels/iso_test_arena.tscn")
	_expect(arena_scene != null, "arena scene loads")
	if arena_scene == null:
		return

	# Untyped on purpose: the test pokes at the arena script's exports.
	var arena = arena_scene.instantiate()
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var floor_layer: TileMapLayer = arena.get("floor_layer")
	var wall_layer: TileMapLayer = arena.get("wall_layer")
	var spawn_actor: Node2D = arena.get("spawn_actor")
	var props_root: Node2D = arena.get("props_root")

	_expect(floor_layer != null, "floor_layer export resolved from the scene")
	_expect(wall_layer != null, "wall_layer export resolved from the scene")
	_expect(props_root != null, "props_root export resolved from the scene")
	_expect(spawn_actor != null, "spawn_actor export resolved from the scene")
	if floor_layer == null or wall_layer == null or props_root == null or spawn_actor == null:
		return

	_expect(floor_layer.tile_set != null and floor_layer.tile_set.tile_size == Iso.TILE_SIZE,
		"floor layer uses the isometric TileSet at %s" % str(floor_layer.tile_set.tile_size))

	var floor_count := floor_layer.get_used_cells().size()
	var wall_count := wall_layer.get_used_cells().size()
	_expect(floor_count > 250, "floor tiles placed (%d cells)" % floor_count)
	_expect(wall_count > 60, "wall tiles placed (%d cells)" % wall_count)

	var expected_spawn: Vector2 = arena.cell_center(Vector2i(8, 10))
	_expect(spawn_actor.global_position.is_equal_approx(expected_spawn),
		"actor was moved onto the 'P' spawn (%s)" % spawn_actor.global_position)

	var expected_props := 6
	_expect(props_root.get_child_count() == expected_props,
		"props spawned (%d of %d)" % [props_root.get_child_count(), expected_props])

	var world_node := arena.get_node_or_null("World") as Node2D
	_expect(world_node != null and world_node.y_sort_enabled, "World node has y_sort_enabled for depth sorting")
	_expect(wall_layer.y_sort_enabled, "wall layer has y_sort_enabled")

	var rows: PackedStringArray = arena.get("ascii_rows")
	var widths := {}
	for row in rows:
		widths[row.length()] = true
	_expect(widths.size() == 1, "every ASCII row has the same width (%s)" % str(widths.keys()))

	await _check_wall_collision(arena, floor_layer, wall_layer)
	await _check_prop_collision(props_root)
	await _check_open_ground_movement(arena)


func _check_wall_collision(arena, floor_layer: TileMapLayer, wall_layer: TileMapLayer) -> void:
	print("[collision]")
	_expect(wall_layer.get_cell_source_id(PUSH_WALL_CELL) >= 0, "wall exists at %s" % PUSH_WALL_CELL)
	_expect(floor_layer.get_cell_source_id(PUSH_START_CELL) >= 0, "walkable floor exists at %s" % PUSH_START_CELL)

	var from: Vector2 = arena.cell_center(PUSH_START_CELL)
	var to: Vector2 = arena.cell_center(PUSH_WALL_CELL)
	var direction := (to - from).normalized()

	# Validate the checker itself before trusting it with the invariant below.
	_expect(_is_inside_wall(to, wall_layer), "overlap check: a wall cell centre counts as inside")
	_expect(not _is_inside_wall(from, wall_layer), "overlap check: a walkable cell centre counts as outside")

	await get_tree().physics_frame
	var hit := _ray(from, to)
	_expect(not hit.is_empty(), "ray from the walkable cell hits wall collision")

	var body := _make_probe(from)
	await get_tree().physics_frame
	var entered_wall := false
	for i in PUSH_FRAMES:
		body.velocity = direction * PUSH_SPEED
		body.move_and_slide()
		if _is_inside_wall(body.global_position, wall_layer):
			entered_wall = true
			break
		await get_tree().physics_frame
	var travelled := (body.global_position - from).dot(direction)
	_expect(travelled > 1.0, "body actually moved toward the wall (%.1f px)" % travelled)
	# Sliding along a diamond face is expected isometric behaviour; what must never
	# happen is the body ending up inside a wall cell.
	_expect(not entered_wall, "body is never inside a wall cell while pushing into one")
	body.queue_free()


## Exact diamond membership test. TileMapLayer.local_to_map() rounds with floor(),
## which can report a neighbouring cell for points near a diamond edge, so the
## engine's inverse is not precise enough to prove "did not enter the wall".
func _is_inside_wall(point: Vector2, wall_layer: TileMapLayer) -> bool:
	var centre_cell := Iso.world_to_cell(point, wall_layer)
	for offset_y in range(-1, 2):
		for offset_x in range(-1, 2):
			var cell := centre_cell + Vector2i(offset_x, offset_y)
			if wall_layer.get_cell_source_id(cell) < 0:
				continue
			var cell_centre := Iso.cell_to_world(cell, wall_layer)
			var normalised := absf(point.x - cell_centre.x) / Iso.TILE_HALF.x \
				+ absf(point.y - cell_centre.y) / Iso.TILE_HALF.y
			if normalised < 1.0:
				return true
	return false


func _check_prop_collision(props_root: Node2D) -> void:
	var crate := props_root.get_node_or_null("crate_8_3") as Node2D
	_expect(crate != null, "crate prop exists at cell (8, 3)")
	if crate == null:
		return
	var hit := _ray(crate.global_position + Vector2(0.0, -26.0), crate.global_position)
	_expect(not hit.is_empty() and hit.get("collider") == crate, "crate prop is solid")


func _check_open_ground_movement(arena) -> void:
	print("[movement]")
	var start: Vector2 = arena.cell_center(WALK_START_CELL)
	var body := _make_probe(start)
	await get_tree().physics_frame
	for i in WALK_FRAMES:
		body.velocity = Vector2(WALK_SPEED, 0.0)
		body.move_and_slide()
		await get_tree().physics_frame
	var advanced := body.global_position.x - start.x
	_expect(advanced > 60.0, "character moves freely on open ground (%.1f px)" % advanced)
	body.queue_free()


func _make_probe(at: Vector2) -> CharacterBody2D:
	var body := CharacterBody2D.new()
	var collision := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 6.0
	collision.shape = circle
	body.add_child(collision)
	body.global_position = at
	add_child(body)
	return body


func _ray(from: Vector2, to: Vector2) -> Dictionary:
	var world := get_viewport().find_world_2d()
	if world == null:
		return {}
	var query := PhysicsRayQueryParameters2D.create(from, to, 0xFFFFFFFF)
	return world.direct_space_state.intersect_ray(query)


func _check_event_bus() -> void:
	print("[events]")
	var bus := get_node_or_null("/root/Events")
	_expect(bus != null, "Events autoload is registered at /root/Events")
	if bus == null:
		return
	for signal_name in ["noise_emitted", "weapon_fired", "enemy_died", "player_died", "mission_completed", "score_changed"]:
		_expect(bus.has_signal(signal_name), "Events.%s exists" % signal_name)


## Phase 2: the player must move in screen space, normalise diagonals, aim with
## the mouse-fed target, and die exactly once.
func _check_player() -> void:
	print("[player]")
	var scene: PackedScene = load("res://scenes/player/player.tscn")
	_expect(scene != null, "player scene loads (res://scenes/player/player.tscn)")
	if scene == null:
		return

	# Placed far from the arena so no level geometry interferes with the probes.
	var player = scene.instantiate()
	player.global_position = Vector2(5000, 5000)
	player.aim_source = AIM_MANUAL
	add_child(player)
	await get_tree().physics_frame
	await get_tree().process_frame

	_expect(player is CharacterBody2D, "player is a CharacterBody2D")
	_expect(
		player.collision_layer == 2 and player.collision_mask == 1,
		"player on layer 'player' (2), masks 'world' (1)"
	)
	_expect(player.health == player.max_health, "player starts at %d/%d health" % [player.health, player.max_health])

	var sprite: AnimatedSprite2D = player.get_node("Sprite")
	var frames: SpriteFrames = sprite.sprite_frames
	for anim in ["idle", "walk", "death", "shoot", "melee", "hurt", "reload"]:
		var has_frames := frames != null and frames.has_animation(anim) and frames.get_frame_count(anim) > 0
		_expect(has_frames, "animation '%s' has frames" % anim)
	_expect(frames != null and not frames.get_animation_loop(&"death"), "death animation does not loop")
	_expect(frames != null and not frames.get_animation_loop(&"shoot"), "shoot animation is a one-shot")
	_expect(frames != null and frames.get_frame_count(&"walk") == 4, "walk cycle has 4 frames (%d)" % frames.get_frame_count(&"walk"))

	var start: Vector2 = player.global_position
	Input.action_press("move_right")
	for _i in 12:
		await get_tree().physics_frame
	Input.action_release("move_right")
	var moved: Vector2 = player.global_position - start
	_expect(moved.x > 10.0, "move_right walks +X in screen space (%.1f px)" % moved.x)
	_expect(absf(moved.y) < 1.0, "pure right input does not drift on Y (%.2f px)" % moved.y)

	Input.action_press("move_right")
	Input.action_press("move_down")
	await get_tree().physics_frame
	var early_speed: float = player.velocity.length()
	for _i in 11:
		await get_tree().physics_frame
	var diagonal_speed: float = player.velocity.length()
	Input.action_release("move_right")
	Input.action_release("move_down")
	_expect(early_speed < player.move_speed - 1.0, "movement ramps up instead of snapping (%.1f after one frame)" % early_speed)
	_expect(
		absf(diagonal_speed - player.move_speed) < 1.5,
		"diagonal speed reaches move_speed (%.1f vs %.1f px/s)" % [diagonal_speed, player.move_speed]
	)
	_expect(diagonal_speed <= player.move_speed + 0.5, "diagonal movement is not faster than cardinal")

	var pivot: Node2D = player.get_node("WeaponPivot")
	# `process_frame` resumes before the node's own _process for that frame, so the
	# rotation step is called directly here: the test asserts the maths, not the
	# engine's callback order.
	player.set_aim_target(player.global_position + Vector2.UP * 200.0)
	player.call("_update_weapon_rotation")
	_expect(
		absf(pivot.rotation + PI * 0.5) < 0.05,
		"weapon pivot points at the aim target (%.2f rad)" % pivot.rotation
	)

	player.set_aim_target(player.global_position + Vector2.LEFT * 200.0)
	player.call("_update_weapon_rotation")
	_expect(player.get_node("WeaponPivot/WeaponVisual").scale.y < 0.0, "weapon flips upright when aiming left")
	_expect(sprite.flip_h, "character faces left when aiming left")

	_expect(player.take_damage(1, player.global_position + Vector2.RIGHT), "a hit lands while vulnerable")
	_expect(player.health == player.max_health - 1, "health drops to %d" % (player.max_health - 1))
	_expect(not player.take_damage(1), "invulnerability window blocks an instant second hit")
	player.set("_invulnerable", 0.0)
	_expect(player.take_damage(99), "lethal damage lands")
	_expect(player.is_dead, "player enters the dead state at 0 health")
	_expect(player.collision_layer == 0, "dead player stops being hittable")
	_expect(pivot.visible == false, "dead player hides the weapon visual")

	player.queue_free()


## Phase 3: weapon data integrity plus the full combat loop - fire, cooldown,
## reload, dry fire, pellet spread, melee sweep, pickup, drop, throw, holster.
func _check_combat() -> void:
	print("[weapons]")
	for weapon_id in WEAPON_IDS:
		var path := "res://resources/weapons/%s.tres" % weapon_id
		var weapon = load(path)
		_expect(weapon != null, "%s.tres loads" % weapon_id)
		if weapon == null:
			continue
		_expect(
			weapon.damage > 0 and weapon.fire_rate > 0.0 and weapon.reach > 0.0,
			"%s has sane combat values (dmg %d, %.1f/s, reach %.0f)" % [
				weapon_id, weapon.damage, weapon.fire_rate, weapon.reach
			]
		)
		_expect(
			weapon.sound_path != "" and ResourceLoader.exists(weapon.sound_path),
			"%s sound exists" % weapon_id
		)
		_expect(
			weapon.sprite_path != "" and ResourceLoader.exists(weapon.sprite_path),
			"%s sprite exists" % weapon_id
		)
		if weapon.is_firearm():
			_expect(
				weapon.ammo_capacity > 0 and weapon.reload_time > 0.0,
				"%s has a magazine and a reload time" % weapon_id
			)

	print("[combat]")
	var scene: PackedScene = load("res://scenes/player/player.tscn")
	var player = scene.instantiate()
	player.global_position = Vector2(6000, 6000)
	player.aim_source = AIM_MANUAL
	add_child(player)
	await _wait_physics(2)

	var handler = player.get_node("WeaponPivot/WeaponVisual/WeaponHandler")
	_expect(handler != null, "player owns a WeaponHandler")
	if handler == null:
		return

	var pistol = load("res://resources/weapons/pistol.tres")
	var knife = load("res://resources/weapons/knife.tres")
	var shotgun = load("res://resources/weapons/shotgun.tres")

	var katana = load("res://resources/weapons/katana.tres")
	var bat = load("res://resources/weapons/bat.tres")
	var pipe_weapon = load("res://resources/weapons/pipe.tres")
	var revolver = load("res://resources/weapons/revolver.tres")
	_expect(katana.reach > knife.reach, "katana outranges the knife (%.0f vs %.0f)" % [katana.reach, knife.reach])
	_expect(knife.fire_rate > katana.fire_rate, "knife swings faster than the katana")
	_expect(bat.damage > pipe_weapon.damage, "bat hits harder than the pipe (%d vs %d)" % [bat.damage, pipe_weapon.damage])
	_expect(revolver.damage > pistol.damage, "revolver hits harder than the pistol (%d vs %d)" % [revolver.damage, pistol.damage])
	_expect(shotgun.pellets > 1 and shotgun.ammo_capacity <= revolver.ammo_capacity, "shotgun is a multi-pellet close-range weapon")

	handler.equip(pistol)
	_expect(
		handler.has_weapon() and handler.ammo == pistol.ammo_capacity,
		"pistol equips with a full magazine (%d rounds)" % handler.ammo
	)

	# The target is placed and registered before the shot so the test does not race
	# the physics server registering a new body against a bullet already in flight.
	var target := _make_dummy(Vector2(6120, 6000))
	await _wait_physics(2)

	var bullets_before := _count_bullets()
	_expect(handler.try_attack(Vector2.RIGHT), "pistol fires")
	_expect(
		handler.ammo == pistol.ammo_capacity - 1,
		"firing spends exactly one round (%d left)" % handler.ammo
	)
	_expect(
		_count_bullets() == bullets_before + 1,
		"a single bullet node spawned"
	)
	_expect(not handler.try_attack(Vector2.RIGHT), "fire rate blocks an instant second shot")

	await _wait_physics(6)

	# Damage is asserted with a directly launched bullet at a known position and
	# heading, so the check cannot be perturbed by the aiming pivot's offset.
	var bullet_scene: PackedScene = load("res://scenes/projectiles/bullet.tscn")
	_expect(bullet_scene != null, "bullet scene loads")
	var bullet = bullet_scene.instantiate()
	bullet.launch(Vector2(6080, 6000), Vector2.RIGHT, 900.0, 2, 0, 200.0, 100.0, RID(), &"pistol")
	add_child(bullet)
	await _wait_physics(10)
	_expect(
		target.damage_taken >= 2,
		"a bullet damages an enemy-layer target (%d dmg)" % target.damage_taken
	)

	handler.equip(knife)
	_expect(handler.try_attack(Vector2.RIGHT), "knife swings")
	var melee_target := _make_dummy(player.global_position + Vector2(22, 0))
	await _wait_physics(1)
	handler.set("_cooldown", 0.0)
	_expect(handler.try_attack(Vector2.RIGHT), "knife swings again after the cooldown")
	_expect(
		melee_target.damage_taken == knife.damage,
		"melee sweep deals %d damage (%d)" % [knife.damage, melee_target.damage_taken]
	)
	_expect(
		is_equal_approx(melee_target.last_force, knife.knockback),
		"melee passes the weapon knockback (%.0f)" % melee_target.last_force
	)

	handler.equip(pistol)
	handler.set("_cooldown", 0.0)
	handler.try_attack(Vector2.RIGHT)
	_expect(handler.start_reload(), "reload starts when the magazine is not full")
	_expect(handler.is_reloading, "handler reports the reloading state")
	handler.tick(5.0)
	_expect(
		not handler.is_reloading and handler.ammo == pistol.ammo_capacity,
		"reload refills the magazine to %d" % handler.ammo
	)

	handler.set("_cooldown", 0.0)
	handler.set("ammo", 0)
	var dry_seen := [false]
	handler.dry_fire.connect(func() -> void: dry_seen[0] = true)
	_expect(not handler.try_attack(Vector2.RIGHT), "an empty gun refuses to fire")
	_expect(dry_seen[0], "an empty gun emits dry_fire")

	handler.equip(shotgun)
	var pellets_before := _count_bullets()
	handler.try_attack(Vector2.RIGHT)
	_expect(
		_count_bullets() - pellets_before == shotgun.pellets,
		"shotgun fires %d pellets (%d)" % [shotgun.pellets, _count_bullets() - pellets_before]
	)

	# --- pickup -------------------------------------------------------------
	handler.equip(null)
	var pickup_scene: PackedScene = load("res://scenes/weapons/weapon_pickup.tscn")
	_expect(pickup_scene != null, "pickup scene loads")
	var pickup = pickup_scene.instantiate()
	add_child(pickup)
	pickup.setup(pistol, 5)
	pickup.global_position = player.global_position
	await _wait_physics(30)
	_expect(handler.data == pistol, "walking onto a pickup equips that weapon")
	_expect(handler.ammo == 5, "pickup keeps its remaining ammo (%d)" % handler.ammo)

	# --- drop ---------------------------------------------------------------
	var pickups_before := _count_pickups()
	_expect(handler.drop_current(Vector2.LEFT), "weapon drops")
	_expect(not handler.has_weapon(), "dropping clears the weapon slot")
	_expect(_count_pickups() == pickups_before + 1, "dropping spawns a pickup in the level")

	# --- throw --------------------------------------------------------------
	handler.equip(knife)
	pickups_before = _count_pickups()
	_expect(handler.throw_current(Vector2.RIGHT), "weapon throws")
	_expect(not handler.has_weapon(), "throwing clears the weapon slot")
	_expect(_count_pickups() == pickups_before + 1, "throwing spawns a flying pickup")

	# --- holster / switch ---------------------------------------------------
	handler.equip(pistol, 7)
	handler.toggle_holster()
	_expect(not handler.has_weapon(), "switching holsters the weapon")
	handler.toggle_holster()
	_expect(
		handler.data == pistol and handler.ammo == 7,
		"switching back restores the weapon and its ammo"
	)

	player.queue_free()
	target.queue_free()
	melee_target.queue_free()


## Phase 4: archetype data, grid navigation invariants, perception (vision, FOV,
## occlusion, range), hearing, the death event, and enemy->player combat.
## State numbers are Enemy.State: 0 IDLE, 2 SUSPICIOUS, 5 ATTACK, 8 DEAD.
func _check_enemies() -> void:
	print("[enemies]")
	for archetype_id in ["guard", "shooter", "heavy", "aggressive", "elite"]:
		var data = load("res://resources/enemies/%s.tres" % archetype_id)
		_expect(data != null, "%s archetype loads" % archetype_id)
		if data == null:
			continue
		_expect(
			data.max_health > 0 and data.vision_range > 0.0,
			"%s has health and vision (hp %d, %.0f px)" % [archetype_id, data.max_health, data.vision_range]
		)
		_expect(
			ResourceLoader.exists("res://resources/weapons/%s.tres" % String(data.weapon_id)),
			"%s weapon resource exists (%s)" % [archetype_id, data.weapon_id]
		)
		_expect(
			ResourceLoader.exists("res://resources/sprites/%s_frames.tres" % archetype_id),
			"%s sprite frames exist" % archetype_id
		)

	print("[navigation]")
	var nav := NavGrid.new()
	add_child(nav)
	var open: Array[Vector2i] = []
	for x in 10:
		for y in 3:
			open.append(AI_ORIGIN + Vector2i(x, y))
	nav.build(open)
	_expect(nav.walkable_count() == 30, "nav grid indexes all 30 walkable cells (%d)" % nav.walkable_count())

	var start := Iso.cell_to_local(AI_ORIGIN + Vector2i(0, 1))
	var goal := Iso.cell_to_local(AI_ORIGIN + Vector2i(9, 1))
	var path := nav.find_cell_path(start, goal)
	_expect(not path.is_empty(), "a path exists across open ground (%d cells)" % path.size())
	_expect(
		not path.is_empty() and path[0] == AI_ORIGIN + Vector2i(0, 1)
			and path[path.size() - 1] == AI_ORIGIN + Vector2i(9, 1),
		"the path starts and ends on the requested cells"
	)
	var all_walkable := true
	for cell in path:
		if not nav.is_walkable(cell):
			all_walkable = false
	_expect(all_walkable, "every cell on the path is walkable")

	# Column x=5 becomes a wall with a single gap at y=0.
	var gapped: Array[Vector2i] = []
	for cell in open:
		if cell.x == AI_ORIGIN.x + 5 and cell.y != AI_ORIGIN.y:
			continue
		gapped.append(cell)
	nav.build(gapped)
	var around := nav.find_cell_path(start, goal)
	var uses_gap := false
	var crosses_wall := false
	for cell in around:
		if cell.x == AI_ORIGIN.x + 5 and cell.y == AI_ORIGIN.y:
			uses_gap = true
		if cell.x == AI_ORIGIN.x + 5 and cell.y != AI_ORIGIN.y:
			crosses_wall = true
	_expect(not around.is_empty(), "a path exists around a wall that has a gap")
	_expect(uses_gap and not crosses_wall, "the path goes through the gap and never through the wall")

	print("[ai]")
	var player_scene: PackedScene = load("res://scenes/player/player.tscn")
	var enemy_scene: PackedScene = load("res://scenes/enemies/enemy.tscn")
	_expect(enemy_scene != null, "enemy scene loads")
	if enemy_scene == null:
		return

	var player = player_scene.instantiate()
	player.aim_source = AIM_MANUAL
	player.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(2, 1))
	add_child(player)
	await _wait_physics(2)

	var guard = enemy_scene.instantiate()
	guard.data = load("res://resources/enemies/guard.tres")
	guard.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(0, 1))
	add_child(guard)
	await _wait_physics(2)
	_expect(guard.state <= 1, "an unalerted enemy starts idle or on patrol (state %d)" % guard.state)

	guard.facing = Vector2.RIGHT
	_expect(guard.call("_can_see_player"), "enemy sees the player ahead, in range, with a clear line")
	guard.facing = Vector2.LEFT
	_expect(not guard.call("_can_see_player"), "enemy cannot see behind itself")

	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(1, 1))
	var wall_shape := CollisionShape2D.new()
	var wall_rect := RectangleShape2D.new()
	wall_rect.size = Vector2(40, 40)
	wall_shape.shape = wall_rect
	wall.add_child(wall_shape)
	add_child(wall)
	guard.facing = Vector2.RIGHT
	await _wait_physics(2)
	_expect(not guard.call("_can_see_player"), "a wall occludes line of sight")
	wall.queue_free()
	await _wait_physics(2)

	player.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(0, 1)) + Vector2(600, 0)
	await _wait_physics(2)
	_expect(not guard.call("_can_see_player"), "a player beyond vision range is not seen")

	print("[hearing]")
	var death_events: Array = []
	var on_death := func(_enemy, _killer, weapon_id) -> void: death_events.append(weapon_id)
	Events.enemy_died.connect(on_death)

	player.queue_free()
	await _wait_physics(2)
	guard.call("_change_state", 0)
	Events.noise_emitted.emit(guard.global_position + Vector2(40, 0), 400.0, null)
	await _wait_physics(2)
	_expect(guard.state == 2, "a nearby gunshot makes an idle enemy suspicious (state %d)" % guard.state)

	_expect(
		guard.take_damage(99, guard.global_position + Vector2.RIGHT, 100.0, &"knife"),
		"lethal damage lands on an enemy"
	)
	_expect(guard.state == 8, "the enemy enters the DEAD state")
	_expect(not guard.is_alive(), "is_alive() is false once dead")
	_expect(
		death_events.size() == 1 and death_events[0] == &"knife",
		"enemy_died fired once, carrying the killing weapon"
	)
	Events.enemy_died.disconnect(on_death)
	guard.queue_free()
	await _wait_physics(1)

	print("[separation]")
	var first = enemy_scene.instantiate()
	first.data = load("res://resources/enemies/guard.tres")
	var second = enemy_scene.instantiate()
	second.data = load("res://resources/enemies/guard.tres")
	var stack_point := Iso.cell_to_local(AI_ORIGIN + Vector2i(7, 1))
	first.global_position = stack_point
	second.global_position = stack_point
	add_child(first)
	add_child(second)
	await _wait_physics(40)
	var spread: float = first.global_position.distance_to(second.global_position)
	_expect(spread > 5.0, "enemies push apart instead of stacking (%.1f px)" % spread)
	var both_walkable := (
		nav.is_walkable(Iso.local_to_cell(first.global_position))
		and nav.is_walkable(Iso.local_to_cell(second.global_position))
	)
	_expect(both_walkable, "separation never pushes an enemy off the walkable grid")
	first.queue_free()
	second.queue_free()
	await _wait_physics(2)

	print("[enemy combat]")
	var victim = player_scene.instantiate()
	victim.aim_source = AIM_MANUAL
	victim.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(4, 1))
	add_child(victim)
	await _wait_physics(2)

	var attacker = enemy_scene.instantiate()
	attacker.data = load("res://resources/enemies/guard.tres")
	attacker.global_position = Iso.cell_to_local(AI_ORIGIN + Vector2i(2, 2))
	add_child(attacker)
	await _wait_physics(2)
	attacker.facing = Vector2.RIGHT
	attacker.set("last_known_player_position", victim.global_position)
	attacker.call("_change_state", 5)

	var health_before: int = victim.health
	await _wait_physics(24)
	_expect(
		victim.health < health_before,
		"an enemy in ATTACK damages the player (%d -> %d hp)" % [health_before, victim.health]
	)

	victim.queue_free()
	attacker.queue_free()
	nav.queue_free()


## Phase 5: the mission instantiates, spawns its cast from the ASCII map, blocks
## navigation behind closed doors, and completes when the player reaches the exit.
func _check_mission() -> void:
	print("[mission]")
	var scene: PackedScene = load("res://scenes/levels/neon_market.tscn")
	_expect(scene != null, "neon market scene loads")
	if scene == null:
		return

	var mission = scene.instantiate()
	add_child(mission)
	await _wait_physics(4)

	_expect(mission.player != null, "mission spawns the player")
	_expect(mission.enemy_count() == 7, "mission spawns 7 enemies (%d)" % mission.enemy_count())
	_expect(mission.doors.size() == 2, "mission has 2 doors (%d)" % mission.doors.size())
	_expect(mission.has_exit, "mission has an exit marker")
	_expect(mission.nav != null, "mission builds a navigation grid")
	if mission.nav != null:
		_expect(
			mission.nav.walkable_count() > 150,
			"navigation covers the level (%d walkable cells)" % mission.nav.walkable_count()
		)

	var spawns_walkable := true
	var spawns_in_nav := true
	for entry in mission.enemy_spawns:
		if not mission.is_walkable(entry["cell"]):
			spawns_walkable = false
		if mission.nav != null and not mission.nav.is_walkable(entry["cell"]):
			spawns_in_nav = false
	_expect(spawns_walkable, "every enemy spawn cell is walkable")
	_expect(spawns_in_nav, "the navigation grid includes every enemy spawn cell")

	var tint: CanvasModulate = null
	for child in mission.get_children():
		if child is CanvasModulate:
			tint = child
	var rain: CPUParticles2D = null
	for node in mission.find_children("*", "CPUParticles2D", true, false):
		rain = node
		break
	var lights := 0
	for _node in mission.find_children("*", "PointLight2D", true, false):
		lights += 1
	_expect(tint != null, "the mission applies a night colour grade")
	_expect(rain != null and rain.amount > 0, "the mission has a rain emitter")
	_expect(lights > 0, "neon signs cast point lights (%d)" % lights)

	mission.camera.call("add_shake", 4.0, 0.2)
	_expect(
		is_equal_approx(float(mission.camera.call("shake_strength")), 4.0),
		"the camera accepts shake impulses"
	)

	_expect(mission.hud != null, "the mission has a HUD")
	var system = mission.get_node_or_null("ScoreSystem")
	_expect(system != null, "the mission has a score system")
	if system != null:
		system.set("save_path", "user://test_highscores.json")
		system.start()
		Events.weapon_fired.emit(mission.player, Vector2.ZERO, 800.0)
		Events.enemy_damaged.emit(null, 2, &"pistol")
		Events.enemy_died.emit(null, mission.player, &"knife")
		_expect(system.kills == 1 and system.score > 0, "a kill scores points (%d)" % system.score)
		_expect(system.combo == 1, "a kill starts a combo")

		var first_score: int = system.score
		Events.enemy_died.emit(null, mission.player, &"knife")
		_expect(
			system.score > first_score,
			"a second kill adds score (%d -> %d)" % [first_score, system.score]
		)
		_expect(system.combo == 2, "a second kill raises the combo (%d)" % system.combo)
		_expect(
			system.shots == 1 and system.hits == 1,
			"shots and hits are counted (%d hit / %d shot)" % [system.hits, system.shots]
		)
		var summary: Dictionary = system.finish(true)
		_expect(String(summary.get("rank", "")) != "", "the run is ranked (%s)" % summary.get("rank", ""))
		_expect(system.load_highscores().size() >= 1, "the high score is saved")
		_expect(system.accuracy() > 0.0, "accuracy is computed (%.2f)" % system.accuracy())

	var door = mission.doors[0]
	_expect(not door.is_open, "doors start closed")
	_expect(not mission.is_walkable(door.cell), "a closed door cell is not walkable")

	mission.player.global_position = door.global_position + Vector2(24, 0)
	await _wait_physics(2)
	_expect(mission.call("_try_open_nearest_door"), "the player opens a door with interact")
	_expect(door.is_open, "the door reports itself open")
	_expect(mission.is_walkable(door.cell), "an open door cell becomes walkable")

	var completed := [false]
	var on_complete := func(_summary) -> void: completed[0] = true
	Events.mission_completed.connect(on_complete)
	mission.player.global_position = mission.exit_position
	await _wait_physics(3)
	_expect(completed[0] and mission.is_finished(), "reaching the exit completes the mission")
	Events.mission_completed.disconnect(on_complete)

	mission.queue_free()
	await _wait_physics(2)
	_mission_checks_completed = true


## Phase 9: settings persistence and corruption handling, the shared UI theme,
## every menu scene, and the full menu -> mission -> pause flow.
func _check_ui() -> void:
	print("[settings]")
	var original_path: String = Settings.config_path
	Settings.config_path = "user://test_settings.cfg"
	Settings.master_volume = 0.42
	Settings.music_volume = 0.33
	Settings.camera_lead = 0.21
	Settings.screen_shake = false
	Settings.resolution = Vector2i(1600, 900)
	_expect(Settings.save_settings(), "settings write to the user directory")

	Settings.master_volume = 1.0
	Settings.music_volume = 1.0
	Settings.camera_lead = 0.5
	Settings.screen_shake = true
	Settings.resolution = Vector2i(1280, 720)
	Settings.load_settings()
	_expect(is_equal_approx(Settings.master_volume, 0.42), "master volume round-trips (%.2f)" % Settings.master_volume)
	_expect(is_equal_approx(Settings.music_volume, 0.33), "music volume round-trips")
	_expect(is_equal_approx(Settings.camera_lead, 0.21), "camera look-ahead round-trips")
	_expect(not Settings.screen_shake, "screen shake toggle round-trips")
	_expect(Settings.resolution == Vector2i(1600, 900), "resolution round-trips")

	var corrupt := FileAccess.open(Settings.config_path, FileAccess.WRITE)
	corrupt.store_string("not a config file at all")
	corrupt.close()
	Settings.load_settings()
	_expect(
		is_equal_approx(Settings.master_volume, 0.85) and Settings.screen_shake,
		"a corrupted settings file restores defaults"
	)

	Settings.config_path = original_path
	Settings.reset_defaults()
	Settings.set_and_save()

	print("[saves]")
	var scores_path := "user://test_scores.json"
	var broken := FileAccess.open(scores_path, FileAccess.WRITE)
	broken.store_string("{{{ not json")
	broken.close()
	_expect(ScoreSystem.read_scores(scores_path).is_empty(), "a corrupted high-score file reads as no scores")
	_expect(
		ScoreSystem.read_scores("user://definitely_missing.json").is_empty(),
		"a missing high-score file reads as no scores"
	)

	var scorer := ScoreSystem.new()
	scorer.set("save_path", scores_path)
	add_child(scorer)
	scorer.start()
	Events.enemy_died.emit(null, null, &"knife")
	var saved_summary: Dictionary = scorer.finish(true)
	var reloaded: Array = scorer.load_highscores()
	_expect(reloaded.size() == 1, "a finished run is written to disk (%d entries)" % reloaded.size())
	if reloaded.size() == 1:
		_expect(
			int(reloaded[0].get("score", 0)) == int(saved_summary.get("score", -1)),
			"the persisted score matches the summary"
		)
	scorer.queue_free()
	await _wait_physics(1)

	print("[layout]")
	var hud = load("res://scenes/ui/hud.tscn").instantiate()
	add_child(hud)
	await _wait_physics(1)
	_expect(hud.get_node("Kills").anchor_left == 1.0, "the kill counter is anchored to the right edge")
	_expect(hud.get_node("Timer").anchor_left == 1.0, "the timer is anchored to the right edge")
	_expect(hud.get_node("Status").anchor_top == 1.0, "health and ammo are anchored to the bottom edge")
	_expect(hud.get_node("Objective").anchor_left == 0.5, "the objective is centred")
	_expect(
		hud.get_node("DamageFlash").anchor_right == 1.0
			and hud.get_node("DamageFlash").anchor_bottom == 1.0,
		"the damage flash covers the viewport"
	)
	hud.queue_free()
	await _wait_physics(1)

	var narrow_view := SubViewport.new()
	narrow_view.size = Vector2i(1366, 768)
	add_child(narrow_view)
	var narrow_hud = load("res://scenes/ui/hud.tscn").instantiate()
	narrow_view.add_child(narrow_hud)
	await _wait_physics(2)
	var right_edge: float = narrow_hud.get_node("Kills").get_global_rect().end.x
	_expect(
		absf(right_edge - 1342.0) < 3.0,
		"right HUD edge tracks a 1366 px wide viewport (%.1f)" % right_edge
	)
	narrow_view.queue_free()
	await _wait_physics(1)

	print("[ui]")
	var theme := UiTheme.shared()
	_expect(theme != null and theme.default_font != null, "the UI theme builds with a letter-spaced font")
	_expect(theme.has_stylebox("normal", "Button"), "buttons have an idle style")
	_expect(theme.has_stylebox("hover", "Button"), "buttons have a hover style")

	for path in [
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/mission_briefing.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/settings_menu.tscn",
		"res://scenes/ui/credits_panel.tscn",
	]:
		var scene: PackedScene = load(path)
		_expect(scene != null, "%s loads" % path.get_file())

	var menu = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	await _wait_physics(2)
	_expect(
		menu.find_children("*", "Button", true, false).size() == 4,
		"main menu offers new game, settings, credits and quit (%d)" % menu.find_children("*", "Button", true, false).size()
	)
	_expect(menu.has_signal("new_game_requested"), "main menu exposes its flow signals")
	menu.queue_free()

	var pause_menu = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child(pause_menu)
	await _wait_physics(1)
	_expect(
		pause_menu.process_mode == Node.PROCESS_MODE_ALWAYS,
		"pause menu keeps processing while the tree is paused"
	)
	_expect(
		pause_menu.find_children("*", "Button", true, false).size() == 4,
		"pause menu offers resume, restart, settings and menu"
	)
	pause_menu.queue_free()

	var briefing = load("res://scenes/ui/mission_briefing.tscn").instantiate()
	add_child(briefing)
	await _wait_physics(2)
	_expect(briefing.has_signal("begin_requested"), "briefing can start the mission")
	var labels: Array = briefing.find_children("*", "Label", true, false)
	var mentions_market := false
	for label in labels:
		if "NEON MARKET" in label.text:
			mentions_market = true
	_expect(mentions_market, "briefing names the mission")
	briefing.queue_free()
	await _wait_physics(2)

	print("[flow]")
	var game = load("res://scenes/main/main.tscn").instantiate()
	add_child(game)
	for _i in 120:
		if game.current_kind() == 1:
			break
		await get_tree().process_frame
	_expect(game.current_kind() == 1, "game root boots into the main menu")
	_expect(game.current_screen() is MainMenu, "the booted screen is the main menu")
	for _i in 120:
		if not game.call("is_busy"):
			break
		await get_tree().process_frame

	game.call("_start_mission")
	for _i in 180:
		if game.current_kind() == 3:
			break
		await get_tree().process_frame
	_expect(game.current_kind() == 3, "starting a game switches to the mission")
	_expect(game.current_screen() is NeonMarket, "the mission screen is NEON MARKET")

	game.call("_pause")
	_expect(get_tree().paused, "pausing stops the tree")
	game.call("_resume")
	_expect(not get_tree().paused, "resuming restarts the tree")

	get_tree().paused = false
	game.queue_free()
	await _wait_physics(2)


func _make_dummy(at: Vector2) -> DummyTarget:
	var dummy := DummyTarget.new()
	dummy.collision_layer = 4
	dummy.collision_mask = 0
	dummy.global_position = at
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 9.0
	shape.shape = circle
	dummy.add_child(shape)
	add_child(dummy)
	return dummy


func _count_bullets() -> int:
	return get_tree().get_nodes_in_group("bullet").size()


func _count_pickups() -> int:
	return get_tree().get_nodes_in_group("pickup").size()


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await get_tree().physics_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  %s" % message)
	else:
		_failures.append(message)
		print("  FAIL  %s" % message)


func _report() -> void:
	print("=== %d checks, %d failed ===" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("RESULT: PASS")
		get_tree().quit(0)
		return
	for failure in _failures:
		printerr("FAILED: %s" % failure)
	print("RESULT: FAIL")
	get_tree().quit(1)
