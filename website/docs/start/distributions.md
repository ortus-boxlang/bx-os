---
title: Distributions
order: 1
summary: CachyOS and Arch, openSUSE Tumbleweed and Slowroll, Ubuntu 26.04 and Debian 13: what differs and what is Arch-only.
---

# Distributions

BxOS runs on:

| Distribution | Package manager | Notes |
| --- | --- | --- |
| CachyOS, Arch Linux | pacman, AUR (yay) | The reference platform: every app and feature. CachyOS has `yay` in its repository; on plain Arch the installer builds `yay-bin` from the AUR. |
| openSUSE Tumbleweed, Slowroll | zypper | Flatpak for apps zypper lacks. |
| Ubuntu 26.04 LTS | apt | Noctalia from its own apt repository. Flatpak for apps apt lacks. |
| Debian 13 (trixie) | apt | Hyprland from trixie-backports, Noctalia from its own apt repository. kitty is the default terminal (Debian has no ghostty). |

On an Apple Silicon Mac, Arch Linux means [Asahi Alarm](apple-silicon.md).

BxOS works out which one you are on from `/etc/os-release`. Other systems are not supported.

## The catalog per distribution

The app catalog has two parts:

- `src/resources/catalog/apps.json` says what each app is: its name, category, tier and profiles. It is the same everywhere.
- `src/resources/catalog/install/DISTRO.json` says how to install it on that distribution: the packages, Flathub, or a script. `ubuntu.json` extends `debian.json` and lists only what differs.

An app that a distribution's file does not list is not offered there. `bxos catalog show ID` says so.

```bash
bxos catalog coverage                 # how many apps each distribution offers
bxos catalog list --distro debian     # the catalog as another distribution sees it
bxos catalog check                    # validates every install file
```

When the distribution has no package for an app, BxOS installs it from Flathub, for your user only (`flatpak install --user`). It adds the Flathub remote, and installs flatpak first, when they are missing.

## Extra repositories

Some packages come from outside the main archive. BxOS adds these repositories only when the install needs them, and only once:

- **Debian 13:** `trixie-backports`, for Hyprland and its tools (hyprland, hypridle, hyprlock, uwsm, the portal, quickshell). They install with `apt-get install -t trixie-backports`, so the newer libraries they need come from backports too. A system that already lists backports is left as it is.
- **Debian 13 and Ubuntu 26.04:** Noctalia's apt repository at pkg.noctalia.dev, for the `noctalia` shell and `noctalia-greeter`. The login screen is greetd + Noctalia Greeter on all four distributions (as on current CachyOS); `setup hyprland` installs both packages and makes greetd the display manager. On Debian/Ubuntu the apt packages configure greetd themselves; BxOS still disables any other display manager so two never contend for the login screen.

## What is Arch-only

- **The AUR.** `bxos pkg search --aur` and AUR installs work only on Arch.
- **`bxos kernel`.** Kernel switching uses Arch's kernel packages.
- **The boot splash.** It is built with mkinitcpio.
- **xremap.** On other distributions, install it yourself (its release binary or `cargo install`). BxOS then configures it the same way.
- **Nerd Fonts packages.** openSUSE, Debian and Ubuntu do not package them. `bxos appearance font install` says so and points to nerdfonts.com.

## Contributing an install file

`bxos catalog map DISTRO` proposes the install file for a distribution. Run it on that distribution (a container is enough). It asks the package manager for each app's Arch package names, then Flathub, and reports each app as found, flatpak or missing. With `--write` it updates `src/resources/catalog/install/DISTRO.json`. Review the result before you commit it.

```bash
docker run --rm -it -v "$PWD":/src -w /src debian:trixie bash
bxos catalog map debian --write
```

Arch names spelled differently on a distribution go in the file's `names` map (for example `fd` is `fd-find` on Debian). An empty value means the distribution needs nothing for that package. In a file that `extends` another, `{ "source": "none" }` drops an app the parent offers and this release lacks.
