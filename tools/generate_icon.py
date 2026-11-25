"""
NEON DISTRICT - application icon (Phase 10)
===========================================

Draws a 128x128 icon from the same palette as the game: a dark plate, a cyan
isometric diamond and a magenta inner diamond. No text, so it stays legible at
16x16 in a taskbar.

Run:  python tools/generate_icon.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "ui" / "icon.png"

SIZE = 128
BG = (6, 8, 18, 255)
CYAN = (53, 231, 255, 255)
MAGENTA = (255, 62, 165, 255)
DEEP = (18, 20, 40, 255)


def main() -> None:
    image = Image.new("RGBA", (SIZE, SIZE), BG)
    draw = ImageDraw.Draw(image)

    for inset in range(10, 22):
        alpha = int(255 * (1.0 - (inset - 10) / 12.0))
        draw.rectangle([inset, inset, SIZE - inset, SIZE - inset], outline=(53, 231, 255, alpha))

    draw.polygon([(64, 20), (112, 44), (64, 68), (16, 44)], fill=DEEP, outline=CYAN)
    draw.polygon([(64, 56), (112, 80), (64, 104), (16, 80)], fill=(30, 12, 30, 255), outline=MAGENTA)
    draw.line([(64, 20), (64, 104)], fill=(255, 255, 255, 90), width=1)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    image.save(OUT)
    print(f"  {OUT.relative_to(ROOT)}  {SIZE}x{SIZE}")


if __name__ == "__main__":
    main()
