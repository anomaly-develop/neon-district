# Phase 9 — UI/UX and Audio Presentation

## Goal

Turn the HUD-only prototype into a coherent product: title screen, briefing,
pause, settings, credits, results, and a HUD that reads at a glance.

## Files

| File | Role |
| --- | --- |
| `scripts/main/game_root.gd` | screen manager and flow owner |
| `scenes/main/main.tscn` | game root, overlays, fade |
| `scripts/core/settings.gd` | persisted settings + application |
| `scripts/ui/ui_theme.gd` | shared theme, styleboxes, widget factories |
| `scripts/ui/main_menu.gd` + scene | title screen |
| `scripts/ui/mission_briefing.gd` + scene | mission briefing |
| `scripts/ui/pause_menu.gd` + scene | pause overlay |
| `scripts/ui/settings_menu.gd` + scene | graphics/audio/gameplay settings |
| `scripts/ui/credits_panel.gd` + scene | credits |
| `scripts/ui/hud.gd` + scene | mission HUD and results |
| `scripts/core/audio_tools.gd` | looped streams, one-shot playback |

## Flow

```
MainMenu → MissionBriefing → NeonMarket → (results overlay)
      ↑            ↑                 |
      └── settings / credits ────────┘
```

`GameRoot` swaps screens behind a 0.16 s fade and connects screens by signal name
(`new_game_requested`, `begin_requested`, `back_requested`, `settings_requested`,
`credits_requested`, `quit_requested`), so a new screen only declares what it
emits. HUD and pause buttons raise `Events.retry_requested` / `menu_requested`,
which the root handles — no screen holds a reference to the manager.

## Pause correctness

| Node | Process mode | Result |
| --- | --- | --- |
| `Main` (GameRoot) | ALWAYS | still receives the pause key |
| `Screen` (mission) | PAUSABLE | enemies, bullets, timers, scoring clock stop |
| Overlays | ALWAYS | pause/settings/credits stay clickable |

This is the part that usually breaks: if the root inherits PAUSABLE the pause key
stops working; if the screen inherits ALWAYS the game keeps simulating behind the
menu. Both are asserted.

## Settings

`user://settings.cfg` via `ConfigFile`, applied on load and on every change:

- Master / Music / SFX / Ambience volumes → bus volume and mute.
- Fullscreen, VSync, Resolution (1280×720, 1600×900, 1920×1080) → DisplayServer.
- Camera look-ahead → the camera rig's lead factor. Absolute mouse aiming has no
  sensitivity concept, so the control is named for its real effect.
- Screen shake → the camera ignores shake impulses.
- Visual effects → rain visibility and blood.

A missing file means first launch (defaults). A file that exists but cannot be
parsed, or lacks the audio section, restores defaults explicitly.

## HUD and results

- Anchored corners: score/combo top-left, kills/timer top-right, health/ammo and
  the control hint bottom-left, objective centred. Nothing sits in the play area.
- Damage flash, combo multiplier, objective line, weapon + ammo readout.
- Results panel: rank reveal (scale + fade), score count-up, time, kills,
  accuracy, damage and bonuses, plus Retry and Main Menu buttons.
- The world freezes behind the results (actors stop, bullets clear) without
  pausing the tree, so the buttons stay live.

## Menu presentation

Dark navy plate, neon streaks drifting across the backdrop, dust particles, a
letter-spaced title pulsing between 82% and 100% opacity, and buttons that turn
magenta on hover with a soft click. The best saved run is shown when one exists.
No "Continue" entry: there is no mid-run save, so the control would be dead.

## Validation

- Settings round-trip for volume, camera lead, shake and resolution; corrupted
  file restores defaults; high scores survive a corrupt file.
- Theme builds with styleboxes for normal/hover.
- All five UI scenes load; the menu exposes exactly four actions; pause menu is
  ALWAYS and offers four actions; briefing names the mission.
- Flow: root boots into the menu, starts the mission, pauses and resumes.
- Suite at the end of this phase: **253 checks, 0 failed**.

## Limitations

- No gamepad navigation; keyboard/mouse only.
- Menu animation is tween-driven, not a shader; it is cheap but simple.
- The results panel is a HUD overlay rather than a separate scene.
