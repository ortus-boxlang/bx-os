---
title: Launcher
order: 5
summary: The BxOS launcher on Super+Space (apps, actions, themes, calculator, clipboard), and Vicinae as an alternative.
---

# Launcher

On other desktops, or if you prefer it, search apps, files, your clipboard and BxOS's own actions from one keyboard-first box. [Vicinae](https://github.com/vicinaehq/vicinae) is the launcher and menu BxOS recommends and the wizard's default (Noctalia's own launcher, Walker, Rofi, Fuzzel and Wofi are still choices), drawn in your BxOS theme.

## The BxOS launcher (Noctalia panel)

On the Noctalia desktop, `Super+Space` opens the BxOS launcher: one flat search box, drawn in your theme. Type and it ranks, best first:

- a **calculator answer** (`2*(3+4)` gives `14`; Enter copies it);
- an **Ask Boxy** row, and **Tab** switches the whole panel to a chat with Boxy (see below);
- **menu actions** with their path, such as `Trigger › Capture`, so every action of `bxos menu` is one search away;
- **applications** with their icons, and **themes** (Enter applies the theme);
- a **Clipboard history** row, which opens the clipboard panel: the history on the left, the full text of the highlighted entry on the right, Enter copies it back (`Super+Ctrl+V` opens it directly);
- **web searches** (DuckDuckGo, Google, GitHub, BoxLang docs) at the end.

<video src="../../assets/clips/launcher-panel.webm" poster="../../assets/screenshots/launcher-answer.webp" autoplay loop muted playsinline width="100%"></video>

![The launcher with a calculator answer](../../assets/screenshots/launcher-answer.webp)

![Menu actions on themed icon tiles, with their path](../../assets/screenshots/launcher-search.webp)

![A theme row, and the Ask Boxy row](../../assets/screenshots/launcher-ask-boxy.webp)

![The clipboard history with the entry on the right](../../assets/screenshots/launcher-clipboard.webp)

Every row sits on a rounded **icon tile** tinted with the theme's colours: menu actions get a glyph for what they do (a camera for screenshots, a palette for themes), sections keep their colour (Remove and System are red), web searches and Boxy are the tertiary colour, and an application shows its own icon. The tiles follow the Noctalia theme, so a theme change recolours them.

### Boxy mode

Press **Tab** (or Enter on the *Ask Boxy* row, or `Super+Alt+B` to open the launcher already in chat mode) and the launcher becomes a chat with your default agent, Boxy. Type, press Enter, and the answer appears; a tool Boxy wants to run shows **Approve** and **Reject**. **New chat** starts a thread over, **Open full chat** opens the chat window, and Tab goes back to the launcher. If Boxy is not set up or not running, the panel says so and offers **Make Boxy** or **Start**. It uses `bxos ai agents ask TEXT --thread=ID --json` (not `bxos ai ask`, which asks the local model directly).

![Boxy mode: an example conversation with a tool waiting for approval](../../assets/screenshots/launcher-boxy.webp)

### The app grid

`Super+Alt+A`, or the Apps icon at the start of the dock (the teal `bxos-grid` icon), opens every installed application as a grid of icon tiles: tabs by group, typing filters at once, arrows move, Enter starts the app, and F2 switches between each application's own icon and a themed glyph tile. `bxos apps list --json` is the data.

![The app grid with app icons](../../assets/screenshots/apps-grid-app-icons.webp)

![The app grid with theme icons](../../assets/screenshots/apps-grid-theme-icons.webp)

<video src="../../assets/clips/apps-grid.webm" autoplay loop muted playsinline width="100%"></video>

### The emoji picker

`Super+Ctrl+E` opens a grid of about 1,870 emoji: tabs by category (Recent, Smileys, People, Nature, Food, Travel, Activities, Objects, Symbols, Flags), typing searches names and keywords, arrows move, Enter copies the emoji and closes. What you copied lands on the Recent tab. If the panel is not there (no Noctalia), the key falls back to the rofimoji picker.

```bash
bxos emoji list happy --limit=20 --json   # the search
bxos emoji list --category=food           # one category
bxos emoji recent                         # what you copied last
bxos emoji copy 🎉                         # onto the clipboard (wl-copy)
```

The emoji data is [gemoji](https://github.com/github/gemoji) (MIT, copyright GitHub, Inc.), packed in the binary.

![The emoji picker](../../assets/screenshots/emoji-picker.webp)

### Window mode

The app grid, the emoji picker and the shortcut viewer have a bigger twin that fills the screen. Press `F3` in the popup to swap to the window, and `F3` again to come back. The window lays the grid out for your screen: more columns, taller lists. It is the same panel script run from a second entry of the plugin (`apps-window`, `emoji-window`, `keys-window`), so you can also open one directly:

```bash
noctalia msg panel-toggle bxos/launcher:apps-window
```

![The app grid as a window](../../assets/screenshots/apps-window.webp)

![The emoji picker as a window](../../assets/screenshots/emoji-window.webp)

![The shortcut viewer as a window](../../assets/screenshots/shortcuts-window.webp)

### AI on the selection

`Super+Alt+E` opens your selected text on the left and six actions on the right. The result appears below the actions; `F2` copies it. See [Local AI](../ai/local-ai.md#work-on-selected-text). The screenshots show example text and example results (the sandbox that made them has no model).

![AI on the selection: a summary](../../assets/screenshots/ai-text-summary.webp)

### The menu

`Super+Alt+Space` opens the BxOS menu as a panel in the same style, like the Omarchy menu: the sections as icon tiles, a header with where you are (`Trigger › Capture`), Enter or Right to go in, Left to go back, type to filter the level. It lists the same entries as `bxos menu` (`bxos menu level "Trigger > Capture" --json` is the data), and a leaf runs through `bxos launcher run`.

![The menu panel, top level](../../assets/screenshots/menu-panel-root.webp)

![A level of the menu panel](../../assets/screenshots/menu-panel-capture.webp)

<video src="../../assets/clips/menu-panel.webm" autoplay loop muted playsinline width="100%"></video>

Things you run often rise to the top (kept in `~/.local/state/bxos/launcher.json`). F2 opens the Actions list for the highlighted row. The menu panel is on `Super+Alt+Space`, for browsing by section.

The panels are the `bxos/launcher` plugin. They call the same commands you can run yourself:

```bash
bxos launcher search capture --json     # the ranked rows
bxos launcher run theme:nord            # what Enter does for a row
bxos launcher run web:ddg bash docs     # answer and web rows take the words typed
bxos clipboard list token --json        # the clipboard history, filtered
bxos clipboard copy 42                  # put one entry back
```

The clipboard needs `cliphist` and `wl-clipboard` (`bxos install cliphist wl-clipboard`). The ranking idea follows [oma-cast](https://github.com/typecraft-dev/oma-cast) (MIT).

## Vicinae

### Try it

```bash
bxos pkg install vicinae
bxos launcher setup --yes
bxos launcher                  # what is set up
```

<video src="../../assets/clips/launcher-cli.webm" poster="../../assets/screenshots/launcher-status.webp" autoplay loop muted playsinline width="100%"></video>

`bxos launcher setup` shows its plan first. With `--yes` it:

- makes Vicinae BxOS's launcher and menu (the same as `bxos runner set vicinae` and `bxos runner menu-set vicinae`), so `bxos menu` opens in Vicinae;
- writes the **BxOS theme** for Vicinae and selects it;
- adds BxOS's actions to Vicinae's search as **script commands**;
- starts the Vicinae server when it is not running.

Vicinae's own `settings.json` is never edited.

## It follows your theme

Every `bxos theme set` rewrites `~/.local/share/vicinae/themes/bxos.toml` from the theme's colours: the background, the text, the accent for selection and focus, and the theme's red, green, yellow, blue, magenta and cyan. Vicinae watches that folder, so the change shows at once. When Vicinae is your launcher, BxOS also selects the theme.

![The Vicinae theme BxOS writes](../../assets/screenshots/launcher-theme.webp)

## Run BxOS from the search

| Command | What it does |
|---|---|
| BxOS Control Center | Every BxOS command as one menu |
| Agenda | Your calendars for the next 7 days |
| Next event | Your next event today, shown under the command's name |
| Remind me | A reminder: what, then `30m`, `2h` or `09:25` |
| Reminders | The reminders still to come |
| World clock | The time in your world clock zones |
| Next theme | Switch to the next BxOS theme |
| Check for updates | Whether a BxOS update is waiting |
| Scheduled tasks | The scheduler's tasks and how they ran |
| BoxLang servers | Your BoxLang apps and their ports |
| Lock screen | Lock the screen |

They live in `~/.local/share/vicinae/scripts/bxos`. Vicinae reads its script folders when it starts, every 15 minutes, and when you run **Reload Script Directories**. `bxos launcher scripts --yes` writes them again, and `bxos launcher scripts remove --yes` deletes them. Script commands of your own in other folders are not touched.

## Search your files

Vicinae indexes your home folder in the background and keeps the index up to date.

```bash
bxos launcher files            # Vicinae's file search
bxos launcher files invoice    # with "invoice" already typed
```

Next: [The menu](menu.md), [Themes](../customize/themes.md).
