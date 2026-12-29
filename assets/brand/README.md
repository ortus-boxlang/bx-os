# Brand sources

- `bxos/` is the official BxOS logo package ("B4 Precision", v1.0): SVG masters, transparent PNG exports, the Fastfetch ASCII logos and a
  preview sheet. Read `bxos/README.md` for the naming (gradient-dark, gradient-light, mono-dark, mono-light) and the usage rules. The JPG
  exports are left out; they are the PNGs on a solid background.
- Palette (the package): mint #00FF78, cyan #00DBFF, midnight #080F1C, white #FFFFFF. Wordmark in Poppins Bold (outlined in the SVGs).
- Every BxOS image is made from the package, never redrawn: `matchbox assets/build.bxs && node assets/render.js` (app icons, logo, bar
  plates) and `python3 tools/gen-brand.py` (boot splash, login logos, site logo and favicon, README banner).
- `boxlang-icon-full.svg`, `boxlang-icon-mono-dark.svg` and `matchbox-icon-full.svg` are copied unchanged from Ortus-Solutions/ortus-artwork
  (official Ortus logos), for the Powered by BoxLang note.
