"""Builds the obstacle sprite sheet from the raw obstacle art.

NOT part of the app: run it on your computer whenever the art changes.

  Input:   assets/characters/Obstacles/raw/  two sheets (see SHEETS below)
  Output:  assets/characters/Obstacles/obstacle_sheet.png    every obstacle
           assets/characters/Obstacles/obstacle_sheet.json   where each is
           assets/characters/Obstacles/obstacle_preview.png  a picture to
                                                             check sizes

Run from the project root (uses the same setup as the skier script):
  tools/.venv/bin/python tools/build_obstacle_sheet.py

What it does:
  1. SLICE each sheet into its obstacles, using the skier script's shape
     finder: each obstacle is a separate shape, and small detached bits
     (impact marks, snow puffs, motion lines) join the nearest one.
  2. TRIM each obstacle to its visible pixels.
  3. SCALE them against the skier, in lane widths. SIZES says how big each
     obstacle should be (its height or width, in lanes); the skier is
     SKIER_HEIGHT_LANES tall in the game. A hit version gets the same
     scale as its normal version, so it lines up when they swap.
  4. Note each obstacle's ANCHOR: the middle of where it sits on the snow
     (for the rolling snowman head, its middle).
  5. PACK everything into one sheet and write the JSON, including
     PIXELS_PER_LANE, so the game knows how to size them.
  6. Draw a PREVIEW with a glide frame of the skier and a lane-wide bar,
     to check the sizes by eye.
"""

from __future__ import annotations

import json
import sys
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_skier_sheet import SheetError, checkerboard, split_shapes, visible_mask  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets" / "characters" / "Obstacles"
RAW = FOLDER / "raw"
SKIER_SHEET = ROOT / "assets" / "characters" / "skier"

# ── Settings ────────────────────────────────────────────────────────────

# The sheets, and the obstacles in each, left to right.
SHEETS = {
    "Colorful Winter Obstacle Sprite Sheet.png": [
        "rock",
        "snowman",
        "log",
        "ice",
        "stump",
        "slow_sign",
    ],
    "Rolling Snowman and Fallen SLOW Sign.png": [
        "snowman_body",
        "snowman_head",
        "rock_hit",
        "slow_sign_hit",
    ],
}

# How tall the skier is in the game, in lane widths. (The skier is drawn
# 80% of a lane wide; its glide frames fill a box 1.8 times as tall as it
# is wide, so about 1.44 lanes.)
SKIER_HEIGHT_LANES = 1.44

# How big each obstacle is: ("height" or "width", size in lanes).
SIZES = {
    "rock": ("height", 0.42),  # About knee height.
    "snowman": ("height", SKIER_HEIGHT_LANES),  # As tall as the skier.
    "log": ("width", 1.0),  # One lane wide.
    "ice": ("width", 0.95),  # Nearly a lane: hard to miss, easy to see.
    "stump": ("height", 0.55),
    "slow_sign": ("height", 1.15),
}

# The hit versions are drawn bigger than the normal ones, so each is
# scaled to match its normal version by measuring a part that doesn't
# change: (normal version, what to measure). See feature() below.
MATCH = {
    "snowman_body": ("snowman", "base_width"),  # The bottom snowball.
    "rock_hit": ("rock", "grey_width"),  # The grey stone.
    "slow_sign_hit": ("slow_sign", "orange_area"),  # The orange board.
}
# Uses another hit version's scale (it was drawn with it).
SAME_SCALE_AS = {"snowman_head": "snowman_body"}

# Keep only the main shape and what's directly above or below it: drops
# the motion lines and snow puffs drawn beside these (the head spins as it
# rolls, so lines drawn around it would spin too).
ONLY_MAIN_SHAPE = {"snowman_body", "snowman_head"}

# Anchored at their middle instead of where they touch the snow.
CENTRE_ANCHOR = {"snowman_head", "ice"}

PIXELS_PER_LANE = 280  # Sheet pixels for one lane width.
PADDING = 4  # Empty pixels around each obstacle on the sheet.
SHEET_MAX_WIDTH = 2048


@dataclass
class Obstacle:
    name: str
    image: Image.Image  # Trimmed, before scaling.
    scaled: Image.Image | None = None
    anchor: tuple[float, float] = (0, 0)  # In scaled pixels.
    x: int = 0  # Where it sits on the sheet.
    y: int = 0


