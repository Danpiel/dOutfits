"""Draws the addon icon (Media/icon.tga, 64x64) and the project logo (.github/logo.png, 400x400).

An icon in the manner of the game's own item icons: a full square, painted light from the upper
left, a dark outline round the subject. A blue tunic with gold trim hangs on a gold hook in front
of a second, crimson garment (a set and the next one), over a faint arcane ring (they change by
themselves). Run from the repository root with Pillow and numpy installed:
    python3 tools/make_icons.py [root] [preview.png]
"""

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
N = 1024  # drawing size; scaled down at the end
RNG = np.random.default_rng(1867121)

Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / (N - 1)


def P(points, dx=0.0, dy=0.0, scale=1.0, angle=0.0, cx=0.5, cy=0.55):
    """Normalised points to pixels, turned and scaled about (cx, cy), then moved."""
    a = math.radians(angle)
    out = []
    for x, y in points:
        x, y = (x - cx) * scale, (y - cy) * scale
        x, y = x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)
        out.append(((x + cx + dx) * N, (y + cy + dy) * N))
    return out


def mask_polygon(points):
    img = Image.new("L", (N, N), 0)
    ImageDraw.Draw(img).polygon(points, fill=255)
    return np.asarray(img, dtype=np.float32) / 255


def mask_lines(lines, width):
    img = Image.new("L", (N, N), 0)
    draw = ImageDraw.Draw(img)
    for line in lines:
        draw.line(line, fill=255, width=int(width * N), joint="curve")
        r = width * N / 2
        for x, y in (line[0], line[-1]):
            draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return np.asarray(img, dtype=np.float32) / 255


def grow(mask, pixels):
    img = Image.fromarray((mask * 255).astype(np.uint8))
    size = int(pixels) * 2 + 1
    return np.asarray(img.filter(ImageFilter.MaxFilter(size)), dtype=np.float32) / 255


def blur(field, radius):
    img = Image.fromarray(np.clip(field * 255, 0, 255).astype(np.uint8))
    return np.asarray(img.filter(ImageFilter.GaussianBlur(radius)), dtype=np.float32) / 255


def noise(scale, amount):
    """Smooth noise in [-amount, amount]: random cells blown up."""
    cells = max(2, int(N / scale))
    small = RNG.random((cells, cells)).astype(np.float32)
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)
    return (np.asarray(img, dtype=np.float32) / 255 - 0.5) * 2 * amount


def over(base, color, alpha):
    """Paints color (an RGB triple or an N x N x 3 field) over base where alpha says."""
    color = np.asarray(color, dtype=np.float32)
    a = np.clip(alpha, 0, 1)[..., None]
    return base * (1 - a) + color * a


def mix(dark, light, t):
    dark, light = np.asarray(dark, np.float32), np.asarray(light, np.float32)
    t = np.clip(t, 0, 1)[..., None]
    return dark * (1 - t) + light * t


FRONT = -0.03  # the tunic stands a little left of the middle

# Light comes from the upper left: 1 there, 0 at the lower right.
LIGHT = np.clip(1.15 - (X * 0.55 + Y * 0.75), 0, 1)

TUNIC = [
    (0.415, 0.235), (0.315, 0.262), (0.205, 0.330), (0.135, 0.455), (0.215, 0.515),
    (0.300, 0.430), (0.305, 0.600), (0.255, 0.865), (0.375, 0.885), (0.500, 0.855),
    (0.625, 0.885), (0.745, 0.865), (0.695, 0.600), (0.700, 0.430), (0.785, 0.515),
    (0.865, 0.455), (0.795, 0.330), (0.685, 0.262), (0.585, 0.235), (0.500, 0.350),
]


def background():
    r = np.sqrt((X - 0.5) ** 2 + (Y - 0.45) ** 2)
    t = np.clip(1 - r / 0.75, 0, 1)
    img = mix((9, 7, 8), (78, 50, 34), t ** 1.6)
    img += noise(140, 10)[..., None] + noise(14, 4)[..., None]
    # Brushed streaks, as painted backgrounds have.
    streaks = blur(np.clip(RNG.random((N, N)).astype(np.float32), 0, 1), 6)
    img += ((streaks - 0.5) * 28)[..., None]
    return img


