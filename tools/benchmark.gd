extends Node

## Headless CPU benchmark for the mission.
##
## WHAT THIS MEASURES
## ------------------
## Script and physics cost only: headless has no renderer, so this is NOT a frame
## rate claim. It reports average process+physics time per frame and the node
## count, which is what a logic regression would move. Visual performance still
## needs a windowed run.
##
## Run: godot --headless --path . res://tools/benchmark.tscn --quit-after 1200

const WARMUP_FRAMES := 60
const SAMPLE_FRAMES := 420

var _mission: Node
var _frames := 0
var _total_usec := 0
var _sampled := 0


func _ready() -> void:
	_mission = load("res://scenes/levels/neon_market.tscn").instantiate()
	add_child(_mission)
	print("=== NEON DISTRICT benchmark ===")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames <= WARMUP_FRAMES:
		return
	if _sampled < SAMPLE_FRAMES:
		var usec := int(Performance.get_monitor(Performance.TIME_PROCESS) * 1_000_000.0)
		usec += int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1_000_000.0)
		_total_usec += usec
		_sampled += 1
		return
	_report()


func _report() -> void:
	var average := float(_total_usec) / maxf(1.0, float(_sampled))
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var objects := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("frames sampled: %d" % _sampled)
	print("avg script+physics: %.3f ms/frame" % (average / 1000.0))
	print("nodes: %d   objects: %d" % [nodes, objects])
	print("note: headless has no renderer; this is logic cost, not frame rate")
	get_tree().quit()
