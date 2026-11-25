extends SceneTree

## Generates the five EnemyData archetypes.
##
## Behaviour lives in Enemy's FSM; these resources only choose the numbers, so
## tuning a guard's eyesight never risks breaking the state machine.
##
## Run:  godot --headless --path . --script tools/build_enemies.gd

const DATA_SCRIPT := preload("res://resources/enemies/enemy_data.gd")
const OUT_DIR := "res://resources/enemies"
const FRAMES_PATTERN := "res://resources/sprites/%s_frames.tres"
const WEAPON_PATTERN := "res://resources/weapons/%s.tres"

const TABLE := [
	{
		"id": "guard", "name": "Guard", "hp": 3,
		"walk": 92.0, "chase": 132.0, "vision": 240.0, "fov": 100.0, "hearing": 420.0,
		"reaction": 0.34, "attack": 200.0, "preferred": 140.0, "weapon": "pistol",
		"wait": 1.4, "search": 3.5, "spread": 6.0, "retreats": false, "scale": 1.0, "resist": 1.0,
	},
	{
		"id": "shooter", "name": "Shooter", "hp": 3,
		"walk": 88.0, "chase": 126.0, "vision": 300.0, "fov": 110.0, "hearing": 460.0,
		"reaction": 0.26, "attack": 260.0, "preferred": 190.0, "weapon": "smg",
		"wait": 1.0, "search": 4.0, "spread": 7.0, "retreats": true, "scale": 1.0, "resist": 1.0,
	},
	{
		"id": "heavy", "name": "Heavy", "hp": 7,
		"walk": 70.0, "chase": 100.0, "vision": 220.0, "fov": 95.0, "hearing": 380.0,
		"reaction": 0.45, "attack": 170.0, "preferred": 110.0, "weapon": "shotgun",
		"wait": 1.8, "search": 3.0, "spread": 6.0, "retreats": false, "scale": 1.12, "resist": 2.0,
	},
	{
		"id": "aggressive", "name": "Aggressor", "hp": 4,
		"walk": 112.0, "chase": 168.0, "vision": 260.0, "fov": 120.0, "hearing": 420.0,
		"reaction": 0.16, "attack": 46.0, "preferred": 30.0, "weapon": "bat",
		"wait": 0.8, "search": 4.5, "spread": 0.0, "retreats": false, "scale": 1.0, "resist": 1.2,
	},
	{
		"id": "elite", "name": "Elite", "hp": 5,
		"walk": 100.0, "chase": 150.0, "vision": 320.0, "fov": 115.0, "hearing": 500.0,
		"reaction": 0.14, "attack": 300.0, "preferred": 200.0, "weapon": "rifle",
		"wait": 1.0, "search": 5.0, "spread": 3.0, "retreats": true, "scale": 1.05, "resist": 1.3,
	},
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failures := 0
	for row in TABLE:
		if not _write(row):
			failures += 1
	print("Enemy archetypes written: %d / %d" % [TABLE.size() - failures, TABLE.size()])
	quit(0 if failures == 0 else 1)


func _write(row: Dictionary) -> bool:
	var archetype_id := String(row["id"])
	var frames_path := FRAMES_PATTERN % archetype_id
	var weapon_path := WEAPON_PATTERN % row["weapon"]
	if not FileAccess.file_exists(frames_path):
		printerr("%s: missing sprite frames %s" % [archetype_id, frames_path])
		return false
	if not FileAccess.file_exists(weapon_path):
		printerr("%s: missing weapon %s" % [archetype_id, weapon_path])
		return false

	var data = DATA_SCRIPT.new()
	data.id = StringName(archetype_id)
	data.display_name = row["name"]
	data.max_health = int(row["hp"])
	data.move_speed = float(row["walk"])
	data.chase_speed = float(row["chase"])
	data.vision_range = float(row["vision"])
	data.vision_angle_deg = float(row["fov"])
	data.hearing_range = float(row["hearing"])
	data.reaction_time = float(row["reaction"])
	data.attack_range = float(row["attack"])
	data.preferred_distance = float(row["preferred"])
	data.weapon_id = StringName(row["weapon"])
	data.patrol_wait = float(row["wait"])
	data.search_time = float(row["search"])
	data.extra_spread = float(row["spread"])
	data.retreats = bool(row["retreats"])
	data.sprite_scale = float(row["scale"])
	data.knockback_resistance = float(row["resist"])

	var path := "%s/%s.tres" % [OUT_DIR, archetype_id]
	var save_error := ResourceSaver.save(data, path)
	if save_error != OK:
		printerr("%s: could not save (%s)" % [archetype_id, error_string(save_error)])
		return false
	print("  %-10s hp %d  vision %.0f  weapon %-7s attack %.0f" % [
		archetype_id, data.max_health, data.vision_range, data.weapon_id, data.attack_range
	])
	return true
