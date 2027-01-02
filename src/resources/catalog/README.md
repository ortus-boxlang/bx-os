# BxOS catalog

`apps.json` is the app catalog (schema 4): what each app is (name, category, tier, profiles, description). How to install an app lives in one file per distribution under `install/`: `arch.json` (CachyOS and Arch), `suse.json` (openSUSE Tumbleweed and Slowroll), `debian.json` (Debian 13) and `ubuntu.json` (Ubuntu 26.04, extends `debian.json`). An app a distribution's file does not list is not offered there. Web apps (`source: web`, `url`) stay in `apps.json` and need no install entry. See docs/guides/distributions.md.

Install file (schema 1): `distro`, `title`, `packager`, optional `extends`, `defaults` (`terminal`), `names` (Arch package name to this distribution's, `""` when it needs none), `repos` (extra repositories added before a package in their `for` list), and `apps` (id to its install entry). `bxos catalog map DISTRO --write`, run on that distribution, proposes the entries.

- `tier`: `default` (installed by a plain install) or `optional` (offered in the picker). Apps that are not listed are not part of the catalog.
- `image` (optional): `false` leaves the app out of Try images. `bxos install --edition=try` (and `bxos init --defaults --edition=try`, which the image factory runs) skips it in the default set and in profiles; naming the app still installs it, and Setup offers it. Every other install ignores the field.
- `source` (install file): on Arch `pacman` (official or CachyOS repo), `aur`, `pkgbuild` (build from a public PKGBUILD with `makepkg` as the normal user), `script`, `unresolved` (no installable package found yet); on openSUSE `zypper`, on Debian and Ubuntu `apt`; everywhere `flatpak` (Flathub, `--user`) and `script`.
- `targets` (install file): package names, or Flathub application ids for `flatpak`.
- `repo_targets` (install file, optional): pacman packages that install the app in place of its source when a configured repository has all of them, such as `strata-bin` from [bxos] for the Strata script. An `aur` app does this with its own `targets`, so it needs no `repo_targets`. Elsewhere the app installs from its source. The AUR packages that [bxos] builds are pinned in `packaging/aur.txt`.
- `origin`: why the entry exists (`owner-pick`, `omarchy-desktop`, `omarchy-web`, `omarchy-shell-tool`, `gaming`, `owner-request`).
- `macos`: suggested macOS equivalent. A suggestion, not a verified mapping.
- `provides` (install file, script apps, optional): the program the installer puts in `~/.local/bin` (or on the PATH). An app with it counts as installed when that program is there, so a re-run does not run the installer into "already exists" (strata).
- `conflicts` (install file, optional): packages this one cannot be installed beside (timeshift and `cachyos-snapper-support`). When one of them is installed, `bxos install` skips the app and says why, instead of failing the whole transaction.
- `cpus` (install file, optional): the CPUs the entry installs on (`x86_64`, `aarch64`); every CPU when absent. On any other CPU the app is not offered: `bxos catalog show ID` says it has no build for that CPU (exit 4). Zoom and OnlyOffice are `["x86_64"]`.
- `x86_64` / `aarch64` (install file, optional): an object whose keys replace the entry's on that CPU (`source`, `targets`, `repo`, `pkgbuild`, `aur_targets`, `repo_targets`, `script`, `verified_on`, `note`, `conflicts`, `provides`; not `tier`). On aarch64 Vicinae is the AUR source package `vicinae` and Podman Desktop comes from the AUR. `catalog check` checks the catalog as each CPU sees it. `BXOS_CPU` stands in for the machine's CPU (tests).
- `verified_on` (install file): date the package target was resolved against the CachyOS repos (cachyos, v3, v4), Arch (core, extra, multilib) and the AUR.

Status: draft for testing. `pkgbuild.ref` is `master` and must be pinned to a commit before an installer uses it. The Omarchy app inventory comes from the unofficial store omarchyapps.com and the Omarchy 4.5 notes. Curation continues after testing.

## Schema 3 (presentation metadata)

- `groups`: ordered top-level sections (`id`, `title`, `blurb`, `order`). `categories`: ordered sub-sections (`group`, `title`, `order`). Every app's `group` is a group `id` and its `category` is a category `title` of that group. Apps are stored sorted by group, category, default tier first, then name.
- `description`: one line for a picker. `description_source` says where it came from: `arch` (official package description), `aur` (AUR description), `pkgbuild` (the `pkgdesc` of the Omarchy PKGBUILD) or `curated` (written by hand: web apps, multi-package entries, unresolved entries).
- `homepage`: upstream URL from the same package metadata, or the web app URL.
- `macos`: macOS equivalent or "(same)" when the app exists on macOS, `null` when there is no useful mapping.
- Found while enriching: the AUR package `hype` is a Twitch tool, not the Omarchy presentation app, so `hype` is now `unresolved`.

## Profiles and shells (0.3.0)

- `profiles`: ordered top-level list (`id`, `title`, `blurb`, `order`), like `groups`. An app joins profiles through `profiles`, a map of profile id to `default` or `optional` for that profile: `{ "jq": { "core": "default", "terminal": "optional" } }`. `install --profile=NAME` installs the `default` members; `--optional` adds the `optional` ones. An app's own `tier` still decides a plain `install`. Every profile needs at least one `default` member.
