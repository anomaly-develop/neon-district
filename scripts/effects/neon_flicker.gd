class_name NeonFlicker
extends PointLight2D

## Sign lighting that never sits still.
##
## Two sine waves at unrelated frequencies sum to a wobble that does not read as
## a loop, and a per-light phase seed keeps neighbouring signs out of sync. Energy
## stays within a narrow band so readability is unaffected: the light breathes, it
## never switches the street off.

@export var base_energy := 1.15
@export var flicker_amount := 0.18
@export var flicker_speed := 7.0

var _time := 0.0
var _phase := 0.0


func _ready() -> void:
	_phase = randf() * TAU
	_time = _phase
	energy = base_energy


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	var wobble := sin(_time + _phase) * 0.6 + sin(_time * 2.7 + _phase * 1.7) * 0.4
	energy = base_energy + wobble * flicker_amount
