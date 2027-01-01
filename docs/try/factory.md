---
title: Image factory
order: 4
summary: How the Try BxOS disk images are built from a monthly Arch snapshot, checked and published.
---

# Image factory

Status: **built, first runs.** `try/factory/build-image.sh` and `.github/workflows/try-images.yml`. The x86_64 image boots to Setup in CI. The aarch64 image is not tested yet. Not built: the lock file, our own copy of the packages and image signatures.

The factory builds the disk image a new Try BxOS machine starts from: Arch Linux, BxOS in full OS mode and `bxos-try`, for x86_64 (Windows) and aarch64 (macOS). It lives in `bx-os/try/factory/` and runs in CI.

## Monthly snapshots

Arch changes every day. Building from the live repositories would give a different image each day, and an Arch change could break the build or the desktop. So each month the factory freezes the package set:

1. On the 1st of the month CI takes that day's package set.
2. It resolves everything the image needs, and writes a lock file: each package's name, version, architecture and SHA-256.
3. It copies those exact packages to S3, so the month's build can be repeated at any time, from our copy.
4. Images for that month are built only from the copy.

| Architecture | Source of the monthly set |
| --- | --- |
| x86_64 | The Arch Linux Archive's repositories for that date (`archive.archlinux.org/repos/YYYY/MM/DD/`) |
| aarch64 | Arch Linux ARM's mirrors on that date (it keeps no dated archive of its own that we rely on, so our S3 copy is the snapshot) |

After a machine is created it is an ordinary Arch system: `bxos update` moves it to the current repositories, like BxOS on real hardware. The snapshot only decides what a new machine starts with.

## Inputs and outputs

| Input | Example |
| --- | --- |
| Architecture | `x86_64`, `aarch64` |
| Snapshot | `2026-12-01` (its lock file) |
| BxOS | The release and channel to install (`stable`, `snapshot`) |
| Answers | The wizard's defaults: the catalog's `default` tier |
| Disk size | 64 GiB, sparse (it grows to that on the host only as it fills) |

| Output | Example |
| --- | --- |
| Disk image | `bxos-try-1.0.0-x86_64.img.zst` |
| Manifest | `bxos-try-1.0.0-x86_64.json`: version, snapshot, size, SHA-256, and the build identity (`build`, `built`, `revision`, `commit`, `bxos`) |
| Signature | `.sig` beside each file, Ed25519 with the BxOS release key |

The image version is the BxOS version it ships ([Releases](../developer/release-and-docs.md)): `1.0.0` from a release on `main`, `1.0.0-snapshot` from `development`. A snapshot image replaces the previous one; the build id, build date and commit tell them apart, inside the image (`/usr/lib/bxos/full-os.json`, shown by `bxos about`) and in its manifest.

## Targets and editions

The same script builds a Try image and installs BxOS from the live ISO (`bxos installer apply`, [COMMAND-CONTRACT 13.89](../architecture/COMMAND-CONTRACT.md)).

| Setting | Values |
| --- | --- |
| `TARGET` | `image` (default): the sparse disk file and its partitions on loop devices. `disk`: partitions the caller made, `ESP_DEV` and `ROOT_DEV` (a partition or an open LUKS mapping); the ESP is formatted only with `ESP_FORMAT=1` (default), so dual boot keeps the one Windows made |
| `EDITION` | `try` (default): guest tools, `bxos-try`, `bxos init --edition=try`, the 6.5 GB budget. `iso`: no guest tools, the full `bxos init --defaults`, no budget. `mac`: the Apple Silicon image for Asahi's installer (aarch64, `TARGET=image` only), see [The Mac image](#the-mac-image) |
| `EXTRA_PKGS` | The hardware profile's packages (microcode, GPU drivers, T2 support) |
| `KERNEL_OPTIONS` | Words added to the Limine `cmdline:` (the T2 options) |

With no settings the Try image is built exactly as before. `tests/factory-target-test.sh` checks the settings and refusals.

## The Mac image

