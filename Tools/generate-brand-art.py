#!/usr/bin/env python3
"""Draws the Peek mark (Wi-Fi signal above, eye below, all black) and writes its assets.

Artwork is described once in a 100 x 100 design space and rendered both as SVG and, with
4x supersampling, as PNG. Needs Pillow (python3 -m pip install pillow) only when regenerating.

  python3 Tools/generate-brand-art.py
"""
from __future__ import annotations

import math
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
INK = "#0A0A0A"

# Mark geometry in a 100 x 100 design space.
ARC_CENTER = (50.0, 38.0)
ARC_RADII = (12.0, 22.0, 32.0)
ARC_SPAN = (-50.0, 50.0)  # degrees either side of straight up
ARC_WIDTH = 6.4
DOT = (50.0, 38.0, 4.2)
EYE_TOP = 53.5
EYE_MID = 68.0
EYE_BOTTOM = 82.5
EYE_LEFT = 10.0
EYE_RIGHT = 90.0
EYE_CURVE = 0.49  # cubic control fraction of half-width
PUPIL = (50.0, 68.0, 9.3)


def arc_points(radius: float, steps: int = 40) -> list[tuple[float, float]]:
    start, end = ARC_SPAN
    points = []
    for i in range(steps + 1):
        deg = -90.0 + start + (end - start) * i / steps
        rad = math.radians(deg)
        points.append((ARC_CENTER[0] + radius * math.cos(rad), ARC_CENTER[1] + radius * math.sin(rad)))
    return points


def arc_path(radius: float) -> str:
    start, end = ARC_SPAN
    a0 = math.radians(-90.0 + start)
    a1 = math.radians(-90.0 + end)
    x0, y0 = ARC_CENTER[0] + radius * math.cos(a0), ARC_CENTER[1] + radius * math.sin(a0)
    x1, y1 = ARC_CENTER[0] + radius * math.cos(a1), ARC_CENTER[1] + radius * math.sin(a1)
    return f"M{x0:.2f} {y0:.2f} A{radius:.2f} {radius:.2f} 0 0 1 {x1:.2f} {y1:.2f}"


def eye_path() -> str:
    span = EYE_RIGHT - EYE_LEFT
    half = span / 2
    c = half * EYE_CURVE
    # Top lid from left corner to right corner, mirror for the bottom lid.
    return (
        f"M{EYE_LEFT:.2f} {EYE_MID:.2f} "
        f"C{EYE_LEFT + c:.2f} {EYE_TOP:.2f} {50 - c:.2f} {EYE_TOP:.2f} 50 {EYE_TOP:.2f} "
        f"C{50 + c:.2f} {EYE_TOP:.2f} {EYE_RIGHT - c:.2f} {EYE_TOP:.2f} {EYE_RIGHT:.2f} {EYE_MID:.2f} "
        f"C{EYE_RIGHT - c:.2f} {EYE_BOTTOM:.2f} {50 + c:.2f} {EYE_BOTTOM:.2f} 50 {EYE_BOTTOM:.2f} "
        f"C{50 - c:.2f} {EYE_BOTTOM:.2f} {EYE_LEFT + c:.2f} {EYE_BOTTOM:.2f} {EYE_LEFT:.2f} {EYE_MID:.2f} Z"
    )


def mark_svg(fill: str = INK, background: str | None = None) -> str:
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">']
    if background:
        parts.append(f'<rect width="100" height="100" fill="{background}"/>')
    for radius in ARC_RADII:
        parts.append(
            f'<path d="{arc_path(radius)}" fill="none" stroke="{fill}" stroke-width="{ARC_WIDTH}" '
            'stroke-linecap="round"/>'
        )
    cx, cy, r = DOT
    parts.append(f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}" fill="{fill}"/>')
    # Eye silhouette with a circular pupil knocked out (even-odd fill stays monochrome).
    parts.append(f'<path fill-rule="evenodd" d="{eye_path()} M{PUPIL[0] + PUPIL[2]:.2f} {PUPIL[1]:.2f} A{PUPIL[2]:.2f} {PUPIL[2]:.2f} 0 1 0 {PUPIL[0] - PUPIL[2]:.2f} {PUPIL[1]:.2f} A{PUPIL[2]:.2f} {PUPIL[2]:.2f} 0 1 0 {PUPIL[0] + PUPIL[2]:.2f} {PUPIL[1]:.2f} Z" fill="{fill}"/>')
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


