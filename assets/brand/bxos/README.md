# BxOS logo package: B4 Precision
Version 1.0 • Brand asset kit

**BxOS : The AI-First Developer OS**  
Built for developers. Designed for intelligence.

## Layout
- SVG/: scalable master artwork (text converted to outlines; no external fonts required).
- PNG/: transparent raster exports, width in pixels encoded in filename.
- JPG/: opaque, sRGB raster exports on the intended background, quality 95.
- fastfetch/: standard, compact, and large ASCII logo; plain and Fastfetch color-token versions; example config and installation notes.
- preview/: visual reference sheet.

## Naming
**gradient-dark** means intended for dark backgrounds (white wordmark). **gradient-light** means intended for light backgrounds (midnight wordmark). **mono-dark** is white; **mono-light** is midnight. The gradient is intentionally identical for both backgrounds. On white or very small accessible UI use the monochrome dark-ink treatment if more contrast is needed.

- icons: square, transparent, centered symbol, 16 to 1024 px.
- symbols: standalone tight artwork with small margins, 128 to 1024 px.
- wordmarks: BxOS name alone, 320 to 2560 px.
- horizontal / stacked: symbol + name, with and without the primary tagline, 320 to 2560 px.
- start-menu: rounded launcher tile, 16 to 512 px; for unframed taskbar icons use icons/.

## Design
Mint #00FF78 · Cyan #00DBFF · Midnight #080F1C · White #FFFFFF. Poppins Bold (wordmark) and Poppins Regular (tagline). Keep the mark's left-to-right gradient, negative spaces and proportions intact. Never stretch, add glowing effects to the master, recolor arbitrarily, or place on a busy background.

The B4 Precision monogram was manually reconstructed as clean vector geometry from the approved concept, so its contours are a faithful interpretation rather than a pixel-identical trace. The original concept is not a legal clearance. Trademark similarity and registration availability are not verified.

## Linux launcher integration
For an unframed start icon, use SVG/icons/bxos-icon-gradient-dark.svg. For a framed tile, use SVG/start-menu/bxos-start-tile-gradient-dark.svg. Both can be referenced directly by your launcher.

Example installation in the local hicolor icon theme (run from this package directory):

```bash
install -Dm644 SVG/icons/bxos-icon-gradient-dark.svg ~/.local/share/icons/hicolor/scalable/apps/bxos-start.svg
```

Then set the launcher icon to bxos-start, or use the SVG file path directly. Desktop shell configuration varies; the package does not alter it.
