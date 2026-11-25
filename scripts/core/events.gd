extends Node

## Cross-system event bus.
##
## WHY THIS EXISTS
## ---------------
## Combat, AI, scoring, audio and the HUD are independent systems that all need
## to know when something happened, but must not hold references to each other
## (an enemy should not need to know that a scoreboard exists).
##
## Emitters call `Events.enemy_died.emit(...)`; interested systems connect to the
## signal. Nothing is stored here, so this introduces no gameplay state: it is a
## routing table, not a manager.

## Any sound that AI can hear. `loudness` is in pixels: enemies inside that
## radius investigate the position.
signal noise_emitted(origin: Vector2, loudness: float, source: Node)

## A weapon was discharged. Separate from noise_emitted so the HUD and the audio
## layer can react without re-deriving whether the shot was heard.
signal weapon_fired(shooter: Node, origin: Vector2, loudness: float)

## `killer` may be null (environmental or unknown kill).
signal enemy_died(enemy: Node, killer: Node, weapon_id: StringName)

## Damage actually applied to an enemy. Accuracy is hits / shots.
signal enemy_damaged(enemy: Node, amount: int, weapon_id: StringName)

signal player_damaged(amount: int, remaining: int)
signal player_died

## Mission flow.
signal mission_started
signal mission_completed(summary: Dictionary)
signal mission_failed(reason: String)

## Scoring/HUD notifications.
signal score_changed(total: int)
signal combo_changed(combo: int, time_left: float)
signal kill_registered(total_kills: int, points: int)

## Flow requests raised by the HUD or the pause menu and handled by the game root,
## so no screen needs a reference to the screen manager.
signal retry_requested
signal menu_requested
signal resume_requested
signal briefing_finished
