# Phase 3 — Combat System

## Goal

A complete, lethal weapon system shared by the player and (later) enemies:
5 melee weapons, 5 firearms, pickups, throwing, reloading, ammunition, recoil,
hit detection and weapon-specific audio.

## Files

| File | Role |
| --- | --- |
| `scripts/weapons/weapon_data.gd` | `WeaponData` resource (all numbers) |
| `resources/weapons/*.tres` | 11 generated weapons (fists + 10) |
| `tools/build_weapons.gd` | generates and validates the weapon resources |
| `scripts/weapons/weapon_handler.gd` | shared combat component |
| `scripts/combat/bullet.gd` + `scenes/projectiles/bullet.tscn` | hitscan projectile |
| `scripts/weapons/weapon_pickup.gd` + `scenes/weapons/weapon_pickup.tscn` | ground and thrown weapons |
| `scripts/effects/effects.gd` | muzzle flash, impact spark, positional impact tick |
| `tools/generate_combat_assets.py` | weapon sprites + 18 synthesised WAVs |

## Decisions

- **One handler, both factions.** `WeaponHandler` owns cooldown, ammo, reload,
  swing, bullets, drop, throw and holster. The owner only decides *when* to call
  `try_attack` and in which direction, which is what lets the AI reuse the exact
  player combat rules.
- **Hitscan-by-raycast bullets.** At 1100 px/s a bullet moves ~18 px per frame,
  wider than a 10 px hurtbox, so an `Area2D` would tunnel. Each step raycasts
  from the current position to the next, giving exact impact points.
- **Melee is a shape query plus a line check.** A circle in front of the holder
  finds candidates; a world-layer raycast then rejects hits through wall corners.
- **Throwing costs the weapon.** RMB converts the equipped weapon into a flying
  pickup that damages the first actor it hits, then settles as loot. That is the
  risk/reward loop of the reference game, not an extra system.
- **Collision masks encode the faction rule.** Player shots hit world+enemy,
  enemy shots hit world+player, so nobody can shoot themselves or their allies.

## Weapon table (generated)

| Weapon | Kind | Damage | Rate | Reach | Notes |
| --- | --- | --- | --- | --- | --- |
| Fists | melee | 1 | 2.2/s | 28 | always available (Space) |
| Knife | melee | 3 | 2.6/s | 30 | one-shots guards |
| Katana | melee | 3 | 2.0/s | 42 | longest blade |
| Bat | melee | 2 | 1.6/s | 38 | 260 knockback |
| Pipe | melee | 2 | 1.7/s | 36 | 220 knockback |
| Axe | melee | 3 | 1.2/s | 40 | 300 knockback |
| Pistol | gun | 2 | 4.0/s | 520 | 12 rounds, 1.1 s reload |
| Revolver | gun | 3 | 2.2/s | 620 | 6 rounds, 1.6 s |
| Shotgun | gun | 1×7 | 1.1/s | 300 | 6 shells, 10° spread |
| SMG | gun | 1 | 11.0/s | 420 | 30 rounds, 5° spread |
| Rifle | gun | 2 | 7.0/s | 600 | 25 rounds, 3° spread |

## Validation

- All 11 resources load; each has positive damage/rate/reach, an existing sound
  and sprite, and firearms have a magazine and reload time.
- Firing spends exactly one round, spawns exactly one bullet, and the fire rate
  rejects an immediate second shot.
- A launched bullet damages a real enemy-layer body (asserted with a directly
  launched bullet so the check cannot be perturbed by the aiming pivot).
- The knife sweep deals its 3 damage and passes its 120 knockback.
- Reload refills the magazine; an empty gun refuses to fire and emits `dry_fire`.
- The shotgun spawns exactly 7 pellets.
- Pickup equips on touch and keeps its remaining ammo; drop and throw both clear
  the slot and spawn a pickup; holster/unholster restores the weapon and ammo.
- Suite at the end of this phase: **148 checks, 0 failed**.

## Bugs found by this phase's tests

1. `LAYER_WORLD` was used by the new melee line check but never declared, which
   failed compilation of the handler, then the player, then every AI test.
2. Bullets that stepped *inside* a target reported no hit, because Godot ignores
   rays that start inside a shape by default. Fixed with `hit_from_inside`.

## Limitations / manual checks

- Weapon audio is synthesised placeholder; balance of the mix needs a human ear.
- No per-weapon visual recoil animation; only the camera shake and pivot rotation.
- Firing feel (rate, spread, lethality) needs a play test.
