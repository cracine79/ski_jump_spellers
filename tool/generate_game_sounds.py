"""Generates the newer game sounds in assets/audio/ (a tool, NOT part of the app):

  swoosh.wav       a quick, soft "fsh" for changing lanes
  takeoff.wav      a springy "fwoomp" as the skier leaves the ramp
  sparkle.wav      a fast rising sprinkle of bells for a right answer
  cheer_short.wav  the first second of cheer.wav, faded out: a quick "yay!"
                   for a right answer (run generate_cheer.py first)
  fanfare.wav      a short, bright brass fanfare for unlocking a character
  incoming/moose.wav  a cartoon moose "mwaaa-uhh" bellow (no CC0 moose call
                   was found). Run tool/import_sounds.sh afterwards to turn
                   it into animals/moose.m4a like the other animal calls.

How they're made:
  - swoosh and takeoff: random noise ("shhh") through a filter whose pitch
    sweeps, so the hiss moves like air rushing past. takeoff adds a tone
    gliding up, for the spring.
  - sparkle: five bell notes going up a major chord, each a mix of a few
    pure tones (like a real bell) that rings and fades.
  - fanfare: "brass" notes made of many harmonics that get brighter as
    each note swells, playing da-da-da-DAAA up a C major chord.
  - moose: a low buzzy voice (a sawtooth wave) sliding down in pitch,
    shaped by two filters set to the "aa" vowel that slide toward "uh",
    with a rough flutter and a little breath, like a long nasal "mwaaa".

Run from the project root:  python3 tool/generate_game_sounds.py
Plain Python, no extra packages needed. The same sounds come out every
time (the random noise always starts from the same seed).
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
AUDIO = Path(__file__).resolve().parent.parent / "assets" / "audio"


class BandPass:
    """A simple filter that keeps sounds near one frequency (a "biquad")."""

    def __init__(self, hz: float, q: float):
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0
        self.tune(hz, q)

    def tune(self, hz: float, q: float) -> None:
        w = 2 * math.pi * hz / SAMPLE_RATE
        alpha = math.sin(w) / (2 * q)
        a0 = 1 + alpha
        self.b0, self.b2 = alpha / a0, -alpha / a0
        self.a1, self.a2 = -2 * math.cos(w) / a0, (1 - alpha) / a0

    def __call__(self, x: float) -> float:
        y = self.b0 * x + self.b2 * self.x2 - self.a1 * self.y1 - self.a2 * self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def save(name: str, samples: list[float], peak: float) -> None:
    """Scales the loudest moment to [peak] and writes a 16-bit mono WAV."""
    top = max(abs(s) for s in samples) or 1.0
    frames = b"".join(
        struct.pack("<h", int(max(-1, min(1, s / top * peak)) * 32767))
        for s in samples
    )
    with wave.open(str(AUDIO / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(frames)
    print(f"{name}  {len(samples) / SAMPLE_RATE:.2f} s")


def swell(t: float, rise: float, fall_from: float, end: float) -> float:
    """0 → 1 over [rise] seconds, 1 until [fall_from], then smoothly to 0
    at [end]."""
    if t < rise:
        return math.sin(t / rise * math.pi / 2) ** 2
    if t < fall_from:
        return 1.0
    return max(0.0, math.cos((t - fall_from) / (end - fall_from) * math.pi / 2)) ** 2


def swoosh() -> None:
    duration = 0.28
    f = BandPass(1500, 1.2)
    out = []
    for i in range(int(duration * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        u = t / duration
        # Up then down, like air rushing past.
        f.tune(900 + 1600 * math.sin(u * math.pi), 1.2)
        out.append(f(random.uniform(-1, 1)) * swell(t, 0.07, 0.11, duration))
    save("swoosh.wav", out, 0.5)


def takeoff() -> None:
    duration = 0.6
    hiss = BandPass(400, 1.4)
    out = []
    phase = 0.0
    for i in range(int(duration * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        u = t / duration
        # Rushing air rising fast...
        hiss.tune(400 + 2600 * u ** 0.7, 1.4)
        air = hiss(random.uniform(-1, 1)) * swell(t, 0.05, 0.25, duration)
        # ...and a springy "boing" gliding up, fading quickly.
        hz = 180 + 520 * (1 - (1 - min(1, u * 2.2)) ** 2)
        phase += 2 * math.pi * hz / SAMPLE_RATE
        spring = math.sin(phase) * math.exp(-t * 9) * 0.9
        out.append(air + spring)
    save("takeoff.wav", out, 0.7)


def bell(t: float, hz: float) -> float:
    """A small bell: a few pure tones at bell-like ratios, ringing out."""
    if t < 0:
        return 0.0
    attack = min(1.0, t / 0.004)
    return attack * (
        math.sin(2 * math.pi * hz * t) * math.exp(-t * 7)
        + 0.5 * math.sin(2 * math.pi * hz * 2.76 * t) * math.exp(-t * 12)
        + 0.25 * math.sin(2 * math.pi * hz * 5.4 * t) * math.exp(-t * 18)
    )


def sparkle() -> None:
    duration = 0.8
    c6 = 1046.5
    notes = [c6 * 2 ** (s / 12) for s in (0, 4, 7, 12, 16)]  # C E G C E
    out = []
    for i in range(int(duration * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        out.append(sum(bell(t - n * 0.055, hz) for n, hz in enumerate(notes)))
    save("sparkle.wav", out, 0.45)


def cheer_short() -> None:
    """The start of cheer.wav, faded out after about a second."""
    source = AUDIO / "cheer.wav"
    if not source.exists():
        print("cheer_short.wav  SKIPPED: run tool/generate_cheer.py first")
        return
    with wave.open(str(source), "rb") as w:
        rate, width = w.getframerate(), w.getsampwidth()
        assert width == 2 and w.getnchannels() == 1
        data = w.readframes(w.getnframes())
    samples = [s[0] / 32767 for s in struct.iter_unpack("<h", data)]
    length = int(1.1 * rate)
    fade = int(0.35 * rate)
    out = []
    for i, s in enumerate(samples[:length]):
        left = length - i
        out.append(s * (min(1.0, left / fade) ** 2))
    # Written at the cheer's own sample rate.
    top = max(abs(s) for s in out) or 1.0
    with wave.open(str(AUDIO / "cheer_short.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(s / top * 0.7 * 32767)) for s in out))
    print(f"cheer_short.wav  {length / rate:.2f} s")


def brass(t: float, hz: float, length: float) -> float:
    """One brass note: harmonics that brighten as it swells, with a little
    wobble (vibrato) on long notes."""
    if t < 0 or t > length + 0.25:
        return 0.0
    loud = swell(t, 0.03, length, length + 0.25)
    bright = 0.35 + 0.65 * min(1.0, t / 0.08)  # Brighter after the attack.
    vibrato = 1 + 0.004 * math.sin(2 * math.pi * 5.5 * t) * min(1.0, t / 0.3)
    total = 0.0
    for n in range(1, 10):
        total += math.sin(2 * math.pi * hz * n * vibrato * t) * (bright ** (n - 1)) / n
    return total * loud


def fanfare() -> None:
    g4, c5, e5, g5 = 392.0, 523.25, 659.25, 783.99
    # (start, pitch, length): da-da-da-DAAA, with a chord under the end.
    notes = [
        (0.00, g4, 0.11),
        (0.15, c5, 0.11),
        (0.30, e5, 0.11),
        (0.45, g5, 0.85),
        (0.45, e5, 0.85),
        (0.45, c5, 0.85),
    ]
    duration = 1.6
    out = []
    for i in range(int(duration * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        out.append(sum(brass(t - start, hz, length) for start, hz, length in notes))
    save("fanfare.wav", out, 0.6)


def moose() -> None:
    duration = 1.5
    vowel = [BandPass(750, 4), BandPass(1150, 5)]  # "aa"
    breath = BandPass(900, 1.5)
    phase = 0.0
    out = []
    for i in range(int(duration * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        k = t / duration
        # Pitch: a quick scoop up into the call, then a long slide down.
        hz = 120 + 40 * min(1.0, t / 0.12) - 55 * k
        hz *= 1 + 0.01 * math.sin(2 * math.pi * 6 * t)
        phase = (phase + hz / SAMPLE_RATE) % 1.0
        buzz = 2 * phase - 1  # Sawtooth: bright and buzzy, like a voice.
        buzz *= 1 + 0.35 * math.sin(2 * math.pi * 28 * t)  # Rough flutter.
        if i % 256 == 0:  # The vowel slides from "aa" toward "uh".
            vowel[0].tune(750 - 200 * k, 4)
            vowel[1].tune(1150 - 250 * k, 5)
        voice = vowel[0](buzz) + 0.6 * vowel[1](buzz) + 0.25 * buzz
        air = breath(random.uniform(-1, 1)) * 0.15
        out.append((voice + air) * swell(t, 0.1, 1.0, duration))
    save("incoming/moose.wav", out, 0.8)


if __name__ == "__main__":
    random.seed(7)
    swoosh()
    takeoff()
    sparkle()
    cheer_short()
    fanfare()
    moose()
