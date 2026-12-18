"""Generates assets/audio/bonk.wav: a soft, cartoony "bonk" for bumping
into an obstacle.

How it works: a low sine tone that drops quickly in pitch (like a
rubbery "boing" cut short), plus a short puff of filtered noise for the
soft thud of snow. Both die away fast, so it's gentle, not scary.

Run from the project root:  python3 tool/generate_bonk.py
Change START_HZ, END_HZ, DURATION or PEAK to tweak the sound.
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
DURATION = 0.32  # seconds
START_HZ = 330.0  # the "bo-"
END_HZ = 110.0  # the "-nk"
NOISE_MIX = 0.35  # how much snowy thud
PEAK = 0.6  # loudness (1.0 = maximum)

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "bonk.wav"


def main() -> None:
    random.seed(7)  # Same sound every time.
    n = int(SAMPLE_RATE * DURATION)
    samples = []
    phase = 0.0
    smooth = 0.0  # A simple low-pass filter for the noise: makes it soft.
    for i in range(n):
        t = i / SAMPLE_RATE
        p = i / n
        hz = END_HZ + (START_HZ - END_HZ) * math.exp(-t * 28)
        phase += 2 * math.pi * hz / SAMPLE_RATE
        attack = min(1.0, t / 0.003)  # No click at the start.
        tone = math.sin(phase) * math.exp(-t * 11)
        smooth += (random.uniform(-1, 1) - smooth) * 0.08
        thud = smooth * math.exp(-t * 30) * 4
        fade = 1 - max(0.0, (p - 0.85) / 0.15)  # Clean ending.
        samples.append((tone + thud * NOISE_MIX) * attack * fade)

    top = max(abs(s) for s in samples)
    samples = [s / top * PEAK for s in samples]
    with wave.open(str(OUT), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))
    print(f"wrote {OUT.name}")


if __name__ == "__main__":
    main()
