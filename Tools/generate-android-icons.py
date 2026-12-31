#!/usr/bin/env python3
"""Builds Android launcher icons from the owner-supplied radar artwork.

The adaptive icon uses a solid sage background plus a foreground layer where the
artwork sits inside the central 72 x 72 dp visible area. The outer 18 dp on each
side belong to the launcher's parallax reserve; because both layers use the same
background colour, circular, squircle and rounded-square masks all look clean.

Also refreshes the legacy square and circular fallback PNGs. Needs Pillow.

  python3 Tools/generate-android-icons.py
"""
from __future__ import annotations

import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
ARTWORK = ROOT / "Design" / "AppIcon-artwork.png"
RES = ROOT / "android" / "app" / "src" / "main" / "res"

DENSITIES = {
    "mdpi": 1.0,
    "hdpi": 1.5,
    "xhdpi": 2.0,
    "xxhdpi": 3.0,
    "xxxhdpi": 4.0,
}


def rounded_mask(size: int, shape: str) -> Image.Image:
    """Anti-aliased mask for a circle or a rounded square, at 4x then downsampled."""
    ss = 4
    big = Image.new("L", (size * ss, size * ss), 0)
    draw = ImageDraw.Draw(big)
    box = (0, 0, size * ss - 1, size * ss - 1)
    if shape == "circle":
        draw.ellipse(box, fill=255)
    else:
        radius = int(size * ss * 0.225)
        draw.rounded_rectangle(box, radius=radius, fill=255)
    return big.resize((size, size), Image.LANCZOS)


def main() -> None:
    art = Image.open(ARTWORK).convert("RGB")
    background = art.getpixel((4, 4))
    bg_hex = "#%02X%02X%02X" % background

    for density, scale in DENSITIES.items():
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)

        # Adaptive foreground: 108 dp canvas, artwork filling the central 72 dp.
        canvas_px = round(108 * scale)
        art_px = round(72 * scale)
        offset = (canvas_px - art_px) // 2
        foreground = Image.new("RGB", (canvas_px, canvas_px), background)
        foreground.paste(art.resize((art_px, art_px), Image.LANCZOS), (offset, offset))
        foreground.save(folder / "ic_launcher_foreground.png", optimize=True)

        # Legacy fallbacks. Adaptive XML in mipmap-anydpi-v26 overrides these on API 26+.
        legacy_px = round(48 * scale)
        legacy = art.resize((legacy_px, legacy_px), Image.LANCZOS).convert("RGBA")
        legacy.save(folder / "ic_launcher.png", optimize=True)

        round_icon = legacy.copy()
        round_icon.putalpha(rounded_mask(legacy_px, "circle"))
        round_icon.save(folder / "ic_launcher_round.png", optimize=True)

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    adaptive = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n'
    )
    for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
        (anydpi / name).write_text(adaptive, encoding="utf-8")

    values = RES / "values"
    values.mkdir(parents=True, exist_ok=True)
    (values / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        f'    <color name="ic_launcher_background">{bg_hex}</color>\n'
        '</resources>\n',
        encoding="utf-8",
    )
    print(f"Android launcher icons refreshed (background {bg_hex}).")


if __name__ == "__main__":
    main()
