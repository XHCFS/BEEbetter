#!/usr/bin/env python3
"""Draws the launcher icons and store graphics from the bee riding a pencil. Run from the repo root."""
import pathlib
from PIL import Image, ImageDraw, ImageFont

# the same honey tools/bee.py fills a doodle with, so the bee is one colour and a black line
HONEY = (255, 186, 61)
INK = (28, 28, 30)
RES = pathlib.Path('android/app/src/main/res')
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
# only the lines, white on black, thicker than drawn because an icon is shown small
LINE = Image.open('design/bee-line.png')


def tilted(degrees):
    """The lines turned clockwise, cut to where they start and end."""
    turned = LINE.rotate(-degrees, Image.BICUBIC, expand=True)
    return turned.crop(turned.point(lambda v: 255 if v > 60 else 0).getbbox())


def face(size, seen=900):
    """A square of the lines around the head, seen = how much of the drawing it shows."""
    x, y = 648 - seen // 2, 400 - seen // 2
    return tilted(12).crop((x, y, x + seen, y + seen)).resize((size, size), Image.LANCZOS)


def tile(size, rounded):
    img = Image.new('RGB', (size, size), HONEY)
    img.paste(INK, mask=face(size))
    if rounded:
        m = Image.new('L', (size * 4, size * 4))
        ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=size * 0.88, fill=255)
        img.putalpha(m.resize((size, size), Image.LANCZOS))
    return img


def feature():
    k = 3
    img = Image.new('RGB', (1024 * k, 500 * k), HONEY)
    bee = tilted(20)
    img.paste(INK, (568 * k, 28 * k), bee.resize((round(bee.width * 444 * k / bee.height), 444 * k), Image.LANCZOS))
    d = ImageDraw.Draw(img)
    for x, y, text, weight, size in [(64, 234, 'BEEbetter', 700, 96), (67, 294, 'A private journal that', 500, 35), (67, 339, 'stays on your phone.', 500, 35)]:
        d.text((x * k, y * k), text, INK, ImageFont.truetype(f'assets/fonts/Inter-{weight}.ttf', size * k), anchor='ls')
    return img.resize((1024, 500), Image.LANCZOS)


for name, d in DENSITIES.items():
    tile(round(48 * d), True).save(RES / f'mipmap-{name}/ic_launcher.png')
    # a launcher shows the middle 72 of these 108 and may slide the rest into view
    lines = Image.new('RGB', (round(108 * d),) * 2, INK)
    lines.putalpha(face(round(108 * d), 1350))
    lines.save(RES / f'mipmap-{name}/ic_launcher_foreground.png')
tile(512, False).save('store/icon-512.png')
feature().save('store/feature.png')
