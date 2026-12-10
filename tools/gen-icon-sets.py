#!/usr/bin/env python3
"""Generates the BxOS icon set: one `.svg.tpl` template per icon name, every colour a placeholder that a theme fills in.

    python3 tools/gen-icon-sets.py [--out DIR] [--sheet FILE.html]

Writes DIR/bxos/NAME.svg.tpl (default assets/icons/sets), DIR/bxos/aliases.json and, with --sheet, an HTML contact sheet of the set in three
sample themes (a development aid; the real recolouring is the BoxLang IconRecolor). The names are the neutral BxOS names; aliases.json
maps them to the names other packages ask for.

Each icon comes from one of three sources:
  drawn      our own drawings (tools/bxos_icon_art.py), brand marks drawn by us, in our glass style
  fluent     Microsoft Fluent colour icons (MIT, assets/icons/fluent-color), hues shifted to the theme
  papercraft Omarchy's Papercraft drawing (MIT, assets/icons/sets/papercraft), restyled: multi-colour tint, soft shadows, neutral name

Placeholders in a template:
  {{ icon_ROLE }} {{ icon_ROLE_hi }} {{ icon_ROLE_lo }}   a theme colour, its light and its dark shade (ROLE: main mark red orange yellow green cyan blue)
  {{ icon_paper }} {{ icon_ink }} {{ icon_body }} {{ icon_body_hi }} {{ icon_edge }} {{ icon_shadow }} {{ icon_shadow_soft }}
  {{ brand #rrggbb }} (and _hi, _lo)   a brand colour, saturation cut to 70% and pulled 30% toward the theme's accent
  {{ shift #rrggbb }}                  a fixed colour with its hue rotated so that Fluent's blue becomes the theme's blue

Copyright Ortus Solutions and Luis Majano. Apache License 2.0."""
import base64, colorsys, json, os, re, shutil, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(root, 'tools'))
import bxos_icon_art as art_mod

SETS = os.path.join(root, 'assets/icons/sets')
FLUENT = os.path.join(root, 'assets/icons/fluent-color')
SHADOW = '<filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="DY" stdDeviation="SD" flood-color="#000" flood-opacity=".38"/></filter>'
# the tint role of each glyph-map category, and per-icon exceptions
CAT_TINT = {'ai': 'mark', 'office': 'blue', 'media': 'red', 'game': 'green', 'social': 'cyan', 'web': 'blue', 'develop': 'green', 'system': 'cyan', 'utility': 'orange', 'look': 'mark', 'control': 'blue'}
HINT = {'firefox': 'orange', 'spotify-client': 'green', 'omarchy-spotify': 'green', 'netflix': 'red', 'omarchy-discord': 'blue', 'steam': 'blue', 'whatsapp': 'green',
	'signal-desktop': 'blue', 'dropbox': 'blue', 'docker': 'cyan', 'google-chrome': 'yellow', 'chromium': 'blue', 'obsidian': 'mark', 'slack': 'mark', 'zoom': 'blue',
	'kitty': 'yellow', 'nvim': 'green', 'mpv': 'mark', 'folio': 'yellow', 'omaview': 'cyan', 'brave-desktop': 'orange', 'openclaw': 'red', 'tailscale': 'mark',
	'wechat': 'green', 'xbox-cloud-gaming': 'green', 'microsoft-teams': 'mark', 'microsoft-onedrive': 'blue', 'basecamp': 'green', 'hey': 'blue'}
# Fluent colour icons for names with no drawing of ours (file in assets/icons/fluent-color)
FLUENT_FOR = {'google-contacts': 'people', 'microsoft-onedrive': 'cloud', 'google-messages': 'chat', 'omarchy-models-local-logo': None}


def shadow(dy, sd):
	"""The soft drop shadow filter every BxOS icon carries, for a drawing box of this size (offset dy, blur sd)."""
	return SHADOW.replace('DY', str(dy)).replace('SD', str(sd))


