class_name ScoreSystem
extends Node

## Arcade scoring. It observes the event bus and never touches combat code: the
## same signals that already drive the HUD and the AI are enough to score a run.
##
## Scoring model (all values in ScoreConfig):
##   kill      = kill_base * combo multiplier (+ melee bonus, + multikill bonus)
##   combo     = one step per kill, decays after combo_window of no kills
##   end bonus = time under par + accuracy + a no-damage bonus

signal stats_changed(stats: Dictionary)
signal combo_updated(combo: int, multiplier: float, time_left: float)
signal run_finished(summary: Dictionary)

const DEFAULT_SAVE_PATH := "user://highscores.json"
const MAX_SAVED_SCORES := 5

@export var config: ScoreConfig
@export var save_path := DEFAULT_SAVE_PATH

var score := 0
var kills := 0
var combo := 0
var combo_time_left := 0.0
var elapsed := 0.0
var shots := 0
var hits := 0
var damage_taken := 0
var running := false

var _last_kill_time := -1000.0
var _multikill_chain := 0
var _weapon_kinds: Dictionary = {}


func _ready() -> void:
	if config == null:
		config = ScoreConfig.new()
	Events.enemy_died.connect(_on_enemy_died)
	Events.enemy_damaged.connect(_on_enemy_damaged)
	Events.weapon_fired.connect(_on_weapon_fired)
	Events.player_damaged.connect(_on_player_damaged)


func start() -> void:
	score = 0
	kills = 0
	combo = 0
	combo_time_left = 0.0
	elapsed = 0.0
	shots = 0
	hits = 0
	damage_taken = 0
	_last_kill_time = -1000.0
	_multikill_chain = 0
	running = true
	_emit_stats()


func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	if combo > 0:
		combo_time_left -= delta
		if combo_time_left <= 0.0:
			combo = 0
			combo_time_left = 0.0
			combo_updated.emit(combo, multiplier(), 0.0)


func multiplier() -> float:
	if combo <= 0:
		return 1.0
	return minf(1.0 + float(combo - 1) * config.combo_step, config.combo_max)


func accuracy() -> float:
	if shots <= 0:
		return 0.0
	return clampf(float(hits) / float(shots), 0.0, 1.0)


func _on_enemy_died(_enemy, _killer, weapon_id) -> void:
	if not running:
		return
	kills += 1
	combo += 1
	combo_time_left = config.combo_window

	var points := int(round(float(config.kill_base) * multiplier()))
	if not _is_firearm(weapon_id):
		points += config.melee_kill_bonus

	if elapsed - _last_kill_time <= config.multikill_window:
		_multikill_chain += 1
		points += config.multikill_bonus * maxi(0, _multikill_chain - 1)
	else:
		_multikill_chain = 1
	_last_kill_time = elapsed

	score += points
	combo_updated.emit(combo, multiplier(), combo_time_left)
	_emit_stats()


func _on_enemy_damaged(_enemy, _amount, _weapon_id) -> void:
	if not running:
		return
	hits += 1
	_emit_stats()


func _on_weapon_fired(shooter, _origin, _loudness) -> void:
	if not running or shooter == null or not shooter.is_in_group("player"):
		return
	shots += 1


func _on_player_damaged(amount: int, _remaining: int) -> void:
	if not running:
		return
	damage_taken += amount
	_emit_stats()


## Ends the run, applies the end-of-run bonuses, ranks it and saves the score.
func finish(success: bool, reason := "") -> Dictionary:
	if not running:
		return {}
	running = false

	var time_bonus := 0
	var accuracy_score := 0
	var clean_bonus := 0
	if success:
		time_bonus = int(maxf(0.0, config.time_par_seconds - elapsed) * config.time_bonus_per_second)
		accuracy_score = int(round(float(config.accuracy_bonus) * accuracy()))
		clean_bonus = config.no_damage_bonus if damage_taken == 0 else 0
		score += time_bonus + accuracy_score + clean_bonus

	var summary := {
		"success": success,
		"reason": reason,
		"score": score,
		"kills": kills,
		"time": elapsed,
		"accuracy": accuracy(),
		"damage_taken": damage_taken,
		"time_bonus": time_bonus,
		"accuracy_bonus": accuracy_score,
		"no_damage_bonus": clean_bonus,
		"rank": config.rank_for(score),
	}
	if success:
		save_highscore(summary)
	run_finished.emit(summary)
	_emit_stats()
	return summary


func _is_firearm(weapon_id: StringName) -> bool:
	if weapon_id == &"":
		return false
	if not _weapon_kinds.has(weapon_id):
		var weapon = load("res://resources/weapons/%s.tres" % String(weapon_id))
		_weapon_kinds[weapon_id] = weapon.is_firearm() if weapon != null else true
	return bool(_weapon_kinds[weapon_id])


func _emit_stats() -> void:
	stats_changed.emit({
		"score": score,
		"kills": kills,
		"combo": combo,
		"multiplier": multiplier(),
		"time": elapsed,
		"accuracy": accuracy(),
		"damage_taken": damage_taken,
	})


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func save_highscore(summary: Dictionary) -> void:
	var scores := load_highscores()
	scores.append({
		"score": summary.get("score", 0),
		"rank": summary.get("rank", "D"),
		"kills": summary.get("kills", 0),
		"time": summary.get("time", 0.0),
		"accuracy": summary.get("accuracy", 0.0),
	})
	scores.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	if scores.size() > MAX_SAVED_SCORES:
		scores.resize(MAX_SAVED_SCORES)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("ScoreSystem: could not write %s" % save_path)
		return
	file.store_string(JSON.stringify({"scores": scores}, "  "))


func load_highscores() -> Array:
	return read_scores(save_path)


## Static so the title screen can show the best run without instantiating a
## scoring node. Missing or corrupted files read as "no scores yet".
static func read_scores(path := DEFAULT_SAVE_PATH) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return []
	if typeof(json.data) != TYPE_DICTIONARY:
		return []
	var scores = json.data.get("scores", [])
	return scores if typeof(scores) == TYPE_ARRAY else []
