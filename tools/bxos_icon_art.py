"""The icons BxOS draws by hand for the BxOS icon set (tools/gen-icon-sets.py): generic types and well-known apps.

Every drawing is an SVG fragment on a 128 box. A drawing returns (tint, fragment): `tint` is a role name ("blue", "mark", ...) or a
brand colour ("#2f8bea"), and the fragment uses the tokens @HI@, @C@ and @LO@ for the tint's light, base and dark shade. The generator
turns the tokens into template placeholders (`{{ icon_blue_hi }}` or `{{ brand_hi #2f8bea }}`), so a theme recolours every drawing.

Copyright Ortus Solutions and Luis Majano. Apache License 2.0."""
import math

PAPER = '{{ icon_paper }}'
INK = '{{ icon_ink }}'
GREEN = '{{ icon_green }}'


def rect(x, y, w, h, r, fill, extra=''):
	"""A rounded rectangle."""
	return '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s" %s/>' % (x, y, w, h, r, fill, extra)


def edge(x, y, w, h, r):
	"""The thin light edge that makes a shape read as glass."""
	return '<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="none" stroke="#fff" stroke-opacity=".55" stroke-width="1.6"/>' % (x + .8, y + .8, w - 1.6, h - 1.6, r - .8)


def gloss(x, y, w, h, r):
	"""The soft highlight over the top half of a shape."""
	return '<path d="M%s %.1fV%sa%s %s 0 0 1 %s-%sH%sa%s %s 0 0 1 %s %sV%.1fz" fill="url(#gl)" opacity=".7"/>' % (x, y + h * .5, y + r, r, r, r, r, x + w - r, r, r, r, r, y + h * .5)


def pie(cx, cy, r, a0, a1, fill):
	"""A pie slice from angle a0 to a1 (degrees)."""
	x0, y0 = cx + r * math.cos(math.radians(a0)), cy + r * math.sin(math.radians(a0))
	x1, y1 = cx + r * math.cos(math.radians(a1)), cy + r * math.sin(math.radians(a1))
	return '<path d="M%s %sL%.1f %.1fA%s %s 0 0 1 %.1f %.1fz" fill="%s"/>' % (cx, cy, x0, y0, r, r, x1, y1, fill)


def disc(extra=''):
	"""A round glass base used by the circular marks."""
	return '<circle cx="64" cy="64" r="52" fill="url(#g)"/>' + gloss(12, 12, 104, 104, 52) + '<circle cx="64" cy="64" r="51" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.6"/>' + extra


def sheet_page(inner):
	"""A document page with a folded corner (the base of the office icons)."""
	return ('<path d="M30 8h50l28 28v70a14 14 0 0 1-14 14H30a14 14 0 0 1-14-14V22A14 14 0 0 1 30 8z" fill="url(#g)"/>'
		'<path d="M80 8l28 28H94a14 14 0 0 1-14-14z" fill="#fff" opacity=".55"/>' + inner)


def cells(x0, y0, cols, rows):
	"""A grid of small white cells (a spreadsheet)."""
	return '<g fill="#fff" opacity=".95">' + ''.join('<rect x="%d" y="%d" width="26" height="14" rx="3"/>' % (x0 + c * 32, y0 + r * 20) for r in range(rows) for c in range(cols)) + '</g>'


def lines(ys, widths):
	"""Rows of text on a page."""
	return '<g stroke="#fff" stroke-width="7" stroke-linecap="round">' + ''.join('<path d="M34 %d h%d"/>' % (y, w) for y, w in zip(ys, widths)) + '</g>'


ART = {}


def art(*names):
	"""Registers a drawing function for one or more icon names."""
	def reg(fn):
		for n in names:
			ART[n] = fn
		return fn
	return reg


@art('omarchy-terminal', 'omarchy-terminal-logo')
def terminal():
	return 'mark', (rect(10, 20, 108, 88, 18, 'url(#d)') + rect(10, 20, 108, 22, 18, 'url(#gl)', 'opacity=".35"') + edge(10, 20, 108, 88, 18)
		+ '<circle cx="26" cy="31" r="3.5" fill="{{ icon_red }}"/><circle cx="37" cy="31" r="3.5" fill="{{ icon_yellow }}"/><circle cx="48" cy="31" r="3.5" fill="{{ icon_green }}"/>'
		+ '<path d="M30 58l20 14-20 14" fill="none" stroke="%s" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>' % GREEN
		+ '<path d="M62 90h30" stroke="#fff" stroke-width="8" stroke-linecap="round"/>')


@art('omarchy-browser')
def browser():
	return 'orange', (disc() + '<g fill="none" stroke="#fff" stroke-opacity=".85" stroke-width="4"><ellipse cx="64" cy="64" rx="22" ry="52"/><path d="M14 50h100M14 78h100M64 12v116"/></g>')


