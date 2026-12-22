"""Génère les images App Store dans le style du jeu :
- en-tête de la page produit (3840 x 1646)
- visuel des résultats de recherche (3840 x 2560)

Usage : python3 tools/make_header.py  ->  app-store/header/*.png
"""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

CELL = 110
BG = (3, 9, 14)
GRID = (16, 48, 60)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Couleurs des motos (reprises de l'arène)
CYAN = (64, 232, 255)
ORANGE = (255, 154, 60)
PINK = (236, 72, 190)
GREEN = (80, 230, 130)
YELLOW = (240, 210, 70)
VIOLET = (150, 120, 240)
RED = (235, 70, 85)

# Traînées : liste de points en cases de grille, couleur. Le centre (titre) reste libre.
HEADER_TRAILS = [
    (CYAN, [(-1, 12), (5, 12), (5, 4), (8, 4)]),
    (PINK, [(-1, 2), (3, 2), (3, 9), (1, 9)]),
    (GREEN, [(12, 16), (12, 14), (4, 14)]),
    (YELLOW, [(23, -1), (23, 2), (13, 2), (13, 3)]),
    (ORANGE, [(36, -1), (36, 3), (29, 3), (29, 6), (27, 6)]),
    (VIOLET, [(36, 9), (31, 9), (31, 13), (26, 13), (26, 12)]),
    (RED, [(36, 14), (33, 14), (33, 16)]),
]
SEARCH_TRAILS = [
    (CYAN, [(-1, 18), (5, 18), (5, 6), (8, 6)]),
    (PINK, [(-1, 3), (3, 3), (3, 13), (1, 13)]),
    (GREEN, [(14, 24), (14, 21), (4, 21)]),
    (YELLOW, [(23, -1), (23, 3), (13, 3), (13, 5)]),
    (ORANGE, [(36, -1), (36, 4), (29, 4), (29, 9), (27, 9)]),
    (VIOLET, [(36, 14), (31, 14), (31, 20), (25, 20), (25, 18)]),
    (RED, [(36, 22), (32, 22), (32, 24)]),
]
WIDTH = 26


def px(p):
    return (p[0] * CELL + CELL // 2 - 30, p[1] * CELL + CELL // 2 - 30)


def render(W, H, trails, name):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    for x in range(0, W, CELL):
        d.line([(x, 0), (x, H)], fill=GRID, width=3)
    for y in range(0, H, CELL):
        d.line([(0, y), (W, y)], fill=GRID, width=3)

    # Halo flou puis trait net
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    g = ImageDraw.Draw(glow)
    lines = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    l = ImageDraw.Draw(lines)
    for color, pts in trails:
        p = [px(q) for q in pts]
        g.line(p, fill=color, width=WIDTH * 3, joint="curve")
        l.line(p, fill=color + (255,), width=WIDTH, joint="curve")
        # coins nets
        for q in p:
            l.rectangle([q[0] - WIDTH // 2, q[1] - WIDTH // 2, q[0] + WIDTH // 2, q[1] + WIDTH // 2], fill=color + (255,))
        # tête de moto au dernier point
        hx, hy = p[-1]
        light = tuple(min(255, c + 110) for c in color)
        g.ellipse([hx - 70, hy - 70, hx + 70, hy + 70], fill=color)
        l.ellipse([hx - 38, hy - 38, hx + 38, hy + 38], fill=light + (255,))
    glow = glow.filter(ImageFilter.GaussianBlur(40))
    img = ImageChops.add(img, ImageChops.multiply(glow, Image.new("RGB", (W, H), (150, 150, 150))))
    img.paste(lines, (0, 0), lines)

    # Titre au centre, avec halo
    font = ImageFont.truetype(FONT, 330)
    text = "TLIGHT"
    spacing = 70
    widths = [font.getlength(c) for c in text]
    total = sum(widths) + spacing * (len(text) - 1)
    x0 = (W - total) / 2
    bbox = font.getbbox("T")
    y0 = (H - (bbox[3] - bbox[1])) / 2 - bbox[1] - 60

    def draw_title(draw, fill):
        x = x0
        for c, w in zip(text, widths):
            draw.text((x, y0), c, font=font, fill=fill)
            x += w + spacing

    tglow = Image.new("RGB", (W, H), (0, 0, 0))
    draw_title(ImageDraw.Draw(tglow), CYAN)
    tglow = tglow.filter(ImageFilter.GaussianBlur(45))
    img = ImageChops.add(img, tglow)
    draw_title(ImageDraw.Draw(img), CYAN)

    sub = ImageFont.truetype(FONT, 92)
    s = "MAZE  •  RALLY  •  ARENA  •  DUEL"
    sw = sub.getlength(s)
    ImageDraw.Draw(img).text(((W - sw) / 2, y0 + 470), s, font=sub, fill=(225, 235, 240))

    out = os.path.join(os.path.dirname(__file__), "..", "app-store", "header")
    os.makedirs(out, exist_ok=True)
    path = os.path.abspath(os.path.join(out, name))
    img.save(path)
    print(path)


def main():
    render(3840, 1646, HEADER_TRAILS, "header_3840x1646.png")
    render(3840, 2560, SEARCH_TRAILS, "search_3840x2560.png")


if __name__ == "__main__":
    main()
