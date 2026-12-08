#!/usr/bin/env python3
"""Draws docs/brand/bxos-banner.png: the BxOS laptop, the name and the tagline on white with soft colour corners.
Run when the name or tagline changes:    python3 tools/gen-banner.py       (needs Pillow and the Inter font)"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 2172, 724
FONTS = '/usr/share/fonts/opentype/inter/'
TAGLINE = 'YOUR DEV OS. BEAUTIFUL BY DEFAULT.'
G1, G2, G3, DARK = (0, 255, 120), (0, 219, 255), (8, 124, 255), (14, 22, 36)

def gradient(size, stops):
	w, h = size
	im = Image.new('RGB', size)
	px = im.load()
	for x in range(w):
		t = x / max(1, w - 1) * (len(stops) - 1)
		i = min(int(t), len(stops) - 2); k = t - i
		c = tuple(round(stops[i][j] * (1 - k) + stops[i + 1][j] * k) for j in range(3))
		for y in range(h):
			px[x, y] = c
	return im

bg = Image.new('RGB', (W, H), (250, 252, 253))
for box, colour in (((-420, -520, 420, 160), (120, 240, 210)), ((W - 520, H - 180, W + 380, H + 620), (110, 220, 250))):
	m = Image.new('L', (W, H), 0)
	ImageDraw.Draw(m).ellipse(box, fill=150)
	bg.paste(Image.new('RGB', (W, H), colour), (0, 0), m.filter(ImageFilter.GaussianBlur(40)))  # colour pasted through a blurred mask: no dark fringe

laptop = Image.open(os.path.join(root, 'assets/brand/bxos-laptop.png')).convert('RGBA')
laptop = laptop.crop(laptop.getbbox())
laptop = laptop.resize((640, round(640 * laptop.size[1] / laptop.size[0])), Image.LANCZOS)
lx, ly = 250, (H - laptop.size[1]) // 2 - 30
shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
ImageDraw.Draw(shadow).ellipse((lx + 40, ly + laptop.size[1] + 8, lx + laptop.size[0] - 40, ly + laptop.size[1] + 50), fill=(40, 80, 160, 70))
shadow = shadow.filter(ImageFilter.GaussianBlur(14))
bg.paste(shadow, (0, 0), shadow)
bg.paste(laptop, (lx, ly), laptop)

big = ImageFont.truetype(FONTS + 'Inter-Black.otf', 330)
tx, ty = 960, 160
bx = 'Bx'
bw = int(big.getlength(bx))
d = ImageDraw.Draw(bg)
d.text((tx, ty), bx, font=big, fill=DARK)
osw = int(big.getlength('OS'))
mask = Image.new('L', (W, H), 0)
ImageDraw.Draw(mask).text((tx + bw, ty), 'OS', font=big, fill=255)
ramp = Image.new('RGB', (W, H))
ramp.paste(gradient((osw, H), [G1, G2, G3]), (tx + bw, 0))
bg.paste(ramp, (0, 0), mask)

small = ImageFont.truetype(FONTS + 'Inter-Bold.otf', 46)
x = tx + 8
for ch in TAGLINE:
	d.text((x, 560), ch, font=small, fill=(40, 52, 72))
	x += small.getlength(ch) + 7.5
bg.save(os.path.join(root, 'docs/brand/bxos-banner.png'), optimize=True)
