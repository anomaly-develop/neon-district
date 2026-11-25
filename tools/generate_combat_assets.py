"""
NEON DISTRICT - combat asset generator (Phase 3)
================================================

WHY THIS SCRIPT EXISTS
----------------------
Weapons need a sprite and a voice before the combat system can be tested. No
external art or audio is available, so both are synthesised here:

  * weapon sprites   - 28x10-ish pixel art, grip at the LEFT edge, barrel points
                       +X so WeaponHandler can rotate one pivot for every weapon
  * weapon sounds    - short 16-bit mono WAVs (22050 Hz) built from noise bursts
                       and decaying tones, so each weapon is audibly distinct

Everything is procedural and deterministic (fixed RNG seed), so re-running the
script reproduces identical files.

Run:  python tools/generate_combat_assets.py
Output: assets/weapons/*.png, assets/audio/sfx/*.wav,
        assets/weapons/weapons_manifest.json
"""

from __future__ import annotations

import json
import math
import random
import struct
import wave
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
WEAPON_DIR = ROOT / "assets" / "weapons"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
FX_DIR = ROOT / "assets" / "effects"
MANIFEST = WEAPON_DIR / "weapons_manifest.json"

SAMPLE_RATE = 22050
RNG = random.Random(2077)

# Shared palette with the tilesets/characters.
OUTLINE = (5, 6, 13)
STEEL = (150, 158, 178)
STEEL_HI = (210, 216, 228)
DARK_STEEL = (74, 78, 96)
GRIP = (46, 34, 34)
GRIP_HI = (78, 58, 52)
CYAN = (53, 231, 255)
MAGENTA = (255, 62, 165)
WOOD = (104, 70, 44)
WOOD_HI = (140, 98, 62)

W, H = 30, 12


# ---------------------------------------------------------------------------
# Weapon sprites
# ---------------------------------------------------------------------------
def canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def box(d: ImageDraw.ImageDraw, x0, y0, x1, y1, colour) -> None:
    if x1 >= x0 and y1 >= y0:
        d.rectangle([x0, y0, x1, y1], fill=colour)


def sprite_knife() -> Image.Image:
    img, d = canvas()
    box(d, 2, 5, 8, 8, GRIP)          # handle
    box(d, 3, 6, 7, 7, GRIP_HI)
    box(d, 9, 5, 10, 8, OUTLINE)      # guard
    box(d, 11, 5, 24, 6, STEEL)       # blade
    box(d, 11, 5, 22, 5, STEEL_HI)
    box(d, 25, 5, 27, 6, STEEL_HI)    # tip
    return img


def sprite_katana() -> Image.Image:
    img, d = canvas()
    box(d, 1, 5, 9, 8, GRIP)
    box(d, 2, 6, 8, 7, MAGENTA)       # wrapped grip
    box(d, 10, 3, 10, 9, OUTLINE)     # tsuba
    box(d, 11, 4, 27, 5, STEEL_HI)    # long blade
    box(d, 11, 6, 26, 6, STEEL)
    return img


def sprite_bat() -> Image.Image:
    img, d = canvas()
    box(d, 1, 5, 6, 8, GRIP)
    box(d, 2, 6, 5, 7, GRIP_HI)
    box(d, 7, 4, 20, 9, WOOD)         # barrel tapers wide
    box(d, 21, 3, 27, 10, WOOD_HI)
    box(d, 8, 4, 26, 4, WOOD_HI)
    return img


def sprite_pipe() -> Image.Image:
    img, d = canvas()
    box(d, 1, 5, 27, 8, DARK_STEEL)
    box(d, 2, 5, 26, 6, STEEL)
    box(d, 1, 4, 3, 9, OUTLINE)       # grip ring
    box(d, 24, 4, 26, 9, OUTLINE)
    return img


def sprite_axe() -> Image.Image:
    img, d = canvas()
    box(d, 1, 5, 20, 7, WOOD)         # haft
    box(d, 1, 6, 19, 6, WOOD_HI)
    box(d, 18, 1, 27, 4, STEEL)       # head above the haft
    box(d, 18, 8, 27, 11, STEEL)
    box(d, 25, 1, 27, 11, STEEL_HI)
    return img


def sprite_pistol() -> Image.Image:
    img, d = canvas()
    box(d, 6, 3, 22, 6, OUTLINE)      # slide
    box(d, 7, 4, 21, 5, STEEL)
    box(d, 7, 4, 20, 4, STEEL_HI)
    box(d, 6, 7, 10, 11, OUTLINE)     # grip
    box(d, 7, 8, 9, 10, GRIP)
    box(d, 22, 5, 24, 6, DARK_STEEL)  # muzzle
    return img


