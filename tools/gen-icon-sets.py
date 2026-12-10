#!/usr/bin/env python3
"""Generates the icon sets drawn by BxOS from the glyph map (tools/icon-glyphs.json): `bxos` (static colours, the BxOS tile of
tools/gen-icon-theme.py) and `glasswork` (frosted glass tiles, colour placeholders filled from the active theme).

    python3 tools/gen-icon-sets.py [--out DIR]     writes DIR/bxos/scalable/apps/NAME.svg and DIR/glasswork/NAME.svg.tpl (default assets/icons/sets)

Glyphs are Phosphor (MIT, assets/icons/phosphor) and Simple Icons (CC0, assets/icons/glyphs/simple-icons). The placeholders of a
`.svg.tpl` are the role names Omarchy's templates use (icon_main, icon_paper, ...) so every set is filled the same way (IconRecolor).
Copyright Ortus Solutions and Luis Majano. Apache License 2.0."""
import json, math, os, re, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SI = os.path.join(root, 'assets/icons/glyphs/simple-icons')
PH = os.path.join(root, 'assets/icons/phosphor')
# the tile colours of tools/gen-icon-theme.py: category -> (top, bottom, glow)
CATS = {
	'develop': ('#22d67c', '#00833c', '#00ff78'),
	'system': ('#1bbdea', '#0762c4', '#00dbff'),
	'look': ('#b682ea', '#7640c8', '#ca9ee6'),
	'control': ('#7f9cea', '#4a5fc4', '#8caaee'),
	'utility': ('#f0a43c', '#cf5f2a', '#ffd27a'),
	'alert': ('#ff7479', '#d0344f', '#ff7a85'),
}
# the glyph map has twelve categories, the BxOS tile has six colours
TILE = {'develop': 'develop', 'system': 'system', 'look': 'look', 'control': 'control', 'utility': 'utility', 'alert': 'alert',
	'ai': 'look', 'office': 'control', 'media': 'alert', 'game': 'develop', 'social': 'system', 'web': 'system'}


def superellipse(n=5, r=49, c=50, per=24):
	"""The outline of the BxOS tile as an SVG path on a 100 box."""
	pts = []
	for i in range(per * 4):
		t = 2 * math.pi * i / (per * 4)
		ct, st = math.cos(t), math.sin(t)
		pts.append('%.1f,%.1f' % (c + r * math.copysign(abs(ct) ** (2 / n), ct), c + r * math.copysign(abs(st) ** (2 / n), st)))
	return 'M' + ' L'.join(pts) + 'Z'


def paths_of(svg):
	"""Returns [(d, is_faded)] for every path of an SVG text."""
	return [(m.group(1), 'opacity' in m.group(2)) for m in re.finditer(r'<path[^>]*?\sd="([^"]+)"([^>]*?)/?>', svg)]


def glyph(icon):
	"""Returns ([(d, faded)], box) for a glyph-map entry: the Phosphor duotone paths on 256, or the Simple Icons path on 24."""
	if icon['kind'] == 'si':
		return paths_of(open(os.path.join(SI, icon['glyph'] + '.svg')).read()), 24
	return paths_of(open(os.path.join(PH, icon['glyph'] + '-duotone.svg')).read()), 256


def bxos_svg(icon):
	"""The BxOS tile (style A) with the glyph in white."""
	ps, box = glyph(icon)
	inner = '<g transform="scale(%.5f)">%s</g>' % (256 / box, ''.join('<path d="%s"%s/>' % (d, ' opacity=".35"' if f else '') for d, f in ps))
	top, bot, glow = CATS[TILE[icon['category']]]
	s = 56 / 256
	return ('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 100 100" width="256" height="256">'
		'<defs><path id="t" d="%s"/><linearGradient id="v" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
		'<radialGradient id="g" cx="50" cy="104" r="62" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="%s" stop-opacity=".6"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>'
		'<linearGradient id="gl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".30"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/></linearGradient>'
		'<linearGradient id="r" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".65"/><stop offset=".45" stop-color="#fff" stop-opacity=".08"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>'
		'<g id="p">%s</g></defs><use xlink:href="#t" fill="url(#v)"/><use xlink:href="#t" fill="url(#g)"/><use xlink:href="#t" fill="url(#gl)"/>'
		'<use xlink:href="#t" fill="none" stroke="url(#r)" stroke-width="1.6"/>'
		'<g transform="translate(22 24.2) scale(%.5f)" fill="#000" opacity=".22"><use xlink:href="#p"/></g>'
		'<g transform="translate(22 22) scale(%.5f)" fill="#fff"><use xlink:href="#p"/></g></svg>\n'
		) % (superellipse(), top, bot, glow, glow, inner, s, s)


