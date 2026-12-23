#!/usr/bin/env python3
"""Generate the Sushi Linux wallpaper: a soft, low-contrast maki cross-section on nori green.

    pip install pillow && tools/make-wallpaper.py desktop/wallpapers/sushi.png
"""
import math
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 2560, 1440
NORI_DARK = (7, 15, 11)
NORI_MID = (16, 38, 28)
RICE = (214, 226, 214)
NORI_RING = (9, 22, 16)
SALMON = (255, 140, 105)
CUCUMBER = (122, 180, 120)


def radial_background():
    """Dark green vignette, lighter toward the upper left."""
    img = Image.new("RGB", (W, H), NORI_DARK)
    px = img.load()
    cx, cy = W * 0.30, H * 0.35
    maxd = math.hypot(W, H) * 0.75
    for y in range(0, H):
        for x in range(0, W):
            t = min(1.0, math.hypot(x - cx, y - cy) / maxd)
            t = t * t
            px[x, y] = tuple(int(NORI_MID[i] * (1 - t) + NORI_DARK[i] * t) for i in range(3))
    return img


def circle(draw, cx, cy, r, fill):
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill)


def ring(draw, cx, cy, r, width, color):
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=color, width=width)


def main(out):
    bg = radial_background()

    # Maki cross-section as thin line-art rings (nori / rice / filling), off-centre right.
    # Outlines only: it reads as a design motif, and never fights icons or text.
    cx, cy, R = int(W * 0.74), int(H * 0.54), 470
    lines = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    ring(d, cx, cy, R, 4, RICE + (64,))                         # nori wall
    ring(d, cx, cy, int(R * 0.93), 2, RICE + (30,))             # rice edge
    ring(d, cx, cy, int(R * 0.62), 2, RICE + (22,))
    ring(d, cx, cy, int(R * 0.30), 5, SALMON + (120,))          # filling
    circle(d, cx, cy, int(R * 0.11), SALMON + (150,))           # filling core
    lines = lines.filter(ImageFilter.GaussianBlur(1.1))

    # a wide, soft salmon glow behind it
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    circle(g, cx, cy, int(R * 0.9), SALMON + (46,))
    glow = glow.filter(ImageFilter.GaussianBlur(190))

    img = bg.convert("RGBA")
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, lines).convert("RGB")
    img.save(out, optimize=True)
    print(f"wrote {out} ({W}x{H})")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "sushi.png")
