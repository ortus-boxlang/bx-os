---
title: Full OS mode
order: 1
summary: BxOS as the whole operating system, not a layer on a distribution someone installed. Used by Try BxOS and by a future BxOS ISO.
---

# Full OS mode

Status: **design.**

Today BxOS installs on top of a distribution someone already installed and set up: they made the account, picked the keyboard and time zone, and own the system. In **full OS mode** BxOS is the whole system. It comes as a ready disk image, so BxOS itself has to do what an installer usually does, and it owns updates of the whole machine.

Full OS mode has two editions:

| Edition | Where | Built by |
| --- | --- | --- |
| `try` | The Try BxOS virtual machine on Windows and macOS | [The image factory](factory.md) |
| `iso` | A future BxOS install medium for real hardware | The same factory, with an installer step (later) |

Both share the rules on this page. The `try` edition adds the [guest package](guest-package.md).

## Detection

A machine is in full OS mode when the file `/usr/lib/bxos/full-os.json` exists. It is owned by a package (`bxos-full-os`), so pacman tracks it, and nothing in a user's home can turn the mode on.

```json
{
	"v": 1,
	"edition": "try",
	"image": "2026.12.1",
	"arch": "x86_64",
	"snapshot": "2026-12-01"
}
```

| Field | Meaning |
| --- | --- |
| `v` | The file's format version. |
| `edition` | `try` or `iso`. |
| `image` | The image version the machine was created from. It never changes after the first boot. |
| `arch` | `x86_64` or `aarch64`. |
| `snapshot` | The date of the package snapshot the image was built from. |

One BoxLang class, `bxos.FullOs`, reads it. Every other class asks it (`FullOs::active()`, `FullOs::edition()`), and no class reads the file itself. Without the file every command behaves exactly as today.

## What changes in full OS mode

| Area | Install on a distribution (today) | Full OS mode |
| --- | --- | --- |
| Account | The person made it before installing BxOS | The [first-boot step](first-boot.md) creates it |
| Keyboard, language, time zone | Set by the distribution's installer | Set by the first-boot step (from the host in `try`) |
| `bxos init` | The installer wizard | Already applied when the image was built. `bxos init` can be run again to change choices, as today |
| `bxos update` | Updates BxOS; `bxos system update` updates packages | Both, as one step: a snapper snapshot, then packages, then BxOS. The snapshot shows in the boot menu for rollback |
| Boot menu | The distribution's | Limine, with snapper snapshots as entries |
| `bxos status`, `bxos about` | Show the distribution | Also show the edition, the image version and the snapshot date |
| Hardware commands | Act on the hardware | `try`: power, battery and display follow the host; the commands say so instead of failing (see [guest package](guest-package.md)) |

What does not change: the catalog, themes, the desktop, keys, every command and its flags, and the command contract (plan before `--yes`, `--json`, exit codes).

## Building images needs an image mode in the installer

The wizard writes two kinds of things:

- **System changes:** packages, services, the login screen, the boot splash. These can be applied while the image is built, as root, with no user.
- **User changes:** the dotfiles and settings in a home folder (Hyprland, Noctalia, the shell, the terminal, the theme). There is no user at build time, so these wait for the account.

So the installer gets an **image mode**: `install.sh --yes --image` (and `bxos init --image --defaults`) applies only the system changes and records the user changes it would make in `/usr/share/bxos/first-user.json`. The first-boot step applies that file to the new home. A person installing on a distribution never sees image mode.

## Open points

- The package name for the marker (`bxos-full-os`), or a field in an existing package.
- Whether `iso` uses the same first-boot step unchanged, or adds disk selection before it.
- Which hardware commands need a `try` note, listed command by command in the command contract when the work starts.