def app_icon_svg() -> str:
    scale = 8.3
    tx = 512 - 50 * scale
    ty = 512 - 43.0 * scale
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">\n'
        "<defs>\n"
        '<radialGradient id="paper" cx="0.18" cy="0.12" r="0.95">'
        '<stop offset="0" stop-color="#FBFCFB"/><stop offset="0.55" stop-color="#F0F3F0"/>'
        '<stop offset="1" stop-color="#E0E7E2"/></radialGradient>\n'
        "</defs>\n"
        '<rect width="1024" height="1024" fill="url(#paper)"/>\n'
        f'<g transform="translate({tx:.2f},{ty:.2f}) scale({scale})">\n'
        + "\n".join(
            [f'<path d="{arc_path(r)}" fill="none" stroke="{INK}" stroke-width="{ARC_WIDTH}" stroke-linecap="round"/>' for r in ARC_RADII]
            + [
                f'<circle cx="{DOT[0]}" cy="{DOT[1]}" r="{DOT[2]}" fill="{INK}"/>',
                f'<path fill-rule="evenodd" d="{eye_path()} M{PUPIL[0] + PUPIL[2]} {PUPIL[1]} A{PUPIL[2]} {PUPIL[2]} 0 1 0 {PUPIL[0] - PUPIL[2]} {PUPIL[1]} A{PUPIL[2]} {PUPIL[2]} 0 1 0 {PUPIL[0] + PUPIL[2]} {PUPIL[1]} Z" fill="{INK}"/>',
            ]
        )
        + "\n</g>\n</svg>\n"
    )


def cubic(p0, p1, p2, p3, steps=32):
    out = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        out.append(
            (
                u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
                u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
            )
        )
    return out


def eye_polygon() -> list[tuple[float, float]]:
    half = (EYE_RIGHT - EYE_LEFT) / 2
    c = half * EYE_CURVE
    p = []
    p += cubic((EYE_LEFT, EYE_MID), (EYE_LEFT + c, EYE_TOP), (50 - c, EYE_TOP), (50, EYE_TOP))
    p += cubic((50, EYE_TOP), (50 + c, EYE_TOP), (EYE_RIGHT - c, EYE_TOP), (EYE_RIGHT, EYE_MID))
    p += cubic((EYE_RIGHT, EYE_MID), (EYE_RIGHT - c, EYE_BOTTOM), (50 + c, EYE_BOTTOM), (50, EYE_BOTTOM))
    p += cubic((50, EYE_BOTTOM), (50 - c, EYE_BOTTOM), (EYE_LEFT + c, EYE_BOTTOM), (EYE_LEFT, EYE_MID))
    return p


