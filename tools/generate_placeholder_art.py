"""
NEON DISTRICT - placeholder art generator (Phase 1)
====================================================

WHY THIS SCRIPT EXISTS
----------------------
Phase 1 needs real, correctly-shaped pixel art to prove the isometric system
works. No external art assets are available yet, so this script draws
placeholder tiles and props procedurally with Pillow.

GEOMETRY CONTRACT (very important)
---------------------------------
All isometric tiles use a 64x32 diamond footprint:

        (32,0)
        /    \\
   (0,16)     (64,16)
        \\    /
        (32,32)

Every tile image is drawn so that its *footprint diamond is centred in the
image*. Consequences:

  * A flat floor tile is exactly 64x32 (the image IS the diamond).
  * A wall tile is 64x96: a 32px-tall wall whose 64x32 footprint diamond sits
    at the image centre, with the wall body rising above it and transparent
    padding below it.
  * Because the footprint is always centred, the TileSet does not need any
    per-tile `texture_origin` offset. Makes art replacement much easier.

Run:  python tools/generate_placeholder_art.py
Output: assets/tilesets/*.png, assets/environment/*.png,
        assets/characters/player/*.png

Nothing here is antialiased. Pixel art must stay crisp.
"""

from __future__ import annotations

import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
ROOT = Path(__file__).resolve().parent.parent
TILESET_DIR = ROOT / "assets" / "tilesets"
ENV_DIR = ROOT / "assets" / "environment"
PLAYER_DIR = ROOT / "assets" / "characters" / "player"

TILE_W, TILE_H = 64, 32

# ---------------------------------------------------------------------------
# Palette - sampled from the reference cyberpunk night-market artwork.
# Keep every colour here so the whole game stays visually consistent.
# ---------------------------------------------------------------------------
PALETTE = {
    "void": "#07080F",
    "bg_dark": "#0A0C16",
    "navy": "#141A2E",
    "wall_dark": "#1B2033",
    "wall_mid": "#262C42",
    "wall_light": "#333B57",
    "purple": "#3B2063",
    "purple_deep": "#241238",
    "magenta": "#FF2E97",
    "pink_soft": "#FF79C0",
    "cyan": "#22E0FF",
    "cyan_dim": "#128FA6",
    "blue": "#3B6BFF",
    "orange": "#FF8A3D",
    "amber": "#FFC46B",
    "gray": "#2B2B33",
    "gray_light": "#4A4A58",
    "white": "#E8F2FF",
}


def rgb(hex_color: str) -> tuple[int, int, int]:
    hex_color = PALETTE.get(hex_color, hex_color).lstrip("#")
    return (int(hex_color[0:2], 16), int(hex_color[2:4], 16), int(hex_color[4:6], 16))


def mix(a: str, b: str, t: float) -> tuple[int, int, int]:
    """Linear blend between two palette colours; t=0 -> a, t=1 -> b."""
    ar, ag, ab = rgb(a)
    br, bg, bb = rgb(b)
    return (
        round(ar + (br - ar) * t),
        round(ag + (bg - ag) * t),
        round(ab + (bb - ab) * t),
    )


def rgba(hex_color: str, alpha: int = 255) -> tuple[int, int, int, int]:
    r, g, b = rgb(hex_color)
    return (r, g, b, alpha)


def diamond_points(w: int = TILE_W, h: int = TILE_H, cx: int | None = None, cy: int | None = None):
    """Vertices of an isometric diamond in clockwise order."""
    cx = w // 2 if cx is None else cx
    cy = h // 2 if cy is None else cy
    return [(cx, cy - h // 2), (cx + w // 2, cy), (cx, cy + h // 2), (cx - w // 2, cy)]


def footprint_y_offset(image_height: int) -> int:
    """
    Vertical pixel offset that puts the footprint diamond centre at the image
    centre. Used by the wall painter so tall tiles stay aligned.
    """
    return image_height // 2


# ---------------------------------------------------------------------------
# Floor tiles
# ---------------------------------------------------------------------------
def paint_floor(
    *,
    base: str,
    edge_light: str,
    edge_dark: str,
    seed: int,
    paving: bool = False,
    wet: bool = False,
    neon_edge: str | None = None,
) -> Image.Image:
    """Draw one 64x32 isometric floor tile."""
    img = Image.new("RGBA", (TILE_W, TILE_H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = random.Random(seed)
    diamond = diamond_points()

    # Base fill with a soft vertical gradient (top of the tile catches more neon).
    for y in range(TILE_H):
        t = y / (TILE_H - 1)
        color = mix(edge_light, base, 0.35 + 0.65 * t)
        draw.line([(0, y), (TILE_W, y)], fill=rgba("#%02X%02X%02X" % color))

    # Clip the gradient to the diamond with a mask (source alpha is discarded on
    # purpose, otherwise the pasted pixels would inherit the source alpha).
    mask = Image.new("L", (TILE_W, TILE_H), 0)
    ImageDraw.Draw(mask).polygon(diamond, fill=255)
    out = Image.new("RGBA", (TILE_W, TILE_H), (0, 0, 0, 0))
    out.paste(img.convert("RGB"), (0, 0), mask)
    draw = ImageDraw.Draw(out)

    # Pixel noise: keeps large floors from looking like flat gradients.
    for _ in range(48):
        x = rng.randint(1, TILE_W - 2)
        y = rng.randint(1, TILE_H - 2)
        if mask.getpixel((x, y)) == 0:
            continue
        loght = rng.random() < 0.5
        shade = "#%02X%02X%02X" % mix(base, edge_light if loght else edge_dark, 0.28)
        draw.point((x, y), fill=rgba(shade))

    # Isometric sub-grid (paving) lines: two families of 2:1 diagonals.
    if paving:
        line = "#%02X%02X%02X" % mix(base, edge_dark, 0.6)
        draw.line([(TILE_W // 4, TILE_H // 4), (TILE_W * 3 // 4, TILE_H * 3 // 4)], fill=rgba(line))
        draw.line([(TILE_W * 3 // 4, TILE_H // 4), (TILE_W // 4, TILE_H * 3 // 4)], fill=rgba(line))
        draw.point((TILE_W // 2, TILE_H // 2), fill=rgba(line))

    # Wet reflections: short cyan/white streaks that read as puddle highlights.
    if wet:
        for _ in range(3):
            y = rng.randint(TILE_H // 2, TILE_H - 3)
            x = rng.randint(TILE_W // 4, TILE_W // 2)
            length = rng.randint(6, 14)
            streak = mix("#2E88A8", PALETTE["white"], rng.random() * 0.35)
            draw.line(
                [(x, y), (min(x + length, TILE_W - 2), y)],
                fill=rgba("#%02X%02X%02X" % streak, 110),
            )

    # Rim lighting: light comes from the top-left, so those two edges glow.
    draw.line([diamond[0], diamond[3]], fill=rgba(edge_light, 190))
    draw.line([diamond[0], diamond[1]], fill=rgba(edge_light, 140))
    draw.line([diamond[3], diamond[2]], fill=rgba(edge_dark, 220))
    draw.line([diamond[1], diamond[2]], fill=rgba(edge_dark, 200))

    if neon_edge:
        # A neon strip hugging the bottom two edges of the tile.
        draw.line([diamond[3], diamond[2]], fill=rgba(neon_edge, 235))
        draw.line([diamond[1], diamond[2]], fill=rgba(neon_edge, 200))
        draw.line([(diamond[3][0], diamond[3][1] + 1), (diamond[2][0], diamond[2][1])], fill=rgba(neon_edge, 90))

    return out


# ---------------------------------------------------------------------------
# Wall tiles
# ---------------------------------------------------------------------------
def paint_wall(
    *,
    seed: int,
    face_left: str,
    face_right: str,
    top: str,
    height: int = 32,
    neon_strip: str | None = None,
    windows: bool = False,
) -> Image.Image:
    """
    Cube-style wall block of `height` pixels.

    The footprint diamond is centred in the image (height = TILE_H + 2*height,
    so the extra `height` pixels below it are transparent padding). That keeps
    the "footprint centred" contract, which is what lets the TileSet skip
    per-tile texture_origin offsets.
    """
    img_h = TILE_H + 2 * height
    img = Image.new("RGBA", (TILE_W, img_h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = random.Random(seed)

    cx = TILE_W // 2
    half_w, half_h = TILE_W // 2, TILE_H // 2
    foot_cy = img_h // 2
    top_cy = foot_cy - height

    top_face = [
        (cx, top_cy - half_h),
        (cx + half_w, top_cy),
        (cx, top_cy + half_h),
        (cx - half_w, top_cy),
    ]
    front_base = (cx, foot_cy + half_h)
    front_top = (cx, foot_cy + half_h - height)
    left_top_corner = (cx - half_w, foot_cy - height)
    right_top_corner = (cx + half_w, foot_cy - height)

    draw.polygon(top_face, fill=rgba(top))
    draw.polygon([(cx - half_w, foot_cy), front_base, front_top, left_top_corner], fill=rgba(face_left))
    draw.polygon([front_base, (cx + half_w, foot_cy), right_top_corner, front_top], fill=rgba(face_right))

    left_u, left_v = (TILE_W, TILE_H), (0, height)
    right_u, right_v = (half_w, -half_h), (0, height)

    def face_quad(origin, u, v, su0, su1, sv0, sv1, fill):
        corners = [(su0, sv0), (su1, sv0), (su1, sv1), (su0, sv1)]
        draw.polygon(
            [(origin[0] + u[0] * su + v[0] * sv, origin[1] + u[1] * su + v[1] * sv) for su, sv in corners],
            fill=fill,
        )

    for step in (0.34, 0.68):
        seam_y = foot_cy - height + height * step
        draw.line([(cx - half_w, seam_y), (cx, seam_y + half_h)], fill=rgba("#0B0E18", 110))
        draw.line([(cx, seam_y + half_h), (cx + half_w, seam_y)], fill=rgba("#0B0E18", 110))

    for _ in range(110):
        x = rng.randint(1, TILE_W - 2)
        y = rng.randint(top_cy, foot_cy + half_h - 2)
        if img.getpixel((x, y))[3] == 0:
            continue
        dark = rng.random() < 0.7
        shade = "#%02X%02X%02X" % mix(face_left, "#05060B" if dark else PALETTE["white"], 0.18)
        draw.point((x, y), fill=rgba(shade, 200))

    if windows:
        for row in range(2):
            for col in range(2):
                lit = rng.random() < 0.8
                glass = PALETTE["amber"] if lit else PALETTE["wall_dark"]
                su0 = 0.14 + col * 0.40
                sv0 = 0.16 + row * 0.42
                face_quad(front_top, right_u, right_v, su0, su0 + 0.26, sv0, sv0 + 0.24, rgba(glass, 235))
                face_quad(front_top, right_u, right_v, su0, su0 + 0.26, sv0, sv0 + 0.06, rgba("white", 55))

    if rng.random() < 0.7 and height >= 24:
        ac_origin = left_top_corner
        face_quad(ac_origin, left_u, left_v, 0.10, 0.52, 0.22, 0.62, rgba("#39405C"))
        face_quad(ac_origin, left_u, left_v, 0.10, 0.52, 0.22, 0.30, rgba("#4A5474"))
        for i in range(1, 3):
            sv = 0.22 + i * 0.13
            face_quad(ac_origin, left_u, left_v, 0.14, 0.48, sv, sv + 0.03, rgba("#12151F"))

    if neon_strip:
        draw.line([front_top, front_base], fill=rgba(neon_strip, 255))
        draw.line([(cx + 1, front_top[1]), (cx + 1, front_base[1])], fill=rgba(neon_strip, 110))
        draw.line([(cx - 1, front_top[1]), (cx - 1, front_base[1])], fill=rgba(neon_strip, 70))

    draw.line([top_face[3], top_face[0]], fill=rgba(PALETTE["white"], 55))
    draw.line([top_face[0], top_face[1]], fill=rgba(top, 255))
    draw.line([left_top_corner, top_face[3]], fill=rgba(PALETTE["cyan_dim"], 150))
    draw.line([(cx - half_w, foot_cy), front_base], fill=rgba("#05060B", 200))
    draw.line([front_base, (cx + half_w, foot_cy)], fill=rgba("#05060B", 200))

    return img


# ---------------------------------------------------------------------------
# Props (free-standing objects, drawn bottom-anchored)
# ---------------------------------------------------------------------------
def paint_crate(seed: int = 1) -> Image.Image:
    img = Image.new("RGBA", (40, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # body
    d.polygon([(4, 16), (20, 24), (36, 16), (20, 8)], fill=rgba("#3A3350"))          # top
    d.polygon([(4, 16), (20, 24), (20, 40), (4, 32)], fill=rgba("#241F33"))          # left
    d.polygon([(20, 24), (36, 16), (36, 32), (20, 40)], fill=rgba("#2C2640"))        # right
    # planks
    d.line([(6, 22), (20, 29)], fill=rgba("#15111F"))
    d.line([(22, 29), (34, 22)], fill=rgba("#15111F"))
    d.line([(6, 28), (20, 35)], fill=rgba("#15111F"))
    d.line([(22, 35), (34, 28)], fill=rgba("#15111F"))
    # edge highlight
    d.line([(4, 16), (20, 8)], fill=rgba(PALETTE["purple"], 200))
    d.line([(20, 8), (36, 16)], fill=rgba("#5B4E7E"))
    return img


def paint_barrel(seed: int = 2) -> Image.Image:
    img = Image.new("RGBA", (30, 42), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([2, 2, 28, 12], fill=rgba("#3B4157"))
    d.rectangle([2, 7, 28, 34], fill=rgba("#2B3044"))
    d.ellipse([2, 30, 28, 40], fill=rgba("#1B1F2E"))
    d.line([(3, 15), (27, 15)], fill=rgba("#59617D"))
    d.line([(3, 27), (27, 27)], fill=rgba("#59617D"))
    d.line([(3, 12), (27, 12)], fill=rgba(PALETTE["orange"], 60))
    d.ellipse([2, 2, 28, 12], outline=rgba("#5A6484"))
    return img


def paint_table(seed: int = 3) -> Image.Image:
    img = Image.new("RGBA", (56, 42), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(2, 16), (28, 26), (54, 16), (28, 6)], fill=rgba("#4A3B2E"))     # top
    d.polygon([(2, 16), (28, 26), (28, 32), (2, 22)], fill=rgba("#2A2118"))     # left side
    d.polygon([(28, 26), (54, 16), (54, 22), (28, 32)], fill=rgba("#33281C"))   # right side
    d.line([(6, 16), (28, 25)], fill=rgba(PALETTE["amber"], 70))
    for lx in (8, 46):
        d.rectangle([lx, 22, lx + 3, 38], fill=rgba("#1A1510"))
    return img


def paint_vending(seed: int = 4) -> Image.Image:
    img = Image.new("RGBA", (44, 84), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(4, 16), (22, 26), (40, 16), (22, 6)], fill=rgba("#22304A"))    # top
    d.rectangle([4, 20, 22, 70], fill=rgba("#161E30"))                          # left
    d.rectangle([22, 20, 40, 70], fill=rgba("#1C2740"))                         # right
    # lit front panel (the whole point: a bright prop in a dark alley)
    d.rectangle([8, 26, 19, 62], fill=rgba(PALETTE["cyan_dim"], 230))
    d.rectangle([8, 26, 19, 62], outline=rgba(PALETTE["cyan"], 255))
    for row in range(5):
        y = 30 + row * 6
        d.line([(9, y), (18, y)], fill=rgba(PALETTE["cyan"], 120))
    d.rectangle([24, 26, 37, 44], fill=rgba("#0E1420"))
    d.rectangle([24, 26, 37, 44], outline=rgba(PALETTE["magenta"], 180))
    d.rectangle([24, 50, 37, 54], fill=rgba("#0E1420"))
    d.line([(22, 20), (22, 70)], fill=rgba(PALETTE["magenta"], 90))
    return img


def paint_neon_sign(seed: int = 5) -> Image.Image:
    """Tall vertical sign, like the ones bolted to the alley walls."""
    img = Image.new("RGBA", (18, 76), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([4, 2, 13, 70], fill=rgba("#120C1C"))
    d.rectangle([4, 2, 13, 70], outline=rgba(PALETTE["magenta"], 240))
    d.rectangle([6, 6, 11, 66], outline=rgba(PALETTE["magenta"], 120))
    for row in range(6):
        y = 10 + row * 9
        d.rectangle([6, y, 11, y + 4], fill=rgba(PALETTE["pink_soft"], 220))
    d.line([(4, 2), (4, 70)], fill=rgba(PALETTE["cyan"], 120))
    return img


def paint_trash(seed: int = 6) -> Image.Image:
    img = Image.new("RGBA", (28, 36), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(3, 10), (14, 15), (25, 10), (14, 5)], fill=rgba("#2F374A"))
    d.polygon([(3, 10), (14, 15), (14, 30), (3, 25)], fill=rgba("#1E2433"))
    d.polygon([(14, 15), (25, 10), (25, 25), (14, 30)], fill=rgba("#252C3E"))
    for i in range(4):
        d.line([(5 + i * 4, 14 + i * 2), (5 + i * 4, 26 + i * 2)], fill=rgba("#39415A"))
    return img


# ---------------------------------------------------------------------------
# Actor placeholder
# ---------------------------------------------------------------------------
def paint_debug_actor() -> Image.Image:
    """
    20x36 placeholder actor. Facing is conveyed by a cyan visor at the top of
    the head; the engine flips/rotates a small direction pip at runtime.
    """
    img = Image.new("RGBA", (20, 36), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # soft ground shadow
    d.ellipse([3, 29, 17, 35], fill=(0, 0, 0, 110))
    # legs
    d.rectangle([6, 24, 9, 32], fill=rgba("#1C2236"))
    d.rectangle([11, 24, 14, 32], fill=rgba("#1C2236"))
    # torso (jacket with magenta trim)
    d.rectangle([4, 12, 16, 25], fill=rgba("#2B3350"))
    d.rectangle([4, 12, 6, 25], fill=rgba(PALETTE["magenta"], 210))
    d.rectangle([14, 12, 16, 25], fill=rgba(PALETTE["cyan"], 180))
    # arms
    d.rectangle([2, 14, 4, 22], fill=rgba("#232A42"))
    d.rectangle([16, 14, 18, 22], fill=rgba("#232A42"))
    # head + visor
    d.rectangle([6, 3, 14, 12], fill=rgba("#C9A88E"))
    d.rectangle([6, 3, 14, 5], fill=rgba("#101522"))       # hair
    d.rectangle([7, 7, 13, 9], fill=rgba(PALETTE["cyan"]))  # visor / facing pip
    d.point((7, 7), fill=rgba("white"))
    # rim light
    d.line([(4, 12), (4, 25)], fill=rgba(PALETTE["pink_soft"], 120))
    return img


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main() -> None:
    for directory in (TILESET_DIR, ENV_DIR, PLAYER_DIR):
        directory.mkdir(parents=True, exist_ok=True)

    floors = {
        "floor_concrete_a.png": dict(
            base=PALETTE["navy"], edge_light="#2A3350", edge_dark="#080A12", seed=11
        ),
        "floor_concrete_b.png": dict(
            base="#1A2136", edge_light="#303A5C", edge_dark="#080A12", seed=12
        ),
        "floor_paving.png": dict(
            base="#1D2233", edge_light="#3A4058", edge_dark="#0A0C14", seed=13, paving=True
        ),
        "floor_wet.png": dict(
            base="#141A2B", edge_light="#2E4657", edge_dark="#070910", seed=14, paving=True, wet=True
        ),
        "floor_neon.png": dict(
            base="#1A1430", edge_light="#412A63", edge_dark="#0A0716", seed=15,
            paving=True, neon_edge=PALETTE["magenta"],
        ),
        "floor_drain.png": dict(
            base="#121726", edge_light="#243047", edge_dark="#06070D", seed=16, wet=True
        ),
    }
    for name, kwargs in floors.items():
        paint_floor(**kwargs).save(TILESET_DIR / name)

    # Drain grate detail on top of the drain floor.
    drain = Image.open(TILESET_DIR / "floor_drain.png")
    d = ImageDraw.Draw(drain)
    for i in range(5):
        d.line([(20 + i * 5, 12 + i * 2), (20 + i * 5, 19 + i * 2)], fill=rgba("#05070C", 220))
    drain.save(TILESET_DIR / "floor_drain.png")

    walls = {
        "wall_block.png": dict(
            seed=21, face_left="#151A2B", face_right="#222A42", top="#2C3450", height=32
        ),
        "wall_neon.png": dict(
            seed=22, face_left="#171226", face_right="#2A2144", top="#3A2C60",
            height=32, neon_strip=PALETTE["magenta"],
        ),
        "wall_window.png": dict(
            seed=23, face_left="#141928", face_right="#232B44", top="#303A5A",
            height=32, windows=True,
        ),
        "wall_tall.png": dict(
            seed=24, face_left="#121724", face_right="#1E2538", top="#28304A",
            height=56, neon_strip=PALETTE["cyan"],
        ),
    }
    for name, kwargs in walls.items():
        paint_wall(**kwargs).save(TILESET_DIR / name)

    props = {
        "prop_crate.png": paint_crate(),
        "prop_barrel.png": paint_barrel(),
        "prop_table.png": paint_table(),
        "prop_vending.png": paint_vending(),
        "prop_neon_sign.png": paint_neon_sign(),
        "prop_trash.png": paint_trash(),
    }
    for name, image in props.items():
        image.save(ENV_DIR / name)

    paint_debug_actor().save(PLAYER_DIR / "debug_actor.png")

    # Machine-readable manifest: the Godot side reads this to build the TileSet,
    # so PNG names and tile ids can never drift apart.
    manifest = {
        "tile_size": [TILE_W, TILE_H],
        "floors": [{"file": f, "solid": False} for f in floors],
        "walls": [
            {"file": "wall_block.png", "solid": True},
            {"file": "wall_neon.png", "solid": True},
            {"file": "wall_window.png", "solid": True},
            {"file": "wall_tall.png", "solid": True},
        ],
        "props": [
            {"file": "prop_crate.png", "solid": True, "radius": 14},
            {"file": "prop_barrel.png", "solid": True, "radius": 10},
            {"file": "prop_table.png", "solid": True, "radius": 18},
            {"file": "prop_vending.png", "solid": True, "radius": 12},
            {"file": "prop_neon_sign.png", "solid": False, "radius": 0},
            {"file": "prop_trash.png", "solid": True, "radius": 9},
        ],
        "palette": PALETTE,
    }
    (ROOT / "assets" / "tilesets" / "tileset_manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8"
    )

    print("Generated placeholder art:")
    for p in sorted(TILESET_DIR.glob("*.png")) + sorted(ENV_DIR.glob("*.png")) + sorted(PLAYER_DIR.glob("*.png")):
        with Image.open(p) as im:
            print(f"  {p.relative_to(ROOT)}  {im.size[0]}x{im.size[1]}")


if __name__ == "__main__":
    main()