def neutral(name):
	"""The BxOS name of an icon: Omarchy's `omarchy-` prefix is dropped (`omarchy-agent-claude` is `agent-claude`)."""
	if name == 'omarchy':
		return 'bxos'
	return name[len('omarchy-'):] if name.startswith('omarchy-') else name


# Papercraft drawings whose window tile BxOS drops, leaving the bare mark
BARE = {'Alacritty', 'LimineSnapperSync', 'cliamp', 'com.mitchellh.ghostty', 'omarchy-agent-commandcode', 'omarchy-agent-kiro-cli', 'omasnap', 'org.gnome.DiskUtility', 'foot', 'plain'}
AI_ROLES = ['mark', 'blue', 'cyan', 'orange', 'green', 'red', 'yellow']


WHEEL = ['red', 'orange', 'yellow', 'green', 'cyan', 'blue', 'mark']


def palette_of(tint, name):
	"""Three theme roles for an icon: its tint, a complementary second colour and an analogous third, so one icon shows several theme colours."""
	i = WHEEL.index(tint) if tint in WHEEL else (sum(ord(c) for c in name) % len(WHEEL))
	return WHEEL[i], WHEEL[(i + 3 + len(name) % 2) % len(WHEEL)], WHEEL[(i + 1 + len(name) % 3) % len(WHEEL)]


def tint_of(name, category):
	"""The role (or the brand colour) that tints an icon: a hint, else the category's colour; AI agents and models spread over the roles by name."""
	if name in HINT:
		return HINT[name]
	if category == 'ai':
		return AI_ROLES[sum(ord(c) for c in name) % len(AI_ROLES)]
	return CAT_TINT.get(category, 'blue')


def drawn_template(name, tint, body):
	"""Wraps a hand drawing in the BxOS glass setup: gradients from the tint, a soft shadow."""
	if tint.startswith('#'):
		hi, c, lo = ('{{ brand_hi %s }}' % tint, '{{ brand %s }}' % tint, '{{ brand_lo %s }}' % tint)
	else:
		hi, c, lo = ('{{ icon_%s_hi }}' % tint, '{{ icon_%s }}' % tint, '{{ icon_%s_lo }}' % palette_of(tint, name)[2])
	return ('<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 128 128">\n<title>%s</title>\n<!-- BxOS icon set. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->\n<defs>'
		'<linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="%s"/><stop offset=".55" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
		'<linearGradient id="gl" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".6"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>'
		'<linearGradient id="d" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient>'
		'<linearGradient id="p" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient>'
		'%s</defs>\n<g filter="url(#bxos-sh)">%s</g>\n</svg>\n') % (name, hi, c, lo, shadow(4, 3.5), body)


def fluent_template(name, file):
	"""A Fluent colour icon: its colours become `shift` placeholders, a soft shadow is added."""
	svg = open(os.path.join(FLUENT, file + '.svg')).read()
	svg = re.sub(r'#([0-9a-fA-F]{6})\b', lambda m: '{{ shift #%s }}' % m.group(1).lower(), svg)
	m = re.search(r'<svg[^>]*>', svg)
	head = '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 24 24">\n<title>%s</title>\n<!-- Fluent colour icon, MIT, Copyright (c) 2020 Microsoft Corporation. Recoloured by BxOS. -->\n<defs>%s</defs>\n<g filter="url(#bxos-sh)">' % (name, shadow(.8, .8))
	return head + svg[m.end():].replace('</svg>', '</g>\n</svg>\n')


