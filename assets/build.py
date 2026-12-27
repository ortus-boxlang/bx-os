#!/usr/bin/env python3
"""Generates the BxOS brand images from the official logo package (assets/brand/bxos/, "B4 Precision", see assets/brand/README.md).
The package's SVG masters and PNG exports are used as they are; this script only copies them to the paths BxOS reads and draws the two
bar plates around the mark. Run: python3 assets/build.py && node assets/render.js
Palette (the package): mint #00FF78, cyan #00DBFF, midnight #080F1C, white #FFFFFF."""
import os, re, shutil
os.chdir(os.path.dirname(os.path.abspath(__file__)))
PKG = 'brand/bxos'
MINT, CYAN, MIDNIGHT = "#00FF78", "#00DBFF", "#080F1C"

def read(path):
	return open(os.path.join(PKG, path)).read()

# The mark: the three paths of the monogram in its own 273 x 228 units (from the icon master), so the plates can place it at any size.
ICON = read('SVG/icons/bxos-icon-gradient-dark.svg')
MARK_PATHS = ''.join(re.findall(r'<path d="[^"]+"/>', ICON))
MARK_W, MARK_H = 273, 228

def mark(x, y, width, fill):
	s = width / MARK_W
	return f'<g transform="translate({x:.2f} {y:.2f}) scale({s:.5f})" fill="{fill}">{MARK_PATHS}</g>'

# app icon: the package's icon master (square, transparent, the mark centred). The PNG sizes are the package's own exports.
os.makedirs('icons', exist_ok=True)
open('icons/bxos.svg', 'w').write(ICON.replace('aria-label="bxos-icon-gradient-dark"', 'aria-label="BxOS"').replace('<title>bxos-icon-gradient-dark</title>', '<title>BxOS</title>'))
for size in (16, 24, 32, 48, 64, 128, 256):
	shutil.copyfile(os.path.join(PKG, f'PNG/icons/bxos-icon-gradient-dark-{size}.png'), f'icons/{size}.png')

# Bar plates (the hybrid style: plates only on the logo button and on the Launchpad grid in the dock). A midnight rounded tile with a gradient
# outline and a soft halo (stacked low-opacity rounded squares, no SVG filters) so the plate stays visible on dark and Retro bars. Rendered to
# PNG by render.js.
def plate_svg(inner, label):
	return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" role="img" aria-label="' + label + '">'
		f'<defs><linearGradient id="pg" x1="6" y1="6" x2="58" y2="58" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{MINT}"/><stop offset="1" stop-color="{CYAN}"/></linearGradient>'
		f'<linearGradient id="mg" x1="0" y1="0" x2="{MARK_W}" y2="0" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{MINT}"/><stop offset="1" stop-color="{CYAN}"/></linearGradient></defs>'
		'<rect x="1" y="1" width="62" height="62" rx="18" fill="url(#pg)" opacity=".16"/>'
		'<rect x="3" y="3" width="58" height="58" rx="16" fill="url(#pg)" opacity=".26"/>'
		f'<rect x="5.5" y="5.5" width="53" height="53" rx="14" fill="{MIDNIGHT}" stroke="url(#pg)" stroke-width="2.4"/>' + inner + '</svg>\n')
GRID_SQ = ''.join(
	('<rect x="%.1f" y="%.1f" width="7.2" height="7.2" rx="2" fill="none" stroke="url(#pg)" stroke-width="1.5"/>' % (x + .75, y + .75)) if (r == 0 and k == 2)
	else ('<rect x="%.1f" y="%.1f" width="9" height="9" rx="2.4" fill="url(#pg)"/>' % (x, y))
	for r, y in enumerate((5, 19.5, 34)) for k, x in enumerate((5, 19.5, 34)))
PLATE_GRID = plate_svg('<g transform="translate(14 14) scale(.75)">' + GRID_SQ + '</g>', 'Apps')
PLATE_W = 34
PLATE_LOGO = plate_svg(mark((64 - PLATE_W) / 2, (64 - PLATE_W * MARK_H / MARK_W) / 2, PLATE_W, 'url(#mg)'), 'BxOS menu')
os.makedirs('icons/plates', exist_ok=True)
open('icons/plates/bxos-grid.svg', 'w').write(PLATE_GRID)
open('icons/plates/bxos-menu.svg', 'w').write(PLATE_LOGO)

# logo: the horizontal lockup for dark backgrounds (white wordmark), centred on a 720 x 200 canvas
H_DARK = read('SVG/horizontal/bxos-horizontal-gradient-dark.svg')
inner = H_DARK[H_DARK.index('>') + 1:H_DARK.rindex('</svg>')]
h = 184; w = h * 609 / 212
open('logo.svg', 'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 720 200" width="720" height="200" role="img" aria-label="BxOS">'
	f'<svg x="{(720 - w) / 2:.2f}" y="8" width="{w:.2f}" height="{h}" viewBox="0 0 609 212">{inner}</svg></svg>\n')
# The wallpapers are photographs made per theme (assets/wallpapers/<theme>.jpg, see assets/wallpapers/README.md), not drawn here.
