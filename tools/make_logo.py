"""Zeichnet das Logo: Goblin-Rennfahrer mit Fliegerbrille in einem runden Abzeichen.

Eigenes, generisches Motiv im Sticker-Stil (keine Kopie einer Spielfigur).
Ausgabe: RaceLobby/Media/logo.tga (256x256, 32-Bit mit Alpha).
"""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "RaceLobby", "Media")
N = 1024
INK = (29, 20, 16, 255)
W = 11  # Konturbreite


def new_mask():
    return Image.new("L", (N, N), 0)


def fill(img, mask, color):
    layer = Image.new("RGBA", (N, N), color)
    img.paste(layer, (0, 0), mask)


def vgrad(c1, c2, y0=0, y1=N):
    g = Image.new("RGBA", (N, N))
    px = g.load()
    for y in range(N):
        t = min(1, max(0, (y - y0) / max(1, y1 - y0)))
        c = tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3)) + (255,)
        for x in range(N):
            px[x, y] = c
    return g


def shade(img, shape_mask, color, ellipse, blur=30):
    """Licht/Schatten innerhalb einer Form (weich, auf die Form beschnitten)."""
    m = new_mask()
    ImageDraw.Draw(m).ellipse(ellipse, fill=color[3])
    m = m.filter(ImageFilter.GaussianBlur(blur))
    m = ImageChops.multiply(m, shape_mask)
    fill(img, m, color[:3] + (255,))


def ellipse_shape(img, box, color, light=None, dark=None, clip=None):
    m = new_mask()
    ImageDraw.Draw(m).ellipse(box, fill=255)
    if clip is not None:
        m = ImageChops.multiply(m, clip)
    fill(img, m, color)
    if light:
        shade(img, m, light[0], light[1])
    if dark:
        shade(img, m, dark[0], dark[1])
    return m


def poly_shape(img, pts, color, outline=True):
    m = new_mask()
    ImageDraw.Draw(m).polygon(pts, fill=255)
    fill(img, m, color)
    if outline:
        ImageDraw.Draw(img).polygon(pts, outline=INK, width=W)
    return m


def contour(img, mask, width=W):
    """Kontur um eine beliebige Maske (Rand = Maske minus geschrumpfte Maske)."""
    inner = mask.filter(ImageFilter.MinFilter(width * 2 + 1))
    edge = ImageChops.subtract(mask, inner)
    fill(img, edge, INK)


