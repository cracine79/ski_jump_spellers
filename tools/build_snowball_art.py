"""Prepares the snowball-throw pictures for the start screen (a tool, NOT
part of the app).

Reads each character's assets/characters/<folder>/raw/snowball.png: 3 poses
in a row (packing the snowball, winding up, just thrown). Each pose is
scaled and moved so its skis and legs sit exactly where they are in the
character's waving picture (assets/Homepage/title/<name>_wave_1.png, made by
build_homepage_art.py), so swapping between waving and throwing doesn't
jiggle.

Writes assets/Homepage/title/<name>_snowball_1.png to _3.png. Each is the
waving picture's box grown by PAD_SIDE of its width on the left and right
and PAD_TOP of its height above (a throwing arm can reach past the waving
picture), drawn by the game with the same padding (IdleSkier.snowballPad).
Also cuts assets/Homepage/snowball_splat_drips.png (the splat on the
screen) into its fluffy top and its drips: see build_splat.

Also writes build/snowball_preview.png to check them by eye.

Run: tools/.venv/bin/python tools/build_snowball_art.py
"""

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

from build_homepage_art import cut_points, visible_box

ROOT = Path(__file__).resolve().parent.parent
TITLE = ROOT / "assets" / "Homepage" / "title"
CHARACTERS = ROOT / "assets" / "characters"

# Must match IdleSkier.snowballPadSide and snowballPadTop in
# lib/screens/widgets/start_widgets.dart.
PAD_SIDE = 0.25
PAD_TOP = 0.12

# Waving picture name: the folder with raw/snowball.png.
SOURCES = {
    "title": "skier",  # Zack.
    "ruby": "girl_skier",
    "penny": "Penny",
    "benny": "Benny",
    "maple": "Maple",
    "yeti": "Yeti",
}

# The part of the picture that should match: the bottom of it (boots and
# skis), as a fraction of the waving picture's height.
LOWER = 0.28


def padded(image: Image.Image) -> Image.Image:
    w, h = image.size
    side, top = round(w * PAD_SIDE), round(h * PAD_TOP)
    out = Image.new("RGBA", (w + 2 * side, h + top))
    out.paste(image, (side, top))
    return out


def ski_box(image: Image.Image, lower: float) -> tuple[int, int, int, int]:
    """The visible box of the bottom [lower] of [image]'s visible part."""
    l, t, r, b = visible_box(image)
    band = image.crop((l, b - round((b - t) * lower), r, b))
    bl, _, br, _ = visible_box(band)
    return l + bl, b - round((b - t) * lower), l + br, b


def mismatch(ref_alpha: Image.Image, alpha: Image.Image, top: int) -> int:
    diff = ImageChops.difference(ref_alpha.crop((0, top, *ref_alpha.size)),
                                 alpha.crop((0, top, *alpha.size)))
    return sum(i * n for i, n in enumerate(diff.histogram()))


