"""Generates assets/audio/whoosh.wav: a rising "whoosh" for jump announcements.

How it works: random noise (a "shhh" sound) is passed through a band-pass
filter whose centre frequency sweeps upward, so the hiss rises in pitch.
A quiet sine tone gliding upward is mixed in to make the rise clearer.
The volume swells in, then fades out quickly at the end.

Run from the project root:  python3 tool/generate_whoosh.py
Change DURATION, START_HZ, END_HZ or TONE_MIX to tweak the sound.
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
DURATION = 0.95  # seconds
START_HZ = 250.0  # where the hiss starts
END_HZ = 3200.0  # where it ends up
Q = 1.6  # filter sharpness: higher = more "whistly"
TONE_MIX = 0.12  # how much of the rising tone to mix in
PEAK = 0.8  # final loudness (1.0 = maximum)

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "whoosh.wav"


def main() -> None:
    random.seed(42)  # Same sound every time the script runs.
    n = int(SAMPLE_RATE * DURATION)
    samples = []

    # Band-pass filter state (RBJ "constant 0 dB peak gain" biquad).
    x1 = x2 = y1 = y2 = 0.0
    tone_phase = 0.0

    for i in range(n):
        p = i / n  # Progress through the sound, 0 → 1.

        # Sweep the filter upward, faster toward the end.
        f0 = START_HZ * (END_HZ / START_HZ) ** (p**1.4)
        w0 = 2 * math.pi * f0 / SAMPLE_RATE
        alpha = math.sin(w0) / (2 * Q)
        b0, b2 = alpha, -alpha
        a0, a1, a2 = 1 + alpha, -2 * math.cos(w0), 1 - alpha

        x0 = random.uniform(-1, 1)
        y0 = (b0 * x0 + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1 = x1, x0
        y2, y1 = y1, y0

        # A soft sine gliding from 180 Hz up to 720 Hz.
        tone_hz = 180 * 4 ** p
        tone_phase += 2 * math.pi * tone_hz / SAMPLE_RATE
        tone = math.sin(tone_phase)

        # Swell in over 75% of the sound, then fade out.
        if p < 0.75:
            env = math.sin(math.pi / 2 * p / 0.75) ** 2
        else:
            env = math.cos(math.pi / 2 * (p - 0.75) / 0.25) ** 2

        samples.append(env * ((1 - TONE_MIX) * y0 * 3 + TONE_MIX * tone))

    peak = max(abs(s) for s in samples)
    scale = PEAK / peak

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(
            b"".join(struct.pack("<h", int(s * scale * 32767)) for s in samples)
        )
    print(f"Wrote {OUT} ({DURATION:.2f}s)")


if __name__ == "__main__":
    main()