@art('folio')
def folder():
	return 'yellow', ('<path d="M10 36a12 12 0 0 1 12-12h26l12 12h46a12 12 0 0 1 12 12v50a12 12 0 0 1-12 12H22a12 12 0 0 1-12-12z" fill="url(#g)" opacity=".75"/>'
		+ rect(18, 40, 92, 48, 6, 'url(#p)', 'opacity=".9"')
		+ '<path d="M10 56a12 12 0 0 1 12-12h84a12 12 0 0 1 12 12v42a12 12 0 0 1-12 12H22a12 12 0 0 1-12-12z" fill="url(#g)"/>' + gloss(10, 44, 108, 66, 12) + edge(10, 44, 108, 66, 12))


@art('omaview', 'google-photos')
def photos():
	return 'cyan', (rect(10, 18, 108, 92, 18, 'url(#g)') + gloss(10, 18, 108, 92, 18) + '<circle cx="42" cy="46" r="11" fill="#fff"/>'
		+ '<path d="M10 94l32-34 24 24 16-14 36 34v6a12 12 0 0 1-12 12H22A12 12 0 0 1 10 108z" fill="#fff" opacity=".9"/>' + edge(10, 18, 108, 92, 18))


@art('omarchy-agent', 'omarchy-agent-logo')
def agent():
	return 'mark', ('<path d="M64 10v14" stroke="#fff" stroke-width="7" stroke-linecap="round"/><circle cx="64" cy="10" r="6" fill="#fff"/>'
		+ rect(14, 26, 100, 84, 30, 'url(#g)') + gloss(14, 26, 100, 84, 30) + edge(14, 26, 100, 84, 30) + rect(30, 46, 68, 38, 18, 'url(#d)')
		+ '<circle cx="50" cy="65" r="7" fill="%s"/><circle cx="78" cy="65" r="7" fill="%s"/>' % (GREEN, GREEN))


@art('youtube')
def video():
	return '#ff2d2d', (rect(8, 26, 112, 76, 22, 'url(#g)') + gloss(8, 26, 112, 76, 22) + edge(8, 26, 112, 76, 22) + '<path d="M52 46v36l32-18z" fill="#fff" stroke="#fff" stroke-width="6" stroke-linejoin="round"/>')


@art('microsoft-outlook', 'hey')
def mail():
	return 'cyan', (rect(8, 26, 112, 76, 18, 'url(#g)') + gloss(8, 26, 112, 76, 18) + edge(8, 26, 112, 76, 18)
		+ '<path d="M16 40l48 34 48-34" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>')


@art('omarchy-spotify', 'spotify-client')
def spotify():
	return '#1ed760', (disc() + '<g fill="none" stroke="{{ brand_lo #1ed760 }}" stroke-width="8" stroke-linecap="round"><path d="M34 48c22-8 46-6 64 6"/><path d="M38 66c18-6 36-4 50 4" stroke-width="7"/><path d="M42 82c13-4 25-2 36 4" stroke-width="6"/></g>')


@art('vscode')
def vscode():
	return '#2f8bea', ('<path d="M92 12l24 12v80l-24 12-54-48-18 14-10-8V54l10-8 18 14z" fill="url(#g)"/><path d="M92 38v52L62 64z" fill="#fff" opacity=".35"/>'
		'<path d="M38 76L20 90l-10-8V54" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="2"/>')


@art('firefox')
def firefox():
	return '#ff7a1a', ('<circle cx="64" cy="66" r="50" fill="url(#g)"/><circle cx="68" cy="68" r="28" fill="{{ brand #6c3fd6 }}"/><circle cx="68" cy="68" r="28" fill="url(#gl)" opacity=".5"/>'
		'<path d="M20 50c4-24 24-38 44-38-8 6-10 14-8 22 8-6 20-6 28 2-14-2-22 4-24 12-14-8-30-6-40 2z" fill="{{ brand #ffd05a }}"/>'
		'<path d="M18 74c4 22 24 40 50 40 24 0 42-18 44-40-8 18-24 28-44 26-20-2-34-10-50-26z" fill="{{ brand #ff4d4d }}" opacity=".55"/>')


@art('omarchy-discord')
def discord():
	return '#5865f2', ('<path d="M36 22c8-4 18-6 28-6s20 2 28 6c14 12 24 36 28 60-8 10-20 16-30 18l-6-12c-12 2-28 2-40 0l-6 12c-10-2-22-8-30-18 4-24 14-48 28-60z" fill="url(#g)"/>'
		'<path d="M36 22c8-4 18-6 28-6s20 2 28 6c8 6 14 16 18 28H18c4-12 10-22 18-28z" fill="url(#gl)" opacity=".6"/><ellipse cx="44" cy="68" rx="11" ry="13" fill="#fff"/><ellipse cx="84" cy="68" rx="11" ry="13" fill="#fff"/>')


