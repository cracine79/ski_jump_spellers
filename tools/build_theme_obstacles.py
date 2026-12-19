"""Builds each Shop theme's obstacle sheet from its raw art.

NOT part of the app: run it on your computer whenever the art changes.

A theme swaps three of the classic obstacles for its own (an igloo for
the snowman, and so on). Each theme has two pictures in
assets/characters/Obstacles/raw/: the three obstacles as normal, and the
same three just after being bumped, left to right in the order given in
THEMES below.

  Output:  assets/characters/Obstacles/themes/<theme>_sheet.png   pictures
           assets/characters/Obstacles/themes/<theme>_sheet.json  where
           assets/characters/Obstacles/themes/<theme>_preview.png a check

Each picture is named after the classic obstacle it replaces ("snowman"),
and its bumped version gets "_hit" on the end ("snowman_hit"). The game
uses a theme's picture wherever it has one, and the classic one
otherwise.

Run from the project root:
  tools/.venv/bin/python tools/build_theme_obstacles.py

How it works:
  1. CUT each picture into three at the emptiest columns near the thirds
     (so loose sparkles, feathers and confetti stay with their obstacle).
  2. TRIM each obstacle to its visible pixels.
  3. SCALE each normal obstacle by its size in lanes (as in the classic
     builder); a bumped version gets the same scale, as both pictures
     were drawn at the same size.
  4. ANCHOR at the middle of where it touches the snow.
  5. PACK into one sheet per theme and write the JSON.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_obstacle_sheet import (  # noqa: E402
    PADDING,
    PIXELS_PER_LANE,
    SHEET_MAX_WIDTH,
    ground_anchor,
    skier_glide,
    trim,
)
from build_skier_sheet import SheetError, checkerboard, visible_mask  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "characters" / "Obstacles" / "raw"
OUT = ROOT / "assets" / "characters" / "Obstacles" / "themes"

# Each theme: its two pictures, and its three obstacles left to right:
# (the classic obstacle it replaces, "height" or "width", size in lanes).
THEMES = {
    "northern_lights": (
        "northern_lights_obstacles.png",
        "northern_lights_obstacles_after.png",
        [
            ("snowman", "width", 1.15),  # Igloo: a lane wide.
            ("rock", "height", 0.6),  # Ice crystals.
            ("stump", "height", 1.0),  # Snowy owl on a stump.
        ],
    ),
    "candyland": (
        "candyland_obstacles.png",
        "candyland_obstacles_after.png",
        [
            ("snowman", "height", 1.3),  # Gingerbread man.
            ("rock", "height", 0.6),  # Present.
            ("slow_sign", "height", 1.15),  # Candy-cane SLOW sign.
        ],
    ),
    "dinosaur": (
        "dinosaur_obstacles.png",
        "dinosaur_obstacles_after.png",
        [
            ("rock", "height", 0.6),  # Egg in a nest.
            ("log", "width", 1.0),  # Bone.
            ("snowman", "width", 1.1),  # Baby triceratops.
        ],
    ),
}

ALPHA_CUTOFF = 16


def cut_in_three(picture: Image.Image) -> list[Image.Image]:
    """The three obstacles, cut at the emptiest column near each third."""
    alpha = picture.getchannel("A").point(lambda a: 255 if a > ALPHA_CUTOFF else 0)
    counts = [
        alpha.crop((x, 0, x + 1, picture.height)).histogram()[255]
        for x in range(picture.width)
    ]
    slot = picture.width // 3
    reach = slot // 4
    cuts = [0]
    for k in (1, 2):
        mid = k * slot
        cuts.append(
            min(range(mid - reach, mid + reach + 1), key=lambda x: (counts[x], abs(x - mid)))
        )
    cuts.append(picture.width)
    return [picture.crop((cuts[i], 0, cuts[i + 1], picture.height)) for i in range(3)]


def drop_edge_bits(piece: Image.Image) -> Image.Image:
    """Clears small loose bits touching the left or right edge of a cut:
    pieces of the neighbouring obstacle's sparkles or confetti."""
    cell = 4
    w, h = piece.size
    cw, ch = -(-w // cell), -(-h // cell)
    filled = [v > 0 for v in visible_mask(piece).resize((cw, ch), Image.BOX).tobytes()]
    label = [-1] * (cw * ch)
    groups: list[list[int]] = []
    for start in range(cw * ch):
        if not filled[start] or label[start] >= 0:
            continue
        stack, cells = [start], []
        label[start] = len(groups)
        while stack:
            i = stack.pop()
            cells.append(i)
            x, y = i % cw, i // cw
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                n = ny * cw + nx
                if 0 <= nx < cw and 0 <= ny < ch and filled[n] and label[n] < 0:
                    label[n] = len(groups)
                    stack.append(n)
        groups.append(cells)
    if not groups:
        return piece
    biggest = max(len(g) for g in groups)
    drop = set()
    for g in groups:
        xs = [i % cw for i in g]
        if len(g) < biggest * 0.05 and (min(xs) <= 1 or max(xs) >= cw - 2):
            drop.update(g)
    out = piece.copy()
    px = out.load()
    for y in range(h):
        for x in range(w):
            if (y // cell) * cw + (x // cell) in drop:
                px[x, y] = (0, 0, 0, 0)
    return out


def build_theme(theme: str, normal_file: str, hit_file: str, items: list) -> None:
    pictures = {}
    for file, suffix in ((normal_file, ""), (hit_file, "_hit")):
        path = RAW / file
        if not path.exists():
            raise SheetError(f"missing {path}")
        pieces = cut_in_three(Image.open(path).convert("RGBA"))
        for (kind, _, _), piece in zip(items, pieces):
            piece = drop_edge_bits(piece)
            if visible_mask(piece).getbbox() is None:
                raise SheetError(f"{file}: nothing found for {kind}")
            pictures[kind + suffix] = trim(piece)

    scaled: dict[str, Image.Image] = {}
    for kind, side, lanes in items:
        w, h = pictures[kind].size
        scale = lanes * PIXELS_PER_LANE / (h if side == "height" else w)
        for name in (kind, kind + "_hit"):
            pw, ph = pictures[name].size
            scaled[name] = pictures[name].resize(
                (max(1, round(pw * scale)), max(1, round(ph * scale))), Image.LANCZOS
            )

    # Pack in rows, tallest first.
    order = sorted(scaled, key=lambda n: -scaled[n].height)
    spots: dict[str, tuple[int, int]] = {}
    x = y = row = width = 0
    for name in order:
        w, h = scaled[name].size
        if x + w + PADDING * 2 > SHEET_MAX_WIDTH:
            x, y, row = 0, y + row, 0
        spots[name] = (x + PADDING, y + PADDING)
        x += w + PADDING * 2
        row = max(row, h + PADDING * 2)
        width = max(width, x)
    sheet = Image.new("RGBA", (width, y + row))
    for name in order:
        sheet.paste(scaled[name], spots[name])

    OUT.mkdir(exist_ok=True)
    sheet.save(OUT / f"{theme}_sheet.png", optimize=True)
    frames = {}
    for kind, _, _ in items:
        for name in (kind, kind + "_hit"):
            ax, ay = ground_anchor(scaled[name])
            frames[name] = {
                "x": spots[name][0],
                "y": spots[name][1],
                "w": scaled[name].width,
                "h": scaled[name].height,
                "anchor": [round(ax, 1), round(ay, 1)],
            }
    data = {"pixelsPerLane": PIXELS_PER_LANE, "frames": frames}
    (OUT / f"{theme}_sheet.json").write_text(json.dumps(data, indent=1))
    print(f"{theme}: wrote {theme}_sheet.png ({sheet.width}×{sheet.height})")
    preview(theme, scaled, frames)


def preview(theme: str, scaled: dict[str, Image.Image], frames: dict) -> None:
    """Every obstacle on one line next to the skier, to check sizes."""
    skier = skier_glide()
    gap = 40
    ground = max([f["anchor"][1] for f in frames.values()] + [skier.height]) + 60
    width = gap + skier.width + gap + sum(im.width + gap for im in scaled.values())
    canvas = checkerboard((int(width), int(ground + 70)))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    except OSError:
        font = ImageFont.load_default()
    draw.line([(0, ground), (width, ground)], fill=(120, 140, 200), width=2)
    x = gap
    canvas.alpha_composite(skier, (x, int(ground - skier.height)))
    x += skier.width + gap
    for name, im in scaled.items():
        ax, ay = frames[name]["anchor"]
        canvas.alpha_composite(im, (int(x), int(ground - ay)))
        draw.text((x, ground + 10), name, fill="black", font=font)
        x += im.width + gap
    canvas.convert("RGB").save(OUT / f"{theme}_preview.png")


if __name__ == "__main__":
    try:
        for theme, (normal, hit, items) in THEMES.items():
            build_theme(theme, normal, hit, items)
    except SheetError as e:
        print(f"STOPPED: {e}")
        sys.exit(1)