def place(ref: Image.Image, pose: Image.Image, scale: float) -> Image.Image:
    """[pose] (trimmed) on a canvas the size of [ref], grown by [scale] and
    moved so its lower body best covers [ref]'s."""
    W, H = ref.size
    ref_l, _, ref_r, ref_b = ski_box(ref, 0.12)
    p = pose.resize((round(pose.width * scale), round(pose.height * scale)),
                    Image.LANCZOS)
    pl, _, pr, pb = ski_box(p, 0.12)
    # Line up the skis' bottom centre, then try small shifts.
    x0 = round((ref_l + ref_r) / 2 - (pl + pr) / 2)
    y0 = ref_b - pb
    small = 4  # Search on quarter-size copies.
    ref_alpha = ref.getchannel("A").resize((W // small, H // small))
    top = round(H * (1 - LOWER)) // small
    canvas = Image.new("RGBA", (W, H))
    canvas.paste(p, (x0, y0), p)
    alpha = canvas.getchannel("A").resize((W // small, H // small))
    best = None
    for dx in range(-12, 13):
        for dy in range(-6, 7):
            score = mismatch(ref_alpha, ImageChops.offset(alpha, dx, dy), top)
            if best is None or score < best[0]:
                best = (score, dx, dy)
    _, dx, dy = best
    out = Image.new("RGBA", (W, H))
    out.paste(p, (x0 + dx * small, y0 + dy * small), p)
    return out


def build(name: str, folder: str) -> list[Image.Image]:
    ref = padded(Image.open(TITLE / f"{name}_wave_1.png").convert("RGBA"))
    strip = Image.open(CHARACTERS / folder / "raw" / "snowball.png").convert("RGBA")
    cuts = cut_points(strip)
    poses = []
    for n in range(3):
        pose = strip.crop((cuts[n], 0, cuts[n + 1], strip.height))
        poses.append(pose.crop(visible_box(pose)))
    # The poses are drawn as tall as the waving picture, so one scale (by
    # height) keeps the character the same size in all of them. (Scaling
    # by the skis instead made some characters shrink: their skis are
    # drawn a little bigger in the throw.)
    _, t, _, b = visible_box(ref)
    scale = (b - t) / (sum(p.height for p in poses) / 3)
    frames = []
    for n, pose in enumerate(poses):
        out = place(ref, pose, scale)
        # Anything cut off at the canvas edge would show as a hard line.
        l, t, r, b = visible_box(out)
        if l <= 0 or t <= 0 or r >= out.width:
            print(f"  WARNING: {name} pose {n + 1} touches the edge")
        out.save(TITLE / f"{name}_snowball_{n + 1}.png", optimize=True)
        frames.append(out)
    print(f"{name}: {frames[0].size}")
    return [ref] + frames


def preview(rows: list[list[Image.Image]]) -> None:
    """Each row: waving, then the 3 throw poses, with a line at the ski
    bottom of the waving picture to check they all stand on it."""
    w = max(f.width for row in rows for f in row)
    h = max(f.height for row in rows for f in row)
    sheet = Image.new("RGBA", (w * 4, h * len(rows)), (90, 110, 170, 255))
    draw = ImageDraw.Draw(sheet)
    for i, row in enumerate(rows):
        base = visible_box(row[0])[3]
        for j, f in enumerate(row):
            sheet.alpha_composite(f, (j * w, i * h))
        draw.line([(0, i * h + base), (w * 4, i * h + base)], fill=(255, 80, 80), width=3)
    out = ROOT / "build" / "snowball_preview.png"
    out.parent.mkdir(exist_ok=True)
    sheet.resize((sheet.width // 3, sheet.height // 3)).save(out)
    print(f"preview: {out}")


def build_splat() -> None:
    """The splat on the screen, cut in two across the top of the drips:
    snowball_splat_top.png (the fluffy splat) and snowball_splat_drips.png
    (just the drips, which the game stretches downwards as it melts)."""
    splat = Image.open(ROOT / "assets" / "Homepage" / "snowball_splat_drips.png").convert("RGBA")
    splat = splat.crop(visible_box(splat))
    width = 900
    splat = splat.resize((width, round(splat.height * width / splat.width)), Image.LANCZOS)
    alpha = splat.getchannel("A").point(lambda v: 255 if v > 40 else 0)
    # The drips start where a row is mostly empty: the first such row
    # below the middle.
    widest = max(alpha.crop((0, y, width, y + 1)).histogram()[255] for y in range(splat.height))
    cut = next(
        y for y in range(splat.height // 2, splat.height)
        if alpha.crop((0, y, width, y + 1)).histogram()[255] < widest * 0.5
    )
    # A few rows higher, so the cut is across the drips' tops where they
    # leave the splat, not through any round edge.
    cut -= 6
    splat.crop((0, 0, width, cut)).save(TITLE / "snowball_splat_top.png", optimize=True)
    splat.crop((0, cut, width, splat.height)).save(TITLE / "snowball_splat_drips.png", optimize=True)
    print(f"snowball_splat: {splat.size}, drips from {cut} ({cut / splat.height:.3f} down)")


if __name__ == "__main__":
    build_splat()
    preview([build(name, folder) for name, folder in SOURCES.items()])