def papercraft_template(orig, name, tint, second='mark', third=None):
	"""Omarchy's Papercraft drawing, restyled into the BxOS glass look: its flat fills become gradients of the tint, the paper and the body, the
	dark window tiles turn into glass, shadows turn soft, and the name is neutral."""
	svg = open(os.path.join(SETS, 'papercraft', orig + '.svg.tpl')).read()
	svg = re.sub(r'\s*<desc>.*?</desc>', '', svg, flags=re.S)
	svg = re.sub(r'<title>.*?</title>', '<title>%s</title>' % name, svg)
	if orig in BARE:
		# the tile is a large rectangle and its hard shadow right behind it
		svg = re.sub(r'\s*<rect[^>]*width="(?:3\d\d|4\d\d)"[^>]*fill="\{\{ icon_(?:shadow|body) \}\}"[^>]*/>', '', svg)
		svg = svg.replace(' clip-path="url(#tile)"', '')  # a mark clipped to its tile (herdr's ram) runs free
	# one vertical gradient per role, light at the top as on the drawn icons
	grads = ('<linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_%(t)s_hi }}"/><stop offset=".55" stop-color="{{ icon_%(t)s }}"/><stop offset="1" stop-color="{{ icon_%(c)s_lo }}"/></linearGradient>'
		'<linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient>'
		'<linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient>') % {'t': tint, 'c': third or tint}
	svg = re.sub(r'<linearGradient id="main".*?</linearGradient>', '', svg, flags=re.S)
	svg = svg.replace('fill="{{ icon_main }}"', 'fill="url(#main)"').replace('fill="{{ icon_main_end }}"', 'fill="url(#main)"')
	svg = svg.replace('fill="{{ icon_paper }}"', 'fill="url(#bxp)"').replace('fill="{{ icon_body }}"', 'fill="url(#bxd)"')
	svg = svg.replace('{{ icon_mark }}', '{{ icon_%s }}' % second).replace('{{ icon_main_end }}', '{{ icon_%s_hi }}' % tint).replace('{{ icon_main }}', '{{ icon_%s }}' % tint).replace('{{ icon_shadow }}', '{{ icon_shadow_soft }}')
	if '<defs>' not in svg:
		svg = re.sub(r'(<svg[^>]*>)', r'\1<defs></defs>', svg, count=1)
	vb = re.search(r'viewBox="[-\d.]+ [-\d.]+ ([\d.]+)', svg)
	k = float(vb.group(1)) / 512 if vb else 1
	svg = svg.replace('<defs>', '<defs>' + grads + shadow(round(6 * k, 2), round(8 * k, 2)), 1).replace('</defs>', '</defs>\n<g filter="url(#bxos-sh)">', 1)
	i = svg.rfind('</svg>')
	return svg[:i] + '</g>\n</svg>\n'


FIT = json.load(open(os.path.join(root, 'tools/icon-fit.json')))  # measured per icon: [scale, mark centre x, y, canvas centre x, y]


def fit(tpl, k, bx, by, cx, cy):
	"""Scales an icon about its mark's centre and recentres it, so every icon fills about the same share of the canvas."""
	head = re.match(r'<svg[^>]*>', tpl).group(0)
	body = tpl[len(head):]
	end = body.rindex('</svg>')
	return head + '<g transform="translate(%s %s) scale(%s) translate(%s %s)">' % (cx, cy, k, -bx, -by) + body[:end] + '</g>' + body[end:]


def build():
	"""Returns ({neutral name: template text}, {neutral name: original name}, {neutral name: source})."""
	glyphs = json.load(open(os.path.join(root, 'tools/icon-glyphs.json')))['icons']
	out, alias, source = {}, {}, {}
	for ic in glyphs:
		orig = ic['name']
		name = neutral(orig)
		tint = tint_of(orig, ic['category'])
		if orig == 'omarchy':
			out[name] = open(os.path.join(root, 'assets/icons/bxos.svg')).read()
			source[name] = 'drawn'
		elif orig in art_mod.ART:
			t, body = art_mod.ART[orig]()
			out[name] = drawn_template(name, t, body)
			source[name] = 'drawn'
		elif FLUENT_FOR.get(orig):
			out[name] = fluent_template(name, FLUENT_FOR[orig])
			source[name] = 'fluent'
		else:
			role, second, third = palette_of(tint if not tint.startswith('#') else 'blue', name)
			# BxOS icons are bare marks with no window tile: where Papercraft draws a bare mark (`-logo`), the plain name uses it too
			bare = orig + '-logo'
			src_file = bare if os.path.exists(os.path.join(SETS, 'papercraft', bare + '.svg.tpl')) else orig
			if orig == 'herdr':
				src_file = 'herdr-app'  # its own drawing clips the ram to a tile; herdr-app is the bare ram
			out[name] = papercraft_template(src_file, name, role, second, third)
			source[name] = 'papercraft'
		if name in FIT:
			out[name] = fit(out[name], *FIT[name])
		if name != orig:
			alias[name] = orig
	return out, alias, source


