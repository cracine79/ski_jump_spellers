"""Generates the five landing-hazard sounds in assets/audio/:

  bounce.wav  bumpy hops over moguls: three quick rising-falling "bup"s
  poof.wav    landing in deep powder: a soft, breathy burst of noise
  boing.wav   bouncing off hay bales: a springy, wobbling tone
  rustle.wav  crashing through bushes or a fence: crackly, leafy noise
  swish.wav   spinning out on ice: a long, smooth sweep of airy noise

All are soft and cartoony, never scary. Run from the project root:
  python3 tool/generate_hazard_sounds.py
"""

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"


def write(name: str, samples: list[float], peak: float) -> None:
    top = max(abs(s) for s in samples) or 1
    samples = [s / top * peak for s in samples]
    # Fade the last 10% so it never ends with a click.
    n = len(samples)
    for i in range(int(n * 0.9), n):
        samples[i] *= (n - i) / (n * 0.1)
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))
    print(f"wrote {name}")


def bounce() -> list[float]:
    """Three bouncy "bup"s, each a short tone that rises then falls."""
    out = []
    for k, gap in enumerate([0.16, 0.15, 0.2]):
        phase = 0.0
        n = int(SAMPLE_RATE * gap)
        for i in range(n):
            t = i / SAMPLE_RATE
            hz = 180 + 260 * math.sin(math.pi * min(1, t / 0.09)) - k * 20
            phase += 2 * math.pi * hz / SAMPLE_RATE
            env = min(1, t / 0.004) * math.exp(-t * 26)
            out.append(math.sin(phase) * env)
    return out


def poof() -> list[float]:
    """Soft, low noise that swells and fades, like snow puffing up."""
    random.seed(3)
    n = int(SAMPLE_RATE * 0.55)
    out, smooth = [], 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        smooth += (random.uniform(-1, 1) - smooth) * 0.05
        env = min(1, t / 0.03) * math.exp(-t * 7)
        out.append(smooth * env)
    return out


def boing() -> list[float]:
    """A springy tone that wobbles in pitch and slowly settles."""
    n = int(SAMPLE_RATE * 0.6)
    out, phase = [], 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        hz = 220 + 140 * math.exp(-t * 4) * math.sin(2 * math.pi * 11 * t) + 60 * math.exp(-t * 8)
        phase += 2 * math.pi * hz / SAMPLE_RATE
        env = min(1, t / 0.004) * math.exp(-t * 5)
        out.append((math.sin(phase) + 0.25 * math.sin(phase * 2)) * env)
    return out


def rustle() -> list[float]:
    """Crackly bursts of brighter noise, like leaves and twigs."""
    random.seed(11)
    n = int(SAMPLE_RATE * 0.6)
    out, smooth, last = [], 0.0, 0.0
    bursts = sorted(random.uniform(0, 0.5) for _ in range(9))
    for i in range(n):
        t = i / SAMPLE_RATE
        noise = random.uniform(-1, 1)
        hp = noise - last  # Brighter (less rumbly) noise.
        last = noise
        smooth += (hp - smooth) * 0.35
        env = sum(math.exp(-max(0, t - b) * 40) for b in bursts if t >= b)
        out.append(smooth * min(1.5, env) * math.exp(-t * 2.5))
    return out


def swish() -> list[float]:
    """A long sweep of airy noise, its brightness rising then falling."""
    random.seed(5)
    n = int(SAMPLE_RATE * 1.1)
    out, smooth = [], 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        p = i / n
        bright = 0.04 + 0.3 * math.sin(math.pi * p)  # Filter opens, then closes.
        smooth += (random.uniform(-1, 1) - smooth) * bright
        env = math.sin(math.pi * p) ** 1.5
        out.append(smooth * env)
    return out


if __name__ == "__main__":
    write("bounce.wav", bounce(), 0.55)
    write("poof.wav", poof(), 0.6)
    write("boing.wav", boing(), 0.5)
    write("rustle.wav", rustle(), 0.5)
    write("swish.wav", swish(), 0.45)
