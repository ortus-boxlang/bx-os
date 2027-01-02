# Package mirror

Our own copy, on S3, of everything the BxOS builds download: Arch Linux and Arch Linux ARM packages, the build
containers, the pinned JDKs and the Rust toolchain. The ISO, the Try images and the factory read from it, so a build
does not fail because an outside site is slow, rate limited or gone. The ISO carries one week of it, so an install
needs no network.

Users never use the mirror. An installed BxOS updates from the normal Arch mirrors.

## How it fits together

1. **Mirror (weekly, `.github/workflows/mirror.yml`):** Mondays at 02:41 UTC, the only job that talks to outside sites.
   If it fails, the builds keep using the last good week.
2. **Builds:** the ISO, the Try images and the factory read packages from the mirror first, then upstream as a safety
   net.
3. **ISO:** carries its CPU's week at `/opt/bxos/offline`, and the installer reads only that.
4. **CI:** the nightly ISO runs the `offline` scenario with no network card, so a half-packaged ISO fails.
5. **Stable week:** a week whose nightly ISO passes every install becomes stable. Release builds read it, and it is never
   pruned.

## S3 layout

Base: `https://downloads.ortussolutions.com/ortussolutions/bxos/mirror`

```
arch/                              x86_64 (from archive.archlinux.org)
  pool/FILE, pool/FILE.sig         every package file, stored once
  pool/manifest.json               name, size and SHA-256 of every file in pool/
  YYYY/MM/DD/REPO/os/x86_64/       that week's indexes (core, extra), no package files
  lists/YYYY-MM-DD.txt             the package files that week uses
  installed/iso.txt, try.txt       package names real installs ended with (they join next week's list)
  latest.json                      the newest week
  stable.json                      the newest week that passed the nightly ISO
archlinuxarm/                      aarch64 (from mirror.archlinuxarm.org): the same, indexes at YYYY/MM/DD/aarch64/REPO/
files/PATH                         pinned files (try/mirror/files.json), files/manifest.json
containers/YYYY-MM-DD/             archlinux-x86_64.tar.gz (docker save), ArchLinuxARM-aarch64.tar.gz
containers/latest.json             the newest containers and their SHA-256
```

The mirror keeps the stable week and the two newest weeks. Pool files no kept week uses are deleted.

## What goes in

The package names come from `try/mirror/seed.txt`, the CPU's own list (`try/mirror/ARCH.txt`), the factory's base
list, the ISO profile, archiso's releng list, and `installed/*.txt`. `scripts/mirror.bxs snapshot` adds their
dependencies and downloads only the files the pool lacks, with pacman, which checks each file's SHA-256 and
signature.

Packages that are not in Arch (AUR packages, Strata, jenv) are built into our own `[bxos]` repository instead
(`packaging/aur.txt`, `packaging/bxos-jenv`), so they need no mirror.

Pinned files (`try/mirror/files.json`) have a url, a SHA-256 and the CPUs that use them:

- `rust/dist/...`: laid out like static.rust-lang.org, so `RUSTUP_DIST_SERVER=BASE/files/rust` serves the pinned Rust
  release;
- `java/temurin-MAJOR-CPU.tar.gz`: the JDKs `bxos java` installs, read through `BXOS_JAVA_MIRROR`.

To move a pin, change every entry of it together: the url and the SHA-256 from upstream.

## How builds read it

- pacman: `try/factory/servers.sh` prints the Server lines (the pool, the week, then upstream):
  `mirror_servers ARCH DATE [BASE]`. `MIRROR_BASE=none` turns the mirror off.
- Build containers: `matchbox scripts/mirror.bxs container --arch=ARCH` loads the week's container from the mirror,
  else pulls the upstream one, and prints the image name.
- Which week: `try/factory/plan.sh` (`pick_snap`) picks the stable week for the stable channel and the newest week
  otherwise, else the first of the month before the mirror's first run.

## The ISO's copy

`try/iso/build-iso.sh` runs `matchbox scripts/mirror.bxs offline`, which copies the week's indexes, every file of
its list (checked against `pool/manifest.json`) and the CPU's pinned files into `/opt/bxos/offline`, in the same
layout as on S3. `installer.env` then sets `MIRROR_BASE=file:///opt/bxos/offline`.

- The factory mounts that folder read-only at the same path inside the new system while it builds it, so pacman,
  rustup and `bxos java` in the chroot read it too. At the end it removes the mount and writes the normal Arch mirror
  list.
- `installer hardware` reports `packaged: true`, and an "offline" answer then runs the whole install from the ISO,
  not a copy of the live system with Finishing BxOS at the first sign-in.
- `OFFLINE_MIRROR=0` leaves the copy out (a smaller ISO that downloads while it installs). `OFFLINE_MIRROR=auto`
  copies it only when the mirror has that week: CI's build-only ISO job uses it. The nightly ISO uses the default,
  `1`, and fails rather than ship half packaged.

## When something breaks

The run page summary lists each CPU's week and counts. The report job keeps one GitHub issue, labelled
`package-mirror`: it opens or comments when a job fails or a stable week is older than 10 days, and closes it once a run
is clean. GitHub also emails the failure.

To rerun by hand: Actions, BxOS package mirror, Run workflow (pick the CPU and, optionally, the week).

## Commands

All in `scripts/mirror.bxs` (its header has every option; exit 3 means files are still missing):

| Command | What it does |
| --- | --- |
| `snapshot` | Makes a week: indexes, new pool files, manifest, list, latest.json |
| `promote` | Writes stable.json for a week that passed the nightly ISO |
| `prune` | Lists what to delete, keeping the stable week and the two newest |
| `servers` | Prints the pacman Server lines |
| `files` | Downloads and checks the pinned files |
| `containers` | Stages the week's build containers |
| `container` | Makes the build container from the mirror, else upstream |
| `offline` | Copies one week for one CPU, for the ISO |
