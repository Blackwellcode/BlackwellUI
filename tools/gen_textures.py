"""Generate all of BlackwellUI's own textures from formulas.

Usage: python -I gen_textures.py <addon_dir> [--check]

Nothing here is drawn from or based on an image file: every pixel comes from the
functions below. --check writes nothing and fails when a file under media/pins or
media/textures differs from its formula or is not generated here.
Format: uncompressed true-colour TGA (type 2), 32 bit BGRA, image descriptor 0x28
(top-left origin, 8 alpha bits), power-of-two sizes (the 1.12 renderer needs them).
Without --check it also prints the dot positions for B:DotRing (unit circle,
clockwise from the top), so the addon needs no trigonometry at runtime.
"""
import math
import os
import struct
import sys

SAMPLES = 4  # 4x4 = 16 samples per pixel


def render(width, height, shade):
    """shade(x, y) -> (grey 0..1, alpha 0..1), averaged over the samples of a pixel."""
    pixels = bytearray()
    total = SAMPLES * SAMPLES
    for y in range(height):
        for x in range(width):
            grey = alpha = 0.0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    g, a = shade(x + (sx + 0.5) / SAMPLES, y + (sy + 0.5) / SAMPLES)
                    grey += g * a
                    alpha += a
            value = round(255 * grey / alpha) if alpha else 255
            pixels += bytes((value, value, value, round(255 * alpha / total)))
    return bytes(pixels)


def box(x, y, left, top, right, bottom, r=0.0):
    dx = max(left + r - x, 0, x - (right - r))
    dy = max(top + r - y, 0, y - (bottom - r))
    return left <= x <= right and top <= y <= bottom and dx * dx + dy * dy <= r * r + 1e-9


def oval(x, y, cx, cy, rx, ry):
    return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1


def disc(x, y):
    """White disc: quarters are panel corners, halves are bar caps."""
    return 1.0, 1.0 if oval(x, y, 32, 32, 32, 32) else 0.0


def satin(x, y):
    """Bar fill: soft light band in the upper third, darker towards the bottom."""
    t = y / 64
    return 0.70 + 0.28 * math.exp(-((t - 0.28) / 0.26) ** 2) - 0.10 * t, 1.0


def grid(x, y):
    """Bar fill: 8x8 tiles with a one pixel dark seam."""
    seam = int(x) % 8 == 7 or int(y) % 8 == 7
    return 0.62 if seam else 0.94 - 0.16 * y / 32, 1.0


def gradient(x, y):
    """Bar fill: from 60 percent on the left to full brightness on the right."""
    return 0.60 + 0.40 * x / 256, 1.0


def glow(x, y):
    """Round glow behind a pin (additive)."""
    d = min(1.0, math.hypot(x - 32, y - 32) / 31)
    return 1.0, (1 - d) ** 2 * (1 + 2 * d)


def cache(x, y):
    """Treasure chest: dark outline, barrel lid, body, one centre band, diamond clasp."""
    lid = y <= 30 and oval(x, y, 32, 30, 26, 18)
    body = box(x, y, 6, 30, 58, 54, 3)
    if not (lid or body):
        return 0.0, 0.0
    inner = (y <= 30 and oval(x, y, 32, 30, 23, 15)) or box(x, y, 9, 30, 55, 51, 1.5)
    if not inner:
        return 0.10, 1.0
    if abs(x - 32) + abs(y - 32) <= 9:
        return (0.10 if abs(x - 32) + abs(y - 32) <= 3 else 1.0), 1.0
    if 28.5 <= y <= 31.5:
        return 0.10, 1.0
    if 27 <= x <= 37:
        return 0.96, 1.0
    return (0.82 if y < 30 else 0.66), 1.0


def lair(x, y):
    """Horned skull: outline, cranium, jaw with teeth, eyes, nose, two horns."""
    m = abs(x - 32)

    def horn(grow):
        outer = math.hypot(m - 14, y - 10) <= 17 + grow
        cut = math.hypot(m - 10, y - 4) <= 16 - grow
        return m >= 12 and y >= 3 and outer and not cut and y <= 24

    def head(grow):
        return oval(x, y, 32, 31, 18 + grow, 17 + grow) or box(x, y, 21 - grow, 38, 43 + grow, 57 + grow, 4)

    if not (head(3) or horn(1.5)):
        return 0.0, 0.0
    if not (head(0) or horn(-1.0)):
        return 0.08, 1.0
    if not head(0):
        return 0.74, 1.0
    if oval(m, y, 8.5, 33 + 0.25 * m, 5.5, 5) or (38 <= y <= 44 and m <= (y - 38) * 0.6):
        return 0.08, 1.0
    if y >= 49 and (m <= 0.9 or 5.6 <= m <= 7.4):
        return 0.08, 1.0
    return 0.98 - 0.22 * max(0.0, (y - 20) / 40), 1.0


TEXTURES = {
    "textures/round.tga": (64, 64, disc),
    "textures/satin.tga": (64, 64, satin),
    "textures/grid.tga": (256, 32, grid),
    "textures/gradient.tga": (256, 8, gradient),
    "pins/glow.tga": (64, 64, glow),
    "pins/cache.tga": (64, 64, cache),
    "pins/lair.tga": (64, 64, lair),
}


def tga(width, height, bgra):
    return struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28) + bgra


def check(media):
    bad = 0
    for name, (width, height, shade) in TEXTURES.items():
        path = os.path.join(media, name)
        if not os.path.isfile(path):
            print("missing:", name)
            bad += 1
            continue
        with open(path, "rb") as fh:
            if fh.read() != tga(width, height, render(width, height, shade)):
                print("differs from its formula:", name)
                bad += 1
    for base, _, files in os.walk(media):
        for fn in files:
            rel = os.path.relpath(os.path.join(base, fn), media).replace(os.sep, "/")
            if rel.split("/")[0] not in ("fonts", "screenshots") and rel not in TEXTURES:
                print("not generated by this script:", rel)
                bad += 1
    print("%d textures checked, %d problems" % (len(TEXTURES), bad))
    return 1 if bad else 0


def main():
    media = os.path.join(sys.argv[1], "media")
    if "--check" in sys.argv[2:]:
        return check(media)
    for name, (width, height, shade) in TEXTURES.items():
        path = os.path.join(media, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as fh:
            fh.write(tga(width, height, render(width, height, shade)))
        print("wrote", path, os.path.getsize(path), "bytes")
    count = 24
    points = []
    for i in range(count):
        a = 2 * math.pi * i / count
        points.append("{ %.4f, %.4f }" % (math.sin(a), math.cos(a)))
    print("RING_%d = { %s }" % (count, ", ".join(points)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
