class_name Hud
extends CanvasLayer

## Mission HUD and results panel. It reads the ScoreSystem and the player every
## frame and owns no game state, so it can be replaced without touching gameplay.
##
## Buttons raise requests on the event bus instead of calling the scene manager,
## which keeps the HUD usable from any parent screen.

var system: ScoreSystem
var player: Node

var _displayed_score := 0.0
## Labels are rebuilt at 10 Hz instead of every frame: string formatting per frame
## is pure allocation, and nothing here changes faster than the eye can read.
var _refresh_left := 0.0

@onready var score_label: Label = $Score
@onready var combo_label: Label = $Combo
@onready var kills_label: Label = $Kills
@onready var timer_label: Label = $Timer
@onready var status_label: Label = $Status
@onready var objective_label: Label = $Objective
@onready var damage_flash: ColorRect = $DamageFlash
@onready var results: Control = $Results
@onready var result_title: Label = $Results/Center/Panel/Title
@onready var result_rank: Label = $Results/Center/Panel/Rank
@onready var result_score: Label = $Results/Center/Panel/Score
@onready var result_detail: Label = $Results/Center/Panel/Detail
@onready var retry_button: Button = $Results/Center/Panel/Buttons/Retry
@onready var menu_button: Button = $Results/Center/Panel/Buttons/Menu


func _ready() -> void:
	results.visible = false
	damage_flash.color = Color(0.85, 0.1, 0.2, 0.0)
	retry_button.pressed.connect(func() -> void: Events.retry_requested.emit())
	menu_button.pressed.connect(func() -> void: Events.menu_requested.emit())


func bind(score_system: ScoreSystem, player_node: Node) -> void:
	system = score_system
	player = player_node
	results.visible = false
	if system != null and not system.run_finished.is_connected(_on_run_finished):
		system.run_finished.connect(_on_run_finished)


func set_objective(text: String) -> void:
	objective_label.text = text


func _process(delta: float) -> void:
	if system == null:
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = 0.1
	score_label.text = "SCORE %d" % system.score
	timer_label.text = _format_time(system.elapsed)
	kills_label.text = "KILLS %d" % system.kills
	if system.combo > 1:
		combo_label.text = "x%.2f  COMBO %d" % [system.multiplier(), system.combo]
	elif system.combo == 1:
		combo_label.text = "COMBO 1"
	else:
		combo_label.text = ""
	if player != null and is_instance_valid(player):
		var weapon_text := "FISTS"
		if player.weapon_handler != null:
			weapon_text = player.weapon_handler.ammo_text()
		status_label.text = "HP %d/%d    %s" % [player.health, player.max_health, weapon_text]


func flash_damage() -> void:
	damage_flash.color.a = 0.34
	var tween := create_tween()
	tween.tween_property(damage_flash, "color:a", 0.0, 0.42)


func _on_run_finished(summary: Dictionary) -> void:
	results.visible = true
	var success := bool(summary.get("success", false))
	result_title.text = "MISSION COMPLETE" if success else "YOU DIED"
	result_title.add_theme_color_override(
		"font_color", Color(0.25, 0.95, 1.0) if success else Color(1.0, 0.3, 0.45)
	)
	result_rank.text = String(summary.get("rank", "D"))
	result_detail.text = "TIME      %s\nKILLS     %d\nACCURACY  %d%%\nDAMAGE    %d\nBONUSES   %d" % [
		_format_time(float(summary.get("time", 0.0))),
		int(summary.get("kills", 0)),
		int(round(float(summary.get("accuracy", 0.0)) * 100.0)),
		int(summary.get("damage_taken", 0)),
		int(summary.get("time_bonus", 0))
			+ int(summary.get("accuracy_bonus", 0))
			+ int(summary.get("no_damage_bonus", 0)),
	]
	_animate_reveal(int(summary.get("score", 0)))


## Score counts up and the rank pops in, so the result reads as a reveal rather
## than a static wall of text.
func _animate_reveal(target_score: int) -> void:
	_displayed_score = 0.0
	result_score.text = "SCORE 0"
	result_rank.modulate.a = 0.0
	result_rank.scale = Vector2(1.6, 1.6)
	var tween := create_tween()
	tween.tween_method(_set_displayed_score, 0.0, float(target_score), 0.9)
	tween.parallel().tween_property(result_rank, "modulate:a", 1.0, 0.45).set_delay(0.35)
	tween.parallel().tween_property(result_rank, "scale", Vector2.ONE, 0.35).set_delay(0.35)


func _set_displayed_score(value: float) -> void:
	_displayed_score = value
	result_score.text = "SCORE %d" % int(round(value))


func _format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [total / 60, total % 60]
