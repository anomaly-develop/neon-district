# Phase 7 — Arcade Scoring System

## Goal

Classic arcade scoring on top of the finished combat loop: kills, combos,
multi-kills, end-of-run bonuses, a rank, a results screen and persistent high
scores — with every number tunable.

## Files

| File | Role |
| --- | --- |
| `scripts/scoring/score_config.gd` | `ScoreConfig` resource |
| `resources/scoring/score_config.tres` | the tunable values |
| `scripts/scoring/score_system.gd` | scoring, ranking, persistence |
| `scripts/ui/hud.gd` | score/combo/kills/timer/health/ammo + results |
| `scenes/ui/hud.tscn` | HUD layout |
| `scripts/core/events.gd` | added `enemy_damaged` for accuracy |

## Model

```
kill points   = kill_base × combo multiplier
              + melee_kill_bonus (if the killing weapon is melee)
              + multikill_bonus × (chain − 1)   if within multikill_window
combo         = +1 per kill, decays after combo_window
multiplier    = min(1 + (combo − 1) × combo_step, combo_max)
end bonuses   = (time_par − elapsed) × time_bonus_per_second
              + accuracy_bonus × accuracy
              + no_damage_bonus  (if untouched)
rank          = highest threshold reached
```

Defaults: kill 100, melee +75, multi-kill +50 (2.5 s window), combo step 0.25
capped at ×5, 3 s combo window, par 180 s at 5/s, accuracy 500, no-damage 750,
ranks D/C/B/A/S at 0/3000/6000/9000/12000.

Accuracy is `hits / shots`, where shots are player `weapon_fired` events and hits
are `enemy_damaged` events — so shotgun pellets count individually, which rewards
close range the way the weapon does.

## Persistence

Top five runs are written to `user://highscores.json` as
`{"scores": [{score, rank, kills, time, accuracy}]}`, sorted descending. The path
is an export so tests write to `user://test_highscores.json` instead of the real
file.

## Validation

- The mission has a HUD and a score system.
- A kill scores points and starts a combo; a second kill raises both score and
  combo; shots and hits are counted separately.
- `finish(true)` produces a non-empty rank and writes a high score that can be
  read back; accuracy is non-zero.
- Suite: **217 checks, 0 failed**.

## Limitations / manual checks

- One leaderboard for the whole game, not one per mission.
- No on-screen "new high score" callout.
- The results panel and the moment-to-moment HUD need a visual check at 1920×1080
  and at the 1280×720 window size.
- Score balance (whether an S rank is achievable and how hard) needs real runs.