def sprite_revolver() -> Image.Image:
    img, d = canvas()
    box(d, 4, 3, 20, 6, OUTLINE)
    box(d, 5, 4, 19, 5, STEEL_HI)
    box(d, 8, 6, 13, 10, OUTLINE)     # cylinder
    box(d, 9, 7, 12, 9, STEEL)
    box(d, 5, 7, 8, 11, OUTLINE)      # grip
    box(d, 6, 8, 7, 10, GRIP)
    box(d, 20, 4, 27, 5, STEEL)       # long barrel
    return img


def sprite_shotgun() -> Image.Image:
    img, d = canvas()
    box(d, 1, 4, 6, 9, GRIP)          # stock
    box(d, 2, 5, 5, 8, WOOD)
    box(d, 6, 4, 14, 7, OUTLINE)      # receiver
    box(d, 7, 5, 13, 6, DARK_STEEL)
    box(d, 14, 4, 28, 5, STEEL)       # upper barrel
    box(d, 14, 6, 27, 7, DARK_STEEL)  # lower barrel
    return img


def sprite_smg() -> Image.Image:
    img, d = canvas()
    box(d, 2, 4, 5, 8, OUTLINE)       # stock
    box(d, 5, 3, 18, 7, OUTLINE)      # body
    box(d, 6, 4, 17, 6, DARK_STEEL)
    box(d, 10, 7, 13, 11, OUTLINE)    # magazine
    box(d, 11, 8, 12, 10, STEEL)
    box(d, 18, 4, 27, 6, STEEL)       # barrel
    box(d, 20, 3, 22, 4, CYAN)        # optic
    return img


def sprite_rifle() -> Image.Image:
    img, d = canvas()
    box(d, 0, 4, 5, 8, OUTLINE)       # stock
    box(d, 1, 5, 4, 7, DARK_STEEL)
    box(d, 5, 3, 20, 7, OUTLINE)      # receiver
    box(d, 6, 4, 19, 6, STEEL)
    box(d, 11, 7, 15, 11, OUTLINE)    # magazine
    box(d, 12, 8, 14, 10, DARK_STEEL)
    box(d, 20, 4, 29, 6, STEEL)       # barrel
    box(d, 23, 2, 26, 3, CYAN)        # rail optic
    return img


SPRITES = {
    "knife": sprite_knife,
    "katana": sprite_katana,
    "bat": sprite_bat,
    "pipe": sprite_pipe,
    "axe": sprite_axe,
    "pistol": sprite_pistol,
    "revolver": sprite_revolver,
    "shotgun": sprite_shotgun,
    "smg": sprite_smg,
    "rifle": sprite_rifle,
}


# ---------------------------------------------------------------------------
# Audio synthesis
# ---------------------------------------------------------------------------
def envelope(i: int, count: int, decay: float, attack: float = 0.005) -> float:
    t = i / SAMPLE_RATE
    if t < attack:
        return t / attack
    return math.exp(-(t - attack) * decay)


def noise_burst(count: int, decay: float, gain: float = 1.0) -> list[float]:
    return [RNG.uniform(-1.0, 1.0) * envelope(i, count, decay) * gain for i in range(count)]


def tone(count: int, freq: float, decay: float, gain: float = 1.0, sweep: float = 0.0) -> list[float]:
    out = []
    phase = 0.0
    for i in range(count):
        t = i / SAMPLE_RATE
        f = freq * (1.0 + sweep * t)
        phase += 2.0 * math.pi * f / SAMPLE_RATE
        out.append(math.sin(phase) * envelope(i, count, decay) * gain)
    return out


def mix(*layers: list[float]) -> list[float]:
    count = max(len(layer) for layer in layers)
    out = [0.0] * count
    for layer in layers:
        for i, value in enumerate(layer):
            out[i] += value
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.85 for v in out]


def highpass(samples: list[float]) -> list[float]:
    return [samples[0]] + [samples[i] - samples[i - 1] for i in range(1, len(samples))]


def seconds(value: float) -> int:
    return int(SAMPLE_RATE * value)


def write_wav(name: str, samples: list[float]) -> None:
    target = SFX_DIR / f"{name}.wav"
    with wave.open(str(target), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32000)) for s in samples)
        handle.writeframes(frames)
    print(f"  {target.relative_to(ROOT)}  {len(samples) / SAMPLE_RATE:.2f}s")


