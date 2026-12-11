"""Draws the addon icon (Media/icon.tga, 64x64) and the project logo (.github/logo.png, 400x400).

A white shirt on a hanger over a dark blue tile, with a blue badge of two turning arrows: a set
that changes by itself. Run from the repository root with Pillow installed:
    python3 tools/make_icons.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 2048  # drawing size; scaled down at the end for smooth edges

ACCENT = (51, 187, 255, 255)
WHITE = (245, 247, 250, 255)
DARK = (14, 22, 36, 255)


def p(x, y):
    return (x * S, y * S)


def tile(draw):
    # A rounded tile with a vertical gradient, drawn as stripes clipped by a mask.
    grad = Image.new("RGBA", (S, S))
    gd = ImageDraw.Draw(grad)
    top, bottom = (36, 58, 92), (12, 18, 32)
    for y in range(S):
        t = y / (S - 1)
        color = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        gd.line([(0, y), (S, y)], fill=color)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.2), fill=255)
    return grad, mask


def shirt(draw):
    points = [
        (0.40, 0.25), (0.27, 0.30), (0.12, 0.47), (0.23, 0.56), (0.31, 0.47),
        (0.31, 0.84), (0.69, 0.84), (0.69, 0.47), (0.77, 0.56), (0.88, 0.47),
        (0.73, 0.30), (0.60, 0.25), (0.50, 0.36),
    ]
    draw.polygon([p(x, y) for x, y in points], fill=WHITE)
    # The hanger's hook above the collar.
    # A stem rising from the collar, curving over the top to the left.
    w = int(S * 0.032)
    r = 0.05
    cx, cy = 0.5 - r, 0.145
    draw.arc([p(cx - r, cy - r), p(cx + r, cy + r)], start=150, end=360, fill=WHITE, width=w)
    draw.line([p(0.5, cy), p(0.5, 0.26)], fill=WHITE, width=w)
    end = math.radians(150)
    ex, ey = cx + (r - 0.008) * math.cos(end), cy + (r - 0.008) * math.sin(end)
    dot = 0.017
    draw.ellipse([p(ex - dot, ey - dot), p(ex + dot, ey + dot)], fill=WHITE)


def arrow_arc(draw, cx, cy, r, start, end, width, color):
    box = [p(cx - r, cy - r), p(cx + r, cy + r)]
    draw.arc(box, start=start, end=end, fill=color, width=width)
    # Arrowhead at the end angle, pointing along the arc (clockwise in screen space).
    a = math.radians(end)
    tip_x, tip_y = cx + r * math.cos(a), cy + r * math.sin(a)
    tangent = (-math.sin(a), math.cos(a))
    normal = (math.cos(a), math.sin(a))
    size = 0.075
    head = [
        (tip_x + tangent[0] * size, tip_y + tangent[1] * size),
        (tip_x + normal[0] * size * 0.75, tip_y + normal[1] * size * 0.75),
        (tip_x - normal[0] * size * 0.75, tip_y - normal[1] * size * 0.75),
    ]
    draw.polygon([p(x, y) for x, y in head], fill=color)


def badge(draw):
    cx, cy, r = 0.745, 0.745, 0.205
    draw.ellipse([p(cx - r - 0.03, cy - r - 0.03), p(cx + r + 0.03, cy + r + 0.03)], fill=DARK)
    draw.ellipse([p(cx - r, cy - r), p(cx + r, cy + r)], fill=ACCENT)
    w = int(S * 0.036)
    ar = 0.115
    arrow_arc(draw, cx, cy, ar, 200, 320, w, WHITE)
    arrow_arc(draw, cx, cy, ar, 20, 140, w, WHITE)


def render():
    grad, mask = tile(None)
    image = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    image.paste(grad, (0, 0), mask)
    draw = ImageDraw.Draw(image)
    shirt(draw)
    badge(draw)
    return image


def main():
    image = render()
    os.makedirs(os.path.join(ROOT, "Media"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, ".github"), exist_ok=True)
    image.resize((400, 400), Image.LANCZOS).save(os.path.join(ROOT, ".github", "logo.png"), optimize=True)
    icon = image.resize((64, 64), Image.LANCZOS)
    icon.save(os.path.join(ROOT, "Media", "icon.tga"), rle=False)


if __name__ == "__main__":
    main()