def render_mark(layer: Image.Image, scale: float, ox: float, oy: float, color: tuple[int, int, int, int], hole=None):
    """Draws the mark on an RGBA layer. `hole` is an optional RGBA colour for the pupil."""
    draw = ImageDraw.Draw(layer)

    def xy(p):
        return (ox + p[0] * scale, oy + p[1] * scale)

    width = max(1, round(ARC_WIDTH * scale))
    for radius in ARC_RADII:
        pts = [xy(p) for p in arc_points(radius, 48)]
        draw.line(pts, fill=color, width=width, joint="curve")
        # Round caps via circles at both ends.
        rcap = width / 2
        for end in (pts[0], pts[-1]):
            draw.ellipse((end[0] - rcap, end[1] - rcap, end[0] + rcap, end[1] + rcap), fill=color)
    cx, cy, r = DOT
    x, y = xy((cx, cy))
    draw.ellipse((x - r * scale, y - r * scale, x + r * scale, y + r * scale), fill=color)

    draw.polygon([xy(p) for p in eye_polygon()], fill=color)
    px, py, pr = PUPIL
    x, y = xy((px, py))
    if hole is not None:
        draw.ellipse((x - pr * scale, y - pr * scale, x + pr * scale, y + pr * scale), fill=hole)
    else:
        # Transparent pupil: punch a hole in the alpha channel.
        hole_mask = Image.new("L", layer.size, 255)
        ImageDraw.Draw(hole_mask).ellipse((x - pr * scale, y - pr * scale, x + pr * scale, y + pr * scale), fill=0)
        alpha = layer.getchannel("A")
        layer.putalpha(Image.composite(alpha, Image.new("L", layer.size, 0), hole_mask))


def render_app_icon(size: int = 1024) -> Image.Image:
    ss = 4
    s = size * ss
    # Light sage paper with a soft top-left glow, rendered at supersampled size.
    base = Image.new("RGB", (s, s))
    px = base.load()
    # A small palette of interpolated tones keeps the loop quick while looking smooth.
    c0 = (251, 252, 251)
    c1 = (240, 243, 240)
    c2 = (224, 231, 226)
    for y in range(s):
        fy = y / (s - 1)
        for x in range(s):
            fx = x / (s - 1)
            d = min(1.0, math.hypot(fx - 0.18, fy - 0.12) / 1.15)
            if d < 0.55:
                t = d / 0.55
                col = tuple(round(c0[i] + (c1[i] - c0[i]) * t) for i in range(3))
            else:
                t = (d - 0.55) / 0.45
                col = tuple(round(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
            px[x, y] = col
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    scale = 8.3 * ss
    ox = (512 - 50 * 8.3) * ss
    oy = (512 - 43.0 * 8.3) * ss
    render_mark(layer, scale, ox, oy, (10, 10, 10, 255), hole=None)
    base.paste(layer, (0, 0), layer)
    return base.resize((size, size), Image.Resampling.LANCZOS)


def render_glyph_png(size: int = 512) -> Image.Image:
    ss = 4
    s = size * ss
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    # Mark spans about 80 units; leave a 10-unit margin on every side.
    scale = s / 100.0
    render_mark(layer, scale, 0, 0, (10, 10, 10, 255), hole=None)
    return layer.resize((size, size), Image.Resampling.LANCZOS)


def main() -> None:
    glyph_svg = mark_svg()
    icon_svg = app_icon_svg()
    for path in (
        ROOT / "Design" / "peek-glyph.svg",
        ROOT / "Peek" / "Assets.xcassets" / "PeekGlyph.imageset" / "peek-glyph.svg",
    ):
        path.write_text(glyph_svg, encoding="utf-8")
    (ROOT / "Design" / "AppIcon.svg").write_text(icon_svg, encoding="utf-8")

    # The app icon is the user-supplied radar/eye artwork (Design/AppIcon-artwork.png).
    # The vector icon below is only a fallback when that artwork is missing.
    artwork = ROOT / "Design" / "AppIcon-artwork.png"
    target = ROOT / "Peek" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
    if artwork.exists():
        icon = Image.open(artwork).convert("RGB")
        if icon.size != (1024, 1024):
            icon = icon.resize((1024, 1024), Image.Resampling.LANCZOS)
        icon.save(target, optimize=True)
        print("Wrote app icon from Design/AppIcon-artwork.png")
    else:
        icon = render_app_icon(1024)
        icon.save(target, optimize=True)
        print("Wrote fallback vector icon")
    glyph = render_glyph_png(512)
    glyph.save(ROOT / "Design" / "peek-glyph.png", optimize=True)
    print("Wrote glyph SVG/PNG")


if __name__ == "__main__":
    main()
