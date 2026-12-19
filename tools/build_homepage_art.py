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

from PIL import Image, ImageChops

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
    "penny_wave": ROOT / "assets" / "characters" / "Penny" / "raw" / "penny.png",
    "benny_wave": ROOT / "assets" / "characters" / "Benny" / "raw" / "benny.png",
    "maple_wave": ROOT / "assets" / "characters" / "Maple" / "raw" / "maple.png",
    "yeti_wave": ROOT / "assets" / "characters" / "Yeti" / "raw" / "yeti.png",
}


def lower_body_shift(ref: Image.Image, frame: Image.Image) -> tuple[int, int]:
    """How far to move [frame] so its lower body (the bottom 40%) best
    covers [ref]'s, found by trying every small shift on smaller copies."""
    scale = 4
    w, h = ref.width // scale, ref.height // scale
    a = ref.getchannel("A").resize((w, h))
    b = frame.getchannel("A").resize((w, h))
    top = int(h * 0.6)
    target = a.crop((0, top, w, h))
    best = (None, 0, 0)
    for dx in range(-30, 31):
        for dy in range(-15, 16):
            moved = ImageChops.offset(b, dx, dy).crop((0, top, w, h))
            diff = ImageChops.difference(target, moved).histogram()
            score = sum(i * n for i, n in enumerate(diff))
            if best[0] is None or score < best[0]:
                best = (score, dx, dy)
    return best[1] * scale, best[2] * scale


def align_to(ref: Image.Image, frame: Image.Image) -> Image.Image:
    dx, dy = lower_body_shift(ref, frame)
    if (dx, dy) != (0, 0):
        print(f"  lined up a frame: moved {dx}, {dy} px")
    out = Image.new("RGBA", frame.size)
    out.paste(frame, (dx, dy))
    return out


def cut_points(strip: Image.Image) -> list[int]:
    """Where to cut the strip into its 3 frames: at the emptiest column
    near each third (the nearest one, if several are as empty). A pose
    that reaches past the third, like the Yeti's raised ski pole, then
    isn't chopped off."""
    slot = strip.width // 3
    alpha = strip.getchannel("A").point(lambda a: 255 if a > ALPHA_CUTOFF else 0)
    # Opaque pixels in each column.
    counts = [
        alpha.crop((x, 0, x + 1, strip.height)).histogram()[255]
        for x in range(strip.width)
    ]
    reach = slot // 5
    cuts = [0]
    for k in (1, 2):
        mid = k * slot
        best = min(
            range(mid - reach, mid + reach + 1),
            key=lambda x: (counts[x], abs(x - mid)),
        )
        cuts.append(best)
    cuts.append(strip.width)
    return cuts


def build_wave(name: str, path: Path) -> None:
    strip = Image.open(path).convert("RGBA")
    cuts = cut_points(strip)
    frames = [strip.crop((cuts[n - 1], 0, cuts[n], strip.height)) for n in WAVE_FRAMES]
    # Line every frame up with the first by the lower body (legs and
    # skis), which shouldn't move while waving. Some strips are drawn
    # with the character in a slightly different place in each pose
    # (Penny's and Benny's), which made them slide about.
    frames = [frames[0]] + [align_to(frames[0], f) for f in frames[1:]]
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
