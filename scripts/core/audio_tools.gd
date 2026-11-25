class_name AudioTools
extends RefCounted

## Small audio helpers shared by the mission, the menus and the HUD.
##
## WHY LOOP IN CODE
## ----------------
## The synthesised music and ambience are WAVs. The importer's loop flag is a
## per-file setting, and setting it from code keeps the loop contract next to the
## player that relies on it instead of buried in eight .import files.

const LOOP_FADE_FRAMES := 64


static func looped(path: String) -> AudioStream:
	var stream := load(path) as AudioStream
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var wav := stream.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = _frame_count(wav)
		return wav
	if stream is AudioStreamOggVorbis:
		var ogg := stream.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	return stream


static func _frame_count(wav: AudioStreamWAV) -> int:
	var bytes_per_frame := 2 * (2 if wav.stereo else 1)
	if wav.format == AudioStreamWAV.FORMAT_8_BITS:
		bytes_per_frame = (2 if wav.stereo else 1)
	return maxi(1, wav.data.size() / bytes_per_frame - LOOP_FADE_FRAMES)


## Fire-and-forget sound parented to `parent`, so it is cleaned up with the node
## that caused it and never outlives the scene.
static func play_one_shot(
	parent: Node, path: String, volume_db := 0.0, bus := "SFX", pitch := 1.0
) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.bus = bus
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	parent.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


static func make_looping_player(
	parent: Node, path: String, bus: String, volume_db: float
) -> AudioStreamPlayer:
	var stream := looped(path)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	parent.add_child(player)
	player.play()
	return player
