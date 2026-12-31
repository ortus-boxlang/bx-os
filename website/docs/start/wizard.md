---
title: The setup wizard
order: 3
summary: One guided form for every choice. Re-run it any time.
---

# The setup wizard

The wizard asks for your choices once, shows the commands it will run, and does nothing until you confirm. Re-run it any time with `bxos init`.

```mermaid
flowchart LR
    A["Answer the pages"] --> B["Review: the exact commands"]
    B --> C{"Confirm?"}
    C -->|"yes"| D["Install screen"]
    C -->|"no"| E["Nothing changed"]
    D --> F["Summary and saved answers"]
```

The install itself asks nothing. `bxos init --defaults` sets up the base system (the desktop, login screen, boot splash, launcher, Mac-style keys, terminal, default apps, Java 21 and Rust, the update channel, the laptop power tools and the firewall), and every question waits for **Setup**, which opens the first time you log in (see below).

`bxos init` asks the same questions ahead of time, in a full-screen form with the Setup pages: **Theme**, **Desktop feel**, **Input extras**, **Developer**, **Toolchains**, **Containers**, **Apps**, the three AI pages, then the optional **Backups and NAS** and **VMs and Android**, and a review screen that lists exactly the commands it will run. With the Customize choice on the Apps page there is one more page per catalog group. Nothing runs until you confirm. Before Setup has run, it installs the base system and saves your answers, and Setup opens at the next login with them filled in. Once Setup has been done, `bxos init` runs every step.

<video src="../../assets/clips/wizard.webm" poster="../../assets/screenshots/wizard-welcome.webp" autoplay loop muted playsinline width="100%"></video>

| | |
| --- | --- |
| ![The welcome screen](../../assets/screenshots/wizard-welcome.webp)<br>**Welcome** | ![The Input page: keyboard layouts, scrolling, the Mac-style keys](../../assets/screenshots/wizard-input.webp)<br>**Input:** layouts, scrolling, shortcut style |

## The theme page

The **Theme** page (in the Welcome setup) lists every theme in `src/resources/themes/`, `BxOS` the default, and the wallpaper packs to download. It applies the moment you leave the page, so the colors change under the panel. The icon set is not asked: BxOS's own icons are used. Later: `bxos theme set NAME` or the Appearance panel.

The Theme page also asks for the **Sounds**: the BxOS sound theme (the default, made from KDE's Ocean and Ubuntu's Yaru), Ocean, Classic (freedesktop) or Off, and whether the **startup sound** plays while the boot screen shows. Later: `bxos setup sounds theme NAME --yes`, `bxos setup sounds startup on|off --yes`, and `bxos setup sounds play` to hear one. In an answers file the keys are `sounds` (`bxos`, `ocean`, `freedesktop` or `off`) and `startup_sound` (true or false).

The installer also puts the BxOS boot splash and login screen in place without asking (`bxos setup boot` and `bxos login enable`; each step is skipped on a machine without Plymouth or greetd). To leave them out, set `boot_splash` or `login_screen` to `false` in an answers file.

The firewall is on from the first boot too: the installer installs the catalog's Security profile (firewalld, OpenSnitch and arch-audit: `bxos profile-install security`), turns firewalld on (`bxos security firewall on`), makes `public` the zone for networks it has not seen (`bxos security firewall zone public`) and puts the network you are on in the Home profile (`bxos security profile use home`). If a step cannot run (no network to install firewalld, no sudo) it is skipped and the summary shows the command to run later. To leave all of it out, set `firewall` to `false` in an answers file. See [Security center](../desktop/security.md).

