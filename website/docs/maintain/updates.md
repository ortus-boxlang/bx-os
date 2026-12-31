---
title: Updates and channels
order: 1
summary: Stable and snapshot channels, update checks, notifications, and system updates.
---

# Updates and channels

Use this page to update BxOS, get told when something is waiting, and update the system safely.

## Try it

```bash
bxos update check              # exit 10 means an update is available
bxos update apply --yes        # download, verify, replace atomically (the program and the images)
bxos update rollback --yes     # put back the program the last update replaced
bxos system update --yes       # snapshot first, then the system packages
bxos update all --yes          # everything in one step: snapshot, packages, then BxOS
```

The channel you installed from is remembered (`bxos update channel` shows and changes it). Until the first stable release the default is **snapshot**; a stable build is signed, a snapshot build is checked by SHA-256.

```mermaid
flowchart LR
  A["Channel: stable or snapshot"] --> B["Version info and checksums"]
  B --> C["bxos update check"]
  C -->|"exit 10"| D["bxos update apply"]
  D --> E["Verify signature and SHA-256"]
  E --> F["Replace the program atomically"]
  G["bxos system update"] --> H["Snapshot"] --> I["pacman and AUR update"]
  J["bxos update all"] --> H
  I -.->|"update all only"| D
```

The diagram shows the flows: BxOS updates itself from its channel after verifying, the system update takes a snapshot first, and `update all` does both in that order.

## Pick a channel

| Channel | What it is |
|---|---|
| `stable` | Tagged releases |
| `snapshot` | The bleeding edge: a build of every push to `development` |

```bash
bxos update channel            # show
bxos update channel snapshot       # switch
```

Both are also in the control center (Settings, Updates).

## Update BxOS

```bash
bxos update check              # exit 10 means an update is available
bxos update apply --yes        # download, verify, replace atomically
```

On the stable channel the release information is signed (Ed25519) and the binary's SHA-256 is checked against it; a bad signature or checksum changes nothing. The snapshot channel is checked by SHA-256 only.

`bxos update check` looks at two parts: the program, and the images and wallpapers (the install bundle: brand images, icon sets, wallpapers). `update apply` updates both; `--only=binary` or `--only=assets` picks one. The check shows the download size of the images before anything is fetched. The images are checked against the release's signed hash; a snapshot build is checked by SHA-256 only. If you installed with `setup-local.sh` the images came from your checkout, so `update check` never offers a release bundle over them (the program is still checked). MatchBox (the toolchain) is not touched; move it with `mvm update`, or run the installer again with `--snapshot` or `--matchbox-branch REF` (see [getting started](../start/install.md#which-matchbox)).

## Roll back BxOS

Each time `update apply` replaces the program it keeps the old one next to it, as `NAME.previous` (for example `/usr/local/bin/bxos-native.previous`: the program is `bxos-native`, the file `bxos` next to it is a launcher script that an update never replaces).

```bash
bxos update rollback           # the plan: which version comes back (exit 2)
bxos update rollback --yes     # swap them back
```

The two programs swap places, so running `rollback` again goes forward to the newer one. Only the program moves; the images and wallpapers stay (they only add files). With nothing kept yet, `rollback` exits 4. The System panel's Updates tab shows a **Roll back** button when there is a program to go back to.

## Update everything in one step

```bash
bxos update all                # the plan: every step in order (exit 2)
bxos update all --dry-run      # the same, exit 0
bxos update all --yes          # run it
```

In order:

1. **yay**, on Arch and CachyOS, when no AUR helper is installed: from the repositories when they have it, otherwise `yay-bin` built from the AUR.
2. **A snapshot** with snapper, else timeshift. On a machine that boots with Limine and has `limine-snapper-sync` (CachyOS, the Try images) it shows up in the boot menu, so you can boot the system as it was.
3. **The repository packages** (`sudo pacman -Syu`), then **the AUR packages** (`yay -Sua`).
4. **BxOS:** the images and wallpapers, then the program, as `update apply` does (the old program is kept for `rollback`).

The release information is checked before anything runs: an unreachable or badly signed channel stops it with exit 5 and nothing changed. The first step that fails stops the rest (exit 6); the snapshot stays. **Update all** in the System panel, the updates button in the bar and **Update now** in the Security center run this command in a terminal.

## Get told about updates

```bash
bxos update notifications on     # a daily user timer shows a desktop notification
bxos update notifications off
```

The notification covers BxOS and pending system packages.

## See what is waiting

```bash
bxos system updates            # counts, the package list and whether a restart is needed
bxos system updates --json     # the same as data for scripts and the System panel in the bar
```

It reads only: repository packages from `checkupdates` (the `pacman-contrib` package) and AUR packages from `yay -Qua` or `paru -Qua`. It exits 0 even when updates are waiting, and 4 when `checkupdates` is missing or cannot reach the mirrors.

## Update the system

```bash
bxos system update             # the plan: the snapshot step, then the update steps (exit 2)
bxos system update --yes       # snapshot first (snapper or timeshift), then pacman -Syu and yay -Sua
bxos system update --repo --yes   # the snapshot and the repository packages only
bxos system update --aur --yes    # the snapshot and the AUR packages only (yay, else paru; exit 4 without one)
```

`--all` is the default. Every scope takes the snapshot first, and says so when snapper and timeshift are both missing. In a terminal each step is named as it starts, and a restart is mentioned at the end when the kernel was replaced.

`bxos skills update --yes` refreshes the agent skills BxOS installed.

## Advanced

### When a restart is needed

`system updates` sets `needs_reboot` to true for either of two cases:

- **Pending.** An update in the list replaces a kernel (`linux`, `linux-lts`, `linux-zen`, `linux-cachyos` and the other flavours, not their `-headers` or `-docs`), `systemd`, `glibc`, `linux-firmware`, a CPU microcode package (`intel-ucode`, `amd-ucode`) or the NVIDIA driver. `reboot_pending` is true.
- **Stale.** The kernel that runs is gone from `/usr/lib/modules`, which means an update already replaced it. `reboot_stale` is true.

`reboot_reasons` says why in words. The last full system upgrade comes from `/var/log/pacman.log`.

### Unsigned test builds

An install made with `install.sh --source github:...` (an unsigned test build, see [getting started](../start/install.md)) is not tracked: `update check` reports an update because the program differs from the channel's, and `update apply --yes` replaces it with that channel's build.

Next: [Security](security.md) · [Backups](../data/backups.md) · [Scheduler](../data/scheduler.md)