def logo():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy, R = 512, 540, 440

    # Abzeichen: Schatten, Goldring, Sonnenuntergang innen
    sh = new_mask()
    ImageDraw.Draw(sh).ellipse((cx - R, cy - R + 18, cx + R, cy + R + 18), fill=150)
    fill(img, sh.filter(ImageFilter.GaussianBlur(18)), (0, 0, 0, 255))
    ring = new_mask()
    ImageDraw.Draw(ring).ellipse((cx - R, cy - R, cx + R, cy + R), fill=255)
    img.paste(vgrad((255, 220, 110), (190, 96, 22), cy - R, cy + R), (0, 0), ring)
    contour(img, ring, 9)
    inner = new_mask()
    ri = R - 40
    ImageDraw.Draw(inner).ellipse((cx - ri, cy - ri, cx + ri, cy + ri), fill=255)
    img.paste(vgrad((52, 26, 74), (236, 122, 52), cy - ri, cy + ri), (0, 0), inner)
    # Sonne + Strahlen hinter dem Kopf
    sun = new_mask()
    ImageDraw.Draw(sun).ellipse((cx - 250, cy - 330, cx + 250, cy + 170), fill=60)
    fill(img, ImageChops.multiply(sun.filter(ImageFilter.GaussianBlur(40)), inner), (255, 214, 140, 255))
    contour(img, inner, 7)

    # Lederjacke + Kragen (auf den Innenkreis beschnitten)
    jacket = ellipse_shape(img, (190, 840, 834, 1320), (112, 64, 34, 255),
                           light=((160, 98, 52, 200), (240, 850, 600, 1000)), clip=inner)
    contour(img, jacket, 9)
    # Hals
    neck = new_mask()
    ImageDraw.Draw(neck).rectangle((440, 700, 584, 860), fill=255)
    fill(img, neck, (88, 150, 52, 255))
    # Schal mit flatterndem Ende
    poly_shape(img, [(600, 830), (800, 760), (905, 700), (880, 800), (930, 860), (700, 900)], (214, 60, 44, 255))
    scarf = ellipse_shape(img, (330, 790, 694, 900), (226, 72, 50, 255),
                          light=((255, 130, 90, 220), (360, 790, 560, 850)))
    contour(img, scarf, 9)

    # Ohren (groß, spitz)
    for s in (-1, 1):
        def X(x):
            return cx + s * (x - cx)
        poly_shape(img, [(X(340), 470), (X(40), 300), (X(110), 420), (X(170), 520), (X(330), 610)], (104, 176, 60, 255))
        poly_shape(img, [(X(320), 495), (X(110), 345), (X(165), 440), (X(205), 510), (X(315), 580)],
                   (70, 130, 42, 255), outline=False)

    # Kopf
    head = ellipse_shape(img, (285, 330, 739, 800), (112, 186, 64, 255),
                         light=((160, 222, 100, 210), (300, 360, 600, 600)),
                         dark=((64, 124, 36, 200), (420, 700, 800, 900)))
    contour(img, head)

    # Fliegerkappe (Leder), oben auf dem Kopf
    capm = new_mask()
    ImageDraw.Draw(capm).ellipse((270, 235, 754, 640), fill=255)
    cut = new_mask()
    ImageDraw.Draw(cut).rectangle((0, 0, N, 470), fill=255)
    capm = ImageChops.multiply(capm, cut)
    fill(img, capm, (138, 84, 46, 255))
    shade(img, capm, (190, 128, 74, 220), (330, 250, 560, 400))
    d = ImageDraw.Draw(img)
    d.arc((380, 245, 644, 700), 200, 340, fill=(92, 52, 26, 255), width=7)  # Naht
    contour(img, capm)

    # Brillenband über die Stirn
    band = new_mask()
    ImageDraw.Draw(band).rectangle((262, 395, 762, 462), fill=255)
    hb = new_mask()
    ImageDraw.Draw(hb).ellipse((262, 235, 762, 800), fill=255)
    band = ImageChops.multiply(band, hb)
    fill(img, band, (58, 36, 22, 255))
    contour(img, band, 7)

    # Fliegerbrille (hochgeschoben)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((470, 405, 554, 445), radius=12, fill=(150, 100, 40, 255), outline=INK, width=8)
    for gx in (412, 612):
        r_out, r_in = 98, 68
        rim = new_mask()
        ImageDraw.Draw(rim).ellipse((gx - r_out, 425 - r_out, gx + r_out, 425 + r_out), fill=255)
        img.paste(vgrad((255, 214, 110), (170, 104, 30), 425 - r_out, 425 + r_out), (0, 0), rim)
        contour(img, rim, 9)
        lens = new_mask()
        ImageDraw.Draw(lens).ellipse((gx - r_in, 425 - r_in, gx + r_in, 425 + r_in), fill=255)
        img.paste(vgrad((120, 232, 246), (22, 92, 150), 425 - r_in, 425 + r_in), (0, 0), lens)
        shade(img, lens, (255, 160, 80, 160), (gx - 40, 425 + 10, gx + 90, 425 + 120), blur=20)  # Sonne spiegelt sich
        contour(img, lens, 7)
        d = ImageDraw.Draw(img)
        d.ellipse((gx - 46, 425 - 48, gx - 10, 425 - 14), fill=(255, 255, 255, 230))
        d.ellipse((gx + 14, 425 + 16, gx + 28, 425 + 30), fill=(255, 255, 255, 170))
        for a in range(0, 360, 45):  # Nieten
            import math
            rx, ry = gx + math.cos(math.radians(a)) * 84, 425 + math.sin(math.radians(a)) * 84
            d.ellipse((rx - 6, ry - 6, rx + 6, ry + 6), fill=(110, 70, 26, 255))

    # Augen mit lila Iris
    d = ImageDraw.Draw(img)
    for ex, look in ((428, 10), (596, -10)):
        d.ellipse((ex - 64, 536, ex + 64, 630), fill=(246, 240, 196, 255), outline=INK, width=9)
        ix = ex + look
        d.ellipse((ix - 32, 551, ix + 32, 615), fill=(146, 62, 214, 255))
        d.ellipse((ix - 15, 568, ix + 15, 598), fill=(20, 12, 24, 255))
        d.ellipse((ix - 20, 558, ix - 6, 572), fill=(255, 255, 255, 255))
        # Oberlid (verschmitzt)
        d.chord((ex - 66, 520, ex + 66, 620), 180, 360, fill=(96, 164, 54, 255))
        d.arc((ex - 66, 520, ex + 66, 620), 180, 360, fill=INK, width=9)
        d.line((ex - 66, 570, ex + 66, 570), fill=INK, width=9)
    # Brauen schräg zur Mitte
    d.polygon([(350, 512), (490, 538), (486, 562), (346, 534)], fill=(40, 70, 24, 255))
    d.polygon([(674, 512), (534, 538), (538, 562), (678, 534)], fill=(40, 70, 24, 255))

    # Grinsen mit Zähnen und Goldzahn
    d.chord((372, 652, 652, 772), 12, 168, fill=(70, 18, 30, 255), outline=INK, width=9)
    tongue = new_mask()
    ImageDraw.Draw(tongue).ellipse((486, 742, 570, 772), fill=255)
    m2 = new_mask()
    ImageDraw.Draw(m2).chord((372, 652, 652, 772), 12, 168, fill=255)
    fill(img, ImageChops.multiply(tongue, m2.filter(ImageFilter.MinFilter(19))), (214, 84, 96, 255))
    d = ImageDraw.Draw(img)
    top_y = 722
    for i, tx in enumerate(range(410, 610, 30)):
        col = (255, 206, 72, 255) if i == 5 else (250, 248, 236, 255)
        d.rounded_rectangle((tx, top_y, tx + 26, top_y + 24), radius=6, fill=col, outline=INK, width=5)
    # Nase (lang, spitz nach unten)
    poly_shape(img, [(488, 548), (536, 548), (568, 640), (552, 684), (512, 694), (472, 684), (456, 640)],
               (124, 198, 72, 255))
    d = ImageDraw.Draw(img)
    d.ellipse((480, 585, 504, 640), fill=(176, 232, 120, 255))
    d.ellipse((482, 664, 500, 678), fill=(50, 96, 30, 255))
    d.ellipse((524, 664, 542, 678), fill=(50, 96, 30, 255))

    out = img.resize((256, 256), Image.LANCZOS)
    os.makedirs(OUT, exist_ok=True)
    out.save(os.path.join(OUT, "logo.tga"))
    out.save(os.path.join(os.environ.get("PREVIEW_DIR", OUT), "logo_preview.png"))
    print("logo.tga geschrieben")


if __name__ == "__main__":
    logo()
