# Tools index

Everything under `tools/` is either a Python asset generator or a Godot-side
utility. Run commands from the project root.

## Python asset generators

These write PNG/WAV/JSON under `assets/`. Image generators need Pillow:

```
pip install -r tools/requirements.txt
```

| Tool | Command | Output |
| --- | --- | --- |
| Placeholder art | `python tools/generate_placeholder_art.py` | tiles, props |
| Character art | `python tools/generate_character_art.py` | six 9-frame sheets |
| Combat assets | `python tools/generate_combat_assets.py` | weapon sprites, 18 WAVs, flash/spark/light/rain |
| Audio extras | `python tools/generate_audio_extras.py` | music, ambience, footsteps, UI, alert (stdlib-only) |
| VFX assets | `python tools/generate_vfx_assets.py` | glow and vignette textures |
| Icon | `python tools/generate_icon.py` | application icon |

## Godot resource builders

Run after the generators (and after `--import` if assets changed):

```
godot --headless --path . --import
godot --headless --path . --script tools/build_tileset.gd
godot --headless --path . --script tools/build_sprite_frames.gd
godot --headless --path . --script tools/build_weapons.gd
godot --headless --path . --script tools/build_enemies.gd
```

| Tool | Writes |
| --- | --- |
| `build_tileset.gd` | `resources/tileset.tres` |
| `build_sprite_frames.gd` | sprite-frame resources for characters and effects |
| `build_weapons.gd` | `WeaponData` resources for all 10 weapons |
| `build_enemies.gd` | enemy archetype resources |

## Project setup

```
godot --headless --path . --script tools/setup_project.gd
```

Writes input actions, audio buses, physics layer names, autoloads and
application metadata into `project.godot`.

## Tests and QA

| Tool | Command | Notes |
| --- | --- | --- |
| Smoke test | `godot --headless --path . res://tools/smoke_test.tscn --quit-after 9000` | exit 0 = pass; 263 checks |
| Benchmark | `godot --headless --path . res://tools/benchmark.tscn --quit-after 1200` | logic timing, not FPS |
| Capture | `godot --path . res://tools/capture.tscn --quit-after 1200` | windowed; writes PNGs to `D:/tmp/opencode/shots/` |

See [testing.md](testing.md) for the full workflow.