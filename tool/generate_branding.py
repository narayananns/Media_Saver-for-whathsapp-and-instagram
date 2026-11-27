"""Generates the app icon and splash artwork in assets/branding/.

Run:  python tool/generate_branding.py
Then: dart run flutter_launcher_icons && dart run flutter_native_splash:create

Everything is drawn at 4x and downsampled for smooth edges.
"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "assets" / "branding"
SS = 4  # supersampling factor

# App palette: indigo -> violet -> magenta (distinct from the Instagram and
# WhatsApp logos that appear inside the app).
STOPS = [(0.0, (79, 70, 229)), (0.55, (124, 58, 237)), (1.0, (192, 38, 211))]
WHITE = (255, 255, 255, 255)


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(size):
    """Diagonal gradient, top-left to bottom-right."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            for i in range(len(STOPS) - 1):
                (t0, c0), (t1, c1) = STOPS[i], STOPS[i + 1]
                if t0 <= t <= t1:
                    px[x, y] = lerp(c0, c1, (t - t0) / (t1 - t0))
                    break
    return img.convert("RGBA")


def glyph(size, scale):
    """White download glyph (arrow into a tray), centered, transparent bg.

    [scale] is the glyph height relative to the canvas.
    """
    big = size * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    h = big * scale
    cx, top = big / 2, (big - h) / 2
    stroke = h * 0.13

    r = stroke / 2
    head_y = top + h * 0.62
    arm = h * 0.30

    # Arrow shaft, running all the way into the tip so the join is solid.
    d.rounded_rectangle([cx - r, top, cx + r, head_y], radius=r, fill=WHITE)
    # Arrow head: two rounded strokes meeting at the tip.
    for sign in (-1, 1):
        d.line([(cx + sign * arm, head_y - arm), (cx, head_y)], fill=WHITE, width=round(stroke))
        for x, y in [(cx + sign * arm, head_y - arm), (cx, head_y)]:
            d.ellipse([x - r, y - r, x + r, y + r], fill=WHITE)
    # Tray: three rounded bars (left, bottom, right) for clean corners.
    tray_w, tray_y, tray_side = h * 0.78, top + h * 0.92, h * 0.20
    left, right = cx - tray_w / 2, cx + tray_w / 2
    d.rounded_rectangle([left - r, tray_y - tray_side - r, left + r, tray_y + r], radius=r, fill=WHITE)
    d.rounded_rectangle([right - r, tray_y - tray_side - r, right + r, tray_y + r], radius=r, fill=WHITE)
    d.rounded_rectangle([left - r, tray_y - r, right + r, tray_y + r], radius=r, fill=WHITE)
    return img.resize((size, size), Image.LANCZOS)


def rounded_mask(size, radius_ratio):
    big = size * SS
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, big - 1, big - 1], radius=big * radius_ratio, fill=255)
    return mask.resize((size, size), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    size = 1024
    bg = gradient(size)

    # Legacy Android + iOS icon: full-bleed square (launchers/iOS apply the mask).
    icon = bg.copy()
    icon.alpha_composite(glyph(size, 0.50))
    icon.convert("RGB").save(OUT / "icon.png")

    # Adaptive icon layers. flutter_launcher_icons insets the foreground by
    # 16% per side and launchers show the central ~66%, so 0.48 here gives the
    # same visual glyph size (~50% of the visible icon) as the legacy icon.
    bg.convert("RGB").save(OUT / "icon_background.png")
    glyph(size, 0.48).save(OUT / "icon_foreground.png")

    # Splash (Android < 12, iOS): rounded icon on the plain splash color.
    splash_size = 512
    splash = gradient(splash_size)
    splash.alpha_composite(glyph(splash_size, 0.50))
    splash.putalpha(rounded_mask(splash_size, 0.23))
    splash.save(OUT / "splash.png")

    # Android 12+ splash icon: shown inside a circle on icon_background_color;
    # content must fit the inner 2/3 circle of a 1152 canvas.
    glyph(1152, 0.30).save(OUT / "splash_android12.png")
    print("Wrote", sorted(p.name for p in OUT.iterdir()))


if __name__ == "__main__":
    main()
