#!/usr/bin/env python3
"""Génère le logo Tawsila (assets/images/logo.png, 1024x1024) : épingle de trajet + route."""
from PIL import Image, ImageDraw
N, S = 1024, 4
img = Image.new('RGBA', (N * S, N * S), (0, 0, 0, 0))
d = ImageDraw.Draw(img, 'RGBA')
top, bot = (14, 90, 138), (6, 52, 92)
mask = Image.new('L', img.size, 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, N * S, N * S], 230 * S, fill=255)
grad = Image.new('RGBA', img.size)
gd = ImageDraw.Draw(grad)
for y in range(N * S):
    t = y / (N * S)
    gd.line([(0, y), (N * S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
img.paste(grad, (0, 0), mask)
layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
def P(*pts): return [(x * S, y * S) for x, y in pts]
# route (perspective)
d.polygon(P((330, 900), (694, 900), (560, 560), (464, 560)), fill=(255, 255, 255, 45))
for y0, y1 in ((600, 650), (700, 770), (810, 890)):
    w0 = 8 + (y0 - 560) * 0.05; w1 = 8 + (y1 - 560) * 0.05
    d.polygon(P((512 - w0, y0), (512 + w0, y0), (512 + w1, y1), (512 - w1, y1)), fill=(255, 255, 255, 230))
# épingle
cx, cy, r = 512, 360, 190
d.ellipse(P((cx - r, cy - r), (cx + r, cy + r)), fill=(231, 76, 60, 255))
d.polygon(P((cx - r * 0.82, cy + r * 0.55), (cx + r * 0.82, cy + r * 0.55), (cx, cy + r * 1.75)), fill=(231, 76, 60, 255))
d.ellipse(P((cx - 78, cy - 78), (cx + 78, cy + 78)), fill=(255, 255, 255, 255))
# croissant + étoile stylisés dans le cercle blanc (clin d'œil au drapeau)
d.ellipse(P((cx - 52, cy - 52), (cx + 52, cy + 52)), fill=(231, 76, 60, 255))
d.ellipse(P((cx - 36, cy - 44), (cx + 60, cy + 44)), fill=(255, 255, 255, 255))
img.alpha_composite(layer)
img.resize((N, N), Image.LANCZOS).save('assets/images/logo.png')
