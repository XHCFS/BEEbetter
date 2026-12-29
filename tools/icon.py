#!/usr/bin/env python3
"""Draws the launcher icons: three honeycomb cells, one still filling. Run from the repo root."""
import math, pathlib
from PIL import Image, ImageChops, ImageDraw, ImageFilter

HONEY = (245, 165, 36, 255)
RES = pathlib.Path('android/app/src/main/res')
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def cells(size, scale):
    """White cells on a transparent square, centred, cell radius = scale * size."""
    k = 4
    s = size * k
    r = scale * s
    w = math.sqrt(3) * r
    gap = 0.16 * r
    dx, dy = (w + gap) / 2, (1.5 * r + gap * math.sqrt(3) / 2) / 2
    alpha_all = Image.new('L', (s, s))
    for (cx, cy), alpha in [((0, -dy), 255), ((-dx, dy), 255), ((dx, dy), 120)]:
        mask = Image.new('L', (s, s))
        pts = [(s / 2 + cx + 0.9 * r * math.sin(a), s / 2 + cy - 0.9 * r * math.cos(a)) for a in [i * math.pi / 3 for i in range(6)]]
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        # blur then threshold rounds the corners, then a light blur antialiases the edge
        mask = mask.filter(ImageFilter.GaussianBlur(0.12 * r)).point(lambda v: 255 if v > 90 else 0)
        mask = mask.filter(ImageFilter.GaussianBlur(k * 0.6)).point(lambda v: v * alpha // 255)
        alpha_all = ImageChops.lighter(alpha_all, mask)
    out = Image.new('RGBA', (s, s), (255, 255, 255, 0))
    out.putalpha(alpha_all)
    return out.resize((size, size), Image.LANCZOS)


def tile(size, scale, rounded):
    img = Image.new('RGBA', (size, size))
    m = Image.new('L', (size * 4, size * 4))
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=size * 4 * (0.22 if rounded else 0), fill=255)
    img.paste(Image.new('RGBA', (size, size), HONEY), mask=m.resize((size, size), Image.LANCZOS))
    return Image.alpha_composite(img, cells(size, scale))


for name, d in DENSITIES.items():
    (RES / f'mipmap-{name}').mkdir(exist_ok=True)
    tile(round(48 * d), 0.15, True).save(RES / f'mipmap-{name}/ic_launcher.png')
    cells(round(108 * d), 0.1).save(RES / f'mipmap-{name}/ic_launcher_foreground.png')
pathlib.Path('store').mkdir(exist_ok=True)
tile(512, 0.15, False).save('store/icon-512.png')
