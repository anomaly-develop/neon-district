class_name ScoreConfig
extends Resource

## Every scoring number in one tunable resource, so the arcade feel can be
## balanced in the inspector without touching code.

@export_group("Kills")
@export var kill_base := 100
@export var melee_kill_bonus := 75
@export var multikill_window := 2.5
@export var multikill_bonus := 50

@export_group("Combo")
@export var combo_step := 0.25
@export var combo_max := 5.0
@export var combo_window := 3.0

@export_group("End of run")
@export var time_par_seconds := 180.0
@export var time_bonus_per_second := 5
@export var accuracy_bonus := 500
@export var no_damage_bonus := 750

@export_group("Ranks")
@export var rank_names := PackedStringArray(["D", "C", "B", "A", "S"])
@export var rank_thresholds := PackedInt32Array([0, 3000, 6000, 9000, 12000])


func rank_for(total: int) -> String:
	var rank := rank_names[0] if rank_names.size() > 0 else "D"
	for index in rank_thresholds.size():
		if total >= rank_thresholds[index] and index < rank_names.size():
			rank = rank_names[index]
	return rank