# ---- the contact sheet (a development aid; the real recolouring is the BoxLang IconRecolor) ----
THEMES = {
	'BxOS': dict(main='#00ff78', mark='#ca9ee6', red='#e78284', orange='#ef9f76', yellow='#e5c890', green='#a6d189', cyan='#81c8be', blue='#8caaee', paper='#f2f4ff', body='#303446', ink='#232634', edge='#626880', shadow='#1a1d26'),
	'Tokyo Night': dict(main='#7aa2f7', mark='#bb9af7', red='#f7768e', orange='#ff9e64', yellow='#e0af68', green='#9ece6a', cyan='#7dcfff', blue='#7aa2f7', paper='#f2f4ff', body='#1a1b26', ink='#16161e', edge='#414868', shadow='#0e0e14'),
	'Gruvbox': dict(main='#d79921', mark='#d3869b', red='#fb4934', orange='#fe8019', yellow='#fabd2f', green='#b8bb26', cyan='#8ec07c', blue='#83a598', paper='#fbf1c7', body='#282828', ink='#1d2021', edge='#665c54', shadow='#1d2021'),
}


def _rgb(c):
	return [int(c[i:i + 2], 16) for i in (1, 3, 5)]


def mix(a, b, t):
	"""Mixes two #rrggbb colours (t = share of b)."""
	return '#%02x%02x%02x' % tuple(round(x * (1 - t) + y * t) for x, y in zip(_rgb(a), _rgb(b)))


def _hue(c):
	r, g, b = [v / 255 for v in _rgb(c)]
	return colorsys.rgb_to_hls(r, g, b)[0] * 360


def shift(c, dh):
	"""Rotates the hue of a saturated colour by dh degrees."""
	r, g, b = [v / 255 for v in _rgb(c)]
	h, l, s = colorsys.rgb_to_hls(r, g, b)
	if s > .15:
		h = (h + dh / 360) % 1
	r, g, b = colorsys.hls_to_rgb(h, l, s)
	return '#%02x%02x%02x' % (round(r * 255), round(g * 255), round(b * 255))


def mute(c, k):
	"""Scales a colour's saturation by k (0 to 1) so loud brand colours sit calmer next to the theme."""
	h, l, s = colorsys.rgb_to_hls(*(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)))
	r, g, b = colorsys.hls_to_rgb(h, l, s * k)
	return '#%02x%02x%02x' % (round(r * 255), round(g * 255), round(b * 255))


def fill(tpl, t):
	"""Fills a template's placeholders from a theme palette (the same rules as the BoxLang IconRecolor)."""
	dh = (_hue(t['blue']) - 210 + 180) % 360 - 180
	def one(m):
		key, arg = m.group(1), m.group(2)
		if key == 'shift':
			return shift(arg, dh)
		if key.startswith('brand'):
			c = mix(mute(arg, .7), t['main'], .3)
			return mix(c, '#ffffff', .45) if key == 'brand_hi' else mix(c, '#000000', .28) if key == 'brand_lo' else c
		k = key[len('icon_'):]
		if k == 'shadow_soft':
			return t['shadow'] + '40'
		if k == 'body_hi':
			return mix(t['body'], '#ffffff', .18)
		if k.endswith('_hi') and k[:-3] in t:
			return mix(t[k[:-3]], '#ffffff', .45)
		if k.endswith('_lo') and k[:-3] in t:
			return mix(t[k[:-3]], '#000000', .28)
		return t[k]
	return re.sub(r'\{\{\s*([a-z_]+)(?:\s+(#[0-9a-fA-F]{6}))?\s*\}\}', one, tpl)


