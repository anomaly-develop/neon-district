extends SceneTree

## Generates the WeaponData resources for every weapon in the game.
##
## WHY GENERATED
## -------------
## Balance numbers belong in .tres files so they can be tweaked without touching
## code, but hand-writing ten of them is how values drift. This table is the
## source of truth; the tool validates that every sprite and sound it references
## actually exists before writing, so a typo cannot ship as a silent null.
##
## Run:  godot --headless --path . --script tools/build_weapons.gd

const DATA_SCRIPT := preload("res://scripts/weapons/weapon_data.gd")
const OUT_DIR := "res://resources/weapons"
const MANIFEST := "res://assets/weapons/weapons_manifest.json"
const SFX_DIR := "res://assets/audio/sfx"

## kind: 0 = melee, 1 = firearm
const TABLE := [
	# --- melee -------------------------------------------------------------
	{"id": "fists", "name": "Fists", "kind": 0, "damage": 1, "rate": 2.2, "reach": 28.0, "kb": 90.0, "sound": "fists"},
	{"id": "knife", "name": "Knife", "kind": 0, "damage": 3, "rate": 3.0, "reach": 30.0, "kb": 120.0, "sound": "knife"},
	{"id": "katana", "name": "Katana", "kind": 0, "damage": 3, "rate": 1.8, "reach": 42.0, "kb": 160.0, "sound": "katana"},
	{"id": "bat", "name": "Baseball Bat", "kind": 0, "damage": 3, "rate": 1.3, "reach": 38.0, "kb": 260.0, "sound": "bat"},
	{"id": "pipe", "name": "Metal Pipe", "kind": 0, "damage": 2, "rate": 2.0, "reach": 36.0, "kb": 220.0, "sound": "pipe"},
	{"id": "axe", "name": "Axe", "kind": 0, "damage": 3, "rate": 1.2, "reach": 40.0, "kb": 300.0, "sound": "axe"},
	# --- firearms ----------------------------------------------------------
	{"id": "pistol", "name": "Pistol", "kind": 1, "damage": 2, "rate": 4.0, "reach": 520.0, "kb": 110.0, "sound": "pistol", "mag": 12, "reload": 1.1, "spread": 2.0, "speed": 1100.0, "recoil": 2.0},
	{"id": "revolver", "name": "Revolver", "kind": 1, "damage": 4, "rate": 2.2, "reach": 620.0, "kb": 180.0, "sound": "revolver", "mag": 6, "reload": 1.6, "spread": 1.5, "speed": 1200.0, "recoil": 4.0},
	{"id": "shotgun", "name": "Shotgun", "kind": 1, "damage": 1, "rate": 1.1, "reach": 300.0, "kb": 200.0, "sound": "shotgun", "mag": 6, "reload": 2.0, "spread": 9.0, "speed": 900.0, "recoil": 6.0, "pellets": 7},
	{"id": "smg", "name": "SMG", "kind": 1, "damage": 1, "rate": 11.0, "reach": 420.0, "kb": 60.0, "sound": "smg", "mag": 30, "reload": 1.6, "spread": 5.0, "speed": 1000.0, "recoil": 1.5},
	{"id": "rifle", "name": "Assault Rifle", "kind": 1, "damage": 2, "rate": 7.0, "reach": 600.0, "kb": 120.0, "sound": "rifle", "mag": 25, "reload": 1.8, "spread": 3.0, "speed": 1250.0, "recoil": 2.5},
]


func _initialize() -> void:
	var manifest := _read_manifest()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failures := 0
	for row in TABLE:
		if not _write_weapon(row, manifest):
			failures += 1
	print("Weapons written: %d / %d" % [TABLE.size() - failures, TABLE.size()])
	quit(0 if failures == 0 else 1)


func _read_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write_weapon(row: Dictionary, manifest: Dictionary) -> bool:
	var data = DATA_SCRIPT.new()
	var weapon_id := String(row["id"])
	data.id = StringName(weapon_id)
	data.display_name = row["name"]
	data.kind = int(row["kind"])
	data.damage = int(row["damage"])
	data.fire_rate = float(row["rate"])
	data.reach = float(row["reach"])
	data.knockback = float(row["kb"])
	data.sound_path = "%s/%s.wav" % [SFX_DIR, row["sound"]]

	if data.kind == DATA_SCRIPT.Kind.FIREARM:
		data.ammo_capacity = int(row["mag"])
		data.reload_time = float(row["reload"])
		data.spread_degrees = float(row["spread"])
		data.bullet_speed = float(row["speed"])
		data.recoil = float(row["recoil"])
		data.pellets = int(row.get("pellets", 1))

	# Presentation: the manifest owns the art paths so art can be replaced
	# without touching balance numbers.
	var entry: Dictionary = manifest.get("weapons", {}).get(weapon_id, {})
	if not entry.is_empty():
		data.sprite_path = "res://" + String(entry["sprite"])
		data.muzzle_offset = float(entry["sprite_width"]) - 3.0

	var problems := _validate(data, weapon_id)
	if not problems.is_empty():
		for problem in problems:
			printerr("%s: %s" % [weapon_id, problem])
		return false

	var path := "%s/%s.tres" % [OUT_DIR, weapon_id]
	var save_error := ResourceSaver.save(data, path)
	if save_error != OK:
		printerr("%s: could not save (%s)" % [weapon_id, error_string(save_error)])
		return false
	print("  %-9s %-5s dmg %d  rate %.1f  reach %.0f  %s" % [
		weapon_id,
		"melee" if data.kind == DATA_SCRIPT.Kind.MELEE else "gun",
		data.damage, data.fire_rate, data.reach,
		"mag %d" % data.ammo_capacity if data.ammo_capacity > 0 else "-",
	])
	return true


func _validate(data, weapon_id: String) -> Array[String]:
	var problems: Array[String] = []
	if data.damage <= 0:
		problems.append("damage must be positive")
	if data.fire_rate <= 0.0:
		problems.append("fire_rate must be positive")
	if data.reach <= 0.0:
		problems.append("reach must be positive")
	if data.kind == DATA_SCRIPT.Kind.FIREARM:
		if data.ammo_capacity <= 0:
			problems.append("firearm needs ammo_capacity")
		if data.reload_time <= 0.0:
			problems.append("firearm needs reload_time")
		if data.pellets < 1:
			problems.append("pellets must be >= 1")
	# Every referenced file must exist; a null texture at runtime is silent.
	if data.sound_path != "" and not FileAccess.file_exists(data.sound_path):
		problems.append("missing sound %s" % data.sound_path)
	if data.sprite_path != "" and not FileAccess.file_exists(data.sprite_path):
		problems.append("missing sprite %s" % data.sprite_path)
	if weapon_id != "fists" and data.sprite_path == "":
		problems.append("weapon has no sprite in the manifest")
	return problems
