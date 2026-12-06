---
title: Caches
order: 4
summary: How BxRig keeps the app list, menu, settings, themes and keyboard layouts ready, and how a change shows up at once.
---

# Caches

Panels ask for the same slow lists again and again: the installed apps, the menu, your settings, the themes, the keyboard layouts. BxRig keeps the answer of each and rebuilds it only when what it comes from changed.

## Try it

```bash
bxrig cache status        # what is cached, fresh or stale, and how old
bxrig cache get apps      # the cached app list (built first when needed)
bxrig cache warm          # build everything now
bxrig cache clear         # drop everything (wallpapers are never touched)
```

## What is cached

| Cache | What it holds | Rebuilt when |
|-------|---------------|--------------|
| apps | Installed apps for the grid and search | A `.desktop` file is added, removed or changed |
| menu | The BxRig menu tree | `menu.json`, your apps or your settings change |
| settings | Bar, dock and island settings | Any of those files, or the Noctalia config, changes |
| themes | Themes with colors and previews | A theme is added or removed, or the theme changes |
| layouts | Keyboard layouts from the system XKB catalog | The XKB catalog or your input settings change |
| agenda | Your calendar agenda | After 5 minutes |
| weather | The weather of your place | After 15 minutes |

A cache has no expiry of its own. It remembers a fingerprint of the files it comes from, and the next read compares it, so installing an app or changing a setting shows at once, also when you edit a file by hand. Only the agenda and the weather, which change by themselves, expire by time.

## When it is built

- At login Hyprland runs `bxrig cache verify` (drop what changed while you were away) and `bxrig cache warm`, so the first panel opens ready.
- While you work, the event bus watches the folders the caches come from (`bxrig cache paths` lists them). Two seconds after a change it runs `bxrig cache warm`, which rebuilds only what went stale, so the next panel finds a fresh answer. Install an app, save a setting or add a theme and the cache is ready before you open the panel.
- A read that finds a stale cache rebuilds it first, so a missed event is never a wrong answer.
- Turn the watching off with `bxrig events source disable cache`; reads still rebuild on demand.

The app grid, the quick theme switcher and the Appearance themes tab read through the cache (`bxrig cache get apps --json` gives what `apps list --json` gives).

Wallpapers and downloaded pictures are not part of the cache. The files are in `~/.cache/bxrig/store`, and deleting that folder is always safe.