def sheet(out, source, path):
	"""Writes an HTML contact sheet of every icon in three themes."""
	bg = 'linear-gradient(120deg,#2b1055 0%,#7597de 45%,#f2a65a 75%,#d1496b 100%)'
	h = '<body style="margin:0;font:11px sans-serif;color:#fff;background:%s;padding:14px">' % bg
	for tn, t in THEMES.items():
		h += '<div style="margin:12px 0 4px;font-size:14px">%s</div><div style="display:flex;flex-wrap:wrap;gap:6px">' % tn
		for n in sorted(out):
			s = fill(out[n], t)
			h += '<div style="text-align:center;width:78px"><img width=64 height=64 src="data:image/svg+xml;base64,%s"><div style="font-size:9px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis" title="%s">%s</div></div>' % (base64.b64encode(s.encode()).decode(), source[n], n)
		h += '</div>'
	open(path, 'w').write(h + '</body>')


TILE = """<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 512 512" width="512" height="512" role="img" aria-label="NAME">
<!-- BxOS Tiles icon set. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->
<title>NAME</title>
<defs>
<linearGradient id="bxt-f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}" stop-opacity=".86"/><stop offset="1" stop-color="{{ icon_body }}" stop-opacity=".94"/></linearGradient>
<linearGradient id="bxt-g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".34"/><stop offset=".5" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="bxt-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="{{ icon_shadow }}" flood-opacity=".42"/></filter>
</defs>
<g filter="url(#bxt-sh)"><rect x="24" y="24" width="464" height="464" rx="104" fill="url(#bxt-f)"/></g>
<rect x="24" y="24" width="464" height="232" rx="104" fill="url(#bxt-g)"/>
<rect x="25" y="25" width="462" height="462" rx="103" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="2"/>
INNER</svg>
"""


def tiled(name, tpl):
	"""Puts a BxOS icon on a frosted glass tile, the mark at 65% of the tile; the icon's own tile (if any) is kept as it is."""
	head = re.match(r'<svg[^>]*>', tpl).group(0)
	vb = re.search(r'viewBox="([^"]+)"', head).group(1)
	body = tpl[len(head):tpl.rindex('</svg>')]
	size = 302
	pos = (512 - size) // 2
	inner = '<svg x="%d" y="%d" width="%d" height="%d" viewBox="%s">%s</svg>\n' % (pos, pos, size, size, vb, body)
	return TILE.replace('NAME', name).replace('INNER', inner)


def main():
	"""Writes the templates (and the sheet with --sheet)."""
	args = sys.argv[1:]
	dest = args[args.index('--out') + 1] if '--out' in args else SETS
	out, alias, source = build()
	d = os.path.join(dest, 'bxos')
	os.makedirs(d, exist_ok=True)
	for f in os.listdir(d):
		if f.endswith('.svg.tpl'):
			os.remove(os.path.join(d, f))
	for n, t in out.items():
		open(os.path.join(d, n + '.svg.tpl'), 'w').write(t)
	json.dump(dict(sorted(alias.items())), open(os.path.join(d, 'aliases.json'), 'w'), indent='\t')
	open(os.path.join(d, 'aliases.json'), 'a').write('\n')
	t = os.path.join(dest, 'bxos-tiles')
	os.makedirs(t, exist_ok=True)
	for f in os.listdir(t):
		if f.endswith('.svg.tpl'):
			os.remove(os.path.join(t, f))
	for n, x in out.items():
		open(os.path.join(t, n + '.svg.tpl'), 'w').write(tiled(n, x))
	shutil.copy(os.path.join(d, 'aliases.json'), os.path.join(t, 'aliases.json'))
	counts = {k: list(source.values()).count(k) for k in ('drawn', 'fluent', 'papercraft')}
	print('%d icons: %s' % (len(out), counts))
	if '--sheet' in args:
		sheet(out, source, args[args.index('--sheet') + 1])


if __name__ == '__main__':
	main()
