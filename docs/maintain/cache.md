---
title: Caches
order: 4
summary: How BxOS keeps the app list, themes and keyboard layouts ready, and how a change shows up at once.
---

# Caches

Panels ask for the same slow lists again and again: the installed apps, the themes and the keyboard layouts. BxOS keeps the answer of each and rebuilds it only when what it comes from changed.

## Try it

```bash
bxos cache status        # what is cached, fresh or stale, and how old
bxos cache get apps      # the cached app list (built first when needed)
bxos cache warm          # build everything now
bxos cache clear         # drop everything (wallpapers are never touched)
```

## What is cached

| Cache | What it holds | Rebuilt when |
|-------|---------------|--------------|
| apps | Installed apps for the grid and search | A `.desktop` file is added, removed or changed |
| themes | Themes with colors and previews | A theme is added or removed, or the theme changes |
| layouts | Keyboard layouts and variants from the system XKB catalog, with the ones you chose | The XKB catalog or your chosen layouts change |

A cache has no expiry of its own. It remembers a fingerprint of the files it comes from, and the next read compares it, so installing an app or choosing layouts shows at once, also when you edit a file by hand.

## When it is built

- At login Hyprland runs `bxos cache verify` (drop what changed while you were away) and `bxos cache warm`, so the first panel opens ready.
- While you work, the event bus watches the folders the caches come from (`bxos cache paths` lists them). Two seconds after a change it runs `bxos cache warm`, which rebuilds only what went stale, so the next panel finds a fresh answer. Install an app, choose layouts or add a theme and the cache is ready before you open the panel.
- A read that finds a stale cache rebuilds it first, so a missed event is never a wrong answer.
- Turn the watching off with `bxos events source disable cache`; reads still rebuild on demand.

The app grid, the keyboard layouts panel, the quick theme switcher and the Appearance themes tab read through the cache (`bxos cache get apps --json` gives what `apps list --json` gives).

Not cached on purpose: settings and bar state (small JSON files read directly), the menu (its ticks and conditions follow live state), the agenda and weather (they depend on the network), media art and clipboard images (they have their own image cache) and wallpapers.

Wallpapers and downloaded pictures are not part of the cache. The files are in `~/.cache/bxos/store`, and deleting that folder is always safe.
