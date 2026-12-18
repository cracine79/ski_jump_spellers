"""Prepares the start screen art (a tool, NOT part of the app).

Reads, from assets/Homepage/:
  logo.png  the "Ski Jump Spellers" logo
  max.png   the title_wave strip: 3 frames of Zack waving, in equal
            thirds (the skis are at the same spot in each third, so the
            frames line up as they are)
and assets/characters/girl_skier/raw/ruby.png, the same for Ruby.

Writes, to assets/Homepage/title/:
  logo.png          trimmed to its visible pixels, 1400 px wide
  title_wave_1.png  Zack's wave frames 1 and 2, cut from the strip and
  title_wave_2.png  trimmed to the SAME box, so swapping them doesn't jiggle
  ruby_wave_1.png   Ruby's, the same way
  ruby_wave_2.png

Run: tools/.venv/bin/python tools/build_homepage_art.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "Homepage"
OUT = SOURCE / "title"

LOGO_WIDTH = 1400
WAVE_FRAMES = [1, 2]  # Which frames of the strip to use (1-based).
ALPHA_CUTOFF = 40  # Fainter pixels than this count as empty when trimming.


def visible_box(image: Image.Image) -> tuple[int, int, int, int]:
    """The box around the pixels that aren't (nearly) transparent."""
    alpha = image.getchannel("A").point(lambda v: 255 if v > ALPHA_CUTOFF else 0)
    box = alpha.getbbox()
    if box is None:
        raise SystemExit("An image is completely transparent.")
    return box


def build_logo() -> None:
    logo = Image.open(SOURCE / "logo.png").convert("RGBA")
    logo = logo.crop(visible_box(logo))
    height = round(logo.height * LOGO_WIDTH / logo.width)
    logo = logo.resize((LOGO_WIDTH, height), Image.LANCZOS)
    logo.save(OUT / "logo.png", optimize=True)
    print(f"logo.png {logo.size}")


WAVES = {
    "title_wave": SOURCE / "max.png",  # Zack.
    "ruby_wave": ROOT / "assets" / "characters" / "girl_skier" / "raw" / "ruby.png",
}


def build_wave(name: str, path: Path) -> None:
    strip = Image.open(path).convert("RGBA")
    slot = strip.width // 3
    frames = [
        strip.crop(((n - 1) * slot, 0, n * slot, strip.height)) for n in WAVE_FRAMES
    ]
    # One box that fits every frame, so they stay lined up.
    boxes = [visible_box(f) for f in frames]
    box = (
        min(b[0] for b in boxes),
        min(b[1] for b in boxes),
        max(b[2] for b in boxes),
        max(b[3] for b in boxes),
    )
    for n, frame in zip(WAVE_FRAMES, frames):
        out = frame.crop(box)
        out.save(OUT / f"{name}_{n}.png", optimize=True)
        print(f"{name}_{n}.png {out.size}")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    build_logo()
    for name, path in WAVES.items():
        build_wave(name, path)
