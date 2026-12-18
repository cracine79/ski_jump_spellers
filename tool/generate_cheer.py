"""Generates assets/audio/cheer.wav: a crowd cheering at the finish line.

How it works, three layers mixed together:
  1. Roar:     random noise ("shhh") filtered to the range of voices, its
               loudness gently wobbling like a crowd.
  2. Applause: lots of tiny clicks of noise at random moments (claps),
               filtered so they sound like hands, not ticks.
  3. Woo-hoos: a dozen made-up voices, each a buzzy tone that slides up
               ("woo!") while its vowel opens from "oo" to "ah".
The whole thing swells in fast, holds, then fades away.

Run from the project root:  python3 tool/generate_cheer.py
Change DURATION, VOICES, CLAPS_PER_SECOND or the MIX numbers to tweak it.
It takes a few seconds: it's plain Python, no extra packages needed.
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 22050  # Plenty for a crowd, and twice as fast to make.
DURATION = 2.8  # seconds
VOICES = 12  # how many "woo-hoo" voices
CLAPS_PER_SECOND = 70  # at the loudest moment
MIX_ROAR, MIX_CLAPS, MIX_VOICES = 0.35, 0.5, 0.45
PEAK = 0.8  # final loudness (1.0 = maximum)

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "cheer.wav"


class BandPass:
    """A simple filter that keeps sounds near one frequency (a "biquad")."""

    def __init__(self, hz: float, q: float):
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0
        self.tune(hz, q)

    def tune(self, hz: float, q: float) -> None:
        w0 = 2 * math.pi * hz / SAMPLE_RATE
        alpha = math.sin(w0) / (2 * q)
        a0 = 1 + alpha
        self.b0, self.b2 = alpha / a0, -alpha / a0
        self.a1, self.a2 = -2 * math.cos(w0) / a0, (1 - alpha) / a0

    def __call__(self, x0: float) -> float:
        y0 = self.b0 * x0 + self.b2 * self.x2 - self.a1 * self.y1 - self.a2 * self.y2
        self.x2, self.x1 = self.x1, x0
        self.y2, self.y1 = self.y1, y0
        return y0


def envelope(t: float) -> float:
    """Overall loudness: swell in over 0.25 s, hold, fade over the last 1.2 s."""
    rise = min(1.0, t / 0.25)
    fall = min(1.0, max(0.0, (DURATION - t) / 1.2))
    return math.sin(math.pi / 2 * rise) * fall**1.5


def roar(n: int) -> list[float]:
    low, high = BandPass(550, 0.9), BandPass(1300, 1.2)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        noise = random.uniform(-1, 1)
        wobble = 0.75 + 0.15 * math.sin(t * 9.1) + 0.1 * math.sin(t * 14.3 + 1)
        out.append((low(noise) + 0.6 * high(noise)) * wobble)
    return out


def claps(n: int) -> list[float]:
    raw = [0.0] * n
    t = 0.0
    while t < DURATION:
        # Claps get more frequent as the crowd gets going.
        rate = CLAPS_PER_SECOND * (0.3 + 0.7 * min(1.0, t / 0.4))
        t += random.expovariate(rate)
        start = int(t * SAMPLE_RATE)
        loud = random.uniform(0.3, 1.0)
        for k in range(int(0.012 * SAMPLE_RATE)):  # Each clap lasts 12 ms.
            if start + k < n:
                decay = math.exp(-k / (0.0025 * SAMPLE_RATE))
                raw[start + k] += loud * decay * random.uniform(-1, 1)
    hands = BandPass(1700, 0.8)
    return [hands(x) * 2 for x in raw]


def voice(n: int) -> list[float]:
    """One person going "woo-hoo!": returns their sound for the whole clip."""
    out = [0.0] * n
    start = random.uniform(0.0, 0.8)
    length = random.uniform(0.6, 1.4)
    base = random.uniform(260, 520)  # Some low voices, some high.
    vibrato = random.uniform(5, 7)
    f1, f2 = BandPass(300, 4), BandPass(870, 5)  # The vowel "oo".
    phase = 0.0
    first, last = int(start * SAMPLE_RATE), int((start + length) * SAMPLE_RATE)
    for i in range(first, min(last, n)):
        p = (i - first) / (last - first)  # 0 → 1 through the "woo".
        # Pitch: slide up quickly ("woo!"), then sag a little at the end.
        slide = 1 + 0.45 * math.sin(math.pi / 2 * min(1.0, p / 0.3)) - 0.12 * p
        hz = base * slide * (1 + 0.025 * math.sin(2 * math.pi * vibrato * p * length))
        phase += 2 * math.pi * hz / SAMPLE_RATE
        # A buzzy tone (a few harmonics), like vocal cords.
        tone = sum(math.sin(k * phase) / k for k in range(1, 7))
        # Every 64 samples, open the vowel a little from "oo" toward "ah".
        if i % 64 == 0:
            open_up = min(1.0, p / 0.4)
            f1.tune(300 + 450 * open_up, 4)
            f2.tune(870 + 350 * open_up, 5)
        loud = math.sin(math.pi * p) ** 0.6  # Fade in and out.
        out[i] = (f1(tone) + 0.7 * f2(tone)) * loud
    return out


def main() -> None:
    random.seed(7)  # Same sound every time the script runs.
    n = int(SAMPLE_RATE * DURATION)

    layers = [(roar(n), MIX_ROAR), (claps(n), MIX_CLAPS)]
    voices = [0.0] * n
    for _ in range(VOICES):
        for i, x in enumerate(voice(n)):
            voices[i] += x
    layers.append((voices, MIX_VOICES))

    # Make each layer peak at 1, then mix them at their MIX levels.
    mixed = [0.0] * n
    for samples, level in layers:
        peak = max(abs(s) for s in samples) or 1
        for i, s in enumerate(samples):
            mixed[i] += s / peak * level

    final = [s * envelope(i / SAMPLE_RATE) for i, s in enumerate(mixed)]
    scale = PEAK / max(abs(s) for s in final)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(
            b"".join(struct.pack("<h", int(s * scale * 32767)) for s in final)
        )
    print(f"Wrote {OUT} ({DURATION:.1f}s)")


if __name__ == "__main__":
    main()
