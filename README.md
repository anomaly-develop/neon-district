# NEON DISTRICT

An isometric cyberpunk arcade shooter built with **Godot 4.7.2** and GDScript.
One mission, one night market, one way out — fast, lethal, and scored like an
arcade cabinet.

Current state: **263 automated checks, 0 failures**, clean boot. The Windows
executable is configured but **not built** — see [Release status](#release-status).

## Contents

- [Play it](#play-it)
- [Systems](#systems)
- [Project layout](#project-layout)
- [Asset pipeline](#asset-pipeline)
- [Tests](#tests)
- [Documentation](#documentation)
- [Release status](#release-status)
- [Known limitations](#known-limitations)

## Play it

```
godot --path .
```

On Windows, `PLAY.bat` finds a Godot 4.7.2 executable (PATH, winget, or a local
copy) and launches the project for you.

`scenes/main/main.tscn` boots the game root: title screen → mission briefing →
NEON MARKET.

`scenes/levels/iso_test_arena.tscn` is the Phase 1 debug arena: a small ASCII
map with a live overlay (player/mouse cell, iso parity error, tile counts).
**F1** toggles the overlay, **Esc** quits.

| Input | Action |
| --- | --- |
| WASD / arrows | move (screen-space, normalised diagonals) |
| Mouse | aim |
| Left mouse | attack (shoot or swing) |
| Right mouse | throw the current weapon |
| Space | punch (works while holding a gun) |
| R | reload |
| G | drop weapon |
| Q / wheel | holster or draw |
| E | open a nearby door |
| Esc | pause |
| F5 | restart the mission |

Reach the exit to finish. Two or three hits kill you; one good swing kills them.

## Systems

- **Player** — `CharacterBody2D`, acceleration ramp (full speed ~0.1 s), mouse
  aim, 3 HP, 0.65 s invulnerability, death and quick retry.
- **Combat** — 10 weapons plus fists, all numbers in generated `WeaponData`
  resources. One `WeaponHandler` serves player and AI: cooldown, ammo, reload,
  melee sweep, hitscan bullets, drop, throw, holster. Bullets raycast per frame so
  they cannot tunnel; melee rejects hits through wall corners.
- **Enemies** — five archetypes over a nine-state FSM, cone vision with wall
  occlusion, gunshot hearing, patrols, last-known-position search, reload, local
  separation. Navigation is `AStarGrid2D` over walkable cells, so a path cannot
  contain a wall cell.
- **Mission** — ASCII-authored 28×18 level: 209 walls, 272 floor/prop cells,
  7 enemies, 6 weapons, 2 doors, 1 exit. Doors gate progression and rebuild the
  navigation grid when opened.
- **Presentation** — night colour grade, neon sign lights with `NeonFlicker`
  (dual-sine wobble, per-light phase), screen vignette and soft glow pools from
  generated VFX textures, camera-following rain, muzzle flashes, impact sparks,
  blood, recoil-scaled screen shake, generated music and ambience.
- **Scoring** — kills, melee and multi-kill bonuses, combo multiplier, time,
  accuracy and no-damage bonuses, D→S ranks, top-five persistence.
- **UI** — title screen, briefing, HUD, pause, settings, credits, animated
  results with retry.

## Project layout

```
assets/            generated art and audio (PNG, WAV, JSON manifests)
documentation/     architecture, asset spec, phase reports 01-10
release/           README.txt, LICENSES.txt, export target (exe pending)
resources/         TileSet, weapon/enemy/score resources, sprite frames, bus layout
scenes/            main, levels, player, enemies, weapons, projectiles, effects, ui
scripts/           combat, core, effects, enemy, environment, levels, main,
                   managers, player, scoring, ui, weapons, world
tools/             asset generators (Python), resource builders (GDScript),
                   setup_project, smoke test, benchmark, capture harness
```

## Asset pipeline

All art and audio is generated, so nothing depends on an external pack and every
asset can be rebuilt from source.

The image generators need Pillow (`pip install -r tools/requirements.txt`);
`generate_audio_extras.py` is stdlib-only:

```
python tools/generate_placeholder_art.py    # tiles and props
python tools/generate_character_art.py      # six character sheets
python tools/generate_combat_assets.py      # weapon sprites, weapon/impact audio, effects
python tools/generate_audio_extras.py       # music, ambience, footsteps, UI, alert
python tools/generate_vfx_assets.py         # glow and vignette effect textures
python tools/generate_icon.py               # application icon
```

Then the Godot-side builders:

```
godot --headless --path . --import
godot --headless --path . --script tools/build_tileset.gd
godot --headless --path . --script tools/build_sprite_frames.gd
godot --headless --path . --script tools/build_weapons.gd
godot --headless --path . --script tools/build_enemies.gd
```

`tools/setup_project.gd` writes input actions, audio buses, physics layer names,
autoloads and application metadata into `project.godot`.

## Tests

```
godot --headless --path . res://tools/smoke_test.tscn --quit-after 9000
```

Exit code 0 on pass, 1 on failure. **263 checks** cover: input map, audio buses,
event bus, isometric maths against the engine, level construction, wall collision,
player movement/aim/health/death, every weapon resource and the full combat loop,
all enemy archetypes, navigation invariants, perception and hearing, enemy
separation, the mission's cast and door/exit flow, settings persistence including
corruption, UI construction, HUD layout at a narrow viewport, and the
menu → mission → pause flow.

Logic benchmark (not a frame-rate claim):

```
godot --headless --path . res://tools/benchmark.tscn --quit-after 1200
```

Visual capture (windowed; headless has no renderer):

```
godot --path . res://tools/capture.tscn --quit-after 1200
```

Walks menu → mission → combat → pause → results and writes a PNG per state
under `D:/tmp/opencode/shots/`.

## Documentation

- [Technical architecture](documentation/technical-architecture.md)
- [Asset specification](documentation/asset-spec.md)
- [Tools index](documentation/tools.md)
- [Testing guide](documentation/testing.md)
- Phase reports:
  - [01 — isometric foundation](documentation/phase-01-report.md): grid, collision,
    depth sorting, movement, camera, and the debug arena.
  - [02 — Player controller](documentation/phase-02-report.md): isometric
    movement, mouse aim, health, death, and animation.
  - [03 — Combat system](documentation/phase-03-report.md): 10 weapons, shared
    `WeaponHandler`, pickups, throw, reload, hitscan, and melee sweep.
  - [04 — Enemy AI](documentation/phase-04-report.md): five archetypes,
    nine-state FSM, vision/hearing, patrols, and wall-respecting navigation.
  - [05 — Level design: NEON MARKET](documentation/phase-05-report.md): ASCII
    28×18 mission, spawns, doors, exit, and fail/complete loop.
  - [06 — Art and visual effects](documentation/phase-06-report.md): generated
    character sheets, weapon sprites, rain, flashes, sparks, and night grade.
  - [07 — Arcade scoring](documentation/phase-07-report.md): kills, combos,
    multi-kills, bonuses, ranks, results, and persistent high scores.
  - [08 — Polish, balancing, QA](documentation/phase-08-report.md): movement
    ramp, knockback, damage feedback, weapon balance, and 263 smoke checks.
  - [09 — UI/UX and audio](documentation/phase-09-report.md): title, briefing,
    pause, settings, credits, results, and readable HUD.
  - [10 — Optimisation and release](documentation/phase-10-report.md): hot-path
    audit, Windows export preset, and remaining manual build steps.

## Release status

`export_presets.cfg` defines a Windows Desktop preset (x86_64, embedded PCK,
generated icon, `release/NEON_DISTRICT.exe`). Resource packaging is verified —
`--export-pack` produces a 0.46 MB pack containing every scene, audio file and
resource.

The executable itself is **not built**: the Godot export templates for 4.7.2 are
not installed on this machine, and the 1.28 GB template download measured at
~111 KB/s. Exact installation steps are in
[phase-10-report.md](documentation/phase-10-report.md#manual-steps-to-finish-the-build).

## Known limitations

- One mission; no level select, mid-run save, or "Continue" entry.
- Art and audio are procedural placeholders intended for a production pass.
- Enemies separate locally but do not coordinate as a squad.
- Leaderboard is global, not per mission.
- No gamepad support.
- Interactive and GPU performance testing has not been performed.