def trim(image: Image.Image) -> Image.Image:
    box = visible_mask(image).getbbox()
    if box is None:
        raise SheetError("found an empty obstacle")
    return image.crop(box)


def ground_anchor(image: Image.Image) -> tuple[float, float]:
    """The middle of the bottom of the obstacle: where it sits on the snow.

    Measured from the lowest few rows of pixels, so a sign's post or a
    snowman's base decides where the middle is, not its arms or scarf.
    """
    mask = visible_mask(image)
    w, h = mask.size
    data = mask.tobytes()
    rows = max(3, h // 12)
    xs = [x for y in range(h - rows, h) for x in range(w) if data[y * w + x]]
    return (sum(xs) / len(xs), float(h))


def feature(image: Image.Image, what: str) -> float:
    """Measures a part of an obstacle that looks the same before and after
    it's hit, to match their sizes."""
    w, h = image.size
    px = image.load()
    if what == "base_width":
        # Width of the bottom snowball, 8% up from the bottom.
        y = int(h * 0.92)
        xs = [x for x in range(w) if px[x, y][3] > 16]
        return max(xs) - min(xs)
    if what == "grey_width":
        # Width of the grey stone (snow and outlines left out).
        xs = [
            x
            for y in range(h)
            for x in range(w)
            if px[x, y][3] > 200 and _grey(px[x, y])
        ]
        return max(xs) - min(xs)
    if what == "orange_area":
        # The square root of the orange area, so it grows like a width.
        count = sum(
            1
            for y in range(h)
            for x in range(w)
            if px[x, y][3] > 200 and _orange(px[x, y])
        )
        return count**0.5
    raise ValueError(what)


def _grey(p: tuple[int, ...]) -> bool:
    r, g, b = p[:3]
    return 70 <= r <= 150 and abs(r - g) < 14 and abs(r - b) < 20


def _orange(p: tuple[int, ...]) -> bool:
    r, g, b = p[:3]
    return r > 200 and 90 < g < 175 and b < 80


def only_main_shape(image: Image.Image) -> Image.Image:
    """Clears every detached bit that isn't directly above or below the
    biggest shape."""
    cell = 4
    w, h = image.size
    cw, ch = -(-w // cell), -(-h // cell)
    small = visible_mask(image).resize((cw, ch), Image.BOX)
    filled = [v > 0 for v in small.tobytes()]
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
    main = max(groups, key=len)
    left = min(i % cw for i in main)
    right = max(i % cw for i in main)
    keep = set(main)
    for g in groups:
        xs = [i % cw for i in g]
        if min(xs) >= left and max(xs) <= right:
            keep.update(g)
    out = image.copy()
    px = out.load()
    for y in range(h):
        for x in range(w):
            if (y // cell) * cw + (x // cell) not in keep:
                px[x, y] = (0, 0, 0, 0)
    return out


def build() -> None:
    obstacles: dict[str, Obstacle] = {}
    for file, names in SHEETS.items():
        path = RAW / file
        if not path.exists():
            raise SheetError(f"missing {path}")
        sheet = Image.open(path).convert("RGBA")
        pieces = split_shapes(sheet, len(names))
        if pieces is None or len(pieces) != len(names):
            found = 0 if pieces is None else len(pieces)
            raise SheetError(
                f"{file}: expected {len(names)} obstacles, found {found}. "
                "Check SHEETS, or whether two obstacles touch."
            )
        for name, piece in zip(names, pieces):
            if name in ONLY_MAIN_SHAPE:
                piece = only_main_shape(piece)
            obstacles[name] = Obstacle(name, trim(piece))
            print(f"  {name:14} {obstacles[name].image.size}")

    # Scale: each normal obstacle by SIZES, hit versions to match.
    scales: dict[str, float] = {}
    for name, (side, lanes) in SIZES.items():
        w, h = obstacles[name].image.size
        measured = h if side == "height" else w
        scales[name] = lanes * PIXELS_PER_LANE / measured
    for name, (normal, what) in MATCH.items():
        ratio = feature(obstacles[normal].image, what) / feature(
            obstacles[name].image, what
        )
        scales[name] = scales[normal] * ratio
        print(f"  {name} drawn {1 / ratio:.2f}× as big as {normal}: matched")
    for name, other in SAME_SCALE_AS.items():
        scales[name] = scales[other]
    for name, obstacle in obstacles.items():
        scale = scales[name]
        w, h = obstacle.image.size
        obstacle.scaled = obstacle.image.resize(
            (max(1, round(w * scale)), max(1, round(h * scale))),
            Image.LANCZOS,
        )
        sw, sh = obstacle.scaled.size
        obstacle.anchor = (
            (sw / 2, sh / 2)
            if name in CENTRE_ANCHOR
            else ground_anchor(obstacle.scaled)
        )

    # Pack in rows, tallest first.
    order = sorted(obstacles.values(), key=lambda o: -o.scaled.height)
    x = y = row_height = 0
    width = 0
    for o in order:
        w, h = o.scaled.size
        if x + w + PADDING * 2 > SHEET_MAX_WIDTH:
            x, y, row_height = 0, y + row_height, 0
        o.x, o.y = x + PADDING, y + PADDING
        x += w + PADDING * 2
        row_height = max(row_height, h + PADDING * 2)
        width = max(width, x)
    height = y + row_height
    sheet = Image.new("RGBA", (width, height))
    for o in order:
        sheet.paste(o.scaled, (o.x, o.y))
    sheet.save(FOLDER / "obstacle_sheet.png", optimize=True)

    data = {
        "pixelsPerLane": PIXELS_PER_LANE,
        "frames": {
            o.name: {
                "x": o.x,
                "y": o.y,
                "w": o.scaled.width,
                "h": o.scaled.height,
                "anchor": [round(o.anchor[0], 1), round(o.anchor[1], 1)],
            }
            for o in obstacles.values()
        },
    }
    (FOLDER / "obstacle_sheet.json").write_text(json.dumps(data, indent=1))
    print(f"wrote obstacle_sheet.png ({width}×{height}) and obstacle_sheet.json")
    preview(obstacles)


def preview(obstacles: dict[str, Obstacle]) -> None:
    """Every obstacle standing on one line, next to the skier, with a bar
    one lane wide, to check the sizes."""
    skier = skier_glide()
    items = list(obstacles.values())
    gap = 40
    ground = max([o.anchor[1] for o in items] + [skier.height]) + 60
    width = gap + skier.width + gap + PIXELS_PER_LANE + gap
    width += sum(o.scaled.width + gap for o in items)
    canvas = checkerboard((int(width), int(ground + 80)))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    except OSError:
        font = ImageFont.load_default()
    draw.line([(0, ground), (width, ground)], fill=(120, 140, 200), width=2)

    x = gap
    canvas.alpha_composite(skier, (x, int(ground - skier.height)))
    draw.text((x, ground + 10), "skier", fill="black", font=font)
    x += skier.width + gap
    draw.rectangle([x, ground + 4, x + PIXELS_PER_LANE, ground + 12], fill=(60, 120, 230))
    draw.text((x, ground + 18), "one lane", fill="black", font=font)
    x += PIXELS_PER_LANE + gap
    for o in items:
        ax, ay = o.anchor
        top = ground - ay
        canvas.alpha_composite(o.scaled, (int(x), int(top)))
        draw.ellipse([x + ax - 5, ground - 5, x + ax + 5, ground + 5], outline="red", width=2)
        draw.text((x, ground + 10), o.name, fill="black", font=font)
        x += o.scaled.width + gap
    canvas.convert("RGB").save(FOLDER / "obstacle_preview.png")
    print("wrote obstacle_preview.png")


def skier_glide() -> Image.Image:
    """The skier's first glide frame, scaled to SKIER_HEIGHT_LANES."""
    info = json.loads((SKIER_SHEET / "skier_sheet.json").read_text())
    f = info["frames"]["glide_cycle_1"]
    sheet = Image.open(SKIER_SHEET / "skier_sheet.png").convert("RGBA")
    frame = sheet.crop((f["x"], f["y"], f["x"] + f["w"], f["y"] + f["h"]))
    height = round(SKIER_HEIGHT_LANES * PIXELS_PER_LANE)
    return frame.resize((round(f["w"] * height / f["h"]), height), Image.LANCZOS)


if __name__ == "__main__":
    try:
        build()
    except SheetError as e:
        print(f"STOPPED: {e}")
        sys.exit(1)
