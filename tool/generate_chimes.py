"""Generates assets/audio/chime_0.wav … chime_7.wav: light "ting" sounds for
picking up snowflakes, each one a step higher than the last.

The game plays chime_0 for the first snowflake, chime_1 for the next one
picked up in a row, and so on, so a run of snowflakes climbs up a happy
scale. The steps follow a major pentatonic scale (do re mi so la), which
always sounds cheerful, whatever order the notes come in.

How it works: a small bell is a few sine waves ("partials") at the note's
pitch and some higher, not-quite-harmonic pitches. Each one starts with a
tiny fade-in (so there's no click) and dies away quickly, the higher ones
faster, like a real bell.

Run from the project root:  python3 tool/generate_chimes.py
Change BASE_HZ, STEPS, DURATION or PEAK to tweak the sound.
"""

import math
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
DURATION = 0.45  # seconds
BASE_HZ = 1046.5  # the first chime: a high C
# Semitones above BASE_HZ for each chime: C D E G A C D E.
STEPS = [0, 2, 4, 7, 9, 12, 14, 16]
PEAK = 0.45  # loudness (1.0 = maximum); light, so it doesn't get tiring

# Each partial: (pitch × the note, loudness, how fast it dies away).
PARTIALS = [
    (1.0, 1.0, 9.0),
    (2.0, 0.35, 14.0),
    (2.76, 0.25, 20.0),
    (5.4, 0.08, 32.0),
]

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"


def chime(hz: float) -> list[float]:
    n = int(SAMPLE_RATE * DURATION)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.004)  # 4 ms fade-in: no click.
        value = sum(
            loud * math.exp(-decay * t) * math.sin(2 * math.pi * hz * ratio * t)
            for ratio, loud, decay in PARTIALS
        )
        samples.append(value * attack)
    # Scale so the loudest moment hits PEAK.
    top = max(abs(s) for s in samples)
    return [s / top * PEAK for s in samples]


def save(path: Path, samples: list[float]) -> None:
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(
            b"".join(struct.pack("<h", int(s * 32767)) for s in samples)
        )


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for index, semitones in enumerate(STEPS):
        hz = BASE_HZ * 2 ** (semitones / 12)
        path = OUT_DIR / f"chime_{index}.wav"
        save(path, chime(hz))
        print(f"wrote {path.name}  ({hz:.0f} Hz)")


if __name__ == "__main__":
    main()