@art('steam')
def steam():
	return '#2a475e', (disc() + '<circle cx="82" cy="50" r="16" fill="none" stroke="#fff" stroke-width="7"/><circle cx="82" cy="50" r="6" fill="#fff"/>'
		'<path d="M26 74l28 12" stroke="#fff" stroke-width="9" stroke-linecap="round"/><circle cx="46" cy="94" r="12" fill="none" stroke="#fff" stroke-width="7"/><path d="M52 62l22-8" stroke="#fff" stroke-width="7" stroke-linecap="round"/>')


@art('slack')
def slack():
	return '{{ brand #e01e5a }}', ''.join('<rect x="%d" y="%d" width="%d" height="%d" rx="9" fill="%s"/>' % r for r in [
		(50, 10, 18, 50, '{{ brand #36c5f0 }}'), (68, 22, 18, 18, '{{ brand #36c5f0 }}'), (68, 50, 50, 18, '{{ brand #ecb22e }}'), (88, 68, 18, 18, '{{ brand #ecb22e }}'),
		(60, 68, 18, 50, '{{ brand #2eb67d }}'), (42, 88, 18, 18, '{{ brand #2eb67d }}'), (10, 60, 50, 18, '{{ brand #e01e5a }}'), (22, 42, 18, 18, '{{ brand #e01e5a }}')])


@art('obsidian')
def obsidian():
	return '#8b5cf6', ('<path d="M70 8L28 46l-10 38 30 36 40-4 24-40-12-40z" fill="url(#g)"/><path d="M70 8L56 60l-8 60 40-4z" fill="#fff" opacity=".18"/>'
		'<path d="M70 8l30 34-44 18z" fill="#fff" opacity=".3"/><path d="M18 84l38-24 20 46z" fill="#000" opacity=".12"/>')


@art('docker')
def docker():
	boxes = ''.join('<rect x="%d" y="%d" width="14" height="13" rx="2.5" fill="#fff" opacity=".95"/>' % p for p in [(22, 44), (38, 44), (54, 44), (70, 44), (38, 29), (54, 29), (70, 29), (70, 14)])
	return '#2496ed', ('<path d="M8 62h98c8-2 12-8 14-14 8 2 8 10 4 16-4 28-30 52-66 52C28 116 8 96 8 62z" fill="url(#g)"/>' + gloss(8, 62, 112, 54, 24) + boxes + '<circle cx="38" cy="86" r="4" fill="#fff"/>')


@art('nvim')
def neovim():
	return '#57a143', ('<path d="M14 16l24-8 52 62V8l24 8v100l-24 8-52-62v54l-24-8z" fill="url(#g)"/><path d="M90 8v62L38 8z" fill="#fff" opacity=".28"/>'
		'<path d="M14 16l24-8v100l-24-8z" fill="{{ icon_blue_lo }}" opacity=".5"/>')


@art('whatsapp')
def whatsapp():
	return '#25d366', ('<path d="M64 10a50 50 0 0 1 43 76 50 50 0 0 1-70 22L14 118l10-24A50 50 0 0 1 64 10z" fill="url(#g)"/>'
		'<path d="M64 10a50 50 0 0 1 50 50H14A50 50 0 0 1 64 10z" fill="url(#gl)" opacity=".5"/>'
		'<path d="M46 40c-6 4-6 14 4 28s24 22 34 18c4-2 6-6 4-8l-10-6-6 4c-6-2-14-10-18-18l4-6-6-12z" fill="#fff"/>')


@art('dropbox')
def dropbox():
	return '#0061ff', (''.join('<path d="%s" fill="url(#g)"/>' % d for d in ['M36 14l28 18-28 18-28-18z', 'M92 14l28 18-28 18-28-18z', 'M36 50l28 18-28 18-28-18z', 'M92 50l28 18-28 18-28-18z', 'M36 92l28-18 28 18-28 18z']))


@art('google-chrome')
def chrome():
	return '#4285f4', ('<circle cx="64" cy="64" r="52" fill="{{ brand #ea4335 }}"/>' + pie(64, 64, 52, 30, 150, '{{ brand #34a853 }}') + pie(64, 64, 52, 150, 270, '{{ brand #fbbc05 }}')
		+ '<circle cx="64" cy="64" r="52" fill="url(#gl)" opacity=".4"/><circle cx="64" cy="64" r="24" fill="#fff"/><circle cx="64" cy="64" r="18" fill="url(#g)"/>')


