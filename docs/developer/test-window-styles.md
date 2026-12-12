# Test the window styles on your own machine

For an Arch machine running Hyprland 0.57 and Noctalia. Nothing here needs the download site: you build the title bar package and a pacman repository on your disk.

## 1. Build the package

```bash
hyprland=$(pacman -Q hyprland | awk '{ print $2 }' | sed 's/-.*//')
git ls-remote --tags https://github.com/hyprwm/hyprland-plugins 'v0.57.*' | tail -2
cd packaging/bxos-hyprbars
BXOS_HYPRLAND=$hyprland BXOS_PLUGINS_REF=v0.57.0 makepkg -f --syncdeps
```

Use the newest `v0.57.*` tag the second command prints. The package must match your exact Hyprland version, so rebuild after every Hyprland update.

## 2. Make a local repository and point BxOS at it

```bash
scripts/build-pkg-repo.sh /tmp/bxos-repo/x86_64 packaging/bxos-hyprbars/*.pkg.tar.zst
```

```bash
export BXOS_PKG_URL=file:///tmp/bxos-repo
```

The repository is unsigned, so the plan warns. That is expected.

## 3. Preview, then apply

```bash
bxos setup windows --style=mac --dry-run
bxos setup windows --style=mac --yes
```

It adds the `[bxos]` repository to `pacman.conf`, installs `bxos-hyprbars` and writes the title bar settings. Use `--style=windows` for buttons on the right.

## 4. Check it

```bash
bxos appearance windows style mac
hyprctl reload
```

Check these:

- `~/.config/bxos/theme/look.lua` has `hl.plugin.load` and `bar_buttons_alignment = "left"`.
- New windows float, share one size and centre. Tiled windows (Super toggles float) have no bar.
- The red, yellow and green dots close, minimize and maximize.
- `bxos windows snap tl|tr|bl|br|max` snaps a window.
- `grep decoration-layout ~/.config/gtk-3.0/settings.ini` shows `close,minimize,maximize:`. Open a GTK app such as Files to see its buttons on the left.
- `bxos appearance windows style windows` flips the bars and the GTK layout to the right.
- `bxos appearance windows style tiling` removes the bars and the floating rule.

## 5. Report back

Tell us if the plugin fails to load (look at `hyprctl plugin list` and the Hyprland log), and in which order the left buttons appear (the Mac order is close, minimize, maximize).