def ring(img):
    """A faint arcane ring of gold behind the garments, glowing."""
    layer = Image.new("L", (N, N), 0)
    draw = ImageDraw.Draw(layer)
    c, r = (0.5 * N, 0.53 * N), 0.395 * N
    w = int(0.018 * N)
    for start, end in ((200, 330), (20, 150)):
        draw.arc([c[0] - r, c[1] - r, c[0] + r, c[1] + r], start=start, end=end, fill=255, width=w)
        # Arrowheads at the ends: the ring turns.
        a = math.radians(end)
        tip = (c[0] + r * math.cos(a), c[1] + r * math.sin(a))
        tangent = (-math.sin(a), math.cos(a))
        normal = (math.cos(a), math.sin(a))
        s = 0.055 * N
        draw.polygon([
            (tip[0] + tangent[0] * s, tip[1] + tangent[1] * s),
            (tip[0] + normal[0] * s * 0.7, tip[1] + normal[1] * s * 0.7),
            (tip[0] - normal[0] * s * 0.7, tip[1] - normal[1] * s * 0.7),
        ], fill=255)
    line = np.asarray(layer, dtype=np.float32) / 255
    glow = blur(line, 22) * 1.6 + blur(line, 6)
    img = img + (np.array([255, 190, 80], np.float32) * np.clip(glow, 0, 1)[..., None]) * 0.55
    img = over(img, mix((150, 100, 40), (255, 232, 150), LIGHT + 0.2), line * 0.85)
    return img


def cloth(img, points, dark, mid, light, folds, shade=1.0):
    mask = mask_polygon(points)
    edge = grow(mask, 0.016 * N)
    img = over(img, (6, 5, 8), blur(edge, 3) * 0.95)
    # Folds run down the cloth; a weave of fine noise; light from the upper left.
    fold = 0.5 + 0.5 * np.sin(X * math.pi * folds + noise(160, 0.5) + Y * 1.5)
    t = LIGHT * 1.05 + fold * 0.38 - 0.3 + noise(60, 0.04)
    t = blur(np.clip(t, 0, 1), 6) * shade + noise(6, 0.025)
    # A rim of light along the lit edge.
    lit_edge = np.clip(mask - blur(mask, 10), 0, 1) * LIGHT
    t = t + lit_edge * 0.9
    base = np.where(t[..., None] < 0.5, mix(dark, mid, t * 2), mix(mid, light, (t - 0.5) * 2))
    # The cloth darkens toward its own edges.
    inner = blur(mask, 18)
    base = base * (0.55 + 0.45 * inner)[..., None]
    return over(img, base, mask), mask


def gold(img, mask, width_px=None):
    """Trim of gold: a dark rim, a metal ramp, a hot highlight on the upper left of each band."""
    rim = grow(mask, 0.008 * N)
    img = over(img, (40, 22, 6), rim * 0.95)
    shine = blur(mask, 4)
    t = LIGHT * 0.75 + (shine - 0.5) * 0.6 + noise(20, 0.08)
    color = np.where(t[..., None] < 0.5,
                     mix((95, 58, 14), (205, 150, 52), t * 2),
                     mix((205, 150, 52), (255, 236, 160), (t - 0.5) * 2))
    return over(img, color, mask)


