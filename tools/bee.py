# colours line doodles with one honey fill nudged left: python3 tools/bee.py drawing.png outdir [name:x0,y0,x1,y1:thicker ...]
# doodles that touch need their boxes named: each stroke goes to the box its middle is in, and thicker adds that many pixels all round a line that is shown small
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGBA')
a = np.array(im)[:, :, 3].copy()
named = [b.split(':') for b in sys.argv[3:]]

def disk(r):
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r

def small(mask, most):
    parts, n = nd.label(mask)
    return np.isin(parts, 1 + np.flatnonzero(nd.sum(mask, parts, range(1, n + 1)) < most))

# which doodle every pixel belongs to
owner = np.zeros(a.shape, int)
if named:
    # specks are slips of the pen
    a[small(a > 40, 60)] = 0
    strokes, n = nd.label(a > 40)
    near = nd.distance_transform_edt(strokes == 0, return_distances=False, return_indices=True)
    middles = nd.center_of_mass(strokes > 0, strokes, range(1, n + 1))
    of = np.zeros(n + 1, int)
    for i, (_, box, _) in enumerate(named):
        x0, y0, x1, y1 = map(int, box.split(','))
        of[1:][[x0 <= x < x1 and y0 <= y < y1 for y, x in middles]] = i + 1
    owner = of[strokes[tuple(near)]]
    # small holes are the scribble in an eye and stay open
    open_ = ~small(a <= 40, 700)
    for i, (_, _, thicker) in enumerate(named):
        if int(thicker):
            thick = nd.grey_dilation(np.where(owner == i + 1, a, 0), footprint=disk(int(thicker)))
            a = np.where((owner == i + 1) & open_, thick, a)
ink = a > 40

# group strokes that belong to one doodle
groups, n = nd.label(nd.binary_dilation(ink, disk(18)))
if named:
    groups, n = owner, len(named)
sizes = nd.sum(ink, groups, range(1, n + 1))
keep = [i + 1 for i in np.argsort(sizes)[::-1][:4]]
# a lighter honey than the app accent so the lines stay the boldest thing
honey = np.array([0xFF, 0xBA, 0x3D])
boxes = nd.find_objects(np.where(ink, groups, 0) if named else groups)
# open parts no rule can tell from the gaps between legs, marked by hand:
# a doodle's centre in the drawing, then points inside it and the gap size that closes them
marked = {(859, 482): [(432, 572, 30)]}
# and places inside a doodle that are a real hole, by its name
pierced = {'lock': [(1066, 826)]}
for k in keep:
    sl = boxes[k - 1]
    pad = 40
    y0, y1 = max(sl[0].start - pad, 0), min(sl[0].stop + pad, a.shape[0])
    x0, x1 = max(sl[1].start - pad, 0), min(sl[1].stop + pad, a.shape[1])
    mine = (groups[y0:y1, x0:x1] == k) & ink[y0:y1, x0:x1]
    alpha = np.where(groups[y0:y1, x0:x1] == k, a[y0:y1, x0:x1], 0)
    # close small gaps in the line, then fill the enclosed shape
    # close gaps of growing size so open outlines, like a peeking head, still fill
    def closed(r):
        return nd.binary_fill_holes(nd.binary_closing(np.pad(mine, r), disk(r)))[r:-r, r:-r]
    shape = closed(9)
    # a wider closing fills open outlines like a peeking head, but it also webs
    # between antennae, so keep a new region only when real line surrounds most of it
    extra, count = nd.label(closed(18) & ~shape & ~mine)
    for j in range(1, count + 1):
        region = extra == j
        ring = nd.binary_dilation(region, disk(3)) & ~region
        if region.sum() < 1000 or (ring & mine).sum() / ring.sum() >= .78:
            shape |= region
    for x, y, r in marked.get(((x0 + x1) // 2, (y0 + y1) // 2), []):
        extra, _ = nd.label(closed(r) & ~shape & ~mine)
        if extra[y, x]:
            shape |= extra == extra[y, x]
    gaps, _ = nd.label(~mine)
    for x, y in pierced.get(named[k - 1][0], []) if named else []:
        shape &= gaps != gaps[y - y0, x - x0]
    # one colour, nudged left so it slips past the lines like a quick marker
    # spills past the lines all round, a little more to the left
    fill = np.roll(nd.binary_dilation(shape, disk(12)), -8, axis=1)
    # a tiny gap between two limbs looks like a missed spot
    fill |= small(~(fill | mine), 1500)
    # on dark backgrounds the lines need a thin honey edge or they vanish
    edge = nd.binary_dilation(mine, disk(5))
    h, w = mine.shape
    line = alpha.astype(np.float32) / 255
    dark = fill | edge
    for name, m in (('light', fill), ('dark', dark | small(~dark, 1500))):
        rgba = np.zeros((h, w, 4), np.uint8)
        rgba[m, :3] = honey
        rgba[m, 3] = 255
        rgba[:, :, :3] = (rgba[:, :, :3] * (1 - line[..., None]) + np.array([0x1C, 0x1C, 0x1E]) * line[..., None]).astype(np.uint8)
        rgba[:, :, 3] = np.maximum(rgba[:, :, 3], alpha)
        img = Image.fromarray(rgba)
        img = img.resize((round(w * 480 / max(w, h)), round(h * 480 / max(w, h))), Image.LANCZOS)
        cy, cx = (y0 + y1) // 2, (x0 + x1) // 2
        img.save(f'{out}/{named[k - 1][0] if named else f"bee-{cx}-{cy}"}-{name}.png', optimize=True)
