# Generates the Profit tab's textures in Media/ (white shapes on transparent,
# tinted in game with SetVertexColor): rounded rectangles for nine-slicing,
# a circle, an icon mask, the line icons and the background's soft glow.
# Needs Pillow.
#
#   python Tools/make-media.py
#
# Written as 32-bit uncompressed TGA, bottom-left origin: the plainest form
# every WoW client reads.
import math
import os
import struct
import sys

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media")
SS = 8  # supersampling


def write_tga(img, path, premultiplied=False):
    img = img.convert("RGBA")
    w, h = img.size
    px = img.load()
    data = bytearray()
    for y in range(h - 1, -1, -1):  # bottom row first
        for x in range(w):
            r, g, b, a = px[x, y]
            if premultiplied:
                r = g = b = a
            data += bytes((b, g, r, a))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)
    with open(path, "wb") as f:
        f.write(header)
        f.write(data)


def shape(size, draw_fn):
    """Draw white on an alpha canvas at SS x, return the downsampled RGBA image."""
    big = Image.new("L", (size * SS, size * SS), 0)
    d = ImageDraw.Draw(big)
    draw_fn(d, size * SS)
    alpha = big.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    img.putalpha(alpha)
    return img


def rounded(size, radius):
    def fn(d, n):
        d.rounded_rectangle((0, 0, n - 1, n - 1), radius=radius * SS, fill=255)
    return shape(size, fn)


def pill(w, h, radius):
    big = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, w * SS - 1, h * SS - 1), radius=radius * SS, fill=255)
    img = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    img.putalpha(big.resize((w, h), Image.LANCZOS))
    return img


def circle(size):
    def fn(d, n):
        d.ellipse((0, 0, n - 1, n - 1), fill=255)
    return shape(size, fn)


def glow(size):
    """A round glow: white, alpha 1 in the middle easing to 0 at the edge
    (1 - smoothstep), so there's no visible rim however it's stretched."""
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    px = img.load()
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            d = min(math.hypot(x - c, y - c) / (size / 2.0), 1.0)
            a = 1 - (3 * d * d - 2 * d * d * d)
            px[x, y] = (255, 255, 255, int(round(a * 255)))
    return img


# Icons: drawn in a 24-unit box (like the prototype's SVG icons), stroke 2.
ICON = 32
STROKE = 2.0


def icon(ops):
    def fn(d, n):
        k = n / 24.0
        w = STROKE * k

        def pt(x, y):
            return (x * k, y * k)

        def cap(x, y):
            r = w / 2
            cx, cy = pt(x, y)
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)

        for op in ops:
            kind = op[0]
            if kind == "line":
                pts = op[1]
                for i in range(len(pts) - 1):
                    d.line([pt(*pts[i]), pt(*pts[i + 1])], fill=255, width=int(round(w)))
                for p in pts:
                    cap(*p)
            elif kind == "circle":
                cx, cy, r = op[1:]
                d.ellipse((pt(cx - r, cy - r), pt(cx + r, cy + r)), outline=255, width=int(round(w)))
            elif kind == "disc":
                cx, cy, r = op[1:]
                d.ellipse((pt(cx - r, cy - r), pt(cx + r, cy + r)), fill=255)
            elif kind == "rrect":
                x, y, rw, rh, rx = op[1:]
                d.rounded_rectangle((pt(x, y), pt(x + rw, y + rh)), radius=rx * k, outline=255, width=int(round(w)))
            elif kind == "arc":  # degrees, 0 = east, clockwise (PIL)
                cx, cy, r, a0, a1 = op[1:]
                d.arc((pt(cx - r, cy - r), pt(cx + r, cy + r)), a0, a1, fill=255, width=int(round(w)))
                for a in (a0, a1):
                    cap(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
    return shape(ICON, fn)


ICONS = {
    "search": [("circle", 11, 11, 6), ("line", [(20, 20), (15.5, 15.5)])],
    "close": [("line", [(6.5, 6.5), (17.5, 17.5)]), ("line", [(17.5, 6.5), (6.5, 17.5)])],
    "check": [("line", [(5, 12.5), (9.5, 17), (19, 7.5)])],
    "plus": [("line", [(12, 5.5), (12, 18.5)]), ("line", [(5.5, 12), (18.5, 12)])],
    "minus": [("line", [(5.5, 12), (18.5, 12)])],
    "clock": [("circle", 12, 12, 8), ("line", [(12, 8), (12, 12), (14.5, 13.5)])],
    "lock": [("rrect", 5, 11, 14, 9, 2), ("line", [(8, 11), (8, 8)]), ("line", [(16, 11), (16, 8)]),
             ("arc", 12, 8, 4, 180, 360)],
    "sliders": [("line", [(4, 7), (12.5, 7)]), ("line", [(17.5, 7), (20, 7)]), ("circle", 15, 7, 2.2),
                ("line", [(4, 17), (6.5, 17)]), ("line", [(11.5, 17), (20, 17)]), ("circle", 9, 17, 2.2)],
    "filter": [("line", [(4, 6.5), (20, 6.5)]), ("line", [(7, 12), (17, 12)]), ("line", [(10, 17.5), (14, 17.5)])],
    "down": [("line", [(7, 10), (12, 15), (17, 10)])],
    "up": [("line", [(7, 14), (12, 9), (17, 14)])],
    "open": [("line", [(13.5, 4.5), (19.5, 4.5), (19.5, 10.5)]), ("line", [(19.5, 4.5), (11, 13)]),
             ("line", [(17.5, 14), (17.5, 19.5), (4.5, 19.5), (4.5, 6.5), (10, 6.5)])],
}

# Rounded rectangles for nine-slicing: name -> (texture size, corner radius).
# The slice margin is the radius + 1 (Style.lua knows the same table).
ROUND = {
    "r3": (8, 3), "r4": (16, 4), "r5": (16, 5), "r6": (16, 6), "r7": (16, 7), "r8": (32, 8), "r10": (32, 10),
    "r12": (32, 12), "r14": (32, 14),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, (size, radius) in ROUND.items():
        write_tga(rounded(size, radius), os.path.join(OUT, name + ".tga"))
    write_tga(circle(32), os.path.join(OUT, "circle.tga"))
    # Icon mask: a 32-unit icon with 7-unit corners, drawn at 64 px.
    write_tga(rounded(64, 14), os.path.join(OUT, "mask-icon.tga"), premultiplied=True)
    # Bar mask: the details panel's 240 x 8 bars, 4-unit round ends.
    write_tga(pill(256, 8, 4), os.path.join(OUT, "mask-bar.tga"), premultiplied=True)
    for name, ops in ICONS.items():
        write_tga(icon(ops), os.path.join(OUT, "icon-" + name + ".tga"))
    write_tga(glow(256), os.path.join(OUT, "glow.tga"))
    print("wrote", len(ROUND) + 4 + len(ICONS), "textures to", os.path.normpath(OUT))


if __name__ == "__main__":
    sys.exit(main())
