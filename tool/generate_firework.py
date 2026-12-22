"""Generates assets/audio/firework.wav: one friendly firework for the bonus
jump celebration.

How it works, three parts one after another:
  1. Whistle: a soft tone sliding up in pitch as the rocket climbs.
  2. Pop:     a short, rounded thump of filtered noise (not a loud bang,
              so it's never scary).
  3. Crackle: lots of tiny sparkly clicks that thin out and fade, like
              glitter falling.

Run from the project root:  python3 tool/generate_firework.py
Change WHISTLE_TIME, POP_MIX, CRACKLES or PEAK to tweak it.
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
WHISTLE_TIME = 0.45  # seconds of rising whistle
TAIL_TIME = 0.9  # seconds of pop and crackle after it
WHISTLE_FROM, WHISTLE_TO = 700.0, 1500.0  # Hz
POP_MIX = 0.8
CRACKLES = 140  # tiny clicks in the crackle
PEAK = 0.5  # loudness (1.0 = maximum)

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "firework.wav"


def main() -> None:
    random.seed(11)  # Same sound every time.
    total = int(SAMPLE_RATE * (WHISTLE_TIME + TAIL_TIME))
    pop_at = int(SAMPLE_RATE * WHISTLE_TIME)
    samples = [0.0] * total

    # 1. Whistle: quiet, sliding up, fading in and out.
    phase = 0.0
    for i in range(pop_at):
        p = i / pop_at
        hz = WHISTLE_FROM + (WHISTLE_TO - WHISTLE_FROM) * p * p
        phase += 2 * math.pi * hz / SAMPLE_RATE
        envelope = math.sin(math.pi * p) * 0.25
        samples[i] += math.sin(phase) * envelope

    # 2. Pop: low-passed noise with a fast decay.
    smooth = 0.0
    for i in range(pop_at, total):
        t = (i - pop_at) / SAMPLE_RATE
        smooth += (random.uniform(-1, 1) - smooth) * 0.12
        attack = min(1.0, t / 0.004)
        samples[i] += smooth * 3.0 * attack * math.exp(-t * 18) * POP_MIX

    # 3. Crackle: short bright clicks, more at first, fading away.
    for _ in range(CRACKLES):
        when = TAIL_TIME * (random.random() ** 1.8) * 0.95
        start = pop_at + int(SAMPLE_RATE * (0.05 + when))
        length = int(SAMPLE_RATE * 0.006)
        loud = 0.35 * math.exp(-when * 2.5)
        for k in range(length):
            i = start + k
            if i >= total:
                break
            samples[i] += random.uniform(-1, 1) * loud * (1 - k / length)

    # Fade the very end, then scale to PEAK.
    fade = int(SAMPLE_RATE * 0.08)
    for k in range(fade):
        samples[total - 1 - k] *= k / fade
    top = max(abs(s) for s in samples) or 1
    data = b"".join(
        struct.pack("<h", int(max(-1, min(1, s / top * PEAK)) * 32767))
        for s in samples
    )
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(data)
    print(f"wrote {OUT} ({total / SAMPLE_RATE:.2f} s)")


if __name__ == "__main__":
    main()
