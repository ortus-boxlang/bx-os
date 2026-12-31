---
title: Themes
order: 1
summary: Twenty-four color themes, each with its own wallpaper, that follow you into the shell, terminals, btop, window borders and Neovim.
---

# Themes

Pick one of 24 color themes, each with its own wallpaper, and it follows you into the shell, terminals, btop, window borders and Neovim.

## Try it

```bash
bxos theme list                  # all themes, the current one marked
bxos theme set tokyo-night       # apply one now
bxos theme next                  # or random
```

![The BxOS theme: its wallpaper, the bar and a themed terminal](../../assets/screenshots/themes/bxos.webp)

Setting a theme acts at once. `--dry-run` shows what would be written without changing anything.

## One theme, many places

A theme is one `colors.toml`. Setting it writes the files below.

```mermaid
flowchart LR
  A["colors.toml"] --> B["Noctalia: bar, launcher, panels"]
  A --> C["Terminals and btop"]
  A --> D["Hyprland borders"]
  A --> E["GTK and Qt apps"]
  A --> F["Neovim, tmux, fzf"]
  A --> G["Wallpaper"]
```

## Light, dark or automatic

```bash
bxos theme mode auto             # theme, dark, light or auto
bxos theme status
```

## Pick from the switcher

On Hyprland the Themes row of the bar's quick settings popover (the sliders button), or <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd>, opens the theme switcher: type to filter, see the theme's wallpaper, <kbd>Enter</kbd> applies it everywhere at once.

<video src="../../assets/clips/theme-switcher.webm" poster="../../assets/screenshots/panel-theme-switcher.webp" autoplay loop muted playsinline width="100%"></video>

![The theme switcher, filtered to Kanagawa](../../assets/screenshots/panel-theme-search.webp)

## The look of the bar, dock and island

A theme also brings a look: where the bar and dock sit, how see-through they are, the bar layout and how the island pill rests. It lives in `look.toml` next to the theme's `colors.toml`:

```toml
[bar]
position = "top"
style = "clear"      # opaque | glassy | clear
mode = "always"      # always | autohide | smart
layout = "minimal"   # minimal | standard | dense

[dock]
position = "bottom"
background = "clear" # clear | glass | solid
mode = "smart"

[island]
at-rest = "weather"
rest-weather = "full"
```

`bxos theme set NAME` applies it through the same `bxos appearance` commands you would type, so it replaces the settings you changed by hand until you change them again. `bxos theme set NAME --keep-look` leaves them alone, and `bxos theme look NAME` shows what a theme would set. A theme without a `look.toml` leaves them as they are. If your Noctalia `config.toml` has changes of your own, the bar layout is not rewritten; the command prints the line to run with `--yes`.

## Pick a wallpaper

A theme brings its own wallpaper, but you can pick another one any time. <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>W</kbd> opens the wallpaper panel, and so does the **Backgrounds** button in the theme switcher footer and the **Backgrounds** row in quick settings. It is Noctalia's own panel: tabs for Built-In, Wallpaper, Community and Custom (the bundled WebP collections live under `~/.local/share/bxos/wallpapers`), a filter, favourites, and Dark, Light or Auto. Without Noctalia the key runs `bxos theme wallpaper next`, which, like `random`, steps through the five or six images picked for the current theme.

<video src="../../assets/clips/wallpaper-backgrounds.webm" poster="../../assets/screenshots/wallpaper-panel.webp" autoplay loop muted playsinline width="100%"></video>

![The Backgrounds button in the theme switcher](../../assets/screenshots/theme-switcher-backgrounds.webp)

![The Backgrounds row in quick settings](../../assets/screenshots/quick-backgrounds.webp)

The Themes page of the Control Center (`bxos tui themes`) is the selector: every theme with a color swatch, a filter (type to search, `d` for dark and `l` for light), a preview of the highlighted one (palette roles, a sample terminal and its wallpaper), `r` to preview it live (the whole Control Center is recoloured, nothing is applied; `r` again stops), and `Enter` for the plan and `y` to apply.

