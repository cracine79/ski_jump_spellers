"""Builds the landing sprite sheet from the raw landing art.

NOT part of the app: run it on your computer whenever the art changes.

  Input:   assets/landings/raw/  two sheets (see SHEETS below)
  Output:  assets/landings/landing_sheet.png    every landing patch
           assets/landings/landing_sheet.json   where each one is
           assets/landings/landing_preview.png  a picture to check them

Run from the project root (uses the same setup as the skier script):
  tools/.venv/bin/python tools/build_landing_sheet.py

What it does:
  1. SLICE each sheet into its patches with the skier script's shape
     finder. Small detached bits join the nearest patch.
  2. SCALE every patch to one lane wide (PIXELS_PER_LANE pixels).
  3. PACK them into one sheet and write the JSON, and draw a PREVIEW.

The art is drawn flat, straight from above (like a map), so the game can
lay it onto the slope in true perspective.

(The first set of art, landing_hazzards.png and landing_good.png, was
drawn in perspective; it's kept in raw/ but no longer used. The functions
for squeezing flat art into perspective and removing marks are kept in
case they're needed again: see FLAT and DROP_MARKS_ABOVE.)
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_skier_sheet import SheetError, checkerboard, split_shapes, visible_mask  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets" / "landings"
RAW = FOLDER / "raw"

# ── Settings ────────────────────────────────────────────────────────────

# The sheets, and the patches in each, left to right.
SHEETS = {
    "Six Cartoon Snow Hazard Tiles-1.png": [
        "moguls",
        "powder",
        "hay",
        "fence",
        "pond",
        "bushes",
    ],
    "Snowy Arrow and Flag Tracks-2.png": ["good_chevrons", "good_flags"],
}

# Patches to squeeze into the perspective of MEASURE_FROM (none: all the
# art is flat now, and the game adds the perspective).
FLAT: set[str] = set()

# Patches with marks drawn above them to remove (none in the new art).
DROP_MARKS_ABOVE: set[str] = set()

# The good run used to measure the perspective.
MEASURE_FROM = "good_chevrons"

PIXELS_PER_LANE = 280  # Sheet pixels for one lane width.
PADDING = 4
SHEET_MAX_WIDTH = 2048


def trim(image: Image.Image) -> Image.Image:
    box = visible_mask(image).getbbox()
    if box is None:
        raise SheetError("found an empty patch")
    return image.crop(box)


def shapes(image: Image.Image, cell: int = 4) -> list[set[int]]:
    """Groups of touching visible cells (cell × cell pixels each)."""
    w, h = image.size
    cw, ch = -(-w // cell), -(-h // cell)
    small = visible_mask(image).resize((cw, ch), Image.BOX)
    filled = [v > 0 for v in small.tobytes()]
    label = [-1] * (cw * ch)
    groups: list[set[int]] = []
    for start in range(cw * ch):
        if not filled[start] or label[start] >= 0:
            continue
        stack, cells = [start], set()
        label[start] = len(groups)
        while stack:
            i = stack.pop()
            cells.add(i)
            x, y = i % cw, i // cw
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                n = ny * cw + nx
                if 0 <= nx < cw and 0 <= ny < ch and filled[n] and label[n] < 0:
                    label[n] = len(groups)
                    stack.append(n)
        groups.append(cells)
    return groups


def drop_marks_above(image: Image.Image, cell: int = 4) -> Image.Image:
    """Clears small detached bits near the top of the biggest shape, like
    the "!" lines drawn above the hay."""
    w = image.size[0]
    cw = -(-w // cell)
    groups = shapes(image, cell)
    main = max(groups, key=len)
    top = min(i // cw for i in main)
    drop: set[int] = set()
    for g in groups:
        # Small, and its middle is above the top quarter of the main shape.
        rows = [i // cw for i in g]
        if g is not main and len(g) < len(main) * 0.05 and (
            sum(rows) / len(rows) < top + (max(i // cw for i in main) - top) * 0.25
        ):
            drop |= g
    out = image.copy()
    px = out.load()
    for y in range(image.size[1]):
        for x in range(w):
            if (y // cell) * cw + (x // cell) in drop:
                px[x, y] = (0, 0, 0, 0)
    print(f"    removed {len(drop)} cells of marks above")
    return out


def row_width(image: Image.Image, y: int) -> int:
    """Width of the visible pixels in row [y]."""
    mask = visible_mask(image)
    w = mask.size[0]
    row = mask.crop((0, y, w, y + 1)).tobytes()
    xs = [x for x in range(w) if row[x]]
    return (max(xs) - min(xs)) if xs else 0


def top_ratio(image: Image.Image) -> float:
    """How wide the patch is near its top compared with near its bottom."""
    h = image.size[1]
    return row_width(image, int(h * 0.1)) / row_width(image, int(h * 0.9))


def squeeze(image: Image.Image, top: float) -> Image.Image:
    """Narrows each row: [top] times as wide at the top row, full width at
    the bottom row, centred. Like looking at it lying on the slope."""
    w, h = image.size
    out = Image.new("RGBA", (w, h))
    for y in range(h):
        k = top + (1 - top) * (y / max(1, h - 1))
        nw = max(1, round(w * k))
        row = image.crop((0, y, w, y + 1)).resize((nw, 1), Image.LANCZOS)
        out.paste(row, ((w - nw) // 2, y))
    return out


def build() -> None:
    patches: dict[str, Image.Image] = {}
    for file, names in SHEETS.items():
        path = RAW / file
        if not path.exists():
            raise SheetError(f"missing {path}")
        sheet = Image.open(path).convert("RGBA")
        pieces = split_shapes(sheet, len(names))
        if pieces is None or len(pieces) != len(names):
            found = 0 if pieces is None else len(pieces)
            raise SheetError(
                f"{file}: expected {len(names)} patches, found {found}. "
                "Check SHEETS, or whether two patches touch."
            )
        for name, piece in zip(names, pieces):
            print(f"  {name}")
            if name in DROP_MARKS_ABOVE:
                piece = drop_marks_above(piece)
            patches[name] = trim(piece)

    if FLAT:
        ratio = top_ratio(patches[MEASURE_FROM])
        print(f"  {MEASURE_FROM} is {ratio:.2f}× as wide at the top: squeezing")
        for name in FLAT:
            patches[name] = trim(squeeze(patches[name], ratio))

    # One lane wide each.
    scaled: dict[str, Image.Image] = {}
    for name, image in patches.items():
        w, h = image.size
        s = PIXELS_PER_LANE / w
        scaled[name] = image.resize((PIXELS_PER_LANE, round(h * s)), Image.LANCZOS)
        print(f"  {name:14} {scaled[name].size}")

    # Pack in rows.
    placed: dict[str, tuple[int, int]] = {}
    x = y = row_height = width = 0
    for name, image in scaled.items():
        w, h = image.size
        if x + w + PADDING * 2 > SHEET_MAX_WIDTH:
            x, y, row_height = 0, y + row_height, 0
        placed[name] = (x + PADDING, y + PADDING)
        x += w + PADDING * 2
        row_height = max(row_height, h + PADDING * 2)
        width = max(width, x)
    sheet = Image.new("RGBA", (width, y + row_height))
    for name, image in scaled.items():
        sheet.paste(image, placed[name])
    sheet.save(FOLDER / "landing_sheet.png", optimize=True)

    data = {
        "pixelsPerLane": PIXELS_PER_LANE,
        "frames": {
            name: {
                "x": placed[name][0],
                "y": placed[name][1],
                "w": image.width,
                "h": image.height,
            }
            for name, image in scaled.items()
        },
    }
    (FOLDER / "landing_sheet.json").write_text(json.dumps(data, indent=1))
    print(f"wrote landing_sheet.png ({sheet.width}×{sheet.height}) and .json")
    preview(scaled)


def preview(scaled: dict[str, Image.Image]) -> None:
    gap = 30
    height = max(i.height for i in scaled.values()) + 70
    width = gap + sum(i.width + gap for i in scaled.values())
    canvas = checkerboard((width, height))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    except OSError:
        font = ImageFont.load_default()
    x = gap
    for name, image in scaled.items():
        canvas.alpha_composite(image, (x, 20))
        draw.text((x, height - 40), name, fill="black", font=font)
        x += image.width + gap
    canvas.convert("RGB").save(FOLDER / "landing_preview.png")
    print("wrote landing_preview.png")


if __name__ == "__main__":
    try:
        build()
    except SheetError as e:
        print(f"STOPPED: {e}")
        sys.exit(1)
