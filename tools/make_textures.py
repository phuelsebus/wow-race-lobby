"""Erzeugt die Texturen für das "Mirage Raceway"-Design (RaceLobby/Media/*.tga).

Alles prozedural mit Pillow: Kopfbanner (Sonnenuntergang über den Tausend Nadeln mit
Salzebene und Rennstrecke), Zielflaggen-Streifen, Abzeichen, Pfeil, Verlauf.
Aufruf: python tools/make_textures.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "RaceLobby", "Media")
SS = 4  # Supersampling für weiche Kanten


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def save(img, name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".tga")
    img.convert("RGBA").save(path)  # unkomprimiertes 32-Bit-TGA
    print("geschrieben:", os.path.normpath(path), img.size)


def banner():
    w, h = 512 * SS, 96 * SS
    img = Image.new("RGBA", (w, h))
    px = img.load()
    horizon = int(h * 0.62)
    sky = [(0.0, (34, 20, 52)), (0.45, (112, 40, 74)), (0.8, (224, 112, 52)), (1.0, (250, 186, 96))]
    for y in range(horizon):
        t = y / horizon
        for i in range(len(sky) - 1):
            if sky[i][0] <= t <= sky[i + 1][0]:
                c = lerp(sky[i][1], sky[i + 1][1], (t - sky[i][0]) / (sky[i + 1][0] - sky[i][0]))
                break
        for x in range(w):
            px[x, y] = c + (255,)
    for y in range(horizon, h):  # Salzebene
        t = (y - horizon) / (h - horizon)
        c = lerp((238, 214, 168), (176, 138, 92), t ** 0.7)
        for x in range(w):
            px[x, y] = c + (255,)

    d = ImageDraw.Draw(img)
    # Sonne mit Schein
    sx, sy, r = int(w * 0.74), horizon - 6 * SS, 24 * SS
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((sx - r * 2.4, sy - r * 2.4, sx + r * 2.4, sy + r * 2.4), fill=(255, 200, 110, 90))
    glow = glow.filter(ImageFilter.GaussianBlur(14 * SS))
    img.alpha_composite(glow)
    d = ImageDraw.Draw(img)
    d.ellipse((sx - r, sy - r, sx + r, sy + r), fill=(255, 232, 170, 255))
    for i in range(4):  # Streifen in der Sonne (Retro-Hitze)
        yy = sy + 4 * SS + i * 5 * SS
        d.rectangle((sx - r, yy, sx + r, yy + (1 + i) * SS), fill=(250, 186, 96, 255))

    # Felsnadeln (Tausend Nadeln) in zwei Ebenen
    random.seed(7)

    def needles(color, count, hmin, hmax, wmin, wmax):
        for _ in range(count):
            x = random.randint(0, w)
            top = horizon - random.randint(hmin, hmax) * SS
            bw = random.randint(wmin, wmax) * SS
            tw = max(SS, int(bw * random.uniform(0.25, 0.5)))
            d.polygon([(x - bw, horizon + SS), (x - tw, top), (x + tw, top - SS * random.randint(0, 3)),
                       (x + bw, horizon + SS)], fill=color)

    needles((150, 70, 72, 255), 16, 14, 36, 6, 12)
    needles((84, 34, 44, 255), 12, 24, 62, 5, 11)
    # Tafelberg links
    d.polygon([(0, horizon + SS), (0, horizon - 40 * SS), (70 * SS, horizon - 44 * SS),
               (96 * SS, horizon - 30 * SS), (120 * SS, horizon + SS)], fill=(70, 28, 40, 255))

    # Rennstrecke: Fluchtpunkt am Horizont, Ränder + Mittellinie
    vx, vy = int(w * 0.42), horizon
    for side, col in ((-1, (255, 255, 255, 230)), (1, (255, 255, 255, 230))):
        d.line([(vx + side * 3 * SS, vy), (vx + side * 190 * SS, h)], fill=col, width=3 * SS)
    for i in range(8):
        t0, t1 = (i / 8) ** 1.8, ((i + 0.5) / 8) ** 1.8
        y0, y1 = vy + (h - vy) * t0, vy + (h - vy) * t1
        d.line([(vx, y0), (vx, y1)], fill=(255, 210, 70, 220), width=max(SS, int(SS * (1 + 3 * t1))))

    # obere Ecken abrunden (passt zum Fensterradius), dann auf 512x128 auffüllen
    mask = Image.new("L", (w, h + 40 * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h + 40 * SS), radius=11 * SS, fill=255)
    img.putalpha(mask.crop((0, 0, w, h)))
    img = img.resize((512, 96), Image.LANCZOS)
    canvas = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    canvas.paste(img, (0, 0))
    save(canvas, "banner")


def checker():
    w, h, s = 1024, 16, 8
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(0, h, s):
        for x in range(0, w, s):
            dark = ((x // s) + (y // s)) % 2 == 0
            d.rectangle((x, y, x + s - 1, y + s - 1), fill=(20, 20, 22, 255) if dark else (242, 238, 228, 255))
    save(img, "checker")


def gradient():
    img = Image.new("RGBA", (64, 64))
    px = img.load()
    for y in range(64):
        a = int(255 * (1 - y / 63))
        for x in range(64):
            px[x, y] = (255, 255, 255, a)
    save(img, "gradient")


def arrow():
    n = 64 * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = n / 2
    pts = [(c, n * 0.08), (n * 0.82, n * 0.86), (c, n * 0.66), (n * 0.18, n * 0.86)]
    shadow = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).polygon(pts, fill=(0, 0, 0, 200))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3 * SS))
    img.alpha_composite(shadow)
    d = ImageDraw.Draw(img)
    d.polygon(pts, fill=(255, 255, 255, 255))
    d.polygon([(c, n * 0.08), (c, n * 0.66), (n * 0.18, n * 0.86)], fill=(214, 214, 214, 255))
    save(img.resize((64, 64), Image.LANCZOS), "arrow")


def ui_kit():
    """Bausteine für 9-Slice-Flächen: 64x64, Ecke = 16 Texel (Schatten: 24 Texel)."""
    n = 64 * SS
    def rounded(fill_fn, stroke=None):
        m = Image.new("L", (n, n), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, n - 1, n - 1), radius=15 * SS, fill=255)
        if stroke:
            inner = Image.new("L", (n, n), 0)
            k = int(stroke * SS)
            ImageDraw.Draw(inner).rounded_rectangle((k, k, n - 1 - k, n - 1 - k), radius=15 * SS - k, fill=255)
            from PIL import ImageChops
            m = ImageChops.subtract(m, inner)
        img = Image.new("RGBA", (n, n))
        px = img.load()
        for y in range(n):
            c = fill_fn(y / (n - 1))
            for x in range(n):
                px[x, y] = (c, c, c, 255)
        img.putalpha(m)
        return img.resize((64, 64), Image.LANCZOS)
    save(rounded(lambda t: 255), "round")
    save(rounded(lambda t: int(255 - 70 * t)), "roundgrad")
    save(rounded(lambda t: 255, stroke=2.2), "roundline")
    # weicher Schatten/Schein: Rechteck mit 16 Texel Abstand, stark weichgezeichnet
    sh = Image.new("L", (n, n), 0)
    ImageDraw.Draw(sh).rounded_rectangle((16 * SS, 16 * SS, n - 16 * SS, n - 16 * SS), radius=12 * SS, fill=255)
    sh = sh.filter(ImageFilter.GaussianBlur(6 * SS))
    img = Image.new("RGBA", (n, n), (255, 255, 255, 255))
    img.putalpha(sh)
    save(img.resize((64, 64), Image.LANCZOS), "shadow")
    # Schalter-Knopf
    c = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    d.ellipse((4 * SS, 6 * SS, n - 4 * SS, n - 2 * SS), fill=(0, 0, 0, 90))
    d.ellipse((4 * SS, 4 * SS, n - 4 * SS, n - 4 * SS), fill=(255, 255, 255, 255))
    d.ellipse((4 * SS, 4 * SS, n - 4 * SS, n - 4 * SS), outline=(200, 200, 200, 255), width=2 * SS)
    save(c.filter(ImageFilter.GaussianBlur(1)).resize((64, 64), Image.LANCZOS), "circle")


if __name__ == "__main__":
    ui_kit()
    banner()
    checker()
    gradient()
    arrow()
