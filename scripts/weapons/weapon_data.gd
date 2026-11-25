class_name WeaponData
extends Resource

## Description of one weapon. This is the *only* place weapon numbers live: the
## player and every enemy archetype point at the same resources, so a balance
## change is one edit and cannot drift between factions.
##
## Melee weapons sweep a circle in front of the holder (see WeaponHandler);
## firearms spawn hitscan `Bullet` nodes. Both share damage/knockback, which is
## what lets enemy AI reuse the player's combat code unchanged.

enum Kind { MELEE, FIREARM }

@export var id: StringName = &""
@export var display_name := ""
@export var kind := Kind.MELEE

@export_group("Hit")
@export var damage := 1
@export var knockback := 120.0
## Melee: how far the sweep reaches. Firearm: maximum bullet travel.
@export var reach := 34.0
@export var sound_path := ""

@export_group("Melee")
## Radius multiplier for the swing circle; 0.55 keeps the hitbox readable.
@export var sweep_scale := 0.55

@export_group("Firearm")
@export var ammo_capacity := 0
@export var pellets := 1
@export var spread_degrees := 0.0
@export var reload_time := 1.2
@export var bullet_speed := 1000.0
@export var recoil := 0.0

@export_group("Presentation")
@export var sprite_path := ""
@export var muzzle_offset := 14.0


## Attacks per second. The cooldown is derived from it.
@export var fire_rate := 2.0


## Seconds between attacks.
func cooldown() -> float:
	return 1.0 / maxf(0.1, fire_rate)


func is_firearm() -> bool:
	return kind == Kind.FIREARM


func needs_reload() -> bool:
	return is_firearm() and ammo_capacity > 0


## Display name falls back to the resource id so a missing string is still
## readable in the HUD instead of blank.
func label() -> String:
	return display_name if display_name != "" else String(id)