@art('omarchy-agent-claude', 'omarchy-agent-claude-logo', 'claude-desktop')
def claude():
	return '#d97757', (''.join('<path d="M64 64L%.1f %.1f" stroke="url(#g)" stroke-width="12" stroke-linecap="round"/>' % (64 + 54 * math.cos(math.radians(a)), 64 + 54 * math.sin(math.radians(a))) for a in range(0, 360, 30))
		+ '<circle cx="64" cy="64" r="14" fill="url(#g)"/>')


@art('kitty')
def kitty():
	return 'mark', ('<path d="M16 48l10-30 22 18c10-4 22-4 32 0l22-18 10 30c4 10 4 20 0 30-6 22-22 34-48 34s-42-12-48-34c-4-10-4-20 0-30z" fill="url(#d)"/>'
		'<path d="M16 48l10-30 22 18c10-4 22-4 32 0l22-18 10 30z" fill="url(#gl)" opacity=".3"/><circle cx="48" cy="62" r="7" fill="#fff"/><circle cx="80" cy="62" r="7" fill="#fff"/>'
		'<path d="M52 90l12 6 12-6" fill="none" stroke="{{ icon_green }}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>')


@art('mpv')
def mpv():
	return '#8e44ad', (disc() + '<circle cx="64" cy="64" r="34" fill="url(#d)"/><path d="M54 46v36l30-18z" fill="#fff"/>')


@art('libreoffice-writer', 'omawrite', 'microsoft-word')
def writer():
	return '#2f7fe0', sheet_page(lines((58, 76, 94), (60, 60, 38)))


@art('libreoffice-calc', 'microsoft-excel')
def calc():
	return '#18a303', sheet_page(cells(30, 56, 2, 2))


@art('libreoffice-impress', 'microsoft-powerpoint')
def impress():
	return '{{ brand #e8590c }}', sheet_page('<rect x="30" y="54" width="68" height="40" rx="5" fill="#fff" opacity=".95"/><path d="M40 84l14-14 10 8 16-18 10 10" fill="none" stroke="{{ brand #e8590c }}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>')


@art('libreoffice-draw')
def draw():
	return '#f2b705', sheet_page('<circle cx="52" cy="70" r="16" fill="#fff" opacity=".95"/><path d="M70 96l14-30 14 30z" fill="#fff" opacity=".95"/>')


@art('libreoffice-base')
def base():
	return '#8b5cf6', sheet_page('<g fill="#fff" opacity=".95"><ellipse cx="62" cy="60" rx="24" ry="9"/><path d="M38 60v28c0 5 11 9 24 9s24-4 24-9V60c0 5-11 9-24 9s-24-4-24-9z"/></g>')


@art('libreoffice-math')
def math_():
	return '{{ brand #e8590c }}', sheet_page('<g stroke="#fff" stroke-width="7" stroke-linecap="round"><path d="M40 68h44M62 46v44M40 100h44" opacity=".95"/></g>')


@art('libreoffice-startcenter')
def startcenter():
	return '#18a303', sheet_page('<path d="M34 90V68l30-22 30 22v22z" fill="#fff" opacity=".95"/>')


@art('omarchy-game-vibes', 'com.libretro.RetroArch')
def game():
	return 'mark', ('<path d="M34 34h60c16 0 24 10 28 34l4 22c2 12-6 20-16 20-8 0-12-6-18-14H36c-6 8-10 14-18 14-10 0-18-8-16-20l4-22c4-24 12-34 28-34z" fill="url(#g)"/>'
		+ gloss(2, 34, 124, 40, 22) + '<path d="M38 54v22M27 65h22" stroke="#fff" stroke-width="7" stroke-linecap="round"/><circle cx="86" cy="58" r="6" fill="#fff"/><circle cx="100" cy="72" r="6" fill="#fff"/>')


@art('1password', 'bitwarden')
def lock():
	return 'blue', ('<path d="M42 56V42a22 22 0 0 1 44 0v14" fill="none" stroke="#fff" stroke-width="10" stroke-linecap="round"/>' + rect(18, 54, 92, 62, 18, 'url(#g)')
		+ gloss(18, 54, 92, 62, 18) + edge(18, 54, 92, 62, 18) + '<circle cx="64" cy="82" r="8" fill="%s" opacity=".7"/><path d="M64 86v12" stroke="%s" stroke-opacity=".7" stroke-width="6" stroke-linecap="round"/>' % (INK, INK))


@art('omarchy-models-local', 'omarchy-models-local-logo')
def local_model():
	return 'main', (rect(14, 26, 100, 76, 18, 'url(#g)') + gloss(14, 26, 100, 76, 18) + edge(14, 26, 100, 76, 18)
		+ '<g fill="#fff"><rect x="30" y="44" width="24" height="24" rx="5"/><rect x="62" y="44" width="36" height="8" rx="4"/><rect x="62" y="60" width="26" height="8" rx="4"/><rect x="30" y="78" width="68" height="8" rx="4"/></g>')
