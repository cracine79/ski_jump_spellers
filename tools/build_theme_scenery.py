"""Builds each Shop theme's roadside scenery sheet from its raw art.

NOT part of the app: run it on your computer whenever the art changes.

The trees, bushes, rocks, snowman and cabin beside the run are drawn in
code for the classic theme. A Shop theme can swap them for pictures: two
in assets/scenery/raw/ per theme, each with three things in a row:

  <theme>_trees.png   tall tree, chubby tree, bush
  <theme>_extras.png  cabin, snowman, rock

(Sunny Slopes has only sunny_slopes_extras.png: a ski lodge, a sled with
skis, and a rock with a cardinal. Its trees and bushes stay code-drawn.)

  Output:  assets/scenery/<theme>_sheet.png    pictures
           assets/scenery/<theme>_sheet.json   where
           assets/scenery/<theme>_preview.png  a check

Each picture is named after the decoration it replaces (see SLOTS), and
scaled to that decoration's size in the game. Its size is in "grid units",
the little grid the code-drawn version is drawn on (a tree is 40 × 56), and
PIXELS_PER_UNIT sheet pixels make one unit. The JSON calls that number
"pixelsPerLane" so the game can read it with its obstacle sheet reader.

Run from the project root:
  tools/.venv/bin/python tools/build_theme_scenery.py
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_obstacle_sheet import PADDING, SHEET_MAX_WIDTH, ground_anchor, trim  # noqa: E402
from build_skier_sheet import SheetError, checkerboard, visible_mask  # noqa: E402
from build_theme_obstacles import cut_in_three, drop_edge_bits  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "scenery" / "raw"
OUT = ROOT / "assets" / "scenery"

# Each theme's id in the game: the start of its raw files' names, and
# which of the two pictures it has. Sunny Slopes (the classic theme) has
# only the extras: its trees and bushes stay drawn in code.
THEMES = {
    "classic": ("sunny_slopes", ["extras"]),
    "northern_lights": ("northern_lights", ["trees", "extras"]),
    "candyland": ("candyland", ["trees", "extras"]),
    "dinosaur": ("dinosaur", ["trees", "extras"]),
}

# Sheet pixels for one grid unit: enough for the biggest trees up close.
PIXELS_PER_UNIT = 7

# Each picture, left to right: (name in the game, "height" or "width",
# size in grid units, widest it may be). The code-drawn versions: tree
# 40 × 56, bush 40 × 26, rock 40 × 28, snowman 32 × 50, cabin 80 × 76. The
# game keeps each one's code-drawn width clear of the run, so a picture
# much wider than that would poke onto it: the widest is capped.
SLOTS = {
    "trees": [
        ("pine", "height", 56, 56),
        ("fir", "height", 46, 56),
        ("bush", "width", 38, 38),
    ],
    "extras": [
        ("cabin", "width", 80, 80),
        # Bigger than the code-drawn snowman and rock: the reindeer, snow
        # dinosaur, truffle and bird rock were too small to read at speed.
        ("snowman", "height", 72, 80),
        ("rock", "width", 64, 64),
    ],
}


def build_theme(theme: str, prefix: str, parts: list[str]) -> None:
    scaled: dict[str, Image.Image] = {}
    for part in parts:
        items = SLOTS[part]
        path = RAW / f"{prefix}_{part}.png"
        if not path.exists():
            raise SheetError(f"missing {path}")
        pieces = cut_in_three(Image.open(path).convert("RGBA"))
        for (name, side, units, widest), piece in zip(items, pieces):
            piece = drop_edge_bits(piece)
            if visible_mask(piece).getbbox() is None:
                raise SheetError(f"{path.name}: nothing found for {name}")
            piece = trim(piece)
            w, h = piece.size
            scale = units * PIXELS_PER_UNIT / (h if side == "height" else w)
            scale = min(scale, widest * PIXELS_PER_UNIT / w)
            scaled[name] = piece.resize(
                (max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS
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
    for name, im in scaled.items():
        ax, ay = ground_anchor(im)
        frames[name] = {
            "x": spots[name][0],
            "y": spots[name][1],
            "w": im.width,
            "h": im.height,
            "anchor": [round(ax, 1), round(ay, 1)],
        }
    data = {"pixelsPerLane": PIXELS_PER_UNIT, "frames": frames}
    (OUT / f"{theme}_sheet.json").write_text(json.dumps(data, indent=1))
    print(f"{theme}: wrote {theme}_sheet.png ({sheet.width}×{sheet.height})")
    preview(theme, scaled, frames)


def preview(theme: str, scaled: dict[str, Image.Image], frames: dict) -> None:
    """Every picture on one line, standing on the same ground."""
    gap = 40
    ground = max(f["anchor"][1] for f in frames.values()) + 30
    width = gap + sum(im.width + gap for im in scaled.values())
    canvas = checkerboard((int(width), int(ground + 50)))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    except OSError:
        font = ImageFont.load_default()
    draw.line([(0, ground), (width, ground)], fill=(120, 140, 200), width=2)
    x = gap
    for name, im in scaled.items():
        ay = frames[name]["anchor"][1]
        canvas.alpha_composite(im, (int(x), int(ground - ay)))
        draw.text((x, ground + 10), name, fill="black", font=font)
        x += im.width + gap
    canvas.convert("RGB").save(OUT / f"{theme}_preview.png")


if __name__ == "__main__":
    try:
        for theme, (prefix, parts) in THEMES.items():
            build_theme(theme, prefix, parts)
    except SheetError as e:
        print(f"STOPPED: {e}")
        sys.exit(1)
