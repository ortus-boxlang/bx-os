---
title: Plan
order: 7
summary: The phases and tasks to build Try BxOS, the risks, and what is still open.
---

# Plan

Status (2026-12-20): **Phases 2 and 3.** Full OS mode, first boot and the image factory are built; the image job had its first runs. The app and graphics spikes of Phase 1 are still open. Windows first, then macOS.

## Phase 0: contracts (docs only)

- [x] [Full OS mode](full-os-mode.md)
- [x] [First boot](first-boot.md)
- [x] [Guest package](guest-package.md)
- [x] [Image factory](factory.md)
- [x] [Host app](host-app.md)
- [x] [Runtimes](runtimes.md)
- [x] [VM guests](vm-guests.md)
- [ ] Review and approval of these pages

## Phase 1: spikes

Short experiments that answer the riskiest questions before the real work. Each ends with a written result in this section.

- [ ] **Desktop app:** a Tauri and MatchBox app, built like BxLens Desktop, that starts QEMU, connects to QMP and exchanges `hello` on one virtio-serial port, on Windows and macOS.
- [ ] **Windows guest:** Arch x86_64 and BxOS on the Try Omarchy for Windows runtime. Hyprland and Noctalia speed with VirGL, Venus and CPU rendering.
- [ ] **macOS guest:** BxOS on Arch Linux ARM in a plain VM. List the packages and catalog apps missing on aarch64 (Noctalia, quickshell, xremap and the `default` tier first).
- [ ] **macOS graphics:** the same desktop on the Try Omarchy QEMU runtime, with VirGL.

### Results so far (2026-12-11)

**macOS guest, package check.** Read from Arch Linux ARM's `core`, `extra`, `alarm` and `aur` databases on 2026-12-11, against the installer's prerequisites, the `setup hyprland` package list and the catalog's `default` tier. Nothing was installed yet; this is the list of what exists.

