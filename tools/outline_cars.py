#!/usr/bin/env python3
"""tools/outline_cars.py: the "Car as an outline" pictures (assets/<car>/car_outline.png) from the owner's line
drawings in tools/outline/: sheet.jpg (the Model Y with 5, 6 and 7 seats side by side; the 6 is the Model Y L) and
model3.jpg (the Model 3). Each is inverted (white lines on a black body, transparent round it) and fitted into its photo's frame at twice its size: the
drawing's ink from nose to tail and mirror to mirror onto the photo's, so every position measured on the photo (seat
masks, lights, tyres, rows) still fits (the seats land within ~1 %).
Needs numpy, scipy and Pillow. Run from the repo: python3 tools/outline_cars.py"""
import numpy as np
from PIL import Image
from scipy import ndimage

WHITE = 160   # the lines' grey (the owner's pick: quieter than white, no glare at night)


def cars(path, n):
    """The n largest drawings on the page, left to right, inverted (ink bright), each cropped to its ink."""
    a = 255 - np.asarray(Image.open(path).convert('L')).astype(float)
    lab, k = ndimage.label(ndimage.binary_dilation(a > 60, iterations=3))
    sz = ndimage.sum(np.ones_like(lab), lab, range(1, k + 1))
    out = []
    for b in [i + 1 for i in np.argsort(sz)[::-1][:n]]:
        m = lab == b
        ys, xs = np.where(m & (a > 60))
        box = slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1)
        out.append((xs.min(), a[box] * m[box]))
    return [c for _, c in sorted(out, key=lambda t: t[0])]


sheet = cars('tools/outline/sheet.jpg', 3)
for d, ink in (('car5', sheet[0]), ('carL', sheet[1]), ('car', sheet[2]), ('car3', cars('tools/outline/model3.jpg', 1)[0])):
    photo = Image.open(f'assets/{d}/car.png')
    W, H = photo.size[0] * 2, photo.size[1] * 2
    x0, y0, x1, y1 = (v * 2 for v in photo.getchannel('A').point(lambda v: 255 if v > 20 else 0).getbbox())
    line = Image.fromarray(np.clip(ink, 0, 255).astype(np.uint8)).resize((x1 - x0, y1 - y0), Image.LANCZOS)
    al = np.zeros((H, W))
    al[y0:y1, x0:x1] = np.asarray(line, float)
    al = np.clip((al - 25) * 1.5, 0, 255)   # the paper's grain gone, the strokes full
    # The body inside the drawing's outer line, solid black (the dash's background): it hides the beams and glows
    # drawn under the car, as the photo's body does, or they would light up the cabin through the lines.
    body = ndimage.binary_fill_holes(ndimage.binary_closing(al > 40, iterations=4))
    body = ndimage.gaussian_filter(body.astype(float), 0.7) * 255   # an anti-aliased edge (under the line anyway)
    rgba = np.zeros((H, W, 4), np.uint8)
    rgba[..., :3] = (al / 255 * WHITE).astype(np.uint8)[..., None]     # white over black: the line's own edge
    rgba[..., 3] = np.maximum(al, body).astype(np.uint8)
    Image.fromarray(rgba).save(f'assets/{d}/car_outline.png')
    print(f'assets/{d}/car_outline.png', (W, H))