Setting a theme acts at once. `--dry-run` shows what would be written without changing anything.

## The 24 themes

BxOS ships 24 themes in the `colors.toml` format: fourteen of ours (six dark, five light, among them the neon 80s `bxos-retro`, and three accessible ones: `bxos-contrast-dark`, `bxos-contrast-light` and `bxos-colorblind`, see [Accessibility](accessibility.md)) and ten community themes.

Ours: BxOS, BxOS Cyan, BxOS Forest, BxOS Midnight and BxOS Ember (dark), BxOS Light, BxOS Dawn, BxOS Paper, BxOS Mint and BxOS Sky (light). Community themes: catppuccin, catppuccin-latte, tokyo-night, gruvbox, nord, rose-pine, kanagawa, everforest, matte-black and flexoki-light (MIT, credited in `src/resources/themes/NOTICE.md`). Each one below is shown with its wallpaper and `btop` in a themed terminal.

| | |
| --- | --- |
| ![BxOS](../../assets/screenshots/themes/bxos.webp)<br>**BxOS** · `bxos` · dark | ![BxOS Cyan](../../assets/screenshots/themes/bxos-cyan.webp)<br>**BxOS Cyan** · `bxos-cyan` · dark |
| ![BxOS Forest](../../assets/screenshots/themes/bxos-forest.webp)<br>**BxOS Forest** · `bxos-forest` · dark | ![BxOS Midnight](../../assets/screenshots/themes/bxos-midnight.webp)<br>**BxOS Midnight** · `bxos-midnight` · dark |
| ![BxOS Ember](../../assets/screenshots/themes/bxos-ember.webp)<br>**BxOS Ember** · `bxos-ember` · dark | ![BxOS Light](../../assets/screenshots/themes/bxos-light.webp)<br>**BxOS Light** · `bxos-light` · light |
| ![BxOS Dawn](../../assets/screenshots/themes/bxos-dawn.webp)<br>**BxOS Dawn** · `bxos-dawn` · light | ![BxOS Paper](../../assets/screenshots/themes/bxos-paper.webp)<br>**BxOS Paper** · `bxos-paper` · light |
| ![BxOS Mint](../../assets/screenshots/themes/bxos-mint.webp)<br>**BxOS Mint** · `bxos-mint` · light | ![BxOS Sky](../../assets/screenshots/themes/bxos-sky.webp)<br>**BxOS Sky** · `bxos-sky` · light |
| ![Catppuccin](../../assets/screenshots/themes/catppuccin.webp)<br>**Catppuccin** · `catppuccin` · dark | ![Catppuccin Latte](../../assets/screenshots/themes/catppuccin-latte.webp)<br>**Catppuccin Latte** · `catppuccin-latte` · light |
| ![Tokyo Night](../../assets/screenshots/themes/tokyo-night.webp)<br>**Tokyo Night** · `tokyo-night` · dark | ![Gruvbox](../../assets/screenshots/themes/gruvbox.webp)<br>**Gruvbox** · `gruvbox` · dark |
| ![Nord](../../assets/screenshots/themes/nord.webp)<br>**Nord** · `nord` · dark | ![Rosé Pine](../../assets/screenshots/themes/rose-pine.webp)<br>**Rosé Pine** · `rose-pine` · light |
| ![Kanagawa](../../assets/screenshots/themes/kanagawa.webp)<br>**Kanagawa** · `kanagawa` · dark | ![Everforest](../../assets/screenshots/themes/everforest.webp)<br>**Everforest** · `everforest` · dark |
| ![Matte Black](../../assets/screenshots/themes/matte-black.webp)<br>**Matte Black** · `matte-black` · dark | ![Flexoki Light](../../assets/screenshots/themes/flexoki-light.webp)<br>**Flexoki Light** · `flexoki-light` · light |


## Your own themes

`bxos theme install https://github.com/someone/name-theme` installs a theme repository in the same format (https only). Theme folders you already have from other setups are found automatically, and a [plugin](plugins.md) can bring themes too. A theme is a folder with `colors.toml`, an optional `neovim.lua` and an optional `backgrounds/` folder:

