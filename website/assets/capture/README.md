# Website captures

Screenshots and clips on the site are taken from a real BxOS build, not drawn. Terminal pictures: `scripts/capture-terminal-set.sh` (list of commands inside), which uses `scripts/capture-terminal.sh`, inside the capture desktop (an Arch XFCE webtop with `bxos` installed, `xdotool`, ImageMagick and `ffmpeg`).

## Still to re-capture (they showed the old name before the rename)

Needs data the capture desktop does not have yet (installed bx-agents, models, scheduler, VPN, calendars): ai-agents-cli, ai-agents, ai-anthropic, ai-ask, ai-bench, ai-discover, ai-downloads, ai-pull, ai-translate, android-cli, boxy-look-cli, calendar-agenda, mcp-cli, privacy-cli, remind-list, scheduler-show, scheduler-paused, servers-cli, boxlang-check, boxlang-modules.

Done with `bxos tui PAGE --demo`: the Control Center page pictures (accessibility, ai, ai-boxlang, android, boxy, apps, dashboard, maven, look-fonts, modules, privacy, servers, tasks, themes). Not yet: the interaction variants (ai-page-agents-row, ai-page-answer, ai-page-model, ai-page-pick, ai-page-plan, ai-page-search) and the tui clips.

## Panels

`scripts/capture-panels.sh` opens each Noctalia panel (`noctalia msg panel-toggle ID`), takes it with `grim`, and crops to what changed against the desktop. It needs a running Noctalia session. In the cloud capture desktop that is Sway on the headless backend (`WLR_BACKENDS=headless WLR_RENDERER=pixman`) with the BxOS config from `bxos setup hyprland` and `bootstrap/install.sh bundle`. Hyprland itself does not start there (no GPU or DRM), so panels that read Hyprland (Display, Force Quit) show an error and are not captured. Noctalia locks the screen after a few minutes idle: restart the session before a run.

Done: launcher-answer, launcher-theme, launcher-ask-boxy and keys-viewer-filter (typed with `wtype`), capture-panel, quick-tiles, clock-clocks, notifications, notification-center, launcher-search, launcher-clipboard, menu-panel-root, keys-viewer-all, emoji-picker, panel-agents, panel-theme-switcher, security-overview, wizard-welcome. These are empty states (no clipboard, notifications, agents or media on the capture desktop).

Not yet: displays-screens and force-quit (need Hyprland), media-big and media-mini (need a player), panel-window-system, every other panel, the boot splash and the login screen (both tried, see the skill: Plymouth draws nothing without a console VT, the greeter needs greetd).

Not capturable with this setup: pictures that need clicks (wizard pages beyond the first, security pages, quick-edit), a connected service (vpn-*, media-*), or the floating panel windows (panel-window-*, which come out as a small window on a wide wallpaper). Clips: `scripts/capture-clips.sh` records the typed panel clips with `wf-recorder` (launcher-panel, keys-viewer, menu-panel, quick-settings, theme-switcher); `scripts/capture-terminal-clips.sh` records eight terminal and Control Center clips (accessibility-page, ai-boxlang-page, boxlang-modules-page, devtools-cli, fonts-look, launcher-cli, servers-page, tasks-page). The click-through walkthroughs and the clips that need agents, models, a scheduler, VPN or calendars are still the old ones.

The whole procedure, for every release, is the skill `.agents/custom-skills/bxos-site-captures/SKILL.md`. `scripts/capture-session-start.sh` starts the headless desktop.

## Plugin screens

`plugins-tab`, `plugins-review`, `plugins-permissions`, `plugins-new-permission`, `plugins-restart`, `plugins-update`, `plugins-back` and the clips `plugins-turn-on` and `plugins-allow` come from the real System panel in Noctalia, 2x, with a pretend `bxos` that answers with example plugins. The pictures are cropped to the panel. How to click and record there: `.agents/custom-skills/bxos-site-captures/SKILL.md`, section 3d.
