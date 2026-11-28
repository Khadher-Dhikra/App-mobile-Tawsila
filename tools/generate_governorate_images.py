#!/usr/bin/env python3
"""Génère une illustration distincte pour chacun des 24 gouvernorats tunisiens.

Ces illustrations servent d'images par défaut (et de secours) dans l'application.
Pour utiliser de vraies photographies, remplacez simplement
assets/images/governorates/<id>.jpg par une photo du même nom
(format paysage conseillé, ~1200x750) — aucun changement de code n'est requis.

Usage : python3 tools/generate_governorate_images.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 1200, 750
S = 2  # supersampling
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'images', 'governorates')


def hexc(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


class Scene:
    def __init__(self, sky_top, sky_bottom, seed):
        self.img = Image.new('RGBA', (W * S, H * S))
        self.rng = random.Random(seed)
        top, bot = hexc(sky_top), hexc(sky_bottom)
        d = ImageDraw.Draw(self.img)
        for y in range(H * S):
            d.line([(0, y), (W * S, y)], fill=lerp(top, bot, y / (H * S)))
        self.d = ImageDraw.Draw(self.img, 'RGBA')

    # ---------- primitives (coordonnées logiques 1200x750) ----------
    def P(self, pts):
        return [(x * S, y * S) for x, y in pts]

    def poly(self, pts, color):
        self.d.polygon(self.P(pts), fill=hexc(color) if isinstance(color, str) else color)

    def rect(self, x0, y0, x1, y1, color, r=0):
        c = hexc(color) if isinstance(color, str) else color
        if r:
            self.d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], r * S, fill=c)
        else:
            self.d.rectangle([x0 * S, y0 * S, x1 * S, y1 * S], fill=c)

    def ellipse(self, x0, y0, x1, y1, color):
        c = hexc(color) if isinstance(color, str) else color
        self.d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=c)

    def circle(self, cx, cy, r, color):
        self.ellipse(cx - r, cy - r, cx + r, cy + r, color)

    def line(self, pts, color, w):
        c = hexc(color) if isinstance(color, str) else color
        self.d.line(self.P(pts), fill=c, width=int(w * S), joint='curve')

    def sun(self, cx, cy, r, color='#FFE7A3', glow=True):
        if glow:
            g = Image.new('RGBA', self.img.size, (0, 0, 0, 0))
            gd = ImageDraw.Draw(g)
            c = hexc(color)
            rr = r * 2.2
            gd.ellipse([(cx - rr) * S, (cy - rr) * S, (cx + rr) * S, (cy + rr) * S],
                       fill=(c[0], c[1], c[2], 90))
            g = g.filter(ImageFilter.GaussianBlur(r * S * 0.9))
            self.img.alpha_composite(g)
            self.d = ImageDraw.Draw(self.img, 'RGBA')
        self.circle(cx, cy, r, color)

    def clouds(self, n=3, color=(255, 255, 255, 120), ymax=220):
        for _ in range(n):
            x = self.rng.uniform(50, 1100)
            y = self.rng.uniform(60, ymax)
            for k in range(5):
                rx = self.rng.uniform(30, 70)
                self.ellipse(x + k * 35 - rx, y - rx * 0.45, x + k * 35 + rx, y + rx * 0.45, color)

    def mountains(self, base, peak_min, peak_max, color, n=5, jag=0.0):
        pts = [(0, base)]
        xs = sorted(self.rng.uniform(0, W) for _ in range(n))
        x_prev = 0
        for x in xs:
            pts.append(((x_prev + x) / 2, base - self.rng.uniform(0, 30)))
            pts.append((x, base - self.rng.uniform(peak_min, peak_max)))
            x_prev = x
        pts += [(W, base - self.rng.uniform(0, 40)), (W, H), (0, H)]
        if jag:
            pts = [(x + self.rng.uniform(-jag, jag), y + self.rng.uniform(-jag, jag)) if 0 < x < W else (x, y)
                   for x, y in pts]
        self.poly(pts, color)

    def hills(self, base, amp, color, freq=1.0, phase=0.0):
        pts = [(x, base - amp * (0.5 + 0.5 * math.sin(x / W * math.pi * 2 * freq + phase)))
               for x in range(0, W + 10, 10)]
        self.poly(pts + [(W, H), (0, H)], color)

    def dunes(self, base, amp, color, freq=1.3, phase=0.0):
        pts = []
        for x in range(0, W + 10, 8):
            t = x / W * math.pi * 2 * freq + phase
            y = base - amp * (0.6 * math.sin(t) + 0.4 * math.sin(2.3 * t + 1))
            pts.append((x, y))
        self.poly(pts + [(W, H), (0, H)], color)

    def sea(self, y0, top, bottom, waves=True, y1=H):
        for y in range(int(y0 * S), int(y1 * S)):
            t = (y - y0 * S) / max(1, (y1 - y0) * S)
            self.d.line([(0, y), (W * S, y)], fill=lerp(hexc(top), hexc(bottom), t))
        if waves:
            for _ in range(40):
                x = self.rng.uniform(0, W)
                y = self.rng.uniform(y0 + 8, y1 - 4)
                w = self.rng.uniform(15, 50) * (0.4 + (y - y0) / (y1 - y0 + 1))
                self.line([(x, y), (x + w, y)], (255, 255, 255, 90), 2)

    def ground(self, y0, color):
        self.rect(0, y0, W, H, color)

    # ---------- motifs ----------
    def palm(self, x, y, h, color='#1F3B2D', lean=0.15):
        tx, ty = x + h * lean, y - h
        steps = 12
        for i in range(steps):
            t0, t1 = i / steps, (i + 1) / steps
            p0 = (x + (tx - x) * t0 ** 1.4, y - h * t0)
            p1 = (x + (tx - x) * t1 ** 1.4, y - h * t1)
            self.line([p0, p1], color, max(3, h * 0.06 * (1 - t0 * 0.5)))
        for a in [-160, -130, -100, -70, -40, -10, 15, 200]:
            r = math.radians(a)
            ln = h * 0.55
            ex, ey = tx + math.cos(r) * ln, ty + math.sin(r) * ln * 0.55 + ln * 0.25
            mx, my = tx + math.cos(r) * ln * 0.5, ty - h * 0.06 + math.sin(r) * ln * 0.2
            self.line([(tx, ty), (mx, my), (ex, ey)], color, max(3, h * 0.045))

    def olive(self, x, y, s, color='#4E6B3A', trunk='#5B4632'):
        self.line([(x, y), (x - s * 0.1, y - s * 0.5), (x + s * 0.05, y - s * 0.8)], trunk, s * 0.12)
        for dx, dy, r in [(-0.35, -0.95, 0.42), (0.3, -1.0, 0.45), (0, -1.25, 0.45), (-0.05, -0.85, 0.4)]:
            self.circle(x + dx * s, y + dy * s, r * s, color)

    def tree_round(self, x, y, s, color, fruit=None):
        self.line([(x, y), (x, y - s * 0.6)], '#5B4632', s * 0.12)
        self.circle(x, y - s * 0.95, s * 0.55, color)
        if fruit:
            for _ in range(7):
                a = self.rng.uniform(0, math.tau)
                rr = self.rng.uniform(0, s * 0.42)
                self.circle(x + math.cos(a) * rr, y - s * 0.95 + math.sin(a) * rr, s * 0.07, fruit)

    def pine(self, x, y, h, color):
        self.rect(x - h * 0.04, y - h * 0.2, x + h * 0.04, y, '#4A3A2A')
        for k in range(3):
            yy = y - h * 0.2 - k * h * 0.25
            w = h * (0.32 - k * 0.07)
            self.poly([(x - w, yy), (x + w, yy), (x, yy - h * 0.45)], color)

    def white_house(self, x, y, w, h, wall='#F7F4EE', door='#1C6FB8', dome=False):
        self.rect(x, y - h, x + w, y, wall)
        self.rect(x + w * 0.4, y - h * 0.55, x + w * 0.6, y, door, r=w * 0.08)
        self.rect(x + w * 0.12, y - h * 0.8, x + w * 0.28, y - h * 0.6, door)
        if dome:
            self.ellipse(x + w * 0.2, y - h - w * 0.32, x + w * 0.8, y - h + w * 0.28, wall)

    def medina(self, x0, x1, y, wall='#F7F4EE', door='#1C6FB8', hmin=50, hmax=110):
        x = x0
        while x < x1:
            w = self.rng.uniform(55, 95)
            h = self.rng.uniform(hmin, hmax)
            self.white_house(x, y - self.rng.uniform(0, 25), w, h, wall, door, dome=self.rng.random() < 0.25)
            x += w * 0.85

    def minaret_square(self, x, y, w, h, color='#C9A26B', shade='#A9824F'):
        self.rect(x, y - h, x + w, y, color)
        self.rect(x + w * 0.7, y - h, x + w, y, shade)
        self.rect(x + w * 0.12, y - h - h * 0.22, x + w * 0.88, y - h, color)
        self.rect(x + w * 0.3, y - h - h * 0.36, x + w * 0.7, y - h - h * 0.22, color)
        self.ellipse(x + w * 0.3, y - h - h * 0.46, x + w * 0.7, y - h - h * 0.28, color)
        for k in range(3):
            yy = y - h * (0.3 + k * 0.25)
            self.rect(x + w * 0.4, yy - h * 0.08, x + w * 0.6, yy, '#6B4E2E')
        for k in range(6):
            cx = x + w * (0.05 + k * 0.17)
            self.rect(cx, y - h - h * 0.05, cx + w * 0.1, y - h, color)

    def crenel_wall(self, x0, x1, y, h, color, step=26):
        self.rect(x0, y - h, x1, y, color)
        x = x0
        while x < x1 - step * 0.4:
            self.rect(x, y - h - step * 0.45, x + step * 0.55, y - h, color)
            x += step

    def round_tower(self, x, y, w, h, color, shade):
        self.rect(x, y - h, x + w, y, color)
        self.rect(x + w * 0.65, y - h, x + w, y, shade)
        self.crenel_wall(x - w * 0.08, x + w * 1.08, y - h + 1, 14, color, step=w / 4)

    def amphitheater(self, cx, y, w, h, color='#D2A86E', shade='#B88B52', dark='#7A5532'):
        self.rect(cx - w / 2, y - h, cx + w / 2, y, color)
        self.rect(cx + w * 0.2, y - h, cx + w / 2, y, shade)
        rows = 3
        for r in range(rows):
            yy = y - h + r * h / rows
            n = 14
            for i in range(n):
                ax = cx - w / 2 + (i + 0.25) * w / n
                aw = w / n * 0.5
                ah = h / rows * 0.62
                self.rect(ax, yy + h / rows * 0.25, ax + aw, yy + h / rows * 0.25 + ah, dark, r=aw * 0.5)
            self.rect(cx - w / 2, yy, cx + w / 2, yy + 5, shade)

    def columns(self, x, y, n, spacing, h, color='#E2CDA4', shade='#C4A97C', roof=True):
        for i in range(n):
            cx = x + i * spacing
            self.rect(cx, y - h, cx + spacing * 0.32, y, color)
            self.rect(cx + spacing * 0.22, y - h, cx + spacing * 0.32, y, shade)
            self.rect(cx - spacing * 0.06, y - h - 10, cx + spacing * 0.38, y - h, color)
        self.rect(x - spacing * 0.15, y - 6, x + (n - 1) * spacing + spacing * 0.5, y + 6, shade)
        if roof:
            x0, x1 = x - spacing * 0.15, x + (n - 1) * spacing + spacing * 0.5
            self.rect(x0, y - h - 34, x1, y - h - 10, color)
            self.poly([(x0, y - h - 34), (x1, y - h - 34), ((x0 + x1) / 2, y - h - 34 - (x1 - x0) * 0.16)], color)

    def lighthouse(self, x, y, h, color='#F5F1E8', band='#C8102E'):
        w0, w1 = h * 0.16, h * 0.09
        self.poly([(x - w0, y), (x + w0, y), (x + w1, y - h), (x - w1, y - h)], color)
        for k in range(3):
            t0, t1 = 0.2 + k * 0.25, 0.3 + k * 0.25
            a0, a1 = w0 + (w1 - w0) * t0, w0 + (w1 - w0) * t1
            self.poly([(x - a0, y - h * t0), (x + a0, y - h * t0), (x + a1, y - h * t1), (x - a1, y - h * t1)], band)
        self.rect(x - w1 * 1.3, y - h - h * 0.12, x + w1 * 1.3, y - h, '#2E3440')
        self.circle(x, y - h - h * 0.06, w1 * 0.7, '#FFE08A')
        self.poly([(x - w1 * 1.4, y - h - h * 0.12), (x + w1 * 1.4, y - h - h * 0.12), (x, y - h - h * 0.25)], band)

    def boat(self, x, y, s, hull='#1C6FB8', sail='#FFFFFF'):
        self.poly([(x - s, y - s * 0.25), (x + s, y - s * 0.25), (x + s * 0.7, y), (x - s * 0.7, y)], hull)
        self.line([(x, y - s * 0.25), (x, y - s * 1.4)], '#3B2F2F', s * 0.06)
        self.poly([(x + s * 0.05, y - s * 1.35), (x + s * 0.05, y - s * 0.35), (x + s * 0.75, y - s * 0.35)], sail)

    def ghorfas(self, x, y, cols, rows, cw, ch, color='#D9A066', shade='#B57D45', door='#5C3A1E'):
        for r in range(rows):
            for c in range(cols):
                if r == rows - 1 and c in (0, cols - 1):
                    continue
                cx = x + c * cw
                cy = y - r * ch
                self.rect(cx, cy - ch, cx + cw - 3, cy, color)
                self.ellipse(cx, cy - ch - cw * 0.35, cx + cw - 3, cy - ch + cw * 0.35, color)
                self.rect(cx + cw * 0.32, cy - ch * 0.55, cx + cw * 0.62, cy - 2, door, r=cw * 0.12)
            self.rect(x, y - r * ch - 4, x + cols * cw - 3, y - r * ch, shade)

    def skyline(self, x0, x1, y, color, win=(255, 236, 170, 150), hmin=80, hmax=230):
        x = x0
        while x < x1:
            w = self.rng.uniform(40, 80)
            h = self.rng.uniform(hmin, hmax)
            self.rect(x, y - h, x + w, y, color)
            for wy in range(int(y - h + 12), int(y - 10), 18):
                for wx in range(int(x + 8), int(x + w - 10), 14):
                    if self.rng.random() < 0.45:
                        self.rect(wx, wy, wx + 6, wy + 8, win)
            x += w + self.rng.uniform(2, 10)

    def camel(self, x, y, s, color='#3A2A1E'):
        self.ellipse(x - s * 0.6, y - s * 1.05, x + s * 0.5, y - s * 0.55, color)
        self.ellipse(x - s * 0.35, y - s * 1.3, x + s * 0.15, y - s * 0.85, color)
        self.line([(x + s * 0.45, y - s * 0.8), (x + s * 0.8, y - s * 1.2), (x + s * 1.0, y - s * 1.15)], color, s * 0.14)
        for lx in (-0.45, -0.25, 0.2, 0.38):
            self.line([(x + s * lx, y - s * 0.65), (x + s * lx, y)], color, s * 0.08)

    def jar(self, x, y, s, color='#B5532F', deco='#F2E3C6'):
        self.ellipse(x - s * 0.5, y - s * 1.1, x + s * 0.5, y, color)
        self.rect(x - s * 0.2, y - s * 1.35, x + s * 0.2, y - s * 0.95, color)
        self.rect(x - s * 0.27, y - s * 1.4, x + s * 0.27, y - s * 1.32, color)
        self.rect(x - s * 0.45, y - s * 0.65, x + s * 0.45, y - s * 0.58, deco)
        self.rect(x - s * 0.42, y - s * 0.48, x + s * 0.42, y - s * 0.44, deco)

    def field_rows(self, y0, colors, n=14):
        for i in range(n):
            t0 = i / n
            t1 = (i + 1) / n
            ya = y0 + (H - y0) * t0 ** 1.6
            yb = y0 + (H - y0) * t1 ** 1.6
            self.rect(0, ya, W, yb + 1, colors[i % len(colors)])

    def flowers(self, y0, y1, colors, n=160):
        for _ in range(n):
            x = self.rng.uniform(0, W)
            y = self.rng.uniform(y0, y1)
            r = 2 + (y - y0) / (y1 - y0 + 1) * 6
            self.circle(x, y, r, self.rng.choice(colors))

    def finish(self, name):
        img = self.img.resize((W, H), Image.LANCZOS).convert('RGB')
        # léger grain + vignette inférieure pour la lisibilité des textes
        overlay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        od = ImageDraw.Draw(overlay)
        for y in range(int(H * 0.55), H):
            a = int(110 * max(0.0, (y - H * 0.55) / (H * 0.45)) ** 1.6)
            od.line([(0, y), (W, y)], fill=(8, 18, 32, a))
        img = Image.alpha_composite(img.convert('RGBA'), overlay).convert('RGB')
        noise = Image.effect_noise((W, H), 9).convert('RGB')
        img = Image.blend(img, noise, 0.035)
        os.makedirs(OUT, exist_ok=True)
        img.save(os.path.join(OUT, f'{name}.jpg'), quality=86, optimize=True, progressive=True)


# ---------------------------------------------------------------------------
# Une composition par gouvernorat
# ---------------------------------------------------------------------------

def tunis():
    s = Scene('#7FB3E3', '#F6D7B0', 1)
    s.sun(950, 170, 55)
    s.clouds(2)
    s.mountains(470, 60, 130, '#8E9BB5', n=4)
    s.sea(470, '#3D7EC2', '#1E4E86', y1=560)
    s.skyline(40, 520, 560, '#4A5568', hmin=90, hmax=210)
    s.medina(470, 1200, 600, hmin=60, hmax=120)
    s.minaret_square(760, 560, 46, 190, '#E8D9BC', '#CDBA96')
    s.ground(600, '#D9C9A8')
    s.palm(120, 720, 220)
    s.palm(1110, 730, 200, lean=-0.15)
    s.finish('tunis')


def ariana():
    s = Scene('#9CCBF0', '#FBE3E6', 2)
    s.sun(240, 160, 50, '#FFF1C1')
    s.clouds(3)
    s.hills(500, 70, '#9DBF8E', freq=0.8)
    s.skyline(600, 1150, 520, '#6B7A8F', hmin=70, hmax=170)
    s.hills(560, 50, '#6FA35B', freq=1.1, phase=2)
    s.ground(600, '#5E9447')
    s.flowers(590, 750, ['#E84A7F', '#F27BA4', '#C2185B', '#FFFFFF', '#F8BBD0'], n=420)
    for x in (120, 330, 520):
        s.tree_round(x, 640, 70, '#3F7A34')
    s.finish('ariana')


def ben_arous():
    s = Scene('#86B9E8', '#F3D9B5', 3)
    s.sun(980, 150, 48)
    # Djebel Boukornine (double sommet)
    s.poly([(250, 520), (420, 250), (480, 300), (560, 230), (780, 520)], '#7C8A6E')
    s.poly([(420, 250), (480, 300), (560, 230), (520, 330), (460, 340)], '#93A383')
    s.hills(540, 40, '#A7B48F', freq=0.6)
    s.skyline(0, 1200, 600, '#56606E', hmin=60, hmax=150)
    s.ground(600, '#BFA986')
    s.sea(640, '#3B82C4', '#1D4F86')
    s.olive(1080, 740, 90)
    s.finish('ben_arous')


def manouba():
    s = Scene('#A8D1F2', '#F9E7C4', 4)
    s.sun(860, 170, 52)
    s.clouds(2)
    s.hills(480, 40, '#B7C98F', freq=0.5)
    # palais beylical (arcades)
    s.rect(330, 400, 870, 560, '#F1E6D0')
    for i in range(9):
        x = 360 + i * 56
        s.rect(x, 450, x + 34, 560, '#B28B5E', r=17)
    s.rect(320, 385, 880, 405, '#D8C7A6')
    s.ellipse(560, 300, 640, 400, '#F1E6D0')
    s.ground(560, '#9FBF6B')
    s.field_rows(560, ['#9FBF6B', '#B7CF7E', '#8DB25A'])
    s.olive(120, 720, 90)
    s.olive(1080, 730, 100)
    s.finish('manouba')


def nabeul():
    s = Scene('#7EC4EA', '#FCE3BF', 5)
    s.sun(1000, 150, 50)
    s.sea(430, '#2C8BD0', '#18609E', y1=520)
    s.medina(0, 500, 520, hmin=50, hmax=90)
    s.ground(520, '#E6C79A')
    for i, x in enumerate([560, 660, 760, 860, 960]):
        s.tree_round(x, 600 + (i % 2) * 15, 80, '#2F7D32', fruit='#FF9800')
    s.jar(150, 720, 120)
    s.jar(300, 735, 90, color='#2F6DB5')
    s.jar(420, 728, 105, color='#C46A2B')
    s.finish('nabeul')


def zaghouan():
    s = Scene('#8FC1E6', '#EFE0C6', 6)
    s.sun(260, 140, 45)
    s.mountains(560, 200, 300, '#6E7F5A', n=3)
    s.mountains(580, 80, 140, '#87986C', n=5)
    # Temple des eaux
    s.columns(430, 600, 6, 64, 140)
    s.ground(600, '#C9B48C')
    s.rect(380, 600, 820, 640, '#6FA7C9', r=8)
    s.pine(130, 720, 200, '#3D5E3A')
    s.pine(1080, 720, 220, '#3D5E3A')
    s.finish('zaghouan')


def bizerte():
    s = Scene('#73B6E6', '#FFE0B2', 7)
    s.sun(900, 200, 60, '#FFD58A')
    s.sea(380, '#2A7EC8', '#164C88', y1=750)
    # Vieux port : quais et maisons
    s.rect(0, 380, 1200, 420, '#E9DCC3')
    s.medina(0, 1200, 400, hmin=70, hmax=130)
    s.round_tower(980, 400, 90, 170, '#CDB58C', '#B39A70')
    for x, y, sz in [(200, 560, 55), (420, 600, 65), (680, 545, 45), (860, 640, 75)]:
        s.boat(x, y, sz, hull=s.rng.choice(['#1C6FB8', '#E0533D', '#2E9E6B', '#F2B705']))
    s.finish('bizerte')


def beja():
    s = Scene('#8EC3EC', '#FBE9C0', 8)
    s.sun(300, 150, 55)
    s.clouds(3)
    s.hills(430, 80, '#8DAE5B', freq=0.7)
    s.hills(480, 60, '#A9C06A', freq=1.0, phase=1.5)
    s.field_rows(500, ['#E8C55C', '#DDB648', '#F0D27A', '#CFA43A'], n=16)
    s.olive(1050, 640, 80)
    s.finish('beja')


def jendouba():
    s = Scene('#86BFE8', '#E9F1D4', 9)
    s.sun(980, 140, 45)
    s.mountains(470, 120, 220, '#3E6B45', n=6)
    s.hills(520, 60, '#5C8E4E', freq=1.2)
    # Bulla Regia : colonnes et mosaïque
    s.columns(380, 620, 5, 70, 130, roof=False)
    s.ground(620, '#7FA65A')
    s.rect(330, 620, 740, 660, '#C9A979')
    for i in range(12):
        s.rect(340 + i * 33, 628, 360 + i * 33, 652, ['#8E3B2E', '#E3C28A', '#2F5D7C'][i % 3])
    s.pine(120, 720, 220, '#2F5233')
    s.pine(1050, 730, 240, '#2F5233')
    s.finish('jendouba')


def le_kef():
    s = Scene('#9BC4E6', '#F3D7AC', 10)
    s.sun(260, 160, 50)
    s.mountains(560, 150, 230, '#8C7B62', n=3)
    # Kasbah sur la colline
    s.poly([(350, 560), (520, 360), (760, 360), (920, 560)], '#A08A68')
    s.crenel_wall(480, 800, 370, 90, '#C9AE84', step=30)
    s.round_tower(470, 370, 50, 140, '#C9AE84', '#AE9268')
    s.round_tower(760, 370, 50, 130, '#C9AE84', '#AE9268')
    s.medina(250, 1000, 600, wall='#EEE6D6', hmin=40, hmax=80)
    s.ground(600, '#B49D74')
    s.finish('le_kef')


def siliana():
    s = Scene('#92C2E8', '#F2E2C4', 11)
    s.sun(1000, 150, 45)
    s.mountains(470, 120, 200, '#7D8C68', n=5)
    s.sea(470, '#4E9CC9', '#2F6F9C', waves=False, y1=560)
    # barrage
    s.poly([(0, 470), (380, 470), (420, 600), (0, 600)], '#B6B0A2')
    s.rect(0, 455, 380, 472, '#9E978A')
    s.hills(600, 40, '#A8B67A', freq=0.9)
    s.ground(640, '#C5B37C')
    s.field_rows(640, ['#C5B37C', '#D6C38C', '#B9A66D'], n=8)
    s.olive(900, 720, 80)
    s.olive(1080, 730, 95)
    s.finish('siliana')


def sousse():
    s = Scene('#5EB2EA', '#FFE5B4', 12)
    s.sun(1030, 150, 55)
    s.sea(500, '#1F8FD6', '#0F5C9A')
    s.ground(560, '#F0D9A8')
    s.poly([(0, 480), (700, 480), (760, 560), (0, 560)], '#E9DCC3')
    # Ribat : enceinte + tour Nador
    s.crenel_wall(80, 560, 500, 110, '#D6B98A', step=28)
    s.round_tower(400, 390, 80, 170, '#D6B98A', '#BC9D6E')
    s.rect(250, 440, 290, 500, '#7A5532', r=20)
    s.palm(760, 650, 200)
    s.palm(880, 660, 170, lean=-0.2)
    s.finish('sousse')


def monastir():
    s = Scene('#6CB8EC', '#FFE8C2', 13)
    s.sun(220, 150, 50)
    s.sea(470, '#2193DA', '#0E5A99')
    s.rect(300, 470, 1200, 560, '#ECD9B0')
    s.crenel_wall(420, 1000, 500, 120, '#E2C590', step=26)
    s.round_tower(780, 380, 70, 200, '#E2C590', '#C8A971')
    s.round_tower(480, 420, 60, 130, '#E2C590', '#C8A971')
    s.ground(560, '#F2DDAE')
    s.boat(180, 640, 60, hull='#E0533D')
    s.palm(1100, 740, 220, lean=-0.15)
    s.finish('monastir')


def mahdia():
    s = Scene('#F7B267', '#FCE8C8', 14)
    s.sun(600, 250, 70, '#FFF0C8')
    s.ground(560, '#E3BF86')
    # El Jem
    s.amphitheater(600, 560, 760, 270)
    s.olive(110, 720, 100)
    s.olive(1100, 730, 110)
    s.finish('mahdia')


def sfax():
    s = Scene('#7DBCE8', '#FFE6BE', 15)
    s.sun(1000, 160, 50)
    s.sea(420, '#2C86C9', '#1A5D97', y1=520)
    s.skyline(0, 420, 430, '#5B6573', hmin=60, hmax=150)
    s.crenel_wall(420, 900, 470, 90, '#C9A56C', step=28)
    s.rect(620, 410, 680, 470, '#6B4A2A', r=30)
    s.round_tower(860, 470, 60, 150, '#C9A56C', '#AE8B54')
    s.ground(520, '#D9C08F')
    for i in range(9):
        s.olive(80 + i * 130, 680 + (i % 2) * 40, 70 + (i % 3) * 10)
    s.finish('sfax')


def kairouan():
    s = Scene('#F4C07A', '#FBEAD0', 16)
    s.sun(900, 170, 55, '#FFF2CF')
    s.ground(560, '#D7B27C')
    s.crenel_wall(150, 1050, 560, 120, '#D8B57E', step=30)
    s.minaret_square(250, 560, 120, 260)
    for x in (520, 700):
        s.rect(x, 440, x + 140, 560, '#D8B57E')
        s.ellipse(x + 20, 360, x + 120, 470, '#E5C792')
    s.rect(880, 440, 1000, 560, '#D8B57E')
    s.ellipse(895, 380, 985, 470, '#E5C792')
    for i in range(10):
        s.rect(170 + i * 88, 490, 190 + i * 88, 540, '#8A6236', r=10)
    s.finish('kairouan')


def kasserine():
    s = Scene('#86B6E0', '#EEDCC0', 17)
    s.sun(240, 150, 45)
    # Jebel Chambi
    s.poly([(350, 520), (720, 170), (1150, 520)], '#6F7660')
    s.poly([(720, 170), (790, 260), (760, 300), (700, 250)], '#E9E7E2')
    s.mountains(540, 60, 120, '#8F8C6E', n=6)
    s.ground(600, '#C8B188')
    # Sbeïtla (capitole)
    s.columns(100, 620, 4, 70, 150)
    s.pine(1040, 720, 200, '#41583B')
    s.finish('kasserine')


def sidi_bouzid():
    s = Scene('#8CC5EE', '#FAE7C3', 18)
    s.sun(950, 160, 55)
    s.clouds(2)
    s.hills(480, 30, '#B9B27E', freq=0.5)
    s.field_rows(500, ['#B8C96A', '#9FB55A', '#D6C580', '#A4B865'], n=14)
    for i in range(6):
        s.olive(100 + i * 200, 600 + (i % 2) * 30, 60)
    s.white_house(820, 560, 120, 80)
    s.finish('sidi_bouzid')


def gabes():
    s = Scene('#7FC0E8', '#FCE2BC', 19)
    s.sun(1000, 150, 50)
    s.sea(420, '#2D8DCC', '#1A6099', y1=500)
    s.ground(500, '#CBA977')
    for x in range(40, 1200, 110):
        s.palm(x, 520 + s.rng.uniform(0, 40), s.rng.uniform(150, 230), '#2E5A3A', lean=s.rng.uniform(-0.2, 0.2))
    # Matmata : maison troglodyte
    s.ellipse(330, 590, 870, 740, '#B98B57')
    s.ellipse(380, 610, 820, 730, '#8E6538')
    s.rect(560, 640, 640, 720, '#4E3520', r=40)
    s.finish('gabes')


def medenine():
    s = Scene('#64B9EC', '#FFE9C7', 20)
    s.sun(240, 150, 50)
    s.sea(460, '#14A1D6', '#0B6EA3', y1=620)
    s.ground(560, '#F0DDB3')
    s.poly([(0, 500), (1200, 520), (1200, 560), (0, 560)], '#F0DDB3')
    # mosquée de Djerba blanche
    s.white_house(500, 560, 200, 120, dome=True)
    s.minaret_square(720, 560, 40, 160, '#F7F4EE', '#E3DDD0')
    s.white_house(380, 560, 110, 80)
    s.palm(200, 720, 230)
    s.palm(1000, 720, 210, lean=-0.2)
    s.ghorfas(840, 700, 4, 1, 60, 60)
    s.finish('medenine')


def tataouine():
    s = Scene('#F2A65A', '#FDE3BC', 21)
    s.sun(950, 180, 60, '#FFF0C8')
    s.mountains(520, 100, 170, '#B97C4B', n=4)
    s.ground(560, '#D79B61')
    s.ghorfas(220, 680, 9, 4, 84, 70)
    s.finish('tataouine')


def gafsa():
    s = Scene('#8BBDE6', '#F4D9B2', 22)
    s.sun(240, 160, 48)
    # canyon (Tamerza / Mides)
    s.poly([(0, 300), (300, 330), (420, 420), (420, 750), (0, 750)], '#A86B3C')
    s.poly([(0, 380), (280, 400), (360, 470), (360, 750), (0, 750)], '#8E5631')
    s.poly([(1200, 280), (860, 320), (760, 430), (760, 750), (1200, 750)], '#B07444')
    s.poly([(1200, 380), (900, 400), (820, 480), (820, 750), (1200, 750)], '#935B33')
    s.ground(640, '#6A9BB8')
    # cascade
    s.rect(560, 420, 620, 650, (220, 240, 255, 220))
    s.palm(470, 700, 170)
    s.palm(700, 710, 150, lean=-0.2)
    s.finish('gafsa')


def tozeur():
    s = Scene('#F7A35C', '#FFE1E8', 23)
    s.sun(600, 300, 70, '#FFF3D6')
    # chott el Jérid (lac salé)
    s.sea(470, '#F3D5D9', '#E7C3C9', waves=False)
    for _ in range(30):
        x = s.rng.uniform(0, 1200)
        y = s.rng.uniform(480, 740)
        s.line([(x, y), (x + s.rng.uniform(40, 120), y)], (255, 255, 255, 140), 2)
    for x in range(0, 1200, 70):
        s.palm(x, 480 + s.rng.uniform(-5, 5), s.rng.uniform(120, 190), '#3A2E2A', lean=s.rng.uniform(-0.2, 0.2))
    # brique ocre (motifs de la médina d'Ouled el Hadef)
    s.rect(80, 600, 380, 750, '#C38B52')
    for r in range(5):
        for c in range(10):
            if (r + c) % 2 == 0:
                s.rect(95 + c * 28, 615 + r * 26, 110 + c * 28, 630 + r * 26, '#8E5A2C')
    s.finish('tozeur')


def kebili():
    s = Scene('#F6B26B', '#FFE7C4', 24)
    s.sun(950, 200, 60, '#FFF2D0')
    s.dunes(470, 50, '#E9B675', freq=1.1)
    s.dunes(540, 60, '#E0A35E', freq=1.6, phase=1)
    s.dunes(630, 70, '#D3904B', freq=0.9, phase=2.2)
    s.camel(380, 620, 90)
    s.camel(520, 640, 80)
    s.camel(640, 660, 75)
    s.palm(1080, 700, 180)
    s.finish('kebili')


ALL = [tunis, ariana, ben_arous, manouba, nabeul, zaghouan, bizerte, beja, jendouba, le_kef, siliana,
       sousse, monastir, mahdia, sfax, kairouan, kasserine, sidi_bouzid, gabes, medenine, tataouine,
       gafsa, tozeur, kebili]

if __name__ == '__main__':
    for f in ALL:
        f()
        print('ok', f.__name__)