def build_sounds() -> None:
    n = seconds
    write_wav("pistol", mix(noise_burst(n(0.14), 34), tone(n(0.14), 150, 26, 0.8, sweep=-0.4)))
    write_wav("revolver", mix(noise_burst(n(0.24), 24), tone(n(0.24), 95, 16, 1.0, sweep=-0.35)))
    write_wav("shotgun", mix(noise_burst(n(0.34), 17), tone(n(0.34), 70, 11, 1.0, sweep=-0.3)))
    write_wav("smg", mix(noise_burst(n(0.09), 48), tone(n(0.09), 220, 40, 0.5, sweep=-0.5)))
    write_wav("rifle", mix(noise_burst(n(0.18), 30), tone(n(0.18), 130, 22, 0.9, sweep=-0.45)))
    write_wav("knife", highpass(noise_burst(n(0.16), 26)) + [0.0] * 0)
    write_wav("katana", highpass(mix(noise_burst(n(0.26), 18), tone(n(0.26), 2400, 14, 0.25, sweep=-0.6))))
    write_wav("bat", mix(tone(n(0.2), 160, 20, 1.0, sweep=-0.5), noise_burst(n(0.2), 34, 0.6)))
    write_wav("pipe", mix(tone(n(0.28), 880, 12, 0.7), tone(n(0.28), 1320, 15, 0.4), noise_burst(n(0.2), 30, 0.5)))
    write_wav("axe", mix(tone(n(0.22), 120, 18, 1.0, sweep=-0.4), highpass(noise_burst(n(0.22), 22, 0.5))))

    # utility sounds
    click = mix(noise_burst(n(0.03), 120, 0.8), tone(n(0.03), 1800, 90, 0.4))
    write_wav("dry", click)
    write_wav("reload", click + [0.0] * n(0.14) + click)
    write_wav("fists", mix(tone(n(0.1), 190, 40, 0.8, sweep=-0.5), noise_burst(n(0.1), 60, 0.4)))
    write_wav("hit", mix(tone(n(0.12), 220, 34, 0.9, sweep=-0.6), noise_burst(n(0.06), 70, 0.5)))
    write_wav("enemy_die", mix(tone(n(0.3), 300, 9, 0.7, sweep=-0.7), noise_burst(n(0.06), 60, 0.5)))
    write_wav("pickup", mix(tone(n(0.07), 880, 30, 0.6), [0.0] * n(0.05) + tone(n(0.09), 1320, 26, 0.6)))
    write_wav("impact", mix(noise_burst(n(0.05), 90, 0.8), tone(n(0.05), 900, 70, 0.3)))
    write_wav("empty_click", click)


# ---------------------------------------------------------------------------
# Effect sprites
# ---------------------------------------------------------------------------
def build_effects() -> None:
    # Muzzle flash: a 4-point star, bright core, cyan fringe.
    size = 16
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(0, 8), (7, 6), (8, 0), (9, 6), (16, 8), (9, 10), (8, 16), (7, 10)], fill=(255, 236, 180, 255))
    d.polygon([(3, 8), (8, 7), (8, 3), (8, 13), (8, 9), (13, 8)], fill=(255, 255, 255, 255))
    d.rectangle([7, 7, 9, 9], fill=(255, 255, 255, 255))
    img.save(FX_DIR / "muzzle_flash.png")
    print(f"  {(FX_DIR / 'muzzle_flash.png').relative_to(ROOT)}  16x16")

    spark = Image.new("RGBA", (6, 6), (0, 0, 0, 0))
    ds = ImageDraw.Draw(spark)
    ds.rectangle([2, 0, 3, 5], fill=(255, 240, 200, 255))
    ds.rectangle([0, 2, 5, 3], fill=(255, 200, 120, 220))
    ds.rectangle([2, 2, 3, 3], fill=(255, 255, 255, 255))
    spark.save(FX_DIR / "impact_spark.png")
    print(f"  {(FX_DIR / 'impact_spark.png').relative_to(ROOT)}  6x6")

    # Soft radial light for PointLight2D (neon pools, muzzle glow).
    light = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    dl = ImageDraw.Draw(light)
    for r in range(31, 0, -1):
        a = int(255 * (1.0 - r / 32.0) ** 2)
        dl.ellipse([32 - r, 32 - r, 32 + r, 32 + r], fill=(255, 255, 255, a))
    light.save(FX_DIR / "light_radial.png")
    print(f"  {(FX_DIR / 'light_radial.png').relative_to(ROOT)}  64x64")

    rain = Image.new("RGBA", (2, 10), (0, 0, 0, 0))
    dr = ImageDraw.Draw(rain)
    dr.rectangle([0, 0, 1, 9], fill=(200, 235, 255, 190))
    rain.save(FX_DIR / "rain_streak.png")
    print(f"  {(FX_DIR / 'rain_streak.png').relative_to(ROOT)}  2x10")


def main() -> None:
    WEAPON_DIR.mkdir(parents=True, exist_ok=True)
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    FX_DIR.mkdir(parents=True, exist_ok=True)

    print("Weapon sprites:")
    entries = {}
    for weapon_id, draw_fn in SPRITES.items():
        img = draw_fn()
        path = WEAPON_DIR / f"{weapon_id}.png"
        img.save(path)
        print(f"  {path.relative_to(ROOT)}  {img.width}x{img.height}")
        entries[weapon_id] = {
            "sprite": f"assets/weapons/{weapon_id}.png",
            "sound": f"assets/audio/sfx/{weapon_id}.wav",
            "sprite_width": img.width,
        }

    print("Sounds:")
    build_sounds()

    print("Effects:")
    build_effects()

    MANIFEST.write_text(json.dumps({"weapons": entries}, indent=2), encoding="utf-8")
    print(f"Manifest: {MANIFEST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
