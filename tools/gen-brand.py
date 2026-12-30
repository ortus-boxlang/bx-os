#!/usr/bin/env python3
"""Makes the brand rasters BxOS ships from the official logo package (assets/brand/bxos/, see assets/brand/README.md). Every picture is the
package's own PNG export, scaled down with Lanczos; nothing is redrawn. Run when the logo package changes:
    python3 tools/gen-brand.py       (needs Pillow)
Writes:
    assets/plymouth/logo.png          the boot splash mark (the symbol, 240 px wide)
    assets/plymouth/header-logo.png   the disk password screen's corner logo (the horizontal lockup, 300 px wide)
    assets/login/logo-for-dark.png    the login screen logo on dark themes (white wordmark), 889 x 277
    assets/login/logo-for-light.png   the same on light themes (midnight wordmark)
    website/assets/favicon.png           the site icon, 256 px
    website/assets/bxos-logo.svg         the site logo (the horizontal lockup for dark backgrounds)
    website/assets/bxos-icon.svg         the icon master
    website/docs/brand/bxos-banner.png        the README banner: the lockup with the tagline on white with soft colour corners"""
import os, shutil
from PIL import Image, ImageDraw, ImageFilter
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PKG = os.path.join(root, 'assets/brand/bxos')

def png(path):
	im = Image.open(os.path.join(PKG, 'PNG', path)).convert('RGBA')
	return im.crop(im.getbbox())

def fit(im, w, h):
	"""im scaled to fit inside w x h (never up), centred on a transparent canvas of exactly w x h."""
	s = min(w / im.size[0], h / im.size[1], 1)
	im = im.resize((round(im.size[0] * s), round(im.size[1] * s)), Image.LANCZOS)
	out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
	out.paste(im, ((w - im.size[0]) // 2, (h - im.size[1]) // 2), im)
	return out

def width(im, w):
	return im.resize((w, round(w * im.size[1] / im.size[0])), Image.LANCZOS)

def save(im, rel):
	path = os.path.join(root, rel)
	os.makedirs(os.path.dirname(path), exist_ok=True)
	im.save(path, optimize=True)
	print(rel, im.size)

save(width(png('symbols/bxos-symbol-gradient-dark-1024.png'), 240), 'assets/plymouth/logo.png')
save(width(png('horizontal/bxos-horizontal-gradient-dark-2560.png'), 300), 'assets/plymouth/header-logo.png')
save(fit(png('horizontal/bxos-horizontal-gradient-dark-2560.png'), 889, 277), 'assets/login/logo-for-dark.png')
save(fit(png('horizontal/bxos-horizontal-gradient-light-2560.png'), 889, 277), 'assets/login/logo-for-light.png')
save(Image.open(os.path.join(PKG, 'PNG/icons/bxos-icon-gradient-dark-256.png')).convert('RGBA'), 'website/assets/favicon.png')
shutil.copyfile(os.path.join(PKG, 'SVG/horizontal/bxos-horizontal-gradient-dark.svg'), os.path.join(root, 'website/assets/bxos-logo.svg'))
shutil.copyfile(os.path.join(PKG, 'SVG/icons/bxos-icon-gradient-dark.svg'), os.path.join(root, 'website/assets/bxos-icon.svg'))

# the README banner: white, two soft colour corners, the tagline lockup for light backgrounds in the middle
W, H = 2172, 724
bg = Image.new('RGB', (W, H), (250, 252, 253))
for box, colour in (((-420, -520, 420, 160), (120, 240, 210)), ((W - 520, H - 180, W + 380, H + 620), (110, 220, 250))):
	m = Image.new('L', (W, H), 0)
	ImageDraw.Draw(m).ellipse(box, fill=150)
	bg.paste(Image.new('RGB', (W, H), colour), (0, 0), m.filter(ImageFilter.GaussianBlur(40)))  # colour through a blurred mask: no dark fringe
lockup = fit(png('horizontal/bxos-horizontal-tagline-gradient-light-2560.png'), 1700, 520)
bg.paste(lockup, ((W - lockup.size[0]) // 2, (H - lockup.size[1]) // 2), lockup)
save(bg, 'website/docs/brand/bxos-banner.png')
