"""Bake a repeating 1.32 m pine bed for Magnolia Pines with Pillow and NumPy.

RGB is sRGB reflectance with contact occlusion. Alpha stores linear height
for a small bump contribution. All strokes and filter taps wrap at the edges.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUTPUT = Path(__file__).resolve().parents[1] / "game/assets/landscape/pine-straw.png"
SIZE = 512
SAMPLES = 3
SPAN = SIZE * SAMPLES


def filtered(tile, radius=0):
    """Keep the footprint of the blur or downsampling kernel periodic."""
    border = 6 * SAMPLES
    pad = [(border, border), (border, border)] + [(0, 0)] * (tile.ndim - 2)
    source = Image.fromarray(np.pad(tile, pad, mode="wrap"))
    if radius:
        out = source.filter(ImageFilter.GaussianBlur(radius * SAMPLES))
    else:
        border //= SAMPLES
        n = SIZE + 2 * border
        out = source.resize((n, n), Image.Resampling.LANCZOS)
    return np.asarray(out)[border:-border, border:-border]


def polygon(draw, outline, paint):
    # A stroke may straddle a corner. Draw all adjacent copies it intersects.
    points = [(round(x * SAMPLES), round(y * SAMPLES)) for x, y in outline]
    xs, ys = zip(*points)
    x_wrap = SPAN if min(xs) < 0 else -SPAN if max(xs) >= SPAN else 0
    y_wrap = SPAN if min(ys) < 0 else -SPAN if max(ys) >= SPAN else 0
    draw.polygon(points, paint)
    for dx, dy in [(x_wrap, 0), (0, y_wrap), (x_wrap, y_wrap)]:
        if dx or dy:
            draw.polygon([(x + dx, y + dy) for x, y in points], paint)


def fascicle(draw, rng, x, y, heading, layer):
    # Some needles stay attached in pairs/triples. Older, broken pieces
    # accumulate below the long, more recently fallen rusty needles.
    length = rng.uniform(34, 94) * min(1, 0.56 + layer)
    count = rng.choice([1, 1, 1, 2, 2, 3])
    bend = rng.uniform(-0.13, 0.13)
    red, green, blue = rng.choice([
        (158, 92, 55), (184, 111, 62), (158, 104, 69), (171, 100, 60),
        (186, 129, 75), (186, 114, 59), (150, 99, 64), (162, 119, 81),
    ])
    value = 0.64 + layer * 0.38 + rng.uniform(-0.13, 0.13)
    for n in range(count):
        angle = heading + n * rng.uniform(0.04, 0.26)
        dx, dy = cos(angle), sin(angle)
        reach = length * rng.uniform(0.84, 1.1)
        bow = reach * (bend + rng.uniform(-0.045, 0.045))
        radius = rng.uniform(0.35, 0.76)
        color = value + rng.uniform(-0.075, 0.075)
        height = 54 + layer * 155 + rng.uniform(-14, 12)
        # A curved, tapering ribbon. Subtle darker sheath and a fine ridge
        # along its length give even a subpixel needle a rounded section.
        spine, left, right = [], [], []
        for i in range(13):
            t = i / 12
            s = reach * t
            u = bow * sin(pi * t)
            width = radius * (1.0 - 0.92 * t**4)
            spine.append((x + s*dx - u*dy, y + s*dy + u*dx))
            left.append((spine[-1][0] - width*dy, spine[-1][1] + width*dx))
            right.append((spine[-1][0] + width*dy, spine[-1][1] - width*dx))
        for a, b, gain, lift in ((left, right, 0.91, -9), (left, spine, 1.08, 7)):
            rgba = tuple(round(c * color * gain) for c in (red, green, blue)) + (round(height + lift),)
            polygon(draw, a + b[::-1], rgba)
        polygon(draw, left[:2] + right[1::-1], (92, 60, 40, round(height)))


def chip(draw, rng, x, y, layer):
    """Faceted dark bark scales and tiny pieces of last season's leaves."""
    angle = rng.uniform(0, tau)
    dx, dy = cos(angle), sin(angle)
    length = rng.uniform(3, 13)
    width = length * rng.uniform(0.16, 0.56)
    brightness = rng.uniform(0.7, 1.17)
    tint = rng.choice([(97, 65, 44), (116, 79, 49), (86, 55, 39), (139, 89, 49)])
    height = round(68 + layer * 150)
    for side in (1, -1):
        points = []
        for t, w in [(-1, 0), (-0.6, 0.8), (0, 1), (0.73, 0.7), (1, 0)]:
            s = length * t
            u = side * w * width * rng.uniform(0.65, 1.2)
            points.append((x + s*dx - u*dy, y + s*dy + u*dx))
        rgb = tuple(round(c * (brightness + 0.13 * side)) for c in tint)
        polygon(draw, points, rgb + (height + 9 * side,))


def bake():
    rng = random.Random(40873)
    grain = np.random.default_rng(388).normal(0, 7, (SPAN, SPAN, 1))
    bed = np.clip([73, 46, 31, 32] + grain, 6, 255).astype(np.uint8)
    for i in range(10):
        layer = i / 9.0
        strokes = Image.new("RGBA", (SPAN, SPAN))
        draw = ImageDraw.Draw(strokes)
        for _ in range(230 - 20 * i):
            chip(draw, rng, rng.random()*SIZE, rng.random()*SIZE, layer)
        for _ in range(640 - 43 * i):
            x, y = rng.random()*SIZE, rng.random()*SIZE
            bearing = rng.uniform(0, tau)
            # A few drifts lie parallel to the local rake direction.
            if rng.random() < 0.35:
                bearing = 0.83*sin(tau*y/SIZE) + 0.74*cos(tau*x/SIZE)
                bearing += rng.gauss(0, 0.34) + rng.randrange(2)*pi
            fascicle(draw, rng, x, y, bearing, layer)
        paint = np.asarray(strokes)
        covered = paint[:, :, 3] > 0
        occlusion = filtered(covered.astype(np.uint8)*255, 0.88)
        bed[:, :, :3] = bed[:, :, :3] * (1 - occlusion[:, :, None] * (0.32 / 255))
        bed[covered] = paint[covered]

    # Resample the material channels separately to avoid treating height as opacity.
    # Round into 6-bit colour and 5-bit height bins for the mobile download.
    # Mid-bin heights keep the darkest recesses clear of alpha-border fixes.
    rgb = filtered(bed[:, :, :3]) // 4 * 4 + 2
    height = filtered(bed[:, :, 3]) // 8 * 8 + 4
    tile = np.dstack([rgb, height])
    Image.fromarray(tile).save(OUTPUT, optimize=True)


if __name__ == "__main__":
    bake()
