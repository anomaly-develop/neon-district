extends SceneTree

## Builds AnimatedSprite2D frame resources from the generated character sheets.
##
## WHY A TOOL
## ----------
## SpriteFrames is an engine resource: slicing a sheet into frames is exactly the
## kind of data that should be generated rather than hand-authored, so it cannot
## drift from the PNG it describes. The frame layout lives in
## assets/characters/characters_manifest.json, which the Python generator writes.
##
## Requires the PNGs to be imported first (the .import step), because SpriteFrames
## stores AtlasTextures that point at the imported texture:
##   godot --headless --path . --import
##   godot --headless --path . --script tools/build_sprite_frames.gd

const MANIFEST_PATH := "res://assets/characters/characters_manifest.json"
const OUTPUT_DIR := "res://resources/sprites"

## Frames per second per animation name. Tuned so a walk cycle reads as a walk at
## a 60 FPS game rate, not a flipbook.
const SPEEDS := {
	"idle": 3.0,
	"walk": 9.0,
	"death": 7.0,
	"shoot": 14.0,
	"melee": 12.0,
	"hurt": 10.0,
	"reload": 4.0,
}


func _initialize() -> void:
	var manifest := _read_manifest()
	if manifest.is_empty():
		quit(1)
		return

	var failures := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var characters: Dictionary = manifest["characters"]
	for name in characters:
		if not _build(String(name), characters[name]):
			failures += 1
	quit(0 if failures == 0 else 1)


func _read_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		printerr("Missing manifest: %s (run tools/generate_character_art.py)" % MANIFEST_PATH)
		return {}
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("Manifest is not valid JSON: %s" % MANIFEST_PATH)
		return {}
	return parsed


func _build(char_name: String, entry: Dictionary) -> bool:
	var sheet_path: String = "res://" + String(entry["sheet"])
	var texture := load(sheet_path) as Texture2D
	if texture == null:
		printerr("%s: texture missing, run `--import` first (%s)" % [char_name, sheet_path])
		return false

	var frame_size := Vector2i(int(entry["frame_size"][0]), int(entry["frame_size"][1]))
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")

	var animations: Dictionary = entry["animations"]
	for anim_name in animations:
		var key := StringName(anim_name)
		var spec: Dictionary = animations[anim_name]
		frames.add_animation(key)
		frames.set_animation_loop(key, bool(spec["loop"]))
		frames.set_animation_speed(key, float(SPEEDS.get(anim_name, 8.0)))
		for i in int(spec["count"]):
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(
				(int(spec["start"]) + i) * frame_size.x, 0, frame_size.x, frame_size.y
			)
			frames.add_frame(key, atlas)

	var out_path := "%s/%s_frames.tres" % [OUTPUT_DIR, char_name]
	var save_error := ResourceSaver.save(frames, out_path)
	if save_error != OK:
		printerr("%s: could not save %s (%s)" % [char_name, out_path, error_string(save_error)])
		return false

	print("%s: %d animations [%s] -> %s" % [
		char_name, frames.get_animation_names().size(),
		", ".join(frames.get_animation_names()), out_path,
	])
	return true