def glasswork_tpl(icon):
	"""The Glasswork template: a frosted glass tile and pane, the glyph in the paper colour, every colour a role placeholder."""
	ps, box = glyph(icon)
	s = 200 / box
	g = ''.join('<path d="%s" fill="{{ icon_paper }}"%s/>' % (d, ' opacity=".3"' if f else '') for d, f in ps)
	sh = g.replace('{{ icon_paper }}', '{{ icon_shadow }}')
	return '''<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
<!-- BxOS Glasswork. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->
<title>%(name)s</title>
<defs>
<linearGradient id="gw-base" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_main }}"/><stop offset="1" stop-color="{{ icon_shadow }}"/></linearGradient>
<linearGradient id="gw-gloss" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".5"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<radialGradient id="gw-glow" cx=".28" cy=".04" r=".95"><stop stop-color="{{ icon_main_end }}" stop-opacity=".7"/><stop offset="1" stop-color="{{ icon_main_end }}" stop-opacity="0"/></radialGradient>
<linearGradient id="gw-pane" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fff" stop-opacity=".30"/><stop offset="1" stop-color="#fff" stop-opacity=".06"/></linearGradient>
<filter id="gw-soft" x="-20%%" y="-20%%" width="140%%" height="140%%"><feGaussianBlur stdDeviation="16"/></filter>
<filter id="gw-gs" x="-20%%" y="-20%%" width="140%%" height="140%%"><feGaussianBlur stdDeviation="5"/></filter>
<clipPath id="gw-clip"><rect x="40" y="32" width="432" height="432" rx="116"/></clipPath>
</defs>
<rect x="56" y="78" width="400" height="400" rx="110" fill="{{ icon_shadow }}" opacity=".55" filter="url(#gw-soft)"/>
<rect x="40" y="32" width="432" height="432" rx="116" fill="url(#gw-base)"/>
<g clip-path="url(#gw-clip)"><rect x="40" y="32" width="432" height="432" fill="url(#gw-glow)"/><ellipse cx="256" cy="40" rx="300" ry="190" fill="url(#gw-gloss)" opacity=".55"/></g>
<rect x="41.5" y="33.5" width="429" height="429" rx="114.5" fill="none" stroke="#fff" stroke-opacity=".38" stroke-width="3"/>
<rect x="116" y="108" width="280" height="280" rx="84" fill="url(#gw-pane)" stroke="#fff" stroke-opacity=".45" stroke-width="3"/>
<g transform="translate(156 148) scale(%(s).4f)"><g opacity=".4" filter="url(#gw-gs)" transform="translate(0 %(dy).2f)">%(sh)s</g>%(g)s</g>
</svg>
''' % dict(name=icon['name'], s=s, dy=10 / s, sh=sh, g=g)


def main():
	"""Writes both sets, one icon per entry of the glyph map."""
	out = os.path.join(root, 'assets/icons/sets')
	if '--out' in sys.argv:
		out = sys.argv[sys.argv.index('--out') + 1]
	icons = json.load(open(os.path.join(root, 'tools/icon-glyphs.json')))['icons']
	for ic in icons:
		for rel, text in ((os.path.join('bxos/scalable/apps', ic['name'] + '.svg'), bxos_svg(ic)), (os.path.join('glasswork', ic['name'] + '.svg.tpl'), glasswork_tpl(ic))):
			p = os.path.join(out, rel)
			os.makedirs(os.path.dirname(p), exist_ok=True)
			open(p, 'w').write(text)
	print('wrote %d icons per set to %s' % (len(icons), out))


if __name__ == '__main__':
	main()
