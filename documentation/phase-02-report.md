# Phase 2 — Player Controller

## Goal

Turn the Phase 1 debug mover into a real player: isometric movement, mouse aim,
health, death, and animation, without disturbing the Phase 1 arena or its tests.

## Files

| File | Role |
| --- | --- |
| `scripts/player/player.gd` | `CharacterBody2D` controller, health, death, aim |
| `scenes/player/player.tscn` | body, sprite, aim pivot, hurtbox |
| `scripts/core/events.gd` | `Events` autoload (signal bus) |
| `tools/generate_character_art.py` | procedural character sheets |
| `tools/build_sprite_frames.gd` | sheet → `SpriteFrames` resources |
| `resources/sprites/player_frames.tres` | generated animations |
| `tools/setup_project.gd` | physics layer names, new actions, autoload |

## Decisions

- **Screen-space input.** WASD moves up/down/left/right *on screen*, matching how
  the isometric map is drawn and aimed at. Input is never converted into grid
  axes, so aiming and moving stay in the same space.
- **No acceleration ramp.** Velocity is set directly each physics frame. The
  reference game is arcade-snappy; a ramp made aiming feel sluggish in play.
- **Hurtbox centred on the origin.** The origin is the cell centre. An earlier
  version offset the circle 6 px downward, which caused a real bug in Phase 4
  (enemy shots systematically passed above the player); see phase-04-report.md.
- **Collision is world-only.** The player masks layer `world`; contact damage is
  bullets and melee queries. Actors do not shove each other, so crowding cannot
  push the player into geometry.
- **Camera lives in the level, not in the player.** `follow_camera.gd` already
  owned smoothing and world bounds from Phase 1; Phase 2 only added a
  trauma-style `add_shake` hook that defaults to zero.

## Validation

- `player.tscn` instantiates headless; is a `CharacterBody2D` on layer 2, mask 1.
- Starts at 3/3 health; idle, walk and death animations all have frames; death
  does not loop.
- 12 physics frames of `move_right` produce 28.4 px of +X travel and 0.00 px of
  Y drift.
- Diagonal input produces exactly 155.0 px/s, i.e. the same as cardinal movement.
- Aim: pivot rotation reaches −π/2 for an upward target (asserted by calling the
  rotation step directly, because `process_frame` resumes before the node's own
  `_process` and the first version of the test read a one-frame-stale angle).
- Aiming left flips both the weapon visual and the character sprite.
- A hit lands, the second immediate hit is blocked by the 0.65 s invulnerability
  window, and lethal damage enters the dead state, disables the hurtbox and hides
  the weapon.
- Suite at the end of this phase: **75 checks, 0 failed**.

## Limitations / manual checks

- Art is procedural placeholder: 2 idle frames, 4 walk, 3 death. Needs an artist
  pass (Phase 6 keeps the contract, not the art).
- Feel of the 155 px/s speed and 0.65 s invulnerability needs a human play test;
  the suite only proves the mechanics.
