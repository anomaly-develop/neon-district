# Phase 8 — Gameplay Polish, Balancing and QA

## Goal

Make the existing systems feel good and behave predictably, without weakening the
fast, lethal arcade identity. Every change below is a value or a small behaviour
tweak; no system was replaced.

## 8.1 Gameplay feel

| Change | Before | After | Why |
| --- | --- | --- | --- |
| Movement ramp | velocity set directly | accel 1500, decel 2100 px/s² | full speed in ~0.1 s keeps the snap but removes the ice-slide |
| Knockback | folded into velocity | tracked separately, decays at 900 px/s² | a hit is no longer cancelled by movement input |
| Footsteps | none | 0.28 s interval, ±8% pitch, -14 dB | movement feedback without noise clutter |
| Damage feedback | blink only | red vignette pulse + 3.2 shake | a hit must be felt, not inferred |
| Death | death anim | death anim + pitched-down sting + frozen world | clear failure beat, instant retry |
| Screen shake | fixed per event | scaled by weapon recoil | shotgun thumps, SMG does not |

Player health stays at 3 and no enemy gained health, so time-to-kill is unchanged.

## 8.2 Weapon balancing

| Weapon | Change | Rationale |
| --- | --- | --- |
| Knife | rate 2.6 → 3.0 | fastest blade, shortest reach |
| Katana | rate 2.0 → 1.8 | long reach costs swing speed |
| Baseball bat | damage 2 → 3, rate 1.6 → 1.3 | "slow but powerful" was neither |
| Metal pipe | rate 1.7 → 2.0 | the middle ground between knife and bat |
| Revolver | damage 3 → 4 | 6 rounds must beat the 12-round pistol per shot |
| Shotgun | spread 10° → 9° | tighter cone so close range is reliably lethal |

Unchanged: pistol (2/4.0/12), SMG (1/11.0/30), rifle (2/7.0/25), axe (3/1.2).

Roles now: knife = speed, katana = reach, bat = burst, pipe = balance, axe =
crowd knockback; pistol = reliable, revolver = precision burst, shotgun = close,
SMG = suppression, rifle = mid-range workhorse.

## 8.3 Enemy AI

- **Local separation.** Agents mask only the world layer, so they never collided
  with each other and stacked on one cell. A steering push (26 px radius, 115 px/s
  weight, evaluated at 8 Hz) is added to velocity before `move_and_slide`, so
  walls still win: separation cannot push an enemy through geometry.
- **Degenerate case fixed.** Two enemies at *exactly* the same position have no
  direction to push along; a deterministic per-instance fallback angle breaks the
  tie. This is the case that matters for shared spawn cells.
- **Alert audio.** Entering `ALERT` plays a short two-tone cue at -10 dB, so the
  player hears a room wake up.
- Detection, reaction, accuracy, patrol, search, attack and reload behaviour were
  reviewed and left as tuned in Phase 4; the numbers already produce readable
  archetypes.

## 8.4 Level

- Added a knife next to the player spawn: the first room is now survivable
  unarmed, and the opening 20 seconds teach melee before gunfire.
- Doors remain the only progression gate (A → B → C); both are reachable from
  the open side and open with `E` from 48 px.
- Exit reachability and door order were re-verified by the mission test.

## 8.5 Visual readability

- Soft shadow ellipse under the player and every enemy, so actors sit *on* the
  floor instead of floating over the night grade.
- Bullet tracers widened to 2.5 px and brightened; enemy tracers are distinctly
  red so incoming fire is never mistaken for outgoing.
- Damage vignette and shake communicate hits without obscuring the fight.

## 8.6 Audio

Eight new procedurally generated files:

| File | Use |
| --- | --- |
| `footstep.wav` | player movement, -14 dB, pitch jitter |
| `alert.wav` | enemy detection cue |
| `ui_hover.wav` / `ui_click.wav` / `ui_confirm.wav` | interface feedback |
| `ambience_rain.wav` | mission bed, -15 dB |
| `music_menu.wav` | title theme, -13 dB |
| `music_combat.wav` | mission theme, -10 dB |

Music is 8 dB under SFX by default, and the settings menu scales each bus
independently on top of that.

## 8.7 QA

Automated: **226 checks, 0 failed** at the end of this phase. New checks cover
the movement ramp, weapon role separation, enemy separation, and the "separation
never leaves the walkable grid" invariant.

Manual testing status: not performed. There is no interactive display in this
environment, so feel, mix and readability remain unverified by a human.
