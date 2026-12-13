"""
NEON DISTRICT - post-processing and atmosphere sprites (Phase 11)
================================================================

WHY THIS SCRIPT EXISTS
----------------------
Two visual layers need artwork that is cheap and resolution-independent:

  * a vignette that darkens the screen edges, which focuses the eye on the fight
    and hides the hard cut at the viewport border
  * a soft radial glow reused for neon light pools and pickup highlights

Both are pure gradients, so they are generated rather than drawn by hand.

Run:  python tools/generate_vfx_assets.py
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FX = ROOT / "assets" / "effects"

VIGNETTE_W, VIGNETTE_H = 960, 540
GLOW_SIZE = 64


def vignette() -> None:
    image = Image.new("RGBA", (VIGNETTE_W, VIGNETTE_H), (0, 0, 0, 0))
    pixels = image.load()
    cx, cy = VIGNETTE_W / 2.0, VIGNETTE_H / 2.0
    max_distance = math.hypot(cx, cy)
    for y in range(VIGNETTE_H):
        for x in range(VIGNETTE_W):
            distance = math.hypot(x - cx, y - cy) / max_distance
            # Clear in the middle, opaque at the corners, eased so the darkening
            # is not visible as a ring.
            alpha = int(255 * max(0.0, (distance - 0.42) / 0.58) ** 1.7)
            pixels[x, y] = (2, 3, 9, alpha)
    image.save(FX / "vignette.png")
    print(f"  {(FX / 'vignette.png').relative_to(ROOT)}  {VIGNETTE_W}x{VIGNETTE_H}")


def glow() -> None:
    image = Image.new("RGBA", (GLOW_SIZE, GLOW_SIZE), (0, 0, 0, 0))
    pixels = image.load()
    centre = GLOW_SIZE / 2.0
    for y in range(GLOW_SIZE):
        for x in range(GLOW_SIZE):
            distance = math.hypot(x - centre + 0.5, y - centre + 0.5) / centre
            if distance >= 1.0:
                continue
            falloff = (1.0 - distance) ** 2.2
            pixels[x, y] = (255, 255, 255, int(255 * falloff))
    image.save(FX / "glow_soft.png")
    print(f"  {(FX / 'glow_soft.png').relative_to(ROOT)}  {GLOW_SIZE}x{GLOW_SIZE}")


def main() -> None:
    FX.mkdir(parents=True, exist_ok=True)
    print("Post-processing and atmosphere:")
    vignette()
    glow()


if __name__ == "__main__":
    main()
