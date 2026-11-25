# Asset specification

Everything the art has to obey for the isometric system to line up. The rules here are load-bearing: breaking them shows
up as tiles that do not interlock, actors that float, or collision that does not match what you see.

## Grid

| Property | Value |
| --- | --- |
| Tile footprint | 64 x 32 px diamond (2:1 isometric) |
| Tile shape | `TileSet.TILE_SHAPE_ISOMETRIC` |
| Tile layout | `TileSet.TILE_LAYOUT_DIAMOND_DOWN` |
| Texture filter | nearest (crisp pixels, no smoothing) |
| Pixel snapping | `snap_2d_transforms_to_pixel = true` |

```
        (32,0)
        /    \
  (0,16)      (64,16)
        \    /
        (32,32)
```

## The centring rule

**Every tile image is drawn so that its footprint diamond is centred in the image.** The footprint occupies exactly the
middle 64x32 band, and the tile's world position is the centre of that diamond.

Consequences, all of which the build pipeline relies on:

- A flat floor tile is exactly 64x32 — the image *is* the diamond.
- A 64x96 wall is a 32 px tall wall body rising above the centred footprint, with transparent pixels below it.
- No per-tile `texture_origin` offset is needed anywhere. Replacing art is a file swap.
- A 64x144 tall wall keeps the footprint at `image_height / 2` (y = 72), so it grows upward without shifting its base.

`tools/generate_placeholder_art.py` implements this as `footprint_y_offset()`; `tools/build_tileset.gd` assumes it and
only sets `y_sort_origin` for walls.

## Tile inventory

Floors — 64x32, no collision, drawn on `World/FloorLayer` at `z_index = -5`:

| File | Map char | Used in test arena |
| --- | --- | --- |
| `floor_concrete_a.png` | `.` | yes (default floor) |
| `floor_concrete_b.png` | `,` | no |
| `floor_paving.png` | `=` | yes |
| `floor_wet.png` | `~` | yes |
| `floor_neon.png` | `*` | yes |
| `floor_drain.png` | `d` | yes |

Walls — solid, `y_sort_origin = 16` (footprint centre), collision polygon
`(-32,0) (0,-16) (32,0) (0,16)`:

| File | Size | Map char | Used in test arena |
| --- | --- | --- | --- |
| `wall_block.png` | 64x96 | `#` | yes (borders and interior blocks) |
| `wall_neon.png` | 64x96 | `n` | yes |
| `wall_window.png` | 64x96 | `w` | no |
| `wall_tall.png` | 64x144 | `T` | no |

Props — sprite anchored by its base, optional circle collider (see [Prop anchoring](#prop-anchoring)):

| File | Size | Map char | Solid radius |
| --- | --- | --- | --- |
| `prop_crate.png` | 40x44 | `c` | 13 |
| `prop_barrel.png` | 30x42 | `b` | 10 |
| `prop_vending.png` | 44x84 | `v` | 12 |
| `prop_table.png` | 56x42 | `t` | 18 |
| `prop_trash.png` | 28x36 | `r` | 9 |
| `prop_neon_sign.png` | 18x76 | `s` | none (walk-through) |

Characters: `debug_actor.png` is 20x36 and is a throwaway test sprite, not the player design.

## Palette

Defined once in `tools/generate_placeholder_art.py` and mirrored into `assets/tilesets/tileset_manifest.json`. New art
should sample from this table so the whole game stays in one night palette.

| Name | Hex | Role |
| --- | --- | --- |
| void | `#07080F` | outside the map |
| bg_dark | `#0A0C16` | clear colour, deepest shadows |
| navy | `#141A2E` | base floor |
| wall_dark | `#1B2033` | wall shadow side |
| wall_mid | `#262C42` | wall top |
| wall_light | `#333B57` | wall highlight edge |
| purple | `#3B2063` | neon floor / sign casing |
| purple_deep | `#241238` | deep purple shadow |
| magenta | `#FF2E97` | primary accent, neon |
| pink_soft | `#FF79C0` | secondary accent |
| cyan | `#22E0FF` | player / UI accent, neon |
| cyan_dim | `#128FA6` | damp reflection |
| blue | `#3B6BFF` | cold light |
| orange | `#FF8A3D` | warm light source |
| amber | `#FFC46B` | lamp glow |
| gray | `#2B2B33` | metal, drains |
| gray_light | `#4A4A58` | metal highlight |
| white | `#E8F2FF` | highlights, text |

No antialiasing anywhere — pixel art stays crisp.

## Naming

```
assets/tilesets/floor_<material>.png      floor_concrete_a, floor_wet, floor_drain, ...
assets/tilesets/wall_<style>.png          wall_block, wall_neon, wall_window, wall_tall
assets/environment/prop_<object>.png      prop_crate, prop_barrel, ...
assets/characters/<role>/<name>.png       characters/player/debug_actor.png
```

The tileset builder keys sources by `resource_name`, which it sets to the PNG basename, and `LevelBuilder` maps map
characters to those same basenames. Renaming a tile means renaming the file, the manifest entry and the map character
table in `scripts/levels/level_builder.gd`.

## Prop anchoring

Props are placed at the **cell centre**, and the sprite is offset so its bottom edge sits slightly above that point:

```
sprite.position = (-texture.width / 2, -texture.height + base)
```

`base` is the number of pixels of the sprite that touch the ground (10 for a crate, 6 for trash, 14 for the vending
machine). This is why props of different heights share a common ground line instead of sinking into the floor.

Solid props get a `CircleShape2D` of the radius in the table above, sized against the footprint diamond — big enough to
block, small enough that the player can squeeze past furniture.

## Character anchoring

A character's node origin is its **ground contact point**, because that is what Y-sorting and isometric collision care
about. The sprite is pushed up by half its height so the feet sit on the origin:

```
sprite.offset = (0, -texture.height / 2 + 4)
```

The `+4` is the sprite's own foot padding.

## Adding or replacing art

1. Draw the PNG following the centring rule and the sizes above.
2. Drop it in the matching `assets/` folder.
3. If it is a new tile: add it to `assets/tilesets/tileset_manifest.json` (and to the map-character tables if levels
   should use it).
4. Rebuild: `godot --headless --path . --script tools/build_tileset.gd` — expect `Saved ... with N / N tiles`.
5. Rebuild the atlas manifest only if you changed the generator: `python tools/generate_placeholder_art.py`.
6. `godot --headless --path . --quit-after 1200 res://tools/smoke_test.tscn` — the suite asserts floor cell count, wall
   count, prop count and the iso parity, so a broken replacement fails loudly instead of looking slightly off.

## Replacement checklist for real art

The current art is procedural placeholder work: correct geometry, readable silhouettes, no production detail. When real
art replaces it, keep:

- [ ] 64x32 footprint diamond centred in every tile image.
- [ ] Wall footprints at `image_height / 2`; keep `y_sort_origin = 16`.
- [ ] Floors exactly 64x32 so `map_to_local` stays valid.
- [ ] Props with the ground line at `base` pixels above the image bottom.
- [ ] Characters with the feet on the node origin.
- [ ] No antialiasing, no soft shadows that extend outside the tile cell.
