# Contributing

Thanks for helping improve NEON DISTRICT. This project is a Godot 4.7.2 +
GDScript arcade shooter with a fully generated asset pipeline and a 263-check
smoke suite.

## Ground rules

- **Godot 4.7.2** — do not bump the engine version in `project.godot`.
- **Generated assets only** — art and audio come from `tools/generate_*.py`.
  Do not commit third-party asset packs.
- **One concern per PR** — docs, tooling, or behaviour; not a mix.
- **Smoke test must pass** before opening a PR (see below).

## Development setup

```
git clone https://github.com/anomaly-develop/neon-district.git
cd neon-district
```

On Windows, `PLAY.bat` finds a Godot executable and launches the project.
Otherwise open the folder in Godot 4.7.2 or run `godot --path .`.

Python generators need Pillow once:

```
pip install -r tools/requirements.txt
```

## Workflow

1. Branch from `main`: `git checkout -b <topic>`.
2. Make the change. Keep diffs minimal and focused.
3. Run the smoke test:

   ```
   godot --headless --path . res://tools/smoke_test.tscn --quit-after 9000
   ```

   Exit code 0 = pass. See [testing.md](documentation/testing.md) for the
   benchmark and visual-capture tools.
4. Update docs if behaviour, layout, or commands changed (README,
   `documentation/tools.md`, `documentation/testing.md`).
5. Open a PR using the template. Fill in What / Why and tick the checklist.

## Asset pipeline changes

If you modify a `tools/generate_*.py` script, regenerate outputs and rebuild
resources before testing:

```
python tools/<generator>.py
godot --headless --path . --import
godot --headless --path . --script tools/build_tileset.gd
godot --headless --path . --script tools/build_sprite_frames.gd
godot --headless --path . --script tools/build_weapons.gd
godot --headless --path . --script tools/build_enemies.gd
```

Full command reference: [tools.md](documentation/tools.md).

## Style

- **GDScript** — tabs for indentation, typed signals/returns where practical,
  snake_case for functions and variables, PascalCase for classes.
- **Python** — tabs to match the existing generators, PEP 8 naming.
- **Markdown** — wrap prose near 80 columns; prefer tables for lists of
  commands.

## Reporting issues

Open a GitHub issue with:

- What you expected vs what happened
- Steps to reproduce
- Godot version and OS