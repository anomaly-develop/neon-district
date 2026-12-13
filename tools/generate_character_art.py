"""
NEON DISTRICT - character sprite generator
==========================================

WHY THIS SCRIPT EXISTS
----------------------
The cast needs animation frames before the controller and AI can be built. No
external character art is available, so this script draws placeholder sprites
procedurally with Pillow, in the same palette as the environment.

FRAME CONTRACT
--------------
Every frame is 24x40 with the feet at (12, 38). AnimatedSprite2D is offset by
(0, -18) so the feet sit on the node origin, which is the cell centre the
movement code works with. Same idea as the tileset: no per-frame tweaking.

SHEET LAYOUT (single row, 15 frames)
------------------------------------
    0-1   idle      loop
    2-5   walk      loop
    6-8   death     play once
    9-10  shoot     play once
    11-12 melee     play once
    13    hurt      play once
    14    reload    play once

`characters_manifest.json` records this layout; tools/build_sprite_frames.gd
reads it instead of hard-coding the numbers a second time.

Run:  python tools/generate_character_art.py
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "characters"
MANIFEST = CHAR_DIR / "characters_manifest.json"

FRAME_W, FRAME_H = 24, 40

# feet land here, inside the frame
FEET_Y = 38

# ---------------------------------------------------------------------------
# Palette - deliberately close to assets/tilesets/*.png so the cast reads as
# part of the same world. Each character overrides the accents only.
# ---------------------------------------------------------------------------
BASE_PALETTE = {
    "outline": (5, 6, 13),
    "jacket": (34, 36, 64),
    "jacket_hi": (58, 62, 104),
    "pants": (22, 22, 38),
    "boots": (12, 12, 22),
    "skin": (201, 168, 136),
    "hair": (18, 18, 28),
    "visor": (53, 231, 255),
    "accent": (255, 62, 165),
}

CHARACTERS = {
    "player": {
        "palette": {
            "jacket": (30, 34, 58),
            "jacket_hi": (54, 62, 104),
            "visor": (53, 231, 255),
            "accent": (255, 62, 165),
        },
    },
    # Enemy archetypes share the silhouette and differ by uniform colour so the
    # player can read threat type at a glance; Phase 6 replaces the art, not the code.
    "guard": {
        "palette": {
            "jacket": (54, 58, 40),
            "jacket_hi": (84, 90, 60),
            "visor": (255, 186, 70),
            "accent": (232, 132, 40),
        },
    },
    "shooter": {
        "palette": {
            "jacket": (26, 52, 58),
            "jacket_hi": (44, 84, 92),
            "visor": (86, 255, 214),
            "accent": (40, 200, 170),
        },
    },
    "heavy": {
        "palette": {
            "jacket": (62, 28, 32),
            "jacket_hi": (96, 44, 50),
            "visor": (255, 92, 92),
            "accent": (200, 60, 60),
        },
    },
    "aggressive": {
        "palette": {
            "jacket": (58, 22, 48),
            "jacket_hi": (94, 38, 78),
            "visor": (255, 62, 165),
            "accent": (255, 120, 200),
        },
    },
    "elite": {
        "palette": {
            "jacket": (64, 68, 86),
            "jacket_hi": (104, 110, 134),
            "visor": (255, 255, 255),
            "accent": (150, 230, 255),
        },
    },
}

ANIMATIONS = {
    "idle": {"start": 0, "count": 2, "loop": True},
    "walk": {"start": 2, "count": 4, "loop": True},
    "death": {"start": 6, "count": 3, "loop": False},
    "shoot": {"start": 9, "count": 2, "loop": False},
    "melee": {"start": 11, "count": 2, "loop": False},
    "hurt": {"start": 13, "count": 1, "loop": False},
    "reload": {"start": 14, "count": 1, "loop": False},
}
FRAME_COUNT = 15


def box(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, colour) -> None:
    """Inclusive rectangle. Pixel art means exact pixel bounds, not half-open."""
    if x1 < x0 or y1 < y0:
        return
    draw.rectangle([x0, y0, x1, y1], fill=colour)


def draw_standing(
    img: Image.Image,
    pal: dict,
    bob: int,
    split: int,
    arm: str = "idle",
    lean: int = 0,
) -> None:
    """Upright character. `split` swings the legs, `arm` poses the weapon arm,
    `lean` shifts the torso for recoil and hit reactions."""
    draw = ImageDraw.Draw(img)
    top = 3 + bob
    lx = lean

    # legs first so the torso overlaps them
    left_x, right_x = 8 - split, 12 + split
    for x in (left_x, right_x):
        box(draw, x, 24 + bob, x + 3, 32 + bob, pal["outline"])
        box(draw, x + 1, 25 + bob, x + 2, 31 + bob, pal["pants"])
        box(draw, x, 32 + bob, x + 3, FEET_Y - 1, pal["outline"])
        box(draw, x + 1, 32 + bob, x + 2, FEET_Y - 2, pal["boots"])

    # torso: outline then inset fill, with a lighter chest panel
    box(draw, 6 + lx, 11 + top - 3, 17 + lx, 25 + bob, pal["outline"])
    box(draw, 7 + lx, 12 + top - 3, 16 + lx, 24 + bob, pal["jacket"])
    box(draw, 9 + lx, 13 + top - 3, 14 + lx, 21 + bob, pal["jacket_hi"])
    box(draw, 8 + lx, 22 + bob, 15 + lx, 23 + bob, pal["accent"])

    if arm == "aim":
        # Weapon arm extended toward the aim direction, hand at the far end.
        box(draw, 15 + lx, 14 + top - 3, 21 + lx, 16 + top - 3, pal["outline"])
        box(draw, 16 + lx, 15 + top - 3, 20 + lx, 15 + top - 3, pal["skin"])
    elif arm == "swing":
        # Arm raised across the body: the wind-up and follow-through of a swing.
        box(draw, 14 + lx, 8 + top - 3, 20 + lx, 11 + top - 3, pal["outline"])
        box(draw, 15 + lx, 9 + top - 3, 19 + lx, 10 + top - 3, pal["skin"])
    elif arm == "low":
        # Both arms tucked in: reloading, or clutching a wound.
        box(draw, 6 + lx, 15 + top - 3, 8 + lx, 23 + bob, pal["outline"])
        box(draw, 15 + lx, 15 + top - 3, 17 + lx, 23 + bob, pal["outline"])
    else:
        box(draw, 4 + lx, 13 + top - 3, 6 + lx, 22 + bob, pal["outline"])
        box(draw, 17 + lx, 13 + top - 3, 19 + lx, 22 + bob, pal["outline"])

    # head + visor
    box(draw, 8 + lx, top, 15 + lx, top + 8, pal["outline"])
    box(draw, 9 + lx, top + 1, 14 + lx, top + 7, pal["skin"])
    box(draw, 9 + lx, top, 14 + lx, top + 1, pal["hair"])
    box(draw, 9 + lx, top + 3, 14 + lx, top + 4, pal["visor"])


def draw_death(img: Image.Image, pal: dict, stage: int) -> None:
    """Three-stage collapse: knees, falling, on the ground."""
    draw = ImageDraw.Draw(img)
    if stage == 0:
        # crouched: compressed torso, folded legs
        box(draw, 6, 20, 17, 30, pal["outline"])
        box(draw, 7, 21, 16, 29, pal["jacket"])
        box(draw, 4, 31, 19, 37, pal["outline"])
        box(draw, 6, 32, 17, 36, pal["pants"])
        box(draw, 8, 14, 15, 22, pal["outline"])
        box(draw, 9, 15, 14, 21, pal["skin"])
        box(draw, 9, 15, 14, 16, pal["hair"])
        return

    alpha = 255 if stage == 1 else 150
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d2 = ImageDraw.Draw(layer)
    # body lying along the ground, head to the left
    box(d2, 6, 30, 21, 37, pal["outline"])
    box(d2, 7, 31, 20, 36, pal["jacket"])
    box(d2, 12, 31, 19, 32, pal["accent"])
    box(d2, 1, 30, 6, 36, pal["outline"])
    box(d2, 2, 31, 5, 35, pal["skin"])
    box(d2, 2, 31, 5, 32, pal["hair"])
    if alpha < 255:
        layer.putalpha(layer.getchannel("A").point(lambda a: 0 if a == 0 else alpha))
    img.alpha_composite(layer)


# frames 0-5: idle and walk
STANDING_POSES = [
    {"arm": "idle", "bob": 0, "split": 0},
    {"arm": "idle", "bob": 1, "split": 0},
    {"arm": "idle", "bob": 0, "split": -2},
    {"arm": "idle", "bob": 0, "split": 0},
    {"arm": "idle", "bob": 0, "split": 2},
    {"arm": "idle", "bob": 0, "split": 0},
]

# frames 9-14: shoot, shoot recoil, melee wind-up, melee follow-through,
# hurt, reload
EXTRA_POSES = [
    {"arm": "aim", "bob": 0, "split": 0},
    {"arm": "aim", "bob": 0, "split": 0, "lean": -1},
    {"arm": "swing", "bob": 0, "split": 1},
    {"arm": "swing", "bob": 0, "split": -1, "lean": 1},
    {"arm": "low", "bob": 0, "split": 0, "lean": 2},
    {"arm": "low", "bob": 1, "split": 0},
]


def render_character(name: str, spec: dict) -> Image.Image:
    pal = dict(BASE_PALETTE)
    pal.update(spec.get("palette", {}))
    sheet = Image.new("RGBA", (FRAME_W * FRAME_COUNT, FRAME_H), (0, 0, 0, 0))

    for index, pose in enumerate(STANDING_POSES):
        frame = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))
        draw_standing(
            frame, pal, pose.get("bob", 0), pose.get("split", 0),
            pose.get("arm", "idle"), pose.get("lean", 0),
        )
        sheet.alpha_composite(frame, (index * FRAME_W, 0))

    for stage in range(3):
        frame = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))
        draw_death(frame, pal, stage)
        sheet.alpha_composite(frame, ((6 + stage) * FRAME_W, 0))

    for offset, pose in enumerate(EXTRA_POSES):
        frame = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))
        draw_standing(
            frame, pal, pose.get("bob", 0), pose.get("split", 0),
            pose.get("arm", "idle"), pose.get("lean", 0),
        )
        sheet.alpha_composite(frame, ((9 + offset) * FRAME_W, 0))

    out_dir = CHAR_DIR / name
    out_dir.mkdir(parents=True, exist_ok=True)
    target = out_dir / f"{name}_sheet.png"
    sheet.save(target)
    print(f"  {target.relative_to(ROOT)}  {sheet.width}x{sheet.height}  ({FRAME_COUNT} frames)")
    return sheet


def main() -> None:
    print("Generating character sheets:")
    entries = {}
    for name, spec in CHARACTERS.items():
        render_character(name, spec)
        entries[name] = {
            "sheet": f"assets/characters/{name}/{name}_sheet.png",
            "frame_size": [FRAME_W, FRAME_H],
            "feet": [12, FEET_Y],
            "animations": ANIMATIONS,
        }

    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps({"characters": entries}, indent=2), encoding="utf-8")
    print(f"Manifest: {MANIFEST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
