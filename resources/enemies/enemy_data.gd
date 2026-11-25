class_name EnemyData
extends Resource

## One enemy archetype. Behaviour differences are numbers, not subclasses: the
## FSM in Enemy reads these values, so adding a sixth archetype is a new .tres
## plus a spawn character, not a new state machine.

@export var id: StringName = &""
@export var display_name := ""

@export_group("Durability")
@export var max_health := 3
@export var knockback_resistance := 1.0

@export_group("Movement")
@export var move_speed := 90.0
@export var chase_speed := 130.0
@export var patrol_wait := 1.2

@export_group("Senses")
@export var vision_range := 240.0
@export var vision_angle_deg := 110.0
@export var hearing_range := 420.0
@export var reaction_time := 0.3
@export var search_time := 3.5

@export_group("Combat")
@export var weapon_id: StringName = &"pistol"
## Distance at which the enemy stops closing and starts shooting.
@export var attack_range := 200.0
## Preferred stand-off distance for ranged archetypes.
@export var preferred_distance := 140.0
## Backs away when the player gets closer than preferred_distance.
@export var retreats := false
## Added to the weapon's own spread, so archetypes differ in accuracy.
@export var extra_spread := 4.0

@export_group("Presentation")
@export var sprite_scale := 1.0
