"""Builds the skier sprite sheet from the raw character art.

NOT part of the app: run it on your computer whenever the art changes.

  Input:   assets/characters/<folder>/raw/*.png  (strips of frames)
  Output:  assets/characters/<folder>/skier_sheet.png    every frame, packed
           assets/characters/<folder>/skier_sheet.json   where each frame is
           assets/characters/<folder>/skier_preview.png  a picture to check
  One character at a time: zack (folder skier), ruby (folder
  girl_skier), penny (folder Penny), benny (folder Benny), maple
  (folder Maple) or yeti (folder Yeti). See CHARACTERS below for each one's files and colours.

Setup (once):
  python3 -m venv tools/.venv
  tools/.venv/bin/pip install pillow
Run from the project root:
  tools/.venv/bin/python tools/build_skier_sheet.py zack
  tools/.venv/bin/python tools/build_skier_sheet.py ruby
  tools/.venv/bin/python tools/build_skier_sheet.py penny
  tools/.venv/bin/python tools/build_skier_sheet.py benny
  tools/.venv/bin/python tools/build_skier_sheet.py maple
  tools/.venv/bin/python tools/build_skier_sheet.py yeti

What it does, step by step:
  1. SLICE each strip into frames. Each character is found as a separate
     shape (visible pixels joined together), so a scarf reaching over a
     neighbour's pole still ends up in the right frame. Small detached bits
     (scarf ends, stars, snow spray) join the nearest character. If
     neighbouring characters touch, it cuts at the emptiest column near
     where an evenly spaced cut would be. It stops with a clear message if
     the number of frames doesn't match ANIMATIONS below.
  2. TRIM each frame to its visible pixels.
  3. SCALE so the character is the same size in every file. Every frame in
     a file gets the same scale (so poses keep their relative sizes). The
     scale is chosen so the helmet is as wide as in glide_cycle,
     and glide_cycle frames end up about TARGET_GLIDE_HEIGHT tall.
     (The helmet is measured in the frame where it shows widest. A file
     that never shows the back of the helmet gets a hand correction from
     HAND_ADJUST: see there.) Portraits are close-ups, so instead they're
     scaled to fit a PORTRAIT_SIZE square.
  4. PLACE each frame on a same-size transparent canvas: ground poses with
     the bottom of the skis on one baseline, airborne poses centred on the
     body (the jacket). Portraits get their own square canvas.
  5. PACK the frames into one sheet and write the JSON. To keep the sheet
     small, only each frame's visible pixels are stored, plus where they
     sit on the canvas (the usual "trimmed" sprite-sheet format). Drawing
     a frame at its offset on an empty canvas gives back the full canvas.
  6. Draw a PREVIEW: one row per animation, with guides.
"""

from __future__ import annotations

import json
import math
import statistics
import sys
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
CHARACTERS_DIR = ROOT / "assets" / "characters"
# Set by main() for the character being built.
SKIER = CHARACTERS_DIR / "skier"
RAW = SKIER / "raw"

# ── Settings ────────────────────────────────────────────────────────────

TARGET_GLIDE_HEIGHT = 400  # Final height of a glide_cycle frame, in px.
VISIBLE_ALPHA = 16  # Pixels more transparent than this count as empty.
NOISE_PIXELS = 25  # Specks smaller than this are ignored.
BIG_PIECE = 0.15  # A piece this share of the biggest piece counts as a
#                   character (smaller ones are detached bits).
PADDING = 4  # Empty pixels around each frame on its canvas.
PORTRAIT_SIZE = 256  # Portrait canvases are this many pixels square.
EDGE_SCRAP = 0.015  # Where touching frames were cut apart, bits touching
#                     the cut that are smaller than this share of the
#                     frame are scraps of the neighbour, and are removed.

# Hand corrections to the measured scale (1.0 = as measured). The helmet
# can only be measured properly where we see its back: from the front or
# side, the goggles hide part of the yellow, so it measures narrow and the
# file comes out too big. These were set by comparing the preview with
# glide_cycle (and checked against the size of the jacket).
# (Each character has its own: see CHARACTERS.)
HAND_ADJUST: dict[str, float] = {}
SHEET_MAX_WIDTH = 4096  # Most phones can't use images wider than this.
GAP = 2  # Pixels between canvases on the sheet.

# Kinds of pose: where the frame's anchor point goes.
GROUND = "ground"  # Bottom of the skis on the baseline.
GROUND_LOW = "ground_low"  # Lying in the snow: lowest visible pixel.
AIR = "air"  # Centred on the body.
PORTRAIT = "portrait"  # Own square canvas, centred.


@dataclass
class Animation:
    name: str
    file: str
    frames: int
    kind: str
    rows: int = 1  # Zack's wipeout.png is a grid: 2 rows of 3.
    reverse: bool = False  # The strip is drawn last frame first.


def animations(
    files: dict[str, str],
    wipeout_rows: int,
    backflip_right_to_left: bool = True,
    tricks: tuple[tuple[str, int], ...] = (),
) -> list[Animation]:
    """Every character has the same animations; only the file names (and
    how the wipeout and backflip strips are laid out) differ. [tricks] are
    the character's own signature tricks: (name, frames), drawn in
    raw/<name>.png, left to right."""
    return [
        Animation("glide_cycle", files["glide_cycle"], 3, GROUND),
        Animation("turn_left", files["turn_left"], 1, GROUND),
        Animation("turn_right", files["turn_right"], 1, GROUND),
        Animation("crouch", "crouch.png", 3, GROUND),
        Animation("landing", "landing.png", 3, GROUND),
        Animation("fist_pump", "fist_pump.png", 3, GROUND),
        Animation("stumble", "stumble.png", 4, GROUND),
        Animation("finish_stop", "finish_stop.png", 4, GROUND),
        Animation("wipeout", "wipeout.png", 6, GROUND_LOW, rows=wipeout_rows),
        Animation("spin360", "360spin.png", 8, AIR),
        # backflip.png usually runs right to left: the launch (arms up,
        # stretched out) is on the right, the tuck ready to land on the
        # left. Maple's runs left to right.
        Animation("backflip", "backflip.png", 8, AIR, reverse=backflip_right_to_left),
        Animation("tail_grab", "tail_grab.png", 4, AIR),
        Animation("spread_eagle", "spread_eagle.png", 4, AIR),
        Animation("iron_cross", "iron_cross.png", 4, AIR),
        Animation("portraits", "portraits.png", 5, PORTRAIT),
        *(Animation(name, f"{name}.png", n, AIR) for name, n in tricks),
    ]


# ── Colours ─────────────────────────────────────────────────────────────
# Each character is measured by three colours: the helmet (for size), the
# jacket (the middle of the body) and the skis (the bottom of the skis).


def zack_helmet(r: int, g: int, b: int) -> bool:
    """The helmet yellow (the scarf stripes are the same yellow, so the
    helmet is found as the biggest yellow patch)."""
    return r >= 200 and 150 <= g <= 235 and b <= 90


def zack_jacket(r: int, g: int, b: int) -> bool:
    """The orange jacket."""
    return r >= 200 and 50 <= g < 150 and b <= 60


def zack_skis(r: int, g: int, b: int) -> bool:
    """The red skis (also the scarf stripes and pole baskets)."""
    return r >= 170 and g <= 60 and b <= 80


def ruby_helmet(r: int, g: int, b: int) -> bool:
    """The magenta helmet (the flowers on it are white and yellow, so it's
    still found as the biggest patch)."""
    return r >= 190 and g <= 110 and b >= 200


def ruby_jacket(r: int, g: int, b: int) -> bool:
    """The turquoise jacket (the goggle lenses are close, but small)."""
    return r <= 60 and g >= 140 and b >= 180


def ruby_skis(r: int, g: int, b: int) -> bool:
    """The hot pink skis (the trousers are the same pink, but the skis are
    always the lowest)."""
    return r >= 220 and g <= 80 and 110 <= b <= 190


def penny_teal(r: int, g: int, b: int) -> bool:
    """Penny's teal helmet, which is also the colour of her skis. (Her
    size comes from Zack's sheet, so the helmet is only a fallback; the
    skis are always the lowest teal.)"""
    return r <= 60 and 150 <= g <= 225 and 140 <= b <= 210 and abs(g - b) <= 45


def penny_jacket(r: int, g: int, b: int) -> bool:
    """Penny's purple jacket."""
    return 90 <= r <= 175 and g <= 90 and 120 <= b <= 210


def benny_helmet(r: int, g: int, b: int) -> bool:
    """Benny's orange helmet. (His size comes from Zack's sheet, so the
    helmet is only a fallback.)"""
    return r >= 220 and 90 <= g <= 165 and b <= 60


def benny_jacket(r: int, g: int, b: int) -> bool:
    """Benny's royal blue jacket (darker than his skis)."""
    return r <= 40 and 85 <= g <= 135 and b >= 170


def benny_skis(r: int, g: int, b: int) -> bool:
    """Benny's light blue skis (the goggles are close, but the skis are
    always the lowest)."""
    return r <= 40 and 140 <= g <= 190 and b >= 225


def maple_pink(r: int, g: int, b: int) -> bool:
    """Maple's hot pink helmet, which is also the colour of her skis (and
    trousers). (Her size comes from Zack's sheet, so the helmet is only a
    fallback; the skis are always the lowest pink.)"""
    return r >= 200 and g <= 80 and 90 <= b <= 170


def maple_jacket(r: int, g: int, b: int) -> bool:
    """Maple's purple jacket."""
    return 90 <= r <= 170 and g <= 70 and b >= 120


def yeti_blue(r: int, g: int, b: int) -> bool:
    """The Yeti's bright blue goggles, which are also the colour of his
    skis. (He has no helmet: his size comes from Zack's sheet, so the
    goggles are only a fallback; the skis are always the lowest blue.)"""
    return r <= 70 and 110 <= g <= 200 and b >= 210


def yeti_fur(r: int, g: int, b: int) -> bool:
    """The Yeti's white fur (he has no jacket), for the middle of his
    body. The pale blue shading counts too; the bright blue doesn't."""
    return r >= 175 and g >= 190 and b >= 210


@dataclass
class Character:
    folder: str
    animations: list[Animation]
    helmet: object
    jacket: object
    skis: object
    # Hand corrections to the measured scale: see HAND_ADJUST.
    hand_adjust: dict[str, float]
    # Size by another character's finished sheet instead of the helmet:
    # each file is scaled so its frames come out the same size as that
    # character's frames of the same pose. For a character whose helmet
    # is mostly hidden (Ruby's hair covers it), and it makes both
    # characters the same size in the game.
    size_like: str | None = None


CHARACTERS = {
    "zack": Character(
        folder="skier",
        animations=animations(
            {
                "glide_cycle": "glide_cycle_new.png",
                "turn_left": "turning left loolking left.png",
                "turn_right": "turnihg right looking right.png",
            },
            wipeout_rows=2,
            tricks=(("sky_sprint", 4), ("super_zack", 4), ("ski_juggler", 8), ("helicopter", 8)),
        ),
        helmet=zack_helmet,
        jacket=zack_jacket,
        skis=zack_skis,
        hand_adjust={
            "fist_pump": 0.82,  # Seen from the front: was about 20% too big.
            "turn_right": 0.91,  # Seen from the side: was about 10% too big.
        },
    ),
    "ruby": Character(
        folder="girl_skier",
        animations=animations(
            {
                "glide_cycle": "glide_cycle.png",
                "turn_left": "turning_left.png",
                "turn_right": "turning-right.png",
            },
            wipeout_rows=1,
            tricks=(("hair_flip", 4), ("cartwheel", 8), ("ribbon_twirl", 8), ("unicorn_roll", 8)),
        ),
        helmet=ruby_helmet,
        jacket=ruby_jacket,
        skis=ruby_skis,
        hand_adjust={},
        size_like="zack",
    ),
    "penny": Character(
        folder="Penny",
        animations=animations(
            {
                "glide_cycle": "glide_cycle.png",
                "turn_left": "turning_left.png",
                "turn_right": "turning_right.png",
            },
            wipeout_rows=1,
            tricks=(("flap_flap", 4), ("torpedo", 8), ("jetpack_penny", 8), ("surfs_up", 8)),
        ),
        helmet=penny_teal,
        jacket=penny_jacket,
        skis=penny_teal,
        hand_adjust={},
        size_like="zack",
    ),
    "benny": Character(
        folder="Benny",
        animations=animations(
            {
                "glide_cycle": "glide_cycle.png",
                "turn_left": "turning_left.png",
                "turn_right": "turning_right.png",
            },
            wipeout_rows=1,
            tricks=(("big_roar", 4), ("bear_roll", 8), ("beach_bear", 8), ("ballerina_benny", 8)),
        ),
        helmet=benny_helmet,
        jacket=benny_jacket,
        skis=benny_skis,
        hand_adjust={},
        size_like="zack",
    ),
    "maple": Character(
        folder="Maple",
        animations=animations(
            {
                "glide_cycle": "glide_cycle.png",
                "turn_left": "turning_left.png",
                "turn_right": "turning_right.png",
            },
            wipeout_rows=1,
            tricks=(("antler_grab", 4), ("whirlybird", 8), ("magic_maple", 8), ("antler_lights", 8)),
            backflip_right_to_left=False,
        ),
        helmet=maple_pink,
        jacket=maple_jacket,
        skis=maple_pink,
        hand_adjust={},
        size_like="zack",
    ),
    "yeti": Character(
        folder="Yeti",
        animations=animations(
            {
                "glide_cycle": "glide_cycle.png",
                "turn_left": "turning_left.png",
                "turn_right": "turning_right.png",
            },
            wipeout_rows=1,
            tricks=(("fluff_puff", 4), ("yeti_tornado", 8), ("freebird", 8), ("snowball_surprise", 8)),
        ),
        helmet=yeti_blue,
        jacket=yeti_fur,
        skis=yeti_blue,
        hand_adjust={},
        size_like="zack",
    ),
}

# Set by main() for the character being built.
CHAR: Character | None = None
ANIMATIONS: list[Animation] = []
is_yellow = is_orange = is_red = None  # Helmet, jacket, skis.


class SheetError(Exception):
    """Something's wrong with the art: the message says what."""


# ── 1. Slicing ──────────────────────────────────────────────────────────


def visible_mask(img: Image.Image) -> Image.Image:
    return img.getchannel("A").point(lambda a: 255 if a > VISIBLE_ALPHA else 0)


def profile(mask: Image.Image, axis: str) -> list[int]:
    """Visible pixels in each column (axis="x") or row (axis="y")."""
    w, h = mask.size
    data = mask.tobytes()
    if axis == "x":
        counts = [0] * w
        for y in range(h):
            row = data[y * w : (y + 1) * w]
            for x, v in enumerate(row):
                if v:
                    counts[x] += 1
        return counts
    return [sum(1 for v in data[y * w : (y + 1) * w] if v) for y in range(h)]


def runs(counts: list[int]) -> list[tuple[int, int, int]]:
    """Runs of non-empty columns: (start, end inclusive, pixel count)."""
    out, start, mass = [], None, 0
    for i, v in enumerate(counts + [0]):
        if v and start is None:
            start, mass = i, 0
        if v:
            mass += v
        elif start is not None:
            out.append((start, i - 1, mass))
            start = None
    return out


def split(
    counts: list[int], expected: int, what: str
) -> tuple[list[tuple[int, int]], bool]:
    """Splits a strip into [expected] pieces along one axis.

    Returns (start, end) for each piece, end exclusive, and whether the
    pieces had to be cut apart where they touch.
    """
    pieces = [p for p in runs(counts) if p[2] >= NOISE_PIXELS]
    if not pieces:
        raise SheetError(f"{what}: no visible pixels at all")
    biggest = max(p[2] for p in pieces)
    big = [p for p in pieces if p[2] >= biggest * BIG_PIECE]

    if len(big) > expected:
        raise SheetError(
            f"{what}: found {len(big)} characters but expected {expected}. "
            "Check the frame count in ANIMATIONS, or whether a stray big "
            "mark is in the image."
        )

    if len(big) == expected:
        # Each detached bit joins the nearest character.
        groups = [[p[0], p[1]] for p in big]
        for start, end, _ in pieces:
            if any(start >= g[0] and end <= g[1] for g in groups):
                continue

            def distance(g: list[int]) -> int:
                return max(g[0] - end, start - g[1], 0)

            nearest = min(groups, key=distance)
            nearest[0] = min(nearest[0], start)
            nearest[1] = max(nearest[1], end)
        # A boundary halfway between neighbours, so nothing is lost.
        bounds = [0]
        for a, b in zip(groups, groups[1:]):
            bounds.append((a[1] + 1 + b[0]) // 2)
        bounds.append(len(counts))
        return list(zip(bounds, bounds[1:])), False

    # Too few: some neighbours touch. Cut at the emptiest column near each
    # evenly spaced boundary (a real gap, if there is one nearby, wins).
    print(
        f"  note: {what}: only {len(big)} separate characters for "
        f"{expected} frames (some touch); cutting at the emptiest columns"
    )
    first, last = pieces[0][0], pieces[-1][1] + 1
    pitch = (last - first) / expected
    window = int(pitch * 0.3)
    cuts = [0]
    for i in range(1, expected):
        target = int(first + i * pitch)
        candidates = range(max(1, target - window), min(len(counts) - 1, target + window))
        cuts.append(min(candidates, key=lambda c: (counts[c], abs(c - target))))
    cuts.append(len(counts))
    result = list(zip(cuts, cuts[1:]))
    masses = [sum(counts[a:b]) for a, b in result]
    if min(masses) < max(masses) * BIG_PIECE:
        raise SheetError(
            f"{what}: couldn't find {expected} frames: after cutting, one "
            "piece is almost empty. Check the frame count."
        )
    return result, True


def remove_edge_scraps(frame: Image.Image, left: int, right: int) -> None:
    """Erases small bits touching the cut columns [left] and [right]:
    scraps of the neighbouring frame left behind where touching frames were
    cut apart."""
    w, h = frame.size
    alpha = frame.getchannel("A").tobytes()
    visible = lambda i: alpha[i] > VISIBLE_ALPHA
    limit = int(sum(1 for a in alpha if a > VISIBLE_ALPHA) * EDGE_SCRAP)
    seen: set[int] = set()
    for x in (left, right):
        for y in range(h):
            start = y * w + x
            if start in seen or not visible(start):
                continue
            # Flood out from here; stop early once it's clearly big.
            piece, stack = [start], [start]
            seen.add(start)
            while stack and len(piece) <= limit:
                i = stack.pop()
                for n in (i - 1, i + 1, i - w, i + w):
                    if 0 <= n < w * h and n not in seen and visible(n) and \
                            abs(n % w - i % w) <= 1:
                        seen.add(n)
                        piece.append(n)
                        stack.append(n)
            if len(piece) <= limit:
                for i in piece:
                    frame.putpixel((i % w, i // w), (0, 0, 0, 0))


SEAM_WINDOW = 90  # A wiggly cut may stray this many pixels from its column.
SEAM_STEP = 2  # ...moving at most this many pixels sideways per row.


def find_seam(mask: Image.Image, column: int) -> list[int]:
    """A cut from top to bottom near [column] that crosses as few visible
    pixels as it can, wiggling around skis and poles that reach into the
    neighbouring frame. Returns its x in each row."""
    w, h = mask.size
    data = mask.tobytes()
    lo, hi = max(1, column - SEAM_WINDOW), min(w - 1, column + SEAM_WINDOW)
    xs = range(lo, hi + 1)
    # A tiny cost for straying keeps the cut straight where it can be.
    stray = {x: abs(x - column) * 0.001 for x in xs}
    cost = {x: (data[x] > 0) + stray[x] for x in xs}
    back: list[dict[int, int]] = []
    for y in range(1, h):
        row, came, nxt = y * w, {}, {}
        for x in xs:
            best = min(
                range(max(lo, x - SEAM_STEP), min(hi, x + SEAM_STEP) + 1),
                key=lambda px: cost[px],
            )
            came[x] = best
            nxt[x] = cost[best] + (data[row + x] > 0) + stray[x]
        back.append(came)
        cost = nxt
    x = min(xs, key=lambda px: cost[px])
    seam = [x]
    for came in reversed(back):
        x = came[x]
        seam.append(x)
    return seam[::-1]


def remove_seam_scraps(frame: Image.Image, seams: list[list[int]]) -> None:
    """Like [remove_edge_scraps], but for pieces cut out along wiggly
    seams: erases small bits touching a seam (scraps of the neighbour)."""
    w, h = frame.size
    alpha = frame.getchannel("A").tobytes()
    visible = lambda i: alpha[i] > VISIBLE_ALPHA
    limit = int(sum(1 for a in alpha if a > VISIBLE_ALPHA) * EDGE_SCRAP)
    seen: set[int] = set()
    starts = [
        y * w + min(w - 1, max(0, x + dx))
        for seam in seams
        for y, x in enumerate(seam)
        for dx in (-1, 0, 1)
    ]
    for start in starts:
        if start in seen or not visible(start):
            continue
        piece, stack = [start], [start]
        seen.add(start)
        while stack and len(piece) <= limit:
            i = stack.pop()
            for n in (i - 1, i + 1, i - w, i + w):
                if 0 <= n < w * h and n not in seen and visible(n) and \
                        abs(n % w - i % w) <= 1:
                    seen.add(n)
                    piece.append(n)
                    stack.append(n)
        if len(piece) <= limit:
            for i in piece:
                frame.putpixel((i % w, i // w), (0, 0, 0, 0))


CELL = 4  # Shapes are found on a grid of 4 × 4 pixel cells (much faster).


def split_shapes(region: Image.Image, expected: int) -> list[Image.Image] | None:
    """Finds the characters in [region] as separate shapes.

    Returns one image per character (left to right) holding only that
    character's pixels, or None if fewer than [expected] separate
    characters were found (some touch).
    """
    w, h = region.size
    cw, ch = math.ceil(w / CELL), math.ceil(h / CELL)
    # A cell is filled if any pixel in it is visible.
    small = visible_mask(region).resize((cw, ch), Image.BOX)
    filled = [v > 0 for v in small.tobytes()]

    # Label each group of touching filled cells.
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

    groups = [g for g in groups if len(g) * CELL * CELL >= NOISE_PIXELS]
    biggest = max(len(g) for g in groups)
    big = [g for g in groups if len(g) >= biggest * BIG_PIECE]
    if len(big) > expected:
        # A detached snow splash or spray can be big enough to look like a
        # character. If the extra pieces are clearly smaller than the
        # characters (less than half the smallest), they're just bits.
        big.sort(key=len, reverse=True)
        if len(big[expected]) * 2 <= len(big[expected - 1]):
            big = big[:expected]
    if len(big) > expected:
        raise SheetError(
            f"found {len(big)} characters but expected {expected}. Check the "
            "frame count in ANIMATIONS, or whether a stray big mark is in "
            "the image."
        )
    if len(big) < expected:
        return None

    def box(cells: list[int]) -> tuple[int, int, int, int]:
        xs = [i % cw for i in cells]
        ys = [i // cw for i in cells]
        return min(xs), min(ys), max(xs), max(ys)

    def gap(a: tuple[int, int, int, int], b: tuple[int, int, int, int]) -> int:
        return max(a[0] - b[2], b[0] - a[2], 0) + max(a[1] - b[3], b[1] - a[3], 0)

    # Each small bit joins the nearest character.
    big.sort(key=lambda g: box(g)[0] + box(g)[2])  # Left to right.
    owner = {id(g): k for k, g in enumerate(big)}
    boxes = [box(g) for g in big]
    cell_owner = [-1] * (cw * ch)
    for g in groups:
        k = owner.get(id(g))
        if k is None:
            b = box(g)
            k = min(range(len(big)), key=lambda j: gap(b, boxes[j]))
        for i in g:
            cell_owner[i] = k

    # Cut out each character: only the pixels in its own cells.
    frames = []
    for k in range(len(big)):
        keep = Image.new("L", (cw, ch))
        keep.putdata([255 if o == k else 0 for o in cell_owner])
        keep = keep.resize((cw * CELL, ch * CELL), Image.NEAREST).crop((0, 0, w, h))
        frame = Image.new("RGBA", (w, h))
        frame.paste(region, (0, 0), keep)
        frames.append(frame)
    return frames


def slice_file(anim: Animation) -> list[Image.Image]:
    path = RAW / anim.file
    if not path.exists():
        raise SheetError(f"{anim.name}: can't find {path.relative_to(ROOT)}")
    strip = Image.open(path).convert("RGBA")
    mask = visible_mask(strip)

    # A grid: split into rows first, then each row into columns.
    row_spans = (
        split(profile(mask, "y"), anim.rows, f"{anim.name} rows")[0]
        if anim.rows > 1
        else [(0, strip.height)]
    )
    per_row = anim.frames // anim.rows
    frames = []
    for r, (y0, y1) in enumerate(row_spans):
        label = anim.name if anim.rows == 1 else f"{anim.name} row {r + 1}"
        row = strip.crop((0, y0, strip.width, y1))
        try:
            shapes = split_shapes(row, per_row)
        except SheetError as e:
            raise SheetError(f"{label}: {e}") from None
        if shapes is None:
            # Some characters touch: cut between them at the emptiest columns.
            # The cuts wiggle around skis and poles that overlap.
            row_mask = mask.crop((0, y0, strip.width, y1))
            spans, _ = split(profile(row_mask, "x"), per_row, label)
            rw, rh = row.size
            seams = [[0] * rh] + [find_seam(row_mask, x0) for x0, _ in spans[1:]]
            seams.append([rw] * rh)
            shapes = []
            for left, right in zip(seams, seams[1:]):
                keep = Image.new("L", row.size)
                d = ImageDraw.Draw(keep)
                for y in range(rh):
                    if right[y] > left[y]:
                        d.line([(left[y], y), (right[y] - 1, y)], fill=255)
                piece = Image.new("RGBA", row.size)
                piece.paste(row, (0, 0), keep)
                remove_seam_scraps(
                    piece, [s for s in (left, right) if 0 < s[0] < rw]
                )
                shapes.append(piece)
        for frame in shapes:
            # 2. Trim to the visible pixels.
            frames.append(frame.crop(visible_mask(frame).getbbox()))
    return frames[::-1] if anim.reverse else frames


# ── Measuring a frame ───────────────────────────────────────────────────


@dataclass
class Measure:
    helmet: tuple[int, int, int, int] | None  # x0, y0, x1, y1 (biggest yellow)
    body: tuple[float, float]  # Middle of the jacket.
    ski_bottom: float | None  # Lowest row of the skis.
    ski_x: float | None  # Middle of the skis at the bottom.


def measure(frame: Image.Image) -> Measure:
    w, h = frame.size
    data = frame.tobytes()
    yellow: set[int] = set()
    ox = oy = on = 0
    red_rows: dict[int, list[int]] = {}
    for i in range(w * h):
        r, g, b, a = data[4 * i : 4 * i + 4]
        if a < 128:
            continue
        x, y = i % w, i // w
        # (The skis are checked on their own: for Penny they're the same
        # colour as the helmet.)
        if is_red(r, g, b):
            red_rows.setdefault(y, []).append(x)
        if is_yellow(r, g, b):
            yellow.add(i)
        elif is_orange(r, g, b):
            ox += x
            oy += y
            on += 1

    # The helmet: the biggest connected patch of yellow.
    best: tuple[int, int, int, int] | None = None
    best_size = 0
    while yellow:
        seed = yellow.pop()
        stack, xs, ys = [seed], [], []
        while stack:
            i = stack.pop()
            xs.append(i % w)
            ys.append(i // w)
            for n in (i - 1, i + 1, i - w, i + w):
                if n in yellow and abs(n % w - i % w) <= 1:
                    yellow.discard(n)
                    stack.append(n)
        if len(xs) > best_size:
            best_size = len(xs)
            best = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)

    body = (ox / on, oy / on) if on else (w / 2, h / 2)

    # The skis: the lowest rows with a real line of red, and the middle of
    # the red in the bottom 15% above that.
    ski_bottom = ski_x = None
    for y in sorted(red_rows, reverse=True):
        if len(red_rows[y]) >= 4:
            ski_bottom = y + 1
            break
    if ski_bottom is not None:
        band = [
            x for y, xs in red_rows.items() if ski_bottom - 0.15 * h <= y < ski_bottom
            for x in xs
        ]
        ski_x = sum(band) / len(band)
    return Measure(best, body, ski_bottom, ski_x)


# ── The main steps ──────────────────────────────────────────────────────


@dataclass
class Frame:
    anim: Animation
    index: int  # 1-based
    image: Image.Image  # Scaled, trimmed.
    anchor: tuple[float, float]  # In the scaled image.
    helmet: tuple[float, float, float, float] | None  # In the scaled image.
    canvas: Image.Image | None = None
    canvas_anchor: tuple[int, int] = (0, 0)
    warnings: list[str] = field(default_factory=list)

    @property
    def name(self) -> str:
        return f"{self.anim.name}_{self.index}"


def build() -> None:
    # 1–2. Slice and trim.
    raw: dict[str, list[Image.Image]] = {}
    for anim in ANIMATIONS:
        raw[anim.name] = slice_file(anim)
        print(f"{anim.name:13} {len(raw[anim.name])} frames from {anim.file}")

    # 3. Scale. The helmet width in each file is taken from the frame where
    # it shows best (widest), since it's hidden in some poses.
    measures = {name: [measure(f) for f in frames] for name, frames in raw.items()}

    def helmet_width(name: str) -> int:
        widths = [m.helmet[2] - m.helmet[0] for m in measures[name] if m.helmet]
        if not widths:
            raise SheetError(f"{name}: can't find the helmet in any frame")
        return max(widths)

    reference = None
    if CHAR.size_like:
        folder = CHARACTERS[CHAR.size_like].folder
        path = CHARACTERS_DIR / folder / "skier_sheet.json"
        if not path.exists():
            raise SheetError(f"build {CHAR.size_like} first: no {path.relative_to(ROOT)}")
        reference = json.loads(path.read_text())
        target_helmet = reference["helmetWidth"]
        print(f"\nsized like {CHAR.size_like}\n")
    else:
        glide_height = statistics.median(f.height for f in raw["glide_cycle"])
        glide_scale = TARGET_GLIDE_HEIGHT / glide_height
        target_helmet = helmet_width("glide_cycle") * glide_scale
        print(f"\nhelmet width target: {target_helmet:.0f}px\n")

    def scale_like_reference(name: str) -> float:
        """The scale that makes these frames (width + height) the size of
        the reference character's frames of the same pose."""
        ratios = []
        for img, ref_name in zip(raw[name], reference["animations"][name]):
            ref = reference["frames"][ref_name]
            ratios.append((ref["w"] + ref["h"]) / (img.width + img.height))
        return statistics.median(ratios)

    def scale_like_tail_grab(name: str) -> float:
        """A signature trick the reference doesn't have: its first and
        last frames are the same upright pose as the tail grab's, so size
        them like this character's tail grab."""
        grab = raw["tail_grab"]
        own = raw[name]
        ratios = [
            (grab[0].width + grab[0].height) / (own[0].width + own[0].height),
            (grab[-1].width + grab[-1].height) / (own[-1].width + own[-1].height),
        ]
        return scales["tail_grab"] * statistics.median(ratios)

    scales: dict[str, float] = {}
    frames: list[Frame] = []
    for anim in ANIMATIONS:
        if anim.kind == PORTRAIT:
            biggest = max(max(f.size) for f in raw[anim.name])
            scale = (PORTRAIT_SIZE - 2 * PADDING) / biggest
        else:
            if reference and anim.name in reference["animations"]:
                scale = scale_like_reference(anim.name)
            elif reference:
                scale = scale_like_tail_grab(anim.name)
            else:
                scale = target_helmet / helmet_width(anim.name)
            scale *= HAND_ADJUST.get(anim.name, 1.0)
            scales[anim.name] = scale
        widths = []
        for i, (img, m) in enumerate(zip(raw[anim.name], measures[anim.name]), 1):
            size = (max(1, round(img.width * scale)), max(1, round(img.height * scale)))
            scaled = img.resize(size, Image.LANCZOS)
            if anim.kind == GROUND and m.ski_bottom is not None:
                anchor = (m.ski_x * scale, m.ski_bottom * scale)
            elif anim.kind in (GROUND, GROUND_LOW):
                anchor = (m.body[0] * scale, scaled.height)
            else:
                anchor = (m.body[0] * scale, m.body[1] * scale)
            helmet = tuple(v * scale for v in m.helmet) if m.helmet else None
            frame = Frame(anim, i, scaled, anchor, helmet)
            if anim.kind == GROUND and m.ski_bottom is None:
                frame.warnings.append("no skis found: baseline is the lowest pixel")
            frames.append(frame)
            if helmet:
                widths.append(round(helmet[2] - helmet[0]))
        adjusted = f" (hand-adjusted x{HAND_ADJUST[anim.name]})" \
            if anim.name in HAND_ADJUST else ""
        print(
            f"{anim.name:13} scale {scale:.3f}{adjusted}  helmet widths "
            f"after scaling: {widths}"
        )

    # 4. Same-size canvases.
    body = [f for f in frames if f.anim.kind != PORTRAIT]
    portraits = [f for f in frames if f.anim.kind == PORTRAIT]
    half_w = max(max(f.anchor[0], f.image.width - f.anchor[0]) for f in body)
    ground = [f for f in body if f.anim.kind in (GROUND, GROUND_LOW)]
    air = [f for f in body if f.anim.kind == AIR]
    above = max(f.anchor[1] for f in ground)
    below = max(f.image.height - f.anchor[1] for f in ground)
    half_h = max(max(f.anchor[1], f.image.height - f.anchor[1]) for f in air)
    cw = 2 * math.ceil(half_w) + 2 * PADDING
    ch = math.ceil(max(above + below, 2 * half_h)) + 2 * PADDING
    baseline = ch - PADDING - math.ceil(below)
    print(f"\nframe canvas: {cw} x {ch}, ground baseline at y={baseline}")

    for f in body:
        ax = cw // 2
        ay = baseline if f.anim.kind in (GROUND, GROUND_LOW) else ch // 2
        canvas = Image.new("RGBA", (cw, ch))
        canvas.alpha_composite(
            f.image, (round(ax - f.anchor[0]), round(ay - f.anchor[1]))
        )
        f.canvas, f.canvas_anchor = canvas, (ax, ay)

    side = PORTRAIT_SIZE
    for f in portraits:
        canvas = Image.new("RGBA", (side, side))
        # Centred across, bottoms lined up.
        x = (side - f.image.width) // 2
        y = side - PADDING - f.image.height
        canvas.alpha_composite(f.image, (x, y))
        f.canvas, f.canvas_anchor = canvas, (side // 2, side // 2)
    print(f"portrait canvas: {side} x {side}")

    check(frames, target_helmet)

    # 5. Pack: each frame's visible pixels, left to right in rows, a new
    # row when the row is full. The sheet is made roughly square.
    trimmed = []
    for f in frames:
        box = f.canvas.getchannel("A").getbbox() or (0, 0, 1, 1)
        trimmed.append((f, box, f.canvas.crop(box)))
    area = sum((t.width + GAP) * (t.height + GAP) for _, _, t in trimmed)
    limit = min(SHEET_MAX_WIDTH, max(max(t.width for _, _, t in trimmed),
                                     int(math.sqrt(area) * 1.08)))
    placed: list[tuple[Frame, tuple[int, int, int, int], int, int]] = []
    x = y = row_h = sheet_w = 0
    for f, box, t in trimmed:
        if x + t.width > limit:
            x, y, row_h = 0, y + row_h + GAP, 0
        placed.append((f, box, x, y))
        x += t.width + GAP
        row_h = max(row_h, t.height)
        sheet_w = max(sheet_w, x - GAP)
    sheet = Image.new("RGBA", (sheet_w, y + row_h))
    for (f, box, x, y), (_, _, t) in zip(placed, trimmed):
        sheet.alpha_composite(t, (x, y))
    if sheet.width > SHEET_MAX_WIDTH or sheet.height > SHEET_MAX_WIDTH:
        print(f"  WARNING: the sheet is {sheet.width} x {sheet.height}, bigger "
              f"than {SHEET_MAX_WIDTH}: some phones can't load it")
    sheet.save(SKIER / "skier_sheet.png", optimize=True)

    info = {
        "image": "skier_sheet.png",
        "size": {"w": sheet.width, "h": sheet.height},
        # How wide the yellow helmet is in every frame (portraits aside).
        # The game sizes the skier by this, so a new glide cycle with
        # different proportions doesn't change the character's size.
        "helmetWidth": round(target_helmet, 1),
        "notes": (
            "Made by tools/build_skier_sheet.py. x, y, w, h: where the frame's "
            "pixels are on the sheet. Every frame belongs on a canvas of size "
            "canvas.w x canvas.h (the same for all body frames), with its "
            "pixels drawn at offset. anchor is the point to position the "
            "frame by, on that canvas: the bottom of the skis for ground "
            "poses, the middle of the body for airborne poses, the centre for "
            "portraits. anchorFraction is the anchor as a fraction of the "
            "canvas size."
        ),
        "frames": {
            f.name: {
                "x": x,
                "y": y,
                "w": box[2] - box[0],
                "h": box[3] - box[1],
                "offset": {"x": box[0], "y": box[1]},
                "canvas": {"w": f.canvas.width, "h": f.canvas.height},
                "anchor": {"x": f.canvas_anchor[0], "y": f.canvas_anchor[1]},
                "anchorFraction": {
                    "x": round(f.canvas_anchor[0] / f.canvas.width, 4),
                    "y": round(f.canvas_anchor[1] / f.canvas.height, 4),
                },
                "kind": f.anim.kind,
            }
            for f, box, x, y in placed
        },
        "animations": {
            a.name: [f.name for f in frames if f.anim is a] for a in ANIMATIONS
        },
    }
    (SKIER / "skier_sheet.json").write_text(json.dumps(info, indent=2) + "\n")
    print(f"\nwrote skier_sheet.png ({sheet.width} x {sheet.height}) and .json")

    # 6. Preview.
    preview(frames, target_helmet)


def check(frames: list[Frame], target_helmet: float) -> None:
    """Flags frames that look out of step with the rest of their file."""
    for f in frames:
        if f.helmet:
            width = f.helmet[2] - f.helmet[0]
            # Only flag a helmet that's much WIDER than the target: a
            # narrower one is usually just turned or partly hidden.
            if width > target_helmet * 1.2:
                f.warnings.append(
                    f"helmet {width:.0f}px vs {target_helmet:.0f}px target"
                )
        if f.anim.kind != PORTRAIT and f.canvas is not None:
            box = visible_mask(f.canvas).getbbox()
            if box and (box[0] <= 0 or box[2] >= f.canvas.width or box[1] <= 0):
                f.warnings.append("touches the canvas edge")
    flagged = [f for f in frames if f.warnings]
    print("\nchecks:", "all fine" if not flagged else "")
    for f in flagged:
        print(f"  {f.name}: {'; '.join(f.warnings)}")


def preview(frames: list[Frame], target_helmet: float) -> None:
    """One row per animation: name on the left, then each frame on a
    checkerboard, with guides:
      green line   the ground baseline (ground poses)
      pink cross   the body centre (airborne poses)
      blue box     the measured helmet
    """
    shrink = 0.45
    label_w = 210
    font = ImageFont.load_default(size=22)
    small = ImageFont.load_default(size=15)
    rows = [[f for f in frames if f.anim is a] for a in ANIMATIONS]
    cell = lambda f: (round(f.canvas.width * shrink), round(f.canvas.height * shrink))
    width = label_w + max(sum(cell(f)[0] + 8 for f in row) for row in rows)
    height = sum(max(cell(f)[1] for f in row) + 34 for row in rows) + 10
    out = Image.new("RGB", (width, height), "white")
    draw = ImageDraw.Draw(out)

    y = 10
    for row in rows:
        anim = row[0].anim
        row_h = max(cell(f)[1] for f in row)
        draw.text((10, y + row_h // 2 - 16), anim.name, fill="black", font=font)
        draw.text((10, y + row_h // 2 + 10), f"{len(row)} frames, {anim.kind}",
                  fill="#666", font=small)
        x = label_w
        for f in row:
            w, h = cell(f)
            tile = checkerboard(f.canvas.size)
            tile.alpha_composite(f.canvas)
            tile = tile.resize((w, h), Image.LANCZOS)
            out.paste(tile.convert("RGB"), (x, y))
            d = ImageDraw.Draw(out)
            d.rectangle((x, y, x + w - 1, y + h - 1), outline="#bbb")
            ax, ay = (v * shrink for v in f.canvas_anchor)
            if anim.kind in (GROUND, GROUND_LOW):
                d.line((x, y + ay, x + w, y + ay), fill="#1a9e4a", width=2)
            elif anim.kind == AIR:
                d.line((x + ax - 10, y + ay, x + ax + 10, y + ay), fill="#e0218a", width=2)
                d.line((x + ax, y + ay - 10, x + ax, y + ay + 10), fill="#e0218a", width=2)
            if f.helmet and f.canvas is not None:
                # Helmet box in canvas coordinates.
                ox = f.canvas_anchor[0] - f.anchor[0]
                oy = f.canvas_anchor[1] - f.anchor[1]
                if anim.kind == PORTRAIT:
                    ox = (f.canvas.width - f.image.width) // 2
                    oy = f.canvas.height - PADDING - f.image.height
                hx0, hy0, hx1, hy1 = f.helmet
                d.rectangle(
                    (x + (ox + hx0) * shrink, y + (oy + hy0) * shrink,
                     x + (ox + hx1) * shrink, y + (oy + hy1) * shrink),
                    outline="#1e6fe0", width=2,
                )
            d.text((x + 4, y + 2), str(f.index), fill="#444", font=small)
            if f.warnings:
                d.text((x + 4, y + h - 18), "CHECK", fill="#d00", font=small)
            x += w + 8
        y += row_h + 34
    out.save(SKIER / "skier_preview.png")
    print("wrote skier_preview.png")


def checkerboard(size: tuple[int, int], square: int = 24) -> Image.Image:
    img = Image.new("RGBA", size, (236, 240, 248, 255))
    d = ImageDraw.Draw(img)
    for yy in range(0, size[1], square):
        for xx in range(0, size[0], square):
            if (xx // square + yy // square) % 2:
                d.rectangle((xx, yy, xx + square - 1, yy + square - 1), fill=(222, 228, 240, 255))
    return img


def choose(name: str) -> None:
    global SKIER, RAW, ANIMATIONS, HAND_ADJUST, CHAR
    global is_yellow, is_orange, is_red
    c = CHAR = CHARACTERS[name]
    SKIER = CHARACTERS_DIR / c.folder
    RAW = SKIER / "raw"
    ANIMATIONS = c.animations
    HAND_ADJUST = c.hand_adjust
    is_yellow, is_orange, is_red = c.helmet, c.jacket, c.skis


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in CHARACTERS:
        sys.exit(f"Usage: build_skier_sheet.py {'|'.join(CHARACTERS)}")
    choose(sys.argv[1])
    try:
        build()
    except SheetError as e:
        sys.exit(f"\nSTOPPED: {e}")
