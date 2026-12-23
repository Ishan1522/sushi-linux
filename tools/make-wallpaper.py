#!/usr/bin/env python3
"""Generate the Sushi Linux wallpapers: a soft, low-contrast maki cross-section.

    pip install pillow && tools/make-wallpaper.py assets/wallpapers
"""
import math
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 2560, 1440
# name -> (dark edge, lighter centre, ring colour, accent). "sushi" is the default.
PALETTES = {
    "sushi": ((7, 15, 11),  (16, 38, 28), (214, 226, 214), (255, 140, 105)),
    "tuna":  ((16, 7, 10),  (46, 17, 26), (232, 214, 218), (255, 112, 122)),
    "wasabi": ((8, 14, 6),  (26, 42, 16), (218, 230, 205), (176, 224, 96)),
    "ocean": ((5, 11, 18),  (13, 33, 50), (210, 224, 232), (110, 200, 232)),
}


def radial_background(NORI_DARK, NORI_MID):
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


def render(out, palette):
    NORI_DARK, NORI_MID, RICE, SALMON = palette
    bg = radial_background(NORI_DARK, NORI_MID)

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


def main(outdir):
    import os
    os.makedirs(outdir, exist_ok=True)
    for name, palette in PALETTES.items():
        render(os.path.join(outdir, name + ".png"), palette)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/wallpapers")
