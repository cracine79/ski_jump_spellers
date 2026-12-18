"""Generates assets/audio/tap.wav: a soft, bubbly "boop" for pressing a
menu button.

How it works: a round sine tone that slides quickly UP in pitch (a
cheerful "pop") with a little second tone an octave above for sparkle.
It fades out in about a tenth of a second, so it's light, not clicky.

Run from the project root:  python3 tool/generate_tap.py
Change START_HZ, END_HZ, DURATION or PEAK to tweak the sound.
"""

import math
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
DURATION = 0.16  # seconds
START_HZ = 420.0
END_HZ = 860.0
SPARKLE = 0.25  # How loud the octave-up tone is.
PEAK = 0.55  # loudness (1.0 = maximum)

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "tap.wav"


def main() -> None:
    n = int(SAMPLE_RATE * DURATION)
    samples = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Pitch glides up fast, then settles.
        hz = END_HZ - (END_HZ - START_HZ) * math.exp(-t * 40)
        phase += 2 * math.pi * hz / SAMPLE_RATE
        attack = min(1.0, t / 0.004)  # No click at the start.
        fade = math.exp(-t * 30)
        value = math.sin(phase) + SPARKLE * math.sin(phase * 2)
        samples.append(value * attack * fade)
    loudest = max(abs(s) for s in samples)
    with wave.open(str(OUT), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SAMPLE_RATE)
        out.writeframes(
            b"".join(
                struct.pack("<h", int(s / loudest * PEAK * 32767)) for s in samples
            )
        )
    print(f"Wrote {OUT}")


if __name__ == "__main__":
    main()
