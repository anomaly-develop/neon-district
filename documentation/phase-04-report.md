# Phase 4 — Enemy AI

## Goal

Five extensible enemy archetypes with a nine-state FSM, vision with occlusion,
hearing, patrols, navigation that respects walls, and combat through the same
`WeaponHandler` the player uses.

## Files

| File | Role |
| --- | --- |
| `scripts/enemy/enemy.gd` | FSM, perception, movement, death |
| `resources/enemies/enemy_data.gd` | `EnemyData` resource |
| `resources/enemies/*.tres` | 5 generated archetypes |
| `tools/build_enemies.gd` | generates and validates archetypes |
| `scripts/world/nav_grid.gd` | `AStarGrid2D` navigation over walkable cells |
| `scenes/enemies/enemy.tscn` | body, sprite, weapon pivot, hurtbox |

## Decisions

- **AStarGrid2D instead of NavigationAgent2D.** The level is already a cell grid
  and every walkable cell centre is a legal standing position. A* on that grid
  cannot produce a path through a wall *by construction*, needs no bake step, and
  is deterministic enough to assert in a headless test ("every cell on the path
  is walkable"). A baked navigation polygon could not be verified that way.
- **One script, nine state handlers.** The states share perception, movement and
  combat helpers; splitting them into nine classes would spread one behaviour
  across nine files with no reuse. Extensibility comes from `EnemyData`, so a
  sixth archetype is a resource plus a spawn character.
- **Vision is cone + distance + world-raycast.** Mask 1 means walls and props
  occlude sight but actors do not, so enemies do not blind each other.
- **Hearing is an event, not a poll.** `Events.noise_emitted` carries a radius;
  gunshots are loud (800 px), melee is quiet (200 px).

## Archetypes

| Id | HP | Vision | Weapon | Attack range | Behaviour |
| --- | --- | --- | --- | --- | --- |
| guard | 3 | 240 | pistol | 200 | patrols, basic ranged |
| shooter | 3 | 300 | smg | 260 | keeps distance, retreats when rushed |
| heavy | 7 | 220 | shotgun | 170 | slow, tough, high knockback resistance |
| aggressive | 4 | 260 | bat | 46 | fast, closes to melee |
| elite | 5 | 320 | rifle | 300 | best senses, long-range pressure |

## FSM

`IDLE → PATROL → SUSPICIOUS → ALERT → CHASE → ATTACK → RELOAD → SEARCH → DEAD`

- Seeing the player from a calm state goes straight to `ALERT` (reaction delay),
  then `CHASE`; `ATTACK` begins inside the archetype's attack range.
- Losing sight routes through the last known position into `SEARCH`, then back to
  patrol, so enemies sweep where the player was rather than forgetting instantly.
- Taking damage from an unseen shooter sets the last known position to the shot
  origin and alerts the enemy.
- `RELOAD` is entered when a firearm runs dry during `ATTACK`.

## Validation

- All five archetypes load with health, vision, an existing weapon resource and
  existing sprite frames.
- Navigation: 30-cell grid indexes exactly 30 cells; a path exists across open
  ground and starts/ends on the requested cells; **every cell on the path is
  walkable**; with a wall column plus one gap, the path uses the gap and never
  crosses a wall cell.
- Perception: sees a player ahead in range with a clear line; cannot see behind
  itself; a wall blocks sight; a player beyond vision range is not seen.
- Hearing: a gunshot 40 px away moves an idle enemy to `SUSPICIOUS`.
- Death: lethal damage enters `DEAD`, `is_alive()` is false, and
  `Events.enemy_died` fires once carrying the killing weapon id.
- Combat integration: an enemy forced into `ATTACK` damages a real player
  (3 → 1 HP in 24 physics frames).
- Suite at the end of this phase: **186 checks, 0 failed**.

## Bugs found by this phase's tests

1. **Hurtbox offset vs aim point.** Enemies aim at the player's origin, but the
   hurtbox circle sat 6 px below it, so shots passed above the body. Fixed by
   centring both actors' hurtboxes on the origin (the cell centre) and widening
   them to radius 10.
2. **Test area overlapped the Phase 1 arena**, whose walls both pushed the guard
   and blocked line of sight. The AI tests now build their own grid far away.
3. **The suite reported PASS while a section aborted** on a script error. A
   completion sentinel now fails the run if `_check_mission` does not reach its
   end.

## Limitations / manual checks

- Agents do not avoid each other, so two enemies can overlap while pathing.
- Doors only become traversable after the player opens them (by design), so
  enemies in a sealed area wait instead of hunting through a closed door.
- Per-archetype combat feel needs a play test.
