# Technical architecture

Phase 1 establishes the rules the rest of the game is built on. This document states the decisions, why they were made,
and which invariants later phases must not break.

## 1. Project configuration

| Setting | Value | Why |
| --- | --- | --- |
| `config/name` | Neon District | — |
| Main scene | `res://scenes/main/main.tscn` | one entry point that instances a level |
| Features | `4.7`, `GL Compatibility` | 2D-only game; the compatibility renderer starts fast and runs everywhere |
| Viewport | 1920x1080 | authoring/design resolution |
| Window override | 1280x720 | comfortable default on a 1080p screen |
| Stretch | `canvas_items` + `expand` | UI scales with the window, extra space is revealed rather than letterboxed |
| Texture filter | nearest (`default_texture_filter = 0`) | non-negotiable for pixel art |
| Pixel snap | `snap_2d_transforms_to_pixel = true` | keeps sprites from shimmering between texels |
| Clear colour | `0.027, 0.031, 0.059` | near-black blue, matches the void palette |
| 2D gravity | `0.0` | top-down; nothing should fall |
| Autoload | `Iso` → `scripts/world/iso.gd` | one global place for isometric maths |

No physics layers have been renamed yet; everything solid is on layer 1 for now (see [§9](#9-what-later-phases-must-not-break)).

## 2. Coordinate model

**World space is already projected isometric space.** A cell's world position is the on-screen centre of its diamond,
which is exactly what `TileMapLayer.map_to_local()` returns. `+X` is right on screen, `+Y` is down on screen.

```
cell_to_local(c) = ( (c.x - c.y) * 32 + 32,
                     (c.x + c.y) * 16 + 16 )
```

That single decision cascades:

- **Input stays in screen axes.** `Input.get_vector("move_left","move_right","move_up","move_down")` gives a screen-space
  vector; `W` moves up the screen. On an isometric floor this *looks* diagonal in cell terms, which is what players
  expect from this camera.
- **Aiming is a screen-space vector.** `get_global_mouse_position() - global_position`, normalized. No inverse projection
  needed, so bullets, melee arcs and aim lines are all trivial.
- **Only tile art, tile shape and collision polygons care about 2:1 projection**, and the engine applies those.

### Why `TILE_LAYOUT_DIAMOND_DOWN`

`TileMapLayer.map_to_local()` changes layout with the TileSet's `tile_layout`. Measured on 4.7.2, tile 64x32:

| Layout | Result for `(0,0) (1,0) (0,1) (1,1) (2,1)` |
| --- | --- |
| `TILE_LAYOUT_STACKED` | `(0,0) (64,0) (0,32) (64,32) (128,32)` — a brick grid, rows 32 apart, not a diamond |
| `TILE_LAYOUT_DIAMOND_DOWN` | `(32,16) (64,32) (0,32) (32,48) (64,64)` — the 2:1 diamond, offset by half a cell |

Only `DIAMOND_DOWN` matches the projection, so `iso.gd` carries the same half-cell offset `(32,16)` and the TileSet is
built with `TILE_LAYOUT_DIAMOND_DOWN`. Using `STACKED` produced a **1319.3938 px** divergence between `Iso.cell_to_local()`
and the engine in the first acceptance run — the test caught it, which is why the parity check exists.

The pair is asserted, not assumed:

```gdscript
Iso.cell_to_local(cell) == floor_layer.map_to_local(cell)   # max error 0.0000 px, 3 cells
Iso.local_to_cell(Iso.cell_to_local(cell)) == cell          # exact round trip
```

`Iso` API: `cell_to_local`, `local_to_cell`, `world_to_cell(world, layer)`, `cell_to_world(cell, layer)`,
`snap_to_cell`, `cell_direction`. Layer-aware variants go through the layer's own transform, so moving or scaling a level
cannot desynchronise them.

## 3. Rendering and depth

```
IsoTestArena (Node2D)
└── World (y_sort_enabled)          sorts walls, props and actors together
    ├── FloorLayer  (z_index -5)    never Y-sorted; floors are always underneath
    ├── WallLayer   (y_sort_enabled)
    ├── Props       (y_sort_enabled)
    └── Actors      (y_sort_enabled)
```

- **`y_sort_origin = 16`** on wall tiles moves the sort key from the tile centre to the footprint centre. Without it a
  wall sorts 48 px too high (for a 96 px tall tile) and draws in front of things it should be behind.
- **Walls must be P-sorted per tile**, not as one blob: a 22x18 room has walls at many depths, so each tile sorts on its
  own footprint row.
- **Floors are never Y-sorted** — a floor diamond that sorted against the player would punch holes in the ground.
- **Actors anchor at their feet** (`debug_mover.gd::_anchor_sprite_to_feet`), which is the same point the sort key uses.

## 4. TileSet pipeline

`resources/tilesets/iso_tileset.tres` is **generated**, never hand-edited:

1. `python tools/generate_placeholder_art.py` writes the PNGs plus `tileset_manifest.json` (sizes, solidity, radius,
   palette).
2. `tools/build_tileset.gd` creates a `TileSet` (tile size 64x32, `TILE_SHAPE_ISOMETRIC`, `TILE_LAYOUT_DIAMOND_DOWN`),
   adds one `TileSetAtlasSource` per PNG with `texture_region_size` equal to the full image, sets `resource_name` to the
   PNG basename, creates tile `(0,0)` in each source, and for solid tiles writes the collision polygon and
   `y_sort_origin`.
3. `ResourceSaver.save()` serialises it; the engine owns the format.

Rules learned the hard way:

- **`tileset.add_source(source, id)` must happen before any tile data is written.** Writing `set_collision_polygons_count`
  on an unregistered source fails with `Index p_layer_id = 0 is out of bounds (physics.size() = 0)`.
- The atlas is one full texture per tile, so `texture_region_size` must equal the PNG size, not the 64x32 footprint.
- `resource_name` is the lookup key `LevelBuilder` uses; it is a rename-safe indirection instead of hard-coded source ids.

Physics: one physics layer, `collision_layer = 1`, `collision_mask = 1`; polygon
`(-32,0) (0,-16) (32,0) (0,16)` relative to the tile centre — the footprint diamond itself, which is why wall collision
matches the art exactly and sliding along a face looks correct.

## 5. Level building

`LevelBuilder` (`class_name`, `Node2D`) turns an ASCII map into a playable level.

```
"######################",
"#....................#",
"#..===.......nnn.....#",
"#.......P............#",
"######################"
```

| Char | Meaning | Char | Meaning |
| --- | --- | --- | --- |
| `.` | `floor_concrete_a` | `#` | `wall_block` |
| `,` | `floor_concrete_b` | `n` | `wall_neon` |
| `=` | `floor_paving` | `w` | `wall_window` |
| `~` | `floor_wet` | `T` | `wall_tall` |
| `*` | `floor_neon` | `P` | player spawn (paints default floor) |
| `d` | `floor_drain` | ` ` | empty, nothing placed |

Props: `c` crate, `b` barrel, `v` vending, `t` table, `r` trash, `s` sign — each paints a default floor tile underneath.

**Node contract** (names are the contract, not NodePaths):

| Node | Type | Role |
| --- | --- | --- |
| `World/FloorLayer` | `TileMapLayer` | floors, `z_index -5` |
| `World/WallLayer` | `TileMapLayer` | walls, Y-sorted |
| `World/Props` | `Node2D` | spawned props |
| `World/Actors` | `Node2D` | player, enemies |
| `World/Actors/DebugMover` (or first `CharacterBody2D`) | — | receives the spawn position |

`_ready()` calls `_resolve_scene_links()` then `build()`. `build()` validates layer + tileset + map, indexes sources by
name, resets, paints cells, moves the spawn actor, and emits `level_built(stats)` with
`{floors, walls, props, columns, rows}`.

**Why links are resolved in code:** on 4.7, serialising `floor_layer = NodePath("World/FloorLayer")` for a typed object
export is silently dropped at instantiation — the property stays `null`, `LevelBuilder` reported missing layers and the
room came out empty with no parse error. Name-based resolution in `_resolve_scene_links()` removed the whole class of
failure. Props are also still created in code (`StaticBody2D` + `Sprite2D` + optional `CircleShape2D`); they become proper
scenes and `Resource` definitions in the level-system phase.

`world_bounds()` expands over every used cell of both layers and grows the result by half a tile, giving the camera a
bounding box that includes the diamond overflow.

## 6. Camera

`follow_camera.gd` sets `global_position` to the goal each `_process` and lets `Camera2D` do the smoothing
(`position_smoothing_enabled`, speed 8) instead of lerping by hand — the engine smooths the *drawn* position, which
avoids stutter when physics and render rates differ.

```
goal = target.global_position + (mouse_position - target.global_position) * 0.12
```

The 12% mouse lead means looking where you aim. `apply_world_bounds()` disables limits when the level is smaller than
the view (a bound smaller than the viewport would pin the camera to a corner), and otherwise sets limits from the level
rect. Zoom is 2, so the visible world area is 960x540 against a 1248x640 arena — limits apply.

The camera node's `target` export is assigned by `iso_test_arena.gd` (`camera.set("target", spawn_actor)`) after the level
is built, because the spawn actor is only valid at that point. The `.tscn` therefore contains no `target = NodePath(...)`
line.

## 7. Input

Configured by `tools/setup_project.gd` (`physical_keycode`, so layout-independent) and written into `project.godot`:

| Action | Bindings |
| --- | --- |
| `move_up/down/left/right` | WASD + arrow keys, deadzone 0.2 |
| `fire` / `alt_fire` | left / right mouse |
| `melee` | Space |
| `interact` | E |
| `reload` | R |
| `switch_weapon` | Q |
| `weapon_next` / `weapon_prev` | mouse wheel down / up |
| `pause` | Esc |
| `toggle_debug` | F1 |
| `restart` | F5 |

Only movement, aiming, `toggle_debug` and `ui_cancel` are wired in Phase 1; the rest exist so later phases do not have to
churn project settings.

## 8. Audio

`tools/setup_project.gd` creates the buses **Master / Music / SFX / Ambience**, assigns them and saves
`resources/audio/default_bus_layout.tres`, which `project.godot` references. No audio is played yet; the bus layout is
in place so mixing work in later phases starts from a sane graph.

## 9. What later phases must not break

1. **`Iso.cell_to_local()` must match `map_to_local()`.** It is asserted in `tools/smoke_test.gd`; if a future change
   breaks the pair, the test fails instead of the game drifting.
2. **The TileSet is generated, not edited.** Change `tools/build_tileset.gd` or the art generator, then rebuild.
3. **Never serialise a NodePath into a typed object export.** Assign in code or use `@export_node_path`.
4. **Floors never Y-sort; walls always live in a Y-sorted parent.** This is what makes occlusion correct.
5. **Actors anchor at their feet, walls sort on their footprint** (`y_sort_origin = 16`).
6. **Node names `World/FloorLayer`, `World/WallLayer`, `World/Props`, `World/Actors` are the contract** for every level
   scene. New levels extend `LevelBuilder` and fill `ascii_rows` — gameplay scripts should not need to change.
7. **Movement stays screen-axis.** Cell-relative movement would need a whole inverse-projection layer and would break
   aiming.

## 10. Verification strategy

- `tools/smoke_test.gd` + `.tscn`: headless acceptance suite, 263 checks, exit code 0/1. It covers the input map, audio
  buses, iso parity and round trip, scene loading, resolved exports, tile/prop counts, spawn placement, Y-sort flags, uniform row widths,
  ray hits on wall collision, the "never inside a wall" invariant, prop solidity and free movement.
- `--quit-after <frames>` on every headless run: a scene whose script fails to load otherwise hangs forever.
- Rendered checks are done by running the game windowed and reading a captured frame; headless cannot prove pixels, and
  viewport readbacks destroy the frame-rate reading (145 fps measured over 120 clean frames, versus 1-14 fps shown in the
  overlay during captures).

## 11. Physics layers and the event bus

| Bit | Name | Used by |
| --- | --- | --- |
| 1 | world | tiles, props, doors |
| 2 | player | player body |
| 3 | enemy | enemy bodies |
| 4 | player_shot | player bullets |
| 5 | enemy_shot | enemy bullets |
| 6 | pickup | weapon pickups |
| 7 | interactable | reserved |

Player and enemies mask only `world`, so actors never shove each other; contact
damage is bullets and melee queries. A bullet's mask *is* its faction rule:
player shots hit world+enemy, enemy shots hit world+player.

`Events` (`scripts/core/events.gd`, autoload) routes noise, weapon fire, enemy
damage/death, player damage/death, mission flow and score changes. It stores no
state, so systems stay decoupled without a manager.

## 12. Gameplay systems (Phases 2–7)

- **Combat** — `WeaponData` resources hold every number; `WeaponHandler` is the
  single combat component for both factions (cooldown, ammo, reload, sweep,
  bullets, drop, throw, holster). Bullets are per-frame raycasts, not `Area2D`,
  because a fast bullet would tunnel through a 10 px hurtbox.
- **AI** — `Enemy` runs a nine-state FSM fed by `EnemyData`. Navigation is
  `AStarGrid2D` over the level's walkable cells, so a path cannot contain a wall
  cell by construction and that invariant is testable headlessly.
- **Mission** — `LevelBuilder` parses ASCII into tiles, props and spawn lists
  (enemies `1`–`5`, weapons, doors `D`, exit `E`); `NeonMarket` turns those lists
  into actors, builds the nav grid, wires the camera and owns the fail/complete
  flow. Opening a door appends its cell to the walkable set and rebuilds the grid.
- **Presentation** — `CanvasModulate` night grade, per-sign `PointLight2D`,
  camera-following rain, muzzle flash, impact sparks, blood, recoil-scaled shake.
- **Scoring** — `ScoreSystem` observes the event bus only; `ScoreConfig` holds
  every value; the HUD and results panel read the system; the top five runs
  persist to `user://highscores.json`.

## 13. Screens, pause and process modes

`GameRoot` (`scenes/main/main.tscn`) owns the flow: menu → briefing → mission →
results. Screens are swapped behind a 0.16 s fade and connected by signal name, so
a screen only declares what it emits (`new_game_requested`, `begin_requested`,
`back_requested`, `settings_requested`, `credits_requested`, `quit_requested`).
HUD and pause buttons raise `Events.retry_requested` / `menu_requested`; no screen
holds a reference to the manager.

Process modes are load-bearing:

| Node | Mode | Reason |
| --- | --- | --- |
| `Main` | ALWAYS | must still read the pause key while paused |
| `Screen` | PAUSABLE | mission, enemies, bullets, timers and scoring clock stop |
| Overlays | ALWAYS | pause/settings/credits stay interactive |

Getting this wrong either breaks the pause key (root pausable) or leaves the game
simulating behind the menu (screen always).

The results panel freezes the world by disabling actor processing and clearing
bullets, instead of pausing the tree, so its buttons remain clickable.

## 14. Settings and saves

`Settings` autoload (`scripts/core/settings.gd`) reads and writes
`user://settings.cfg` with `ConfigFile` and applies values to the audio buses and
`DisplayServer`. Missing file = first launch (defaults); file present but
unparsable or missing the `audio` section = corruption, so defaults are restored
explicitly. `camera_lead`, `screen_shake` and `visual_effects` are consumed by the
camera rig and the mission.

High scores live in `user://highscores.json`, top five, sorted on write, read
defensively (`JSON` instance, so a corrupt file returns an empty list instead of
logging a parse error). `ScoreSystem.read_scores()` is static so the title screen
can show the best run without instantiating a scoring node.

## 15. Release pipeline

`export_presets.cfg` defines a Windows Desktop preset (x86_64, embedded PCK,
generated icon, product metadata) writing to `release/NEON_DISTRICT.exe`.
`release/.gdignore` stops Godot from importing the output folder, and the preset
excludes `release/*` from the resource set.

`--export-pack` verifies resource inclusion without an engine template. Producing
the `.exe` additionally requires the 4.7.2 export templates in
`%APPDATA%\Godot\export_templates\4.7.2.stable\`; they are absent on this machine,
which is why the executable is not in `release/` yet.

## 16. Known limitations

- Art and audio are procedural placeholders; the frame/asset contracts are what a
  replacement must honour (see asset-spec.md and the Phase 6 report).
- Props are still built in code by `LevelBuilder`, not authored scenes.
- One mission; no level select, transitions or mid-run saves.
- Enemies separate locally but do not path around each other as a group.
- Accuracy counts shotgun pellets individually.
- One global high-score list, not one per mission.
- Camera lead/smoothing and all combat balance values are first-pass, not
  play-tested feel.
- No interactive or GPU performance verification has been performed.
- Headless exit reports two leaked audio objects from looping WAV playback
  (shutdown only).
