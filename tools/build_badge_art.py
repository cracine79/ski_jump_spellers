"""Cuts the badge emblem sheets into one picture per badge.

assets/badges/raw/badges_sheet_1.png and _2.png are 4x4 grids, read left
to right, top to bottom, in the order of SHEETS below. Each emblem is
trimmed to its own outline, centred on a square and saved as
assets/badges/<id>.png (256x256). Then lib/data/badge_art.dart lists them.

It also cuts the medal frames (raw/medal_frames.png, a 3x3 grid in the
order of FRAMES) so every frame's empty white centre lands in the same
place: a 400x450 picture with a 200-wide centre circle at (200, 230). And
it trims the sunburst (the ninth frame cell) and raw/sparkle.png.

Run: tools/.venv/bin/python tools/build_badge_art.py
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets/badges/raw"
OUT = ROOT / "assets/badges"
SIZE = 256

SHEETS = {
    "badges_sheet_1.png": [
        "clean_run", "signature_move", "superstar", "trick_collector",
        "triple_super", "long_haul", "perfect_speller", "all_the_snowflakes",
        "big_air", "speedy", "hot_streak", "word_wizard",
        "comeback_kid", "test_ready", "trail_explorer", "big_word_boss",
    ],
    "badges_sheet_2.png": [
        "never_give_up", "homework_hero", "snow_day_streak", "ski_buddy",
        "snowflake_collector", "full_crew", "world_traveler", "team_player",
        "yeti_sighting", "oopsie_daisy", "snowball_surprise", "mountain_1",
        "mountain_2", "mountain_3", "mountain_4", "top_of_the_world",
    ],
}


def cut(cell: Image.Image) -> Image.Image:
    alpha = cell.getchannel("A").point(lambda a: 255 if a > 24 else 0)
    box = alpha.getbbox()
    emblem = cell.crop(box)
    side = int(max(emblem.size) * 1.04)
    square = Image.new("RGBA", (side, side))
    square.paste(emblem, ((side - emblem.width) // 2, (side - emblem.height) // 2))
    return square.resize((SIZE, SIZE), Image.LANCZOS)


FRAMES = [
    "bronze", "silver", "gold",
    "locked", "secret", "patch",
    "champ", "crown",
]

# Where a frame's centre circle sits in its saved picture (see above).
FACE = 200
FRAME_W, FRAME_H, FACE_Y = 400, 450, 230


def only_piece_at(im: Image.Image, seed: tuple[int, int]) -> Image.Image:
    """Keeps only the shape joined to [seed], dropping bits of neighbours."""
    solid = Image.fromarray(
        (np.array(im.getchannel("A")) > 24).astype("uint8") * 255
    ).copy()
    ImageDraw.floodfill(solid, seed, 128)
    keep = np.array(solid) == 128
    arr = np.array(im)
    arr[~keep] = 0
    return Image.fromarray(arr)


def cut_frames() -> None:
    im = Image.open(RAW / "medal_frames.png").convert("RGBA")
    cell = im.width / 3
    for i, name in enumerate(FRAMES):
        x, y = i % 3, i // 3
        # A window bigger than the cell: crowns and ribbons spill over.
        pad = cell * 0.3
        left, top = round(x * cell - pad), round(y * cell - pad)
        window = Image.new("RGBA", (round(cell + 2 * pad),) * 2)
        window.paste(im.crop((left, top, left + window.width, top + window.height)))
        # The empty white centre, flooded from the middle of the cell.
        arr = np.array(window).astype(int)
        white = (
            (arr[..., 3] > 200)
            & (arr[..., 0] > 225)
            & (arr[..., 1] > 225)
            & (arr[..., 2] > 225)
        )
        seed = (round(pad + cell * 0.5), round(pad + cell * 0.45))
        mask = Image.fromarray(white.astype("uint8") * 255).copy()
        ImageDraw.floodfill(mask, seed, 128)
        ys, xs = np.nonzero(np.array(mask) == 128)
        d = xs.max() - xs.min()
        cx = (xs.max() + xs.min()) / 2
        cy = ys.max() - d / 2  # a star or crown can dent the top
        frame = only_piece_at(window, seed)
        k = FACE / d
        frame = frame.resize(
            (round(frame.width * k), round(frame.height * k)), Image.LANCZOS
        )
        out = Image.new("RGBA", (FRAME_W, FRAME_H))
        out.alpha_composite(
            frame, (round(FRAME_W / 2 - cx * k), round(FACE_Y - cy * k))
        )
        out.save(OUT / f"frame_{name}.png", optimize=True)
    # The sunburst: the last cell, trimmed square.
    sun = im.crop((round(2 * cell), round(2 * cell), im.width, im.height))
    sun = sun.crop(sun.getchannel("A").getbbox()).resize((512, 512), Image.LANCZOS)
    # Fade it out towards the edge, so no square corners show.
    arr = np.array(sun).astype(float)
    yy, xx = np.mgrid[0:512, 0:512]
    r = np.hypot(xx - 255.5, yy - 255.5) / 256
    arr[..., 3] *= np.clip((1 - r) / 0.35, 0, 1)
    Image.fromarray(arr.astype("uint8")).save(OUT / "sunburst.png", optimize=True)
    sparkle = Image.open(RAW / "sparkle.png").convert("RGBA")
    sparkle = sparkle.crop(sparkle.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
    side = max(sparkle.size)
    square = Image.new("RGBA", (side, side))
    square.paste(sparkle, ((side - sparkle.width) // 2, (side - sparkle.height) // 2))
    square.resize((128, 128), Image.LANCZOS).save(OUT / "sparkle.png", optimize=True)
    print(f"wrote {len(FRAMES)} frames, sunburst and sparkle")


def main() -> None:
    made = []
    for sheet, ids in SHEETS.items():
        im = Image.open(RAW / sheet).convert("RGBA")
        w, h = im.width / 4, im.height / 4
        for i, badge in enumerate(ids):
            x, y = i % 4, i // 4
            cell = im.crop((round(x * w), round(y * h), round((x + 1) * w), round((y + 1) * h)))
            cut(cell).save(OUT / f"{badge}.png", optimize=True)
            made.append(badge)
    names = "\n".join(f"  '{b}'," for b in made)
    (ROOT / "lib/data/badge_art.dart").write_text(
        "/// Badges that have an illustrated emblem in `assets/badges/<id>.png`.\n"
        "/// A badge not listed here shows its icon instead.\n"
        "///\n/// Made by tools/build_badge_art.py.\n"
        f"const Set<String> badgeArt = {{\n{names}\n}};\n"
    )
    print(f"wrote {len(made)} emblems")
    cut_frames()


if __name__ == "__main__":
    main()