The **Input extras** page asks about your fingerprint reader, but only when one is found: it turns the fingerprint on for `sudo`, password prompts and the lock screen (never the login screen), and the summary tells you how to enroll a finger. It also asks about face sign-in, but only when an infrared camera is found: it turns face sign-in on for the login screen (off by default; the installer's Extras answer picks it), and the summary tells you to set up your face in the Security center. The **Desktop feel** page asks about keyboard layouts, natural scrolling, and the shortcut style: "Mac-style Super keys" (on by default) and, when it is on, "Which keyboard do you type on?" (PC: Alt and Win are swapped so Alt acts as Cmd; Apple: no swap). When an Apple Magic or Logitech device is paired or plugged in (or the Mac-style keys are on) **Input extras** also asks "Input devices" (default: detect); the answer becomes the optional step `bxos input offer`, see [Mice, trackpads and keyboards](../desktop/input.md). Off keeps the Traditional keys (classic Super-key tiling keys). The install sets the Mac-style keys up by default, and Setup applies your answer at the end. The answers become `bxos keys style` and the xremap setup, which is installed either way because copy, paste, cut and select all are remaps in both styles. See [Shortcuts](../desktop/shortcuts.md).

## Setup (first login)

The install sets up the base system and asks nothing. Every choice waits until you log in to BxOS for the first time, so you see each change on your real desktop.

At your first login Setup opens by itself, once Noctalia is up. It is the Noctalia panel `bxos/setup` (opened with `noctalia msg panel-open bxos/setup:panel`, the same as `bxos welcome`; at login it waits until Noctalia has loaded the plugin, up to 3 minutes), backed by `bxos wizard spec|state|apply`. The side list groups its pages in chapters:

| Chapter | Pages |
|---|---|
| Look and feel | Theme, Desktop feel (tiling or floating windows, workspaces, scroll direction, keyboard layouts, Mac-style keys), Input extras (night shift, fingerprint, face sign-in, hot corners, mouse and trackpad helpers) |
| Your tools | Developer (git, shell, terminal, SSH key, editor, your dotfiles), Toolchains, Containers (engine, databases, mail catcher), Apps (browser, file manager, VPN, password manager, gaming and the rest) |
| AI | Coding agents, Local AI, Boxy (its model, and whether it checks plugins) |
| More (optional) | Backups and NAS, VMs and Android. Closed by default: Next skips them until you open More in the side list. |

The last page, **You're set**, lists the keys to remember (read from your real shortcuts, so a key you changed shows as you set it) and applies everything. **Skip the rest** (from the second page on) applies the pages you went through and ends Setup; the pages after it run nothing. **Skip setup** ends it with nothing applied.

The final run installs apps and tools with sudo. When sudo wants your password, Setup shows an **Administrator password** page first: type it once, Setup checks it and the whole run uses it. It is handed to `bxos wizard apply` through a private file that bxos deletes at once, and it is never saved. **Back** returns to the pages.

On **Desktop feel**, choose **Floating, Mac style** or **Floating, Windows style** for a macOS-like desktop where new windows overlap and you move and resize them yourself. The choice floats the windows already on the current workspace and stays on for new windows and later logins. You can still tile one window with **Super+T** (**Super+Alt+T** with Mac-style keys), or choose a tiled layout later with `bxos appearance layout dwindle`.

The Local AI page is one list of tools, and you can tick more than one: llama.cpp (managed by BxOS, ticked by default), Ollama, LM Studio, Jan, KoboldCpp and GPT4All. llama.cpp is the one BxOS sets up and keeps for you (it picks models that fit your hardware); the model picks and tuning questions appear only while it is ticked. The other tools are installed as packages.

- **Theme and Desktop feel apply live.** The moment you leave one of them, its choices are applied, so the colours, windows and keyboard change under the panel. The bar, dock, app grid, clock, weather and screensaver are not asked here any more: change them with `bxos appearance ...`, `bxos time world`, `bxos weather` and `bxos screensaver`, or in the Control Center.
- **The rest applies at the end.** It installs packages first (and AI downloads several GB), so it runs together on the progress screen.
- **The launcher is not a question.** Vicinae is the BxOS launcher and menu, so the install always installs and sets it up (its theme, BxOS's actions and file search), before you first log in. Three-finger trackpad gestures are set up in the install too (they need your `input` group, which a login picks up); an answers file can set `gestures` to `false`. `bxos runner set NAME` still switches it later.
- **The session opens it once.** When it finishes (Finish counts even when some steps failed), or you skip it, BxOS remembers that in `~/.local/state/bxos/welcome-done` and never opens it again by itself. Run it any time with plain `bxos welcome` (it opens the panel), from the menu under Setup, Welcome setup, or from the Welcome setup quick action.
- **For scripts:** `bxos init --answers=FILE --yes` runs every step, the install and Setup, and marks Setup as done. `bxos welcome --answers=FILE --yes` runs only the Setup steps.

## An old package database

On Arch and CachyOS, pacman installs from its local copy of the package lists. When that copy is more than 12 hours old and updates are pending, the mirrors may no longer have the files it names, and the install fails with `404`. After you press Enter on the review, BxOS checks this before the first step. If the database is stale it stops, keeps your answers and tells you to run:

```bash
sudo pacman -Syu
```

Then run `bxos init --rerun`. The review page shows the same message in yellow above your answers, so you can fix it before you press Enter; Enter still works, and the install stops with the same message if the database is still old. `bxos setup hyprland`, `setup shell`, `setup terminal` and `setup xremap` stop the same way. If `checkupdates` (from `pacman-contrib`) is missing, only the age is known and you get a warning instead.

## The install screen

When you press Enter on the review, the wizard stays on screen and installs. It does not drop back to a scrolling terminal.

- **Progress.** A bar in your theme's colours, `7 of 16 steps`, the step that runs now with a spinner and how long it has run, and the last line it printed. The apps step also shows its own count (`12 of 43`) while the package manager installs.
- **It says when it is quiet.** A download or a package build can print nothing for minutes. After 8 seconds without output the line says `no output for 42 s` and what the step is running right now (for example `pacman -S ...`, `makepkg`, `curl`), so a long step does not look stuck. Package installs, AUR builds and install scripts print as they go, so you see them in the log (`v`) while they run; a step that waits for a password shows as `sudo`.
- **`v` opens the log** under the bar: every line every step prints, live, with the step it came from. Arrows, PgUp and PgDn scroll it; `End` follows the newest line again; `v` closes it.
- **Ctrl+C asks first.** `y` stops: the running step is killed and the rest is not run.
- **When it ends** the screen shows what worked and what failed, with the exit code and the last line of each failure, and where the log and your answers are saved. `r` runs the failed steps again; Enter leaves. When the steps changed your session, groups or keys, `l` offers to log out (after a `y`); when they changed the boot screen, the login screen or a driver, `b` offers to reboot instead. Nothing happens without the `y`.
- **Your password once, on the screen.** The steps run in the background and the screen owns the terminal, so a sudo prompt could neither be seen nor answered. When sudo would ask for a password, the screen asks for it first (typed hidden, three tries, Esc cancels before anything runs). The steps then run with no terminal and a small helper that gives `sudo` the password. It lives in one file only you can read (mode 600, in a private folder under `$XDG_RUNTIME_DIR`, which is memory, not disk), is never on a command line or in the log, and is deleted when the install ends. If you have no `$XDG_RUNTIME_DIR` or no `setsid`, BxOS asks on the normal terminal before the screen starts instead, and relies on sudo's ticket. With a valid sudo ticket or `NOPASSWD`, nothing is asked.

A step that fails does not stop the others (a missing package should not cost you your keys and defaults): the plan goes on and the failure is shown at the end. Re-running the wizard repeats only what is still missing.

Some things are **skipped, not failed**, and the end says why and how to do them later: the LazyVim starter when `~/.config/nvim` already exists (your config is left alone), Podman's Docker compatibility when the `docker` package is installed (it conflicts with `podman-docker`: remove Docker first, or choose Docker as the engine), an app that conflicts with a package you have (timeshift next to CachyOS's `cachyos-snapper-support`), and an app your distribution's catalog does not offer. `bxos init --dry-run` prints the first two as notes before anything runs.

### What it says when it ends

After you leave the screen the terminal keeps a summary:

```
Done: 29 steps

Already in place (nothing to do):
  editor-lazyvim  /home/you/.config/nvim already exists, so it was left alone. ...
                  later: bxos editor lazyvim --yes
Needs your decision:
  docker-compat   the docker package is installed and conflicts with podman-docker. ...
                  later: bxos containers docker-compat --yes
Skipped:
  session         the BxOS session is not installed here, so there is nothing to preselect. ...

Saved:
  Your answers  ~/.config/bxos/answers.json   (run them again: bxos reinstall)
  The log       ~/.local/state/bxos/logs/init-20261127-160037.log

Next:
  1. Log out and back in, and pick BxOS at the login screen: ... Log out now with: bxos system logout --yes
  2. Open a new terminal to get the new shell and prompt.
  3. See what is set up on this machine: bxos status        Change anything later: bxos menu
```

Something that is already there (Boxy, a Neovim config of yours) is **in place**, not an error. A conflict (the `docker` package against Podman's Docker compatibility) **needs your decision**. Anything else that could not run here is **skipped**, each with the command to do it later. Your answers are saved in `~/.config/bxos/answers.json`; run them again with `bxos reinstall`, or change them and import the file with `bxos init --from=FILE`.

### The log file

Every install writes a log you can read later or send for debugging: `~/.local/state/bxos/logs/init-YYYYMMDD-HHMMSS.log`. It has the BxOS version and the system, the plan, each step's command, every line it printed, its exit code and how long it took, and every exception with its message and stack. Next to it, a folder of the same name holds each step's raw output. The last 20 runs are kept. The path is printed when the install ends and shown on the screen.

`bxos init --plain` keeps the old streaming output instead of the screen, and `bxos init --answers=FILE --yes --screen` runs a saved answers file on the screen. Both write the same log.

## How do you want to start?

After the welcome screen the wizard asks how to begin:

| Choice | What happens |
|---|---|
| **New install** | The whole wizard, page by page, from the defaults (what this machine already has is still marked `✓ installed`). |
| **Import answers from a file** | You type the path of an answers file (`bxos init --export=FILE` makes one; `~/` works). The answers go on top of the defaults and you land on the **review**, ready to go. Esc on the review goes back to the pages if you want to change something. A file that is not there, or is not an answers file, is an error on the screen; keys this version does not ask are ignored and counted ("Imported 24 answers from ... (2 not used by this version)"). |
| **Use my saved answers** | Shown only when you have run the wizard before: your last answers plus what the machine has, straight to the review. |

`bxos init --fresh`, `--rerun` and `--from=FILE` already say how to begin, so they skip this question.

## Run it again

On a machine that is already set up the wizard starts from your saved answers plus what it finds on the system, and marks installed options with `✓ installed`.

| Command | Starts from |
|---|---|
| `bxos init` | your saved answers and what the system has (tune) |
| `bxos init --rerun` | your saved answers only |
| `bxos init --fresh` | the defaults |
| `bxos init --from=FILE` | an answers file from another machine |

Nothing the machine already has is ever removed. `bxos status` shows the same scan without opening the wizard.

## Without a terminal

```bash
bxos init --answers=answers.json --yes     # apply an answers file
bxos init --defaults --yes                  # the wizard's default answers
bxos init --dry-run                         # show the plan only
bxos init --export=answers.json             # save your answers for another machine
```

Answers are saved in `~/.config/bxos/answers.json` (mode 600). They never contain secrets.

## Defaults worth knowing

| Question | Default |
|---|---|
| Desktop | The BxOS shell |
| Shortcut style | Mac-style Super keys on a PC keyboard (Alt and Win swapped) |
| Top bar layout | Standard |
| App grid style | Launchpad |
| Color theme | BxOS |
| Default browser | Brave |
| Workspaces | 4 |
| Shell | zsh with the Starship prompt (Catppuccin Powerline) |
| Terminal | Ghostty |
| File manager | Strata |
| Toolchains | Java and Rust |
| Containers | Podman (with `docker` commands mapped to it) |
| Dictation | Superwhisper (Voxtype is the alternative) |
| Updates | stable channel, daily notification |

## What is always installed

BoxLang, Java 21 (switched with jenv) and Rust (rustup, stable) are part of the stack, so the Toolchains page does not ask about them. It asks for extra Java versions (21 stays global), the IDEs and editors you want (VS Code, IntelliJ IDEA Community, Zed, Cursor, Sublime Text) and the other toolchains. The BoxLang extension question only appears when VS Code is ticked.

## When things are installed

The review lists the steps in order. Apps, including the IDEs and any local model apps you ticked, come first. The local AI setup (llama.cpp and the model downloads) is one step near the end, and only runs when you answered "now"; otherwise nothing is downloaded.

## When it finishes

The last screen is a summary: what failed (press `r` to retry), what to do next (log out, reboot, open a new terminal), what needs your decision, what was skipped and the command to do it later, and where your answers and log are saved. Press `d` to see every step.
