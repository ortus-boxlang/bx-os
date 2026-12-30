---
title: The BxOS Manual
order: 1
summary: BxOS brings an opinionated, beautiful and efficient desktop to Linux, built for developers.
---

# The BxOS Manual

**BxOS** brings an opinionated, beautiful and efficient desktop to Linux, built for developers. It turns a fresh CachyOS or Arch install into a finished developer OS: its own desktop shell (built on Hyprland and Noctalia), BoxLang and MatchBox, your apps, your shell, your AI agents, all chosen in one guided setup. It is a single native program written in [BoxLang](https://boxlang.io) and compiled with [MatchBox](https://matchbox.boxlang.io).

**Supported: CachyOS, Arch Linux, openSUSE Tumbleweed and Slowroll, Ubuntu 26.04 LTS and Debian 13.** See [Distributions](start/distributions.md) for what each one offers.

*This is the documentation for version {{ version }}.*

![BxOS: the BxOS theme with its wallpaper, the bar and a themed terminal](../assets/screenshots/themes/bxos.webp)

<video src="../assets/clips/theme-switcher.webm" poster="../assets/screenshots/panel-theme-switcher.webp" autoplay loop muted playsinline width="100%"></video>

Twenty-four themes, each with its own wallpaper: see them all in [Themes](customize/themes.md).

## Pick your path

<div class="bxos-cards">
<a href="start/"><strong>I am new</strong><span>Install in one command, answer the wizard, take the first-hour tour.</span></a>
<a href="desktop/"><strong>Use it every day</strong><span>The menu, the launcher, Control Center, windows and the Security center.</span></a>
<a href="customize/"><strong>Make it mine</strong><span>Themes, bar, fonts, shortcuts and your own config files.</span></a>
<a href="hotkeys/"><strong>Learn the keys</strong><span>Every hotkey on one page, in both key styles.</span></a>
</div>

## Install

```bash title="One line"
curl -fsSL {{ installUrl }} | bash
```

It checks your machine, downloads and verifies the release, installs everything, then starts the setup wizard. See [Install](start/install.md).

## What you get

| Chapter | What is in it |
|---|---|
| [Get BxOS](start/index.md) | Install, the wizard, your first hour, troubleshooting |
| [The desktop](desktop/index.md) | Hyprland and Noctalia, the menu, shortcuts, the launcher, monitors, power and the Security center |
| [Make it yours](customize/index.md) | Themes, bar and dock, fonts, accessibility, Boxy's look, your own config |
| [Code and tools](build/index.md) | BoxLang and MatchBox, developer tools, databases, VMs, the mail catcher, Android |
| [AI and Boxy](ai/index.md) | Coding agents, local models, your own BoxLang agents, MCP and privacy |
| [Data and services](data/index.md) | The app catalog, BxTimeMachine backups, NAS, the scheduler |
| [Keep it healthy](maintain/index.md) | Updates and channels, security, caches |
| [Hotkeys](hotkeys.md) | Every key BxOS binds, on one page |
| [Command reference](reference/index.md) | Every command and flag, config files |

Building on BxOS? [Extend BxOS](developer/index.md) covers the architecture and a tutorial for every extension point.

## How it behaves

- Nothing changes until you say so: every command prints a plan and needs `--yes`.
- Files you edit are kept. BxOS only rewrites files it wrote itself.
- Everything is also a command, with `--json` output, so you can script it.
