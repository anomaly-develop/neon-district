# Phase 6 — Art and Visual Effects

## Goal

Give the game its night-market identity — dark foundations, neon magenta and
cyan, rain — and the combat feedback that makes hits readable, without letting
missing art block gameplay.

## Files

| File | Role |
| --- | --- |
| `tools/generate_character_art.py` | player + 5 enemy sheets (9 frames each) |
| `tools/generate_combat_assets.py` | weapon sprites, 18 WAVs, flash/spark/light/rain |
| `scenes/effects/rain.tscn` | camera-following `CPUParticles2D` rain |
| `scripts/effects/effects.gd` | muzzle flash, impact, blood |
| `scripts/world/follow_camera.gd` | trauma-style screen shake |
| `scenes/levels/neon_market.tscn` | `CanvasModulate` night grade |
| `scripts/levels/level_builder.gd` | neon signs emit `PointLight2D` |

## What is in place

- **Characters**: one 24×40 frame contract (feet at 12,38) for all six actors,
  colour-coded uniforms: cyan visor for the player, amber guards, teal shooters,
  red heavies, magenta aggressors, white elites.
- **Weapons**: ten 30×12 sprites, grip at the left edge so one pivot rotation
  serves every weapon.
- **Night grade**: `CanvasModulate` at `(0.52, 0.58, 0.8)` darkens the level;
  the HUD is a separate canvas and stays readable.
- **Neon light**: every `s` sign prop gets a magenta `PointLight2D` using a
  generated radial gradient, so the street has colour pools without hand-placed
  lights.
- **Rain**: 240 streak particles, 900 px/s² gravity, emitted in a box that follows
  the camera, so it always covers the view.
- **Feedback**: muzzle flash (0.07 s), impact spark plus a positional tick,
  six-piece blood burst on death, and screen shake scaled by the weapon's recoil
  for player shots and fixed for kills.

## Validation

- The mission applies a `CanvasModulate`.
- A `CPUParticles2D` rain emitter exists with a non-zero particle amount.
- At least one `PointLight2D` exists (one per neon sign).
- `add_shake(4.0)` is accepted and reported by the camera.
- The suite still passes with the new assets: **217 checks, 0 failed**.

## Limitations / manual checks

- All art is procedural placeholder in the correct dimensions and palette. It
  needs a real pixel-art pass; the frame contract (24×40, feet at 12,38, 9 frames:
  2 idle / 4 walk / 3 death) is what a replacement must honour.
- No per-weapon shooting or melee animation frames; the weapon sprite rotates and
  the muzzle flashes instead.
- Visual quality — readability of enemies against the night grade, rain density,
  light intensity — requires looking at the game, not the test log.
- Audio levels are set on the `SFX` bus but the mix needs a human ear.