def draw():
    img = background()
    img = ring(img)

    # The garment behind: crimson, turned, in shadow.
    back = P(TUNIC, dx=0.1, dy=-0.055, scale=0.86, angle=15)
    img, _ = cloth(img, back, (34, 7, 12), (125, 24, 34), (215, 75, 70), 6, shade=0.88)
    moved = dict(dx=0.1, dy=-0.055, scale=0.86, angle=15)
    back_trim = mask_lines([P([(0.415, 0.235), (0.5, 0.35), (0.585, 0.235)], **moved),
                            P([(0.865, 0.455), (0.785, 0.515)], **moved),
                            P([(0.255, 0.865), (0.375, 0.885), (0.5, 0.855), (0.625, 0.885), (0.745, 0.865)], **moved)],
                           0.022)
    img = gold(img, back_trim * 0.8)

    # The hook it hangs on.
    hook = Image.new("L", (N, N), 0)
    hd = ImageDraw.Draw(hook)
    w = int(0.03 * N)
    f = FRONT * N
    cx, cy, r = 0.465 * N + f, 0.13 * N, 0.05 * N
    hd.arc([cx - r, cy - r, cx + r, cy + r], start=160, end=360, fill=255, width=w)
    hd.line([(0.515 * N + f, cy), (0.5 * N + f, 0.25 * N)], fill=255, width=w)
    hd.line([(0.36 * N + f, 0.285 * N), (0.5 * N + f, 0.235 * N), (0.64 * N + f, 0.285 * N)], fill=255, width=int(0.026 * N), joint="curve")
    img = gold(img, np.asarray(hook, dtype=np.float32) / 255)

    # The tunic: royal blue.
    img, tunic = cloth(img, P(TUNIC, dx=FRONT), (8, 20, 58), (28, 78, 170), (110, 180, 245), 6)

    trims = [
        [(0.415, 0.235), (0.5, 0.35), (0.585, 0.235)],  # collar
        [(0.415, 0.235), (0.585, 0.235)],
        [(0.135, 0.455), (0.215, 0.515)],  # cuffs
        [(0.865, 0.455), (0.785, 0.515)],
        [(0.255, 0.865), (0.375, 0.885), (0.5, 0.855), (0.625, 0.885), (0.745, 0.865)],  # hem
        [(0.5, 0.35), (0.5, 0.575)],  # the band down the front
        [(0.5, 0.64), (0.5, 0.855)],
    ]
    img = gold(img, mask_lines([P(t, dx=FRONT) for t in trims], 0.034) * tunic)

    # A leather belt with a gold buckle.
    belt = mask_polygon(P([(0.300, 0.575), (0.700, 0.575), (0.703, 0.640), (0.297, 0.640)], dx=FRONT)) * tunic
    img = over(img, (20, 10, 4), grow(belt, 0.006 * N) * tunic)
    leather = mix((40, 22, 10), (125, 78, 40), LIGHT * 0.9 + noise(12, 0.08))
    img = over(img, leather, belt)
    buckle = mask_polygon(P([(0.455, 0.565), (0.545, 0.565), (0.545, 0.650), (0.455, 0.650)], dx=FRONT))
    hole = mask_polygon(P([(0.478, 0.588), (0.522, 0.588), (0.522, 0.627), (0.478, 0.627)], dx=FRONT))
    img = gold(img, np.clip(buckle - hole, 0, 1))
    img = over(img, leather * 0.6, hole)

    # A gem at the collar's point, catching the light.
    gem = Image.new("L", (N, N), 0)
    gx, gy, gr = (0.5 + FRONT) * N, 0.35 * N, 0.032 * N
    ImageDraw.Draw(gem).ellipse([gx - gr, gy - gr, gx + gr, gy + gr], fill=255)
    gem = np.asarray(gem, dtype=np.float32) / 255
    img = over(img, (30, 6, 6), grow(gem, 0.007 * N))
    img = over(img, mix((120, 10, 20), (255, 110, 110), np.clip(1.4 - ((X - 0.49 - FRONT) ** 2 + (Y - 0.34) ** 2) * 900, 0, 1)), gem)

    # Vignette and a darker rim, like the game's icons.
    r = np.sqrt((X - 0.5) ** 2 + (Y - 0.5) ** 2)
    img = img * np.clip(1.08 - r ** 2 * 1.05, 0.35, 1)[..., None]
    rim = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y))
    img = img * np.clip(0.55 + rim * 9, 0.55, 1)[..., None]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def main():
    art = draw()
    icon = art.resize((64, 64), Image.LANCZOS).filter(ImageFilter.UnsharpMask(radius=1, percent=60, threshold=1))
    icon.convert("RGBA").save(os.path.join(ROOT, "Media", "icon.tga"))
    logo = art.resize((400, 400), Image.LANCZOS)
    logo.save(os.path.join(ROOT, ".github", "logo.png"), optimize=True)
    if PREVIEW:
        # The sizes the game shows it at: the side tab, the list, the flat tab.
        sheet = Image.new("RGB", (400 + 16 + 128 + 16 + 64 + 16 + 32 + 16 + 16, 400), (30, 30, 30))
        sheet.paste(logo, (0, 0))
        x = 416
        for size in (128, 64, 32, 16):
            sheet.paste(icon.resize((size, size), Image.LANCZOS) if size < 64 else icon.resize((size, size), Image.NEAREST), (x, 0))
            x += size + 16
        sheet.save(PREVIEW)


if __name__ == "__main__":
    main()
