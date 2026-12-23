#!/usr/bin/env python3
"""Generate the Sushi Linux wallpapers: soft abstract gradient glows with fine grain.

    pip install pillow && tools/make-wallpaper.py assets/wallpapers
"""
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 2560, 1440
# name -> (dark edge, lighter base, accent glow, second glow). "sushi" is the default.
PALETTES = {
    "sushi":  ((6, 13, 10),  (18, 44, 33), (50, 190, 140), (255, 110, 110)),
    "tuna":   ((14, 6, 9),   (42, 15, 24), (255, 112, 122), (150, 70, 200)),
    "wasabi": ((7, 13, 6),   (22, 40, 15), (176, 224, 96),  (60, 170, 130)),
    "ocean":  ((5, 10, 17),  (12, 30, 47), (110, 200, 232), (120, 96, 224)),
}


def lerp(a, b, t):
    return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))


def render(out, palette):
    dark, base, glow1, glow2 = palette
    sw, sh = W // 4, H // 4                      # paint small, scale up: smooth and fast
    img = Image.new("RGB", (sw, sh))
    px = img.load()
    for y in range(sh):                          # diagonal gradient dark -> base -> dark
        for x in range(sw):
            t = (x / sw * 0.5 + (1 - y / sh) * 0.5)      # 0 bottom-left .. 1 top-right
            px[x, y] = lerp(dark, base, t * t * (3 - 2 * t))

    def blob(cx, cy, rx, ry, color, alpha, blur):
        # additive light, so glows stay luminous instead of going muddy over the dark base
        k = alpha / 255.0
        layer = Image.new("RGB", (sw, sh), (0, 0, 0))
        ImageDraw.Draw(layer).ellipse((cx - rx, cy - ry, cx + rx, cy + ry),
                                      fill=tuple(int(c * k) for c in color))
        return layer.filter(ImageFilter.GaussianBlur(blur))

    img = ImageChops.add(img, blob(sw * 0.78, sh * 0.30, sw * 0.24, sh * 0.34, glow1, 100, sw * 0.20))
    img = ImageChops.add(img, blob(sw * 0.55, sh * 0.95, sw * 0.38, sh * 0.20, glow2, 72, sw * 0.22))
    img = ImageChops.add(img, blob(sw * 0.10, sh * 0.12, sw * 0.20, sh * 0.26, glow2, 40, sw * 0.22))
    img = img.resize((W, H), Image.BICUBIC)

    # fine grain hides banding on dark gradients
    random.seed(7)
    noise = Image.effect_noise((W, H), 14).convert("RGB")
    img = Image.blend(img, ImageChops.add(img, noise, scale=2, offset=-64), 0.35)
    img.save(out, optimize=True)
    print(f"wrote {out} ({W}x{H})")


def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    for name, palette in PALETTES.items():
        render(os.path.join(outdir, name + ".png"), palette)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/wallpapers")