`EDITION=mac` builds the package [the Mac installer](https://github.com/ortus-boxlang/bx-os-installer-mac) hands to Asahi's installer ([COMMAND-CONTRACT 13.98](../architecture/COMMAND-CONTRACT.md)):

- Arch Linux ARM plus the Asahi Alarm repository (its key pinned), kernel `linux-asahi`, the full `bxos init --defaults`, no GRUB.
- Boot: m1n1, U-Boot, then Limine at `EFI/BOOT/BOOTAA64.EFI` on a 4 GiB ESP at `/boot`, then the kernel. `update-m1n1` keeps `m1n1/boot.bin` current.
- Output in `$OUT/mac/`: `bxos-mac-VERSION.zip` (`esp/` and a shrunk `root.img`), `installer_data.json`, and the records `IMAGE`, `PACKAGES` and `BUILD`. The build fails a release check (wrong Limine, missing kernel or m1n1, GRUB, build secrets, an encrypted root, versions that disagree).
- On the first boot `bxos-mac-first-boot.service` grows the root into the space the installer gave it, keeping the last 32 MiB free for disk encryption, and makes the Mac's own pacman keyring.

### Publishing the Mac image

`.github/workflows/mac.yml` builds the Mac image (the same build and boot check as CI job 9b, in `.github/actions/mac-image`) and publishes it to `https://downloads.ortussolutions.com/ortussolutions/bxos/mac/` ([installer-mac contract](https://github.com/ortus-boxlang/bx-os-installer-mac/blob/development/docs/CONTRACT.md), section 5). It runs nightly at 06:37 UTC when development has moved, after each release from `main`, and by hand.

| Path | Holds |
|---|---|
| `VERSION/` | `bxos-mac-VERSION.zip`, `installer_data.json`, `IMAGE`, `PACKAGES`, `BUILD`. A snapshot replaces the last one; a stable version never changes |
| `engine/installer-vX.Y.Z.tar.gz` | Asahi's engine, copied from `cdn.asahilinux.org` after it matched the pin in `try/factory/mac-engine.json` |
| `stable/` and `snapshot/` | `catalog.json` and `catalog.json.sig`, signed with the BxOS release key (`BXOS_SIGNING_KEY`). Never unsigned |
| `latest.json` | the newest image per channel, with its commit, so the nightly run skips when nothing moved |

The steps: `mac-publish.bxs stage` lays out the image and the checked engine, `mac-catalog.bxs build` signs the catalog (its `sequence` is one above the published catalog's, whose signature must check), `mac-catalog.bxs verify` and `mac-publish.bxs check` check the catalog and that every file it names is in the folder with its size and SHA-256, and `mac-publish.bxs record` writes `latest.json`. The image and engine go up first, the catalog last. Tested by `tests/mac_catalog_test.bxs` and `tests/mac_publish_test.bxs`.

To move to a new engine, update `try/factory/mac-engine.json` (version, URL, size, SHA-256) and the same pin in the Mac installer's `install.bxs`: the installer refuses a catalog whose engine is not the one it carries.

## Disk layout

| Partition | Size | Contents |
| --- | --- | --- |
| ESP (vfat) | 4 GiB | Limine, `limine.conf`, the kernel and initramfs, and the kernels kept for snapshot entries. Mounted at `/boot`, so pacman updates the kernel where Limine reads it |
| Root (btrfs) | the rest | Subvolumes `@` (root), `@home`, `@log`, `@pkg`, `@snapshots` |

- Limine boots the kernel from `/+BxOS` > `//Linux`. `limine-snapper-sync` (built into the `[bxos]` repository for both CPUs, its service enabled) adds each snapper snapshot under `//Snapshots`, so a broken update can be rolled back from the boot menu. A snapshot boots read-only with a throwaway writable layer (`systemd.volatile=overlay`). Booting a snapshot entry is not tested in CI yet.
- snapper has a `root` config from the build, keeps a snapshot before each update (`bxos update all` takes one first), and BxTimeMachine shows them.
- A pacman hook copies a new Limine loader to the ESP when the `limine` package updates.
- `bxos-try-grow-root.service` grows the root to the disk's size on the first boot.

## Steps

The build runs in a privileged Docker container of the target architecture, on a CI runner of that architecture (x86_64 and arm64 runners), as Try Omarchy does.

1. Create the sparse disk, partition it, format the ESP and btrfs, create the subvolumes.
2. `pacstrap` the base system, the kernel, Limine, snapper and the tools BxOS needs, from the month's copy only.
3. Install BxOS the normal way (the `install.sh` stages), then `bxos init --defaults --edition=try --yes`: the catalog's `default` apps without the ones marked `"image": false` (see [A lean Try image](#a-lean-try-image)), and the system parts of the wizard. The user parts wait for Setup at first login.
4. Install `bxos-full-os` (edition `try`) and `bxos-try`, and enable their units with presets.
5. Configure Limine and snapper, and point pacman's mirror list at the normal mirrors for later updates.
6. Clean up: package cache, logs, machine ID, SSH host keys (each machine makes its own).
7. Zero free space, compress with zstd, write the manifest, sign.

## A lean Try image

A Try image is a full developer machine, but not every big desktop app is preinstalled. The factory runs `bxos init --defaults --edition=try --yes`:

- **Left out, installs on first use** (Setup offers each with one click, or `bxos install NAME`): the apps the catalog marks `"image": false`: VS Code, Pane, Dolphin (and its plugins), ufw, Timeshift, OnlyOffice, Zoom, Slack, Podman Desktop, Beekeeper Studio, virt-manager, Remmina, KDE Connect, LocalSend, CUPS printing (and the PDF printer), Meld and Kompare.
- **Rust on first use:** `rustup` is in the image and points at the stable toolchain, but the toolchain (about 600 MB) is not: the first `cargo` or `rustc` downloads it (minimal profile). `rustup component add rustfmt clippy` adds the two components. The factory builds with `BXOS_EDITION=try` (so `install.sh` writes the default without downloading it) and `RUSTUP_AUTO_INSTALL=0` (so nothing in the build fetches it).
- **Camera:** the factory builds the `v4l2loopback` module with DKMS, keeps the module in the kernel's `extra/` folder and removes the kernel headers and `v4l2loopback-dkms` (about 330 MB). After a kernel update inside the VM, the camera stays off until the next image.
- **Kept:** JDK 21 (the `jdk21-openjdk` package; no extra JDKs), BoxLang, MatchBox, Podman with `docker` through it, Brave (the web apps run in it), the KDE apps (Okular, Gwenview, Ark, Filelight), the Papirus and Breeze icons, `base-devel`, Maven, ripgrep, Neovim, the GitHub CLI and the security tools.
- **Debugger on first use:** gdb leaves a Try image when nothing needs it (`sudo pacman -S gdb` brings it back).
- **Cleaned up:** AUR builds make no `-debug` packages, and yay runs with `--removemake`, so the build tools a build pulled in (Go, CMake) leave with it; what is left over (Node.js, npm, Yarn) is removed once nothing needs them. The template home leaves out download caches (`~/.cache`, `~/.npm/_cacache`, `~/.bvm/cache`).

## Checks

Every build, before it is published:

- **Contract:** the lock file resolves, every package's SHA-256 matches, the image contains `full-os.json`, `bxos-try` and the expected units.
- **Boot:** QEMU boots the image with a test credential that answers the [first-boot step](first-boot.md), and the check waits for the `status` report to say the desktop is ready. x86_64 uses KVM. aarch64 uses KVM where the runner offers it, otherwise emulation, with a longer timeout.
- **Size:** the build fails when the installed image uses more than `BUDGET_GB` (default 6.5 GiB on disk, compressed, decimals allowed; `BUDGET_GB=0` turns the check off). `size-report.txt` (the 40 biggest packages and the biggest folders of the template home) goes with the build logs, so growth is easy to trace.
- **Setup screenshots (by hand):** the workflow `.github/workflows/setup-screenshots.yml` runs only when someone starts it (Actions, Setup screenshots, Run workflow; it takes the bxos and packages of a CI run), never on pull requests. It builds an x86_64 image with the extra `screens` phase (first boot answers itself; that image is never published), boots it under KVM, lets Setup open by itself and clicks through every page with `try/factory/screens.py` (on the Administrator password page it types the password CI made for that run, `SCREENS_PASSWORD`). After Setup, a tour in the image (`bxos-ci-tour`) opens each Security center page in turn, gives it 25 seconds to load and then logs `shot: PAGE` on the serial console; `screens.py` takes the picture when it reads that line. While the tour waits for Setup it logs how Setup's final run is going (`setup:` lines in `serial.log`). Then `bxos-ci-first-use` (`try/factory/first-use-check.sh`) checks the installs on first use as `sam`: the left-out apps, Go, CMake, the headers and DKMS are not in the image, the camera module loads, the first `cargo` fetches Rust, and `bxos install` brings in Dolphin (a repository app) and VS Code (an AUR app). The pictures (`NN-page.png`, `security-PAGE.png`), two videos (`setup.mp4`, `security.mp4`) and `first-use.txt` are the `setup-screens` artifact of the run.

## Publishing

Images go to the Ortus downloads S3, beside the BxOS releases:

```text
https://downloads.ortussolutions.com/ortussolutions/bxos/try/images/
├── 1.0.0/                  a release (stable), never replaced
│   ├── bxos-try-1.0.0-x86_64.img.zst (.sig, .json)
│   └── bxos-try-1.0.0-aarch64.img.zst (.sig, .json)
├── 1.1.0-snapshot/         the current snapshot (snapshot channel), replaced by the next one
├── latest.json          the current image per architecture and channel
└── snapshots/2026-12-01/  the month's package copy and lock files
```

The app reads `latest.json` when it creates a new machine. Existing machines never replace their disk: they update with `bxos update`.

## Schedule

- **Release:** when BxOS CI succeeds on `main`, the images are built from that run and published to the `stable` channel.
- **Nightly:** at 04:17 UTC, a snapshot image when `development` moved since the snapshot image (`try/factory/plan.sh` compares the commits), published to `snapshot`.
- **Monthly:** on the 1st, a snapshot image on that month's Arch snapshot, always, published to `snapshot`.
- **On demand:** a manual run from the Actions tab, from the newest development run or a chosen CI run.

## Open points

- The kernel package on aarch64 (`linux-aarch64` from Arch Linux ARM, or a generic arm64 kernel) and its graphics drivers under QEMU.
- How long snapshot copies are kept on S3 (proposed: 12 months).
