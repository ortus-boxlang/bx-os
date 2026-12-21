---
title: Full OS mode
order: 1
summary: BxOS as the whole operating system, not a layer on a distribution someone installed. Used by Try BxOS and by a future BxOS ISO.
---

# Full OS mode

Status: **built** (`bxos.util.FullOs`, the `bxos-full-os` package, shown by `bxos about`, `bxos status` and `bxos doctor`). The one-step update is `bxos update all` (every install, not only full OS mode).

Today BxOS installs on top of a distribution someone already installed and set up: they made the account, picked the keyboard and time zone, and own the system. In **full OS mode** BxOS is the whole system. It comes as a ready disk image, so BxOS itself has to do what an installer usually does, and it owns updates of the whole machine.

Full OS mode has two editions:

| Edition | Where | Built by |
| --- | --- | --- |
| `try` | The Try BxOS virtual machine on Windows and macOS | [The image factory](factory.md) |
| `iso` | A future BxOS install medium for real hardware | The same factory, with an installer step (later) |

Both share the rules on this page. The `try` edition adds the [guest package](guest-package.md).

## The two ways to get BxOS

### Install on top of a distribution (today)

The person already installed CachyOS or Arch (or another supported distribution), made their account, and set the keyboard and time zone. The one-line installer adds BxOS to that system.

```mermaid
flowchart TD
  A["Person installs CachyOS or Arch, makes an account"] --> B["curl ... install.sh | bash (web-install.sh)"]
  B --> C["Checks: distribution, not root, CPU, sudo"]
  C --> D["Downloads and verifies bxos-linux-CPU and the install bundle"]
  D --> E["install.sh stages, as the person, with sudo: packages, toolchains, binary, path, core"]
  E --> F["The setup wizard: bxos init (the person's answers, or --defaults)"]
  F --> G["Log out, sign in: the BxOS desktop"]
  G --> H["bxos welcome on the desktop"]
```

### Full OS (Try BxOS, later the ISO)

BxOS is the whole system. The image factory does the install once, with the defaults, and the machine only asks for the account on its first boot.

```mermaid
flowchart TD
  subgraph F["Image factory (CI, once a month)"]
    F1["Arch packages from the month's snapshot: pacstrap base, kernel, Limine, snapper"] --> F2["bxos-full-os marker package"]
    F2 --> F3["Temporary build user bxos-build, passwordless sudo"]
    F3 --> F4["The same install as on top of a distribution: install.sh stages, then bxos init --defaults --yes"]
    F4 --> F5["Build home becomes /etc/skel: personal files left out, home paths become @BXOS_HOME@"]
    F5 --> F6["Remove the build user, enable bxos-first-boot.service"]
    F6 --> F7["Checks, compress, publish the image to S3"]
  end
  subgraph H["Try BxOS app (Windows or macOS)"]
    H1["Downloads and verifies the image"] --> H2["Starts the VM with the host's keyboard, language and time zone"]
  end
  subgraph B["First boot (once)"]
    B1["bxos first-boot on the console"] --> B2["Language, Keyboard, Time zone (from the host in try), then the account"]
    B2 --> B3["useradd -m copies /etc/skel; @BXOS_HOME@ replaced with the new home"]
    B3 --> B4["Locale, keyboard, time zone, hostname; first-boot.json written"]
  end
  F7 --> H1
  H2 --> B1
  B4 --> D["The BxOS desktop, already set up with the defaults"]
  D --> E["bxos welcome on the desktop; bxos init changes any choice"]
```

Both paths run the same install steps. The difference is who runs them and when: the person on their own system, or the factory once for every Try BxOS machine.

## Detection

A machine is in full OS mode when the file `/usr/lib/bxos/full-os.json` exists. It is owned by a package (`bxos-full-os`), so pacman tracks it, and nothing in a user's home can turn the mode on.

```json
{
	"v": 1,
	"edition": "try",
	"image": "1.0.0",
	"arch": "x86_64",
	"snapshot": "2026-12-01",
	"build": "57",
	"built": "2026-12-21T04:17:00Z",
	"commit": "abc1234",
	"bxos": "1.0.0+412"
}
```

| Field | Meaning |
| --- | --- |
| `v` | The file's format version. |
| `edition` | `try` or `iso`. |
| `image` | The image version the machine was created from. It never changes after the first boot. |
| `arch` | `x86_64` or `aarch64`. |
| `snapshot` | The date of the package snapshot the image was built from. |
| `build`, `built`, `commit` | The image's build id (the Try images run number), build date and the bx-os commit. Optional: images from before 1.0.0 lack them. |
| `bxos` | The bxos build the image shipped (`1.0.0+412`). Optional. |

