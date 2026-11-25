"""
NEON DISTRICT - music, ambience and interface audio (Phase 8)
=============================================================

WHY THIS SCRIPT EXISTS
----------------------
Phases 1-7 shipped weapon sounds only. Presentation needs a menu theme, a combat
theme, rain ambience, footsteps and interface feedback, none of which can be
sourced externally here.

Music and ambience must loop without a click, so every sustained tone is built
from whole cycles over the loop length and the buffer is cross-faded tail-to-head.
Short one-shots (steps, UI) are plain decaying bursts.

Run:  python tools/generate_audio_extras.py
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SFX = ROOT / "assets" / "audio" / "sfx"
MUSIC = ROOT / "assets" / "audio" / "music"

RATE = 22050
RNG = random.Random(808)


def frames(seconds: float) -> int:
    return int(RATE * seconds)


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(
            b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32000)) for s in samples)
        )
    print(f"  {path.relative_to(ROOT)}  {len(samples) / RATE:.2f}s")


def normalize(samples: list[float], peak: float = 0.85) -> list[float]:
    top = max(1e-6, max(abs(s) for s in samples))
    return [s / top * peak for s in samples]


def adsr(count: int, attack: float, decay: float, sustain: float, release: float) -> list[float]:
    a = max(1, int(attack * RATE))
    d = max(1, int(decay * RATE))
    r = max(1, int(release * RATE))
    s = max(1, count - a - d - r)
    out = []
    for i in range(a):
        out.append(i / a)
    for i in range(d):
        out.append(1.0 - (1.0 - sustain) * (i / d))
    out.extend([sustain] * s)
    for i in range(r):
        out.append(sustain * (1.0 - i / r))
    return out[:count]


def tone(freq: float, count: int, amp: float = 1.0, shape: str = "sine") -> list[float]:
    out = []
    phase = 0.0
    for _ in range(count):
        phase += 2.0 * math.pi * freq / RATE
        if shape == "saw":
            value = 2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0
        elif shape == "square":
            value = 1.0 if math.sin(phase) >= 0.0 else -1.0
        else:
            value = math.sin(phase)
        out.append(value * amp)
    return out


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    alpha = 1.0 - math.exp(-2.0 * math.pi * cutoff_hz / RATE)
    out = []
    state = 0.0
    for sample in samples:
        state += alpha * (sample - state)
        out.append(state)
    return out


def mix_into(target: list[float], source: list[float], offset: int, gain: float = 1.0) -> None:
    for i, value in enumerate(source):
        index = offset + i
        if 0 <= index < len(target):
            target[index] += value * gain


def loop_crossfade(samples: list[float], fade_seconds: float = 0.25) -> list[float]:
    fade = int(fade_seconds * RATE)
    if fade * 2 >= len(samples):
        return samples
    body = samples[: len(samples) - fade]
    tail = samples[len(samples) - fade :]
    for i in range(fade):
        weight = i / fade
        body[i] = body[i] * weight + tail[i] * (1.0 - weight)
    return body


# ---------------------------------------------------------------------------
# One-shots
# ---------------------------------------------------------------------------
def build_one_shots() -> None:
    step = lowpass([RNG.uniform(-1.0, 1.0) for _ in range(frames(0.09))], 900.0)
    step = [s * math.exp(-i / (0.02 * RATE)) for i, s in enumerate(step)]
    write_wav(SFX / "footstep.wav", normalize(step, 0.5))

    alert = tone(880.0, frames(0.09), 0.5) + tone(1320.0, frames(0.09), 0.5)
    alert = [s * math.exp(-i / (0.05 * RATE)) for i, s in enumerate(alert)]
    write_wav(SFX / "alert.wav", normalize(alert, 0.55))

    hover = tone(1600.0, frames(0.045), 0.35)
    hover = [s * math.exp(-i / (0.012 * RATE)) for i, s in enumerate(hover)]
    write_wav(SFX / "ui_hover.wav", normalize(hover, 0.4))

    click = lowpass([RNG.uniform(-1.0, 1.0) for _ in range(frames(0.05))], 2600.0)
    click = [s * math.exp(-i / (0.01 * RATE)) for i, s in enumerate(click)]
    write_wav(SFX / "ui_click.wav", normalize(click, 0.55))

    confirm = tone(660.0, frames(0.1), 0.4) + [0.0] * frames(0.02) + tone(990.0, frames(0.12), 0.4)
    confirm = [s * math.exp(-i / (0.06 * RATE)) for i, s in enumerate(confirm)]
    write_wav(SFX / "ui_confirm.wav", normalize(confirm, 0.5))

    rain = lowpass([RNG.uniform(-1.0, 1.0) for _ in range(frames(2.0))], 1400.0)
    write_wav(MUSIC / "ambience_rain.wav", loop_crossfade(normalize(rain, 0.32), 0.2))


# ---------------------------------------------------------------------------
# Music loops
# ---------------------------------------------------------------------------
def chord_pad(root: float, ratios: list[float], count: int, amp: float) -> list[float]:
    out = [0.0] * count
    for ratio in ratios:
        mix_into(out, tone(root * ratio, count, amp), 0)
    return lowpass(out, 1200.0)


def build_menu_theme() -> None:
    length = frames(8.0)
    out = [0.0] * length
    # A minor pad, two bars of four seconds.
    mix_into(out, chord_pad(110.0, [1.0, 1.2, 1.5], frames(4.0), 0.22), 0)
    mix_into(out, chord_pad(98.0, [1.0, 1.19, 1.5], frames(4.0), 0.22), frames(4.0))

    arp = [440.0, 523.25, 659.25, 523.25]
    for index in range(16):
        note = tone(arp[index % 4], frames(0.45), 0.14)
        env = adsr(len(note), 0.01, 0.12, 0.15, 0.28)
        mix_into(out, [n * e for n, e in zip(note, env)], index * frames(0.5))

    for index in range(2):
        swell = tone(55.0, frames(4.0), 0.18)
        env = adsr(len(swell), 0.4, 0.6, 0.7, 1.2)
        mix_into(out, [s * e for s, e in zip(swell, env)], index * frames(4.0))

    write_wav(MUSIC / "music_menu.wav", loop_crossfade(normalize(out, 0.62)))


def build_combat_theme() -> None:
    length = frames(8.0)
    out = [0.0] * length
    beat = frames(0.5)

    for index in range(16):
        bass = tone(55.0, beat, 0.3, "saw")
        env = adsr(len(bass), 0.005, 0.08, 0.45, 0.12)
        mix_into(out, [s * e for s, e in zip(bass, env)], index * beat)
        if index % 4 == 0:
            kick = tone(60.0, frames(0.16), 0.55)
            kick = [s * math.exp(-i / (0.05 * RATE)) for i, s in enumerate(kick)]
            mix_into(out, kick, index * beat)
        hat = lowpass([RNG.uniform(-1.0, 1.0) for _ in range(frames(0.04))], 7000.0)
        hat = [s * math.exp(-i / (0.008 * RATE)) for i, s in enumerate(hat)]
        mix_into(out, hat, index * beat + beat // 2, 0.35)

    arp = [220.0, 261.63, 329.63, 392.0]
    for index in range(32):
        note = tone(arp[index % 4] * 2.0, frames(0.18), 0.12, "square")
        env = adsr(len(note), 0.005, 0.05, 0.25, 0.1)
        mix_into(out, [s * e for s, e in zip(note, env)], index * frames(0.25))

    write_wav(MUSIC / "music_combat.wav", loop_crossfade(normalize(out, 0.58)))


def main() -> None:
    print("Interface and ambience:")
    build_one_shots()
    print("Music:")
    build_menu_theme()
    build_combat_theme()


if __name__ == "__main__":
    main()
