---
title: Ports and Force Quit
order: 12
summary: See what listens on a port and stop it, from the command line or the Security center, and the Mac style Force Quit window.
---

# Ports and Force Quit

## Ports

The Security center's **Exposure** page and the Control Center Ports page show the same rows: what listens on which port, who started it and how long ago.

![The Ports tab, before it moved to the Security center](../../assets/screenshots/dev-ports.webp)

- A green dot is yours, red is a conflict (two processes on one port), grey is a system service.
- **Open** (a web port) opens `http://localhost:PORT/`.
- **Stop** asks for a second click, then sends SIGTERM, so the process can still save its work. If it is still there after 3 seconds, **Kill -9** appears.
- A system service, or anything that is not yours, is never stopped from here. The row shows the line to run yourself (`sudo kill PID`) and a button that copies it.

The command does the same:

```bash
bxos ports                      # what listens
bxos ports stop 3000 --yes      # SIGTERM; 3000 or :3000, or pid:4102
bxos ports kill pid:4102 --yes  # SIGKILL
bxos ports free 8080 --yes      # stop everything of yours on the port, then check it is free (--force kills what is left)
```

Without `--yes` you get the plan and nothing changes. Not a resource monitor: for CPU and memory use Noctalia's own monitor or your system monitor.

## Force Quit

<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Escape</kbd> (the Mac's Option+Command+Escape) opens the list of open apps. Select one, press **Force Quit** or Enter, and confirm. The app is asked to close first and killed after 3 seconds.

![The Force Quit window](../../assets/screenshots/force-quit.webp)

```bash
bxos forcequit                      # the window
bxos forcequit list                 # the open apps (Hyprland)
bxos forcequit quit slack --yes     # by name, or pid:N
bxos forcequit --pick               # the old way: a crosshair, click the window
```

An app with a process in uninterruptible sleep, stopped or defunct is marked **Not responding**. Hyprland does not tell the compositor's ping, so an app that is only busy is not marked.

## Limits

- The app list needs the BxOS shell. Elsewhere `bxos forcequit --pick` uses the crosshair.
- The Force Quit window was seen in the test desktop with a fake window list, not on a real Hyprland session. The old Ports tab was seen with real ports, but not with a conflict or a stubborn process (those are tested with fake `ss` and `kill`).
- If your Noctalia settings were changed in its own settings window, `settings.toml` can hold its own plugin list and a new plugin like `bxos/forcequit` has to be added to that list before its panel opens. BxOS writes the list into `config.toml` only; a plugins command that also fixes `settings.toml` is planned.