One BoxLang class, `bxos.util.FullOs`, reads it, the way `bxos.util.Distro` reads `/etc/os-release`. Every other class asks it, and no class reads the file itself. Without the file every command behaves exactly as today. `bxos` never writes the file.

A file that exists but is broken (bad JSON, an unknown `v` or `edition`, missing fields) still means full OS mode: `bxos doctor` warns about it, and `bxos update` still takes its snapshot. Tests point at another file with `BXOS_FULL_OS_FILE`.

### `bxos.util.FullOs`

| Method | Returns |
| --- | --- |
| `init( env = "" )` | The instance; `env` is a `bxos.util.Env` for tests |
| `path()` | The marker file's path |
| `active()` | True when the file exists |
| `info()` | `{ v, edition, image, arch, snapshot, build, built, commit, bxos }`, or `{}` when not active. Read once |
| `edition()` | `"try"`, `"iso"` or `""` |
| `isTry()` | True for the `try` edition |
| `image()`, `snapshot()` | Strings, `""` when missing |
| `problems()` | What is wrong with the file, as sentences; empty when it is fine |
| `parse( text )` | `{ info, problems }`. Pure, for tests |
| `summary()` | One line for people, for example `Try BxOS image 1.0.0 (build 57, built 2026-12-21), packages from 2026-12-01` |

Where it shows first: `bxos about` (a `fullOs` block in `--json`, one line in text), `bxos status` (the same line) and `bxos doctor` (a warning when `problems()` is not empty). There is no new command.

### The marker package

`packaging/bxos-full-os/PKGBUILD`, shared by both editions. The factory builds it with the edition and image version and installs it in the image. It is never published to a repository, so pacman never upgrades it and `image` stays the version the machine was created from.

## What changes in full OS mode

| Area | Install on a distribution (today) | Full OS mode |
| --- | --- | --- |
| Account | The person made it before installing BxOS | The [first-boot step](first-boot.md) creates it |
| Keyboard, language, time zone | Set by the distribution's installer | Set by the first-boot step (from the host in `try`) |
| `bxos init` | The installer wizard | Already applied when the image was built. `bxos init` can be run again to change choices, as today |
| `bxos update` | Updates BxOS; `bxos system update` updates packages; `bxos update all` does both | The same commands. `bxos update all` (the Update buttons) takes a snapper snapshot, updates the packages, then BxOS; the snapshot shows in the Limine boot menu for rollback |
| Boot menu | The distribution's | Limine, with snapper snapshots as entries |
| `bxos status`, `bxos about` | Show the distribution | Also show the edition, the image version and the snapshot date |
| Hardware commands | Act on the hardware | `try`: power, battery and display follow the host; the commands say so instead of failing (see [guest package](guest-package.md)) |

What does not change: the catalog, themes, the desktop, keys, every command and its flags, and the command contract (plan before `--yes`, `--json`, exit codes).

## Building images: everything baked in, with the defaults (decided 2026-12-12)

The image has it all: every package of the default set, `bxos`, the toolchains (Java, BVM, BoxLang, MVM, MatchBox) and the desktop set up with the wizard's defaults. First boot then only asks for the account and is fast, with no downloads.

How the factory gets there, with no change to how BxOS installs:

1. It creates a temporary build user, `bxos-build`, with passwordless sudo for the build only.
2. As that user it runs the same install a person runs: `install.sh --yes`, then `bxos init --defaults --yes`. System changes (packages, services, the login screen) land in the image; user changes (dotfiles, Hyprland, Noctalia, the shell, the toolchains under the home folder) land in `/home/bxos-build`.
3. That home becomes the template for new accounts: it is copied to `/etc/skel` (files `useradd -m` copies into every new home), minus anything personal or machine specific (caches, logs, keyrings, SSH keys, shell history).
4. Absolute paths to `/home/bxos-build` inside those files are replaced with a placeholder, `@BXOS_HOME@`, and recorded in `/usr/share/bxos/skel-paths.txt`. The factory fails when one it does not know how to replace is left.
5. The build user and its sudo rule are removed.

At first boot, `useradd -m` copies the template into the new home, and the first-boot step replaces `@BXOS_HOME@` in the files listed in `skel-paths.txt` with the real home path. A person installing on a distribution never sees any of this.

Why not a split install: running the system part at build time and recording the user part for first boot would touch every install step, and first boot would have to download the toolchains (minutes, and only with a network).

## Open points

- Whether `iso` uses the same first-boot step unchanged, or adds disk selection before it.
- Toolchains under the home folder are copied into every new account; fine for one account, worth moving system wide if an image ever has several.
- Which hardware commands need a `try` note, listed command by command in the command contract when the work starts.