| What | Result on aarch64 |
| --- | --- |
| Installer prerequisites (`git curl unzip rustup base-devel gcc-libs jq jdk21-openjdk`) | All present |
| The desktop (`hyprland noctalia uwsm hyprlock hypridle xdg-desktop-portal-hyprland hyprpolkitagent quickshell` and the rest of `setup hyprland`) | All present, except **ghostty** (kitty is present). The login screen moved from SDDM to greetd + Noctalia Greeter: `greetd` 0.10.3 and `noctalia-greeter` 1.7.2 are in ALARM `extra` (checked 2026-12-12) |
| System (`limine snapper btrfs-progs mesa vulkan-virtio virglrenderer v4l2loopback-dkms dkms kmscon`) | All present. The kernel is `linux-aarch64` |
| `yay` | Not in the repositories (also not on plain x86_64 Arch). `yay-bin` from the AUR builds for aarch64 |
| `xremap-hypr-bin` (AUR) | **x86_64 only.** Needs an aarch64 build or `cargo install` |
| Catalog `default` tier, 98 apps | 66 from pacman available; 15 web apps (any architecture); 1 script. From the AUR: 8 build for aarch64 (vscode, pane, beekeeper-studio, disktree, tmog, signed, pacseek, libinput-gestures), 3 do not (podman-tui, slack, zoom). From pacman, missing: ghostty, podman-desktop |
| The `bxos` program | Was not available. Now built: see [aarch64 builds](#aarch64-builds) |

**Both architectures, plain Arch.** `src/resources/catalog/install/arch.json` takes brave (`brave-bin`), localsend and onlyoffice (`onlyoffice-bin`) from the `cachyos` repository. Plain Arch, the base for Try, does not have them, on x86_64 either: they need their AUR packages there.

**Windows guest, image build.** A spike script built an x86_64 disk in a privileged Arch container, from the Arch Linux Archive snapshot for 2026-12-01: GPT, a 512 MiB ESP, btrfs with `@ @home @log @pkg @snapshots`, `pacstrap` of `base linux btrfs-progs limine snapper sudo` (148 packages, 684 MB used, `linux 7.3.6.arch1-2`, `limine 12.11.3`, `snapper 0.13.2`), Limine on the ESP, and `full-os.json`. QEMU (UEFI) boots it through Limine to the kernel. Learned on the way:

- A container has no udev, so the partitions of a disk image need their own loop devices at their offsets.
- `genfstab` writes the build's loop device paths; the factory writes `fstab` by filesystem UUID.
- `/etc/pacman.conf` was missing from the target after `pacstrap`; to explain before the real factory.
- The machine these spikes ran on could not mount vfat, so the ESP was filled with mtools. CI runners can mount it normally.

**Guest contract, end to end.** The same image, booted in QEMU under emulation (no KVM where it ran) with the host settings as a systemd credential over SMBIOS type 11 and one virtio-serial port, `io.bxos.try.status`, on a Unix socket. A probe unit in the guest read the credential (`bxostry.host=windows bxostry.timezone=America/Chicago bxostry.keyboard=us`) and `full-os.json`, and sent a `hello`; the host side received:

```json
{"v":1,"type":"hello","side":"guest","package":"spike","protocols":{"status":[1]},"kernel":"7.3.6-arch1-2","credential":"bxostry.host=windows bxostry.timezone=America/Chicago bxostry.keyboard=us"}
```

So the two mechanisms [the guest package](guest-package.md) is built on work on a stock Arch guest with no kernel command line changes. (The spike scripts were removed once the guest package replaced them.)

### aarch64 builds

Decided: BxOS builds for aarch64, and the Mac image uses ghostty like x86_64.

**`bxos`.** CI job 4b compiles `bxos` on an arm64 runner (`ubuntu-24.04-arm`) with the `matchbox-linux-arm64` snapshot, rebuilds the module plugins for aarch64 in Debian 12, and runs a set of native tests on it. Publish adds `bxos-linux-aarch64` and its `.sha256` to each channel, and `version-latest.properties` gains `sha256_x86_64` and `sha256_aarch64`. `sha256` stays the x86_64 sum, so clients from before this keep working. `install.sh`, `web-install.sh`, `bxos update` and `setup hyprland` accept `aarch64` (`uname -m` `arm64` counts as `aarch64`). A release with no build for the CPU is refused, and `bxos update check` reports no update.

**ghostty.** Arch's own PKGBUILD already lists `aarch64`. What stops it on Arch Linux ARM (checked 2026-12-11):

| Needs | x86_64 Arch | Arch Linux ARM |
|---|---|---|
| ghostty 1.4.0 | `extra` | missing |
| zig 0.17.0 or newer (`minimum_zig_version`) | 0.17.1 | 0.16.0, too old |
| `pandoc-cli` (man pages, `-Demit-docs`) | 3.11 | missing |
| The runtime libraries (gtk4, gtk4-layer-shell, libadwaita, oniguruma, simdutf, glslang, blueprint-compiler, ...) | yes | yes |

Built: ghostty and xremap for aarch64 are in the `[bxos]` package repository (see Phase 5). The plan was: we build ghostty for aarch64 ourselves, from Arch's PKGBUILD with two changes: zig from the official aarch64 tarball on ziglang.org (checked against its published checksum, used only to build), and no `-Demit-docs` until pandoc is there. The package keeps the name `ghostty`, so the catalog does not change. It goes in a small pacman repository of ours, `bxos-alarm`, signed with a BxOS packaging key, on S3 under `ortussolutions/bxos/try/repo/aarch64/`. The aarch64 image adds that repository to `pacman.conf`. The factory builds it on an arm64 runner when Arch's ghostty version changes, and stops using it once Arch Linux ARM ships ghostty.

**xremap.** Same repository: an aarch64 `xremap-hypr` package built with `cargo build --features hypr`. Until then `setup` on aarch64 stops with how to install xremap by hand.

**Apps that stay x86_64 only.** podman-tui, slack and zoom (AUR) and podman-desktop are left out of the aarch64 image. Slack and Zoom have web apps.

## Phase 2: BxOS changes (`bx-os`)

- [x] `bxos.util.FullOs` and the `bxos-full-os` marker package.
- [ ] Image mode in `install.sh` and `bxos init`: system parts now, user parts recorded for first boot. Not built as its own mode: the factory runs the normal install and `bxos init --defaults`, and first boot asks for the account.
- [x] The first-boot step: `FirstBoot`, its TUI pages, `bxos first-boot`, the service.
- [x] One step for the whole machine: `bxos update all` (yay when missing, snapshot, packages, BxOS) on every install, and `bxos update rollback`. Snapshots show in the Limine boot menu of the images (`limine-snapper-sync`).
- [ ] The extension folders `bxos-try` needs: Hyprland, menu, hardware notes.
- [ ] Docs: the user-facing pages for full OS mode and first boot, the command contract entries.

## Phase 3: the guest image (`bx-os`)

- [ ] `try/factory/`: the monthly snapshot job, the lock file, the S3 copy. The image job picks the month's Arch Linux Archive snapshot; the lock file and our own S3 copy are not built.
- [x] The image build for x86_64, with btrfs, snapper and Limine.
- [ ] The image build for aarch64. The first run failed on the Arch Linux ARM keyring (fixed); the next run is the test.
- [x] `bx-os-try/src/guest/`: `bxos-try` version 1 (status, clipboard, display, time zone, keyboard, shared folder, SSH).
- [x] CI: package builds (job 7). (The by-hand Setup screenshots workflow was removed on 2027-01-01.)
- [ ] CI: protocol tests (need `bxos-try`).
- [ ] Publishing images to S3: written in `try-images.yml`, not run with the upload yet.

## Phase 4: Windows (`bx-os-try-windows`, `bx-os-try`)

- [ ] The Windows runtime: sources, patches and build from Try Omarchy for Windows; smoke tests; release to S3.
- [ ] The app's core: first run, start menu, settings, downloads and checks, starting and stopping the machine.
- [ ] The bridges from version 1, then audio devices, camera, battery, Windows Hello, open on host.
- [ ] Signing, installer, updates, release.

## Phase 5: macOS (`bx-os-try-mac`, `bx-os-try`)

- [x] `bxos` for aarch64: CI build, publish, installers and update.
- [x] ghostty and xremap for aarch64: built by CI job 7 into the `[bxos]` package repository (both CPUs, on S3 under `ortussolutions/bxos/packages`) instead of a separate `bxos-alarm` repository.
- [x] ghostty's Zig dependencies come from a BxOS mirror first (`ortussolutions/bxos/mirror/zig/HASH.EXT`, filled by CI job 13 with `scripts/mirror-zig-deps.sh`), then upstream (`packaging/ghostty/zig-deps.sh`): Codeberg blocks cloud runners (HTTP 429), and arocc lives only there, so its GitHub copy (`github.com/Vexu/arocc`, the same commit) fills the mirror. Zig checks every package against its hash in `build.zig.zon.json`, so a wrong file in the mirror fails the build instead of being used.
- [ ] The macOS runtime: QEMU, VirGL and libslirp patches from Try Omarchy; entitlements; smoke tests; release to S3.
- [ ] The app on macOS: permissions, sleep, the Cocoa window.
- [ ] The bridges, then Touch ID.
- [ ] Signing, notarization, `.dmg`, updates, release.

## Phase 6: docs and release

- [ ] User manual: getting started, files and devices, updates and rollback, troubleshooting.
- [ ] `AGENTS.md` and task guides in each repository.
- [ ] A Try BxOS page on bxos.ai and a download page.

## Risks

| Risk | What we do |
| --- | --- |
| BxOS packages or catalog apps missing on Arch Linux ARM | The macOS guest spike lists them first. Missing `default` apps are left out of the aarch64 image; missing core pieces are built in our own repository |
| Hyprland and Noctalia too slow under virtual graphics | The graphics spikes measure it. Lighter defaults on CPU rendering (animations and blur off) |
| The native bridges in Rust take longer than in Swift or Go | Version 1 ships the bridges without native APIs first (clipboard, time zone, keyboard, shared folder); the rest follow |
| QEMU patches are a lot to maintain | Start from the Try Omarchy patch sets, follow their updates, send fixes upstream |
| A monthly Arch snapshot that does not build or boot | The checks stop the publish; the previous month's image stays current |
| Image size | Measure the `default` tier in the factory; set a limit before the first release |

## Open questions

1. Kernel on aarch64: `linux-aarch64` from Arch Linux ARM, or a generic arm64 kernel.
2. The console for the first-boot form: a plain virtual terminal or kmscon.
3. Runtime delivery on Windows: in the installer or downloaded on first run.
4. Image size limit.
5. How long monthly snapshot copies stay on S3.
