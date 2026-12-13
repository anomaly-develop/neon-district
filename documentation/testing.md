# Testing guide

Three QA tools live under `tools/`. Run them from the project root after any
code or asset change. Exit code 0 means pass.

## Smoke test (primary gate)

```
godot --headless --path . res://tools/smoke_test.tscn --quit-after 9000
```

**263 checks** covering input map, audio buses, event bus, isometric maths
against the engine, level construction, wall collision, player
movement/aim/health/death, every weapon resource and the full combat loop,
all enemy archetypes, navigation invariants, perception and hearing, enemy
separation, the mission's cast and door/exit flow, settings persistence
including corruption, UI construction, HUD layout at a narrow viewport, and
the menu → mission → pause flow.

Run this before every PR. It is the checklist item in
`.github/PULL_REQUEST_TEMPLATE.md`.

## Benchmark (logic timing)

```
godot --headless --path . res://tools/benchmark.tscn --quit-after 1200
```

Measures logic cost of movement, combat and AI ticks. This is **not** a
frame-rate claim — headless mode has no renderer. Use it to catch accidental
O(n²) regressions in hot paths.

## Visual capture (windowed only)

```
godot --path . res://tools/capture.tscn --quit-after 1200
```

Headless mode has no renderer, so this **must** run windowed. It walks
menu → mission → combat → pause → results and writes one PNG per state under
`D:/tmp/opencode/shots/`. Inspect the images after large presentation or UI
changes.

## Full rebuild (after asset generator changes)

If you touched anything under `tools/generate_*.py`, rebuild resources before
re-testing — see [tools.md](tools.md) for the exact sequence
(`--import`, then the four `build_*.gd` scripts).