"""Makes the app icons from assets/Homepage/appicon.png (a tool, NOT part
of the app).

The picture should fill the whole square (phones round the corners
themselves). If it has its own rounded corners on a black background
instead (like thumbnail.png), they're handled like this:
  - iOS: the black corners are painted the colour of the icon's blue rim,
    so no black shows where iOS's rounding differs a little from the
    picture's. (iOS icons can't be see-through.)
  - Android: the black corners are made see-through, keeping the
    picture's own rounded shape.

Writes every size into ios/Runner/Assets.xcassets/AppIcon.appiconset/ and
android/app/src/main/res/mipmap-*/ic_launcher.png.

Run from the project root:  tools/.venv/bin/python tools/build_app_icon.py
"""

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "Homepage" / "appicon.png"
IOS = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
ANDROID = ROOT / "android" / "app" / "src" / "main" / "res"
ANDROID_SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

RIM_BLUE = (11, 173, 253)  # The icon's light blue edge.
MARKER = (255, 0, 255)  # Temporary colour for the corners.


def corners_marked() -> Image.Image:
    """The picture with its black corners (if it has any) painted
    [MARKER]."""
    im = Image.open(SOURCE).convert("RGB")
    w, h = im.size
    for xy in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if sum(im.getpixel(xy)) < 60:  # Only a black corner.
            ImageDraw.floodfill(im, xy, MARKER, thresh=90)
    return im


def main() -> None:
    marked = corners_marked()
    w, h = marked.size
    # White where the picture is exactly the marker colour.
    diff = ImageChops.difference(marked, Image.new("RGB", (w, h), MARKER))
    corner = diff.convert("L").point(lambda v: 255 if v == 0 else 0)

    ios = marked.copy()
    ios.paste(RIM_BLUE, mask=corner)
    ios_1024 = ios.resize((1024, 1024), Image.LANCZOS)

    android = marked.convert("RGBA")
    android.putalpha(Image.eval(corner, lambda v: 255 - v))

    contents = json.loads((IOS / "Contents.json").read_text())
    done = set()
    for image in contents["images"]:
        name = image.get("filename")
        if not name or name in done:
            continue
        base = float(image["size"].split("x")[0])
        px = round(base * int(image["scale"].rstrip("x")))
        ios_1024.resize((px, px), Image.LANCZOS).save(IOS / name)
        done.add(name)
        print(f"ios/{name}  {px}px")

    for folder, px in ANDROID_SIZES.items():
        out = ANDROID / f"mipmap-{folder}" / "ic_launcher.png"
        android.resize((px, px), Image.LANCZOS).save(out)
        print(f"android/mipmap-{folder}/ic_launcher.png  {px}px")


if __name__ == "__main__":
    main()