```bash
bxos theme import ~/my-theme --name=mine
bxos theme remove mine
```

Every bundled theme, BxOS's own included, uses the standard `colors.toml`: `mode`, `accent`, `selection`, `muted`, the background shades (`background`, `dark_background`, `darker_background`, `lighter_background`), the foreground shades (`foreground`, `dark_foreground`, `light_foreground`, `bright_foreground`) and the named colours (`red` to `brown`, then `bright_red` to `bright_magenta`). The terminal palette comes from them: black is `background`, white is `foreground`, bright black is `muted`, bright white is `bright_foreground`, and the cursor is `bright_foreground`. The older `color0` to `color15` list is still read, for themes you install from elsewhere.


## Neovim and the prompt

`bxos editor lazyvim --yes` installs the LazyVim starter plus the BxOS layer: transparent background, BoxLang syntax highlighting ([vim-boxlang](https://github.com/ortus-boxlang/vim-boxlang)), no news popups, the neo-tree extra, and live theme following. An existing `~/.config/nvim` is never touched. To add only BoxLang syntax to a LazyVim config you already have: `bxos editor boxlang --yes`.


The starter Starship prompt shows your BoxLang version, like Java, in folders with `.bx`, `.bxs`, `.bxm`, `.cfc`, `.cfm` or `.cfs` files, `box.json` or `Application.bx`. The starter file is written once, so an existing prompt keeps what you have; `bxos config diff starship` shows what is new.

## Advanced

### What changes, by app

| Where | How |
|---|---|
| Noctalia (bar, launcher, panels, notifications) | a generated palette and the light or dark mode |
| Ghostty, kitty, alacritty, foot | generated files that the starter configs include |
| btop | a generated theme file |
| Hyprland window borders | the accent color, read by the managed `bxos.lua` |
| Neovim (LazyVim setup) | the matching colorscheme, applied live without a restart |
| GTK 3 and 4 apps | `~/.config/gtk-4.0/gtk.css` and `gtk-3.0/gtk.css` (libadwaita colors; adw-gtk3 for GTK 3), plus the dark or light preference through gsettings |
| Qt apps | KDE platform theme with generated `kdeglobals` colors, plus qt6ct/qt5ct schemes for non-KDE Qt apps |
| tmux, fzf | `theme/tmux.conf` and `theme/fzf.sh`, with a one-line hint to source them |
| rofi, fuzzel, wofi | a rofi theme (and a `config.rasi` stub when you have none), `fuzzel.ini`, wofi `style.css` |
| Wallpaper | a theme has a manifest-defined WebP default; use `--keep-wallpaper` to skip it. BxOS also ships full WebP collections under `~/.local/share/bxos/wallpapers`; the optional Omarchy collection is installed separately |


A theme can name a font with a `font = "ID"` line in its `colors.toml` (an id of `bxos appearance font list`; other tools ignore the line). `bxos-retro` names `sharetech`, Share Tech Mono Nerd (Arch package `ttf-sharetech-mono-nerd`): once it is installed (`bxos appearance font install sharetech --yes`) `theme set` makes it the shell and terminal font, and until then the plan says so. Other themes leave your font alone.

`bxos banner` prints the BXOS wordmark in the colors of the current theme (`--json` gives the lines); the retro theme uses it as a terminal greeting.

VS Code is opt-in: `bxos theme vscode` shows a plan, `--yes` merges the colors into `workbench.colorCustomizations` of Code, Code - OSS, VSCodium or Cursor (a backup is kept; a settings file with comments is left alone). Not themed: the Starship prompt, browsers and icons. Your own config files are never edited. Terminal configs you wrote yourself need one include line, which `bxos theme set` prints.

Bar, dock, windows, fonts and backgrounds are in [Appearance](appearance.md).

Next: [Appearance](appearance.md), [Accessibility](accessibility.md), [Your own config](your-own-config.md).
