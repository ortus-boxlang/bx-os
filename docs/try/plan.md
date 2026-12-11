---
title: Plan
order: 7
summary: The phases and tasks to build Try BxOS, the risks, and what is still open.
---

# Plan

Status (2026-12-11): **Phase 0.** Windows first, then macOS.

## Phase 0: contracts (docs only)

- [x] [Full OS mode](full-os-mode.md)
- [x] [First boot](first-boot.md)
- [x] [Guest package](guest-package.md)
- [x] [Image factory](factory.md)
- [x] [Host app](host-app.md)
- [x] [Runtimes](runtimes.md)
- [ ] Review and approval of these pages

## Phase 1: spikes

Short experiments that answer the riskiest questions before the real work. Each ends with a written result in this section.

- [ ] **Desktop app:** a Tauri and MatchBox app, built like BxLens Desktop, that starts QEMU, connects to QMP and exchanges `hello` on one virtio-serial port, on Windows and macOS.
- [ ] **Windows guest:** Arch x86_64 and BxOS on the Try Omarchy for Windows runtime. Hyprland and Noctalia speed with VirGL, Venus and CPU rendering.
- [ ] **macOS guest:** BxOS on Arch Linux ARM in a plain VM. List the packages and catalog apps missing on aarch64 (Noctalia, quickshell, xremap and the `default` tier first).
- [ ] **macOS graphics:** the same desktop on the Try Omarchy QEMU runtime, with VirGL.

## Phase 2: BxOS changes (`bx-os`)

- [ ] `bxos.FullOs` and the `bxos-full-os` marker package.
- [ ] Image mode in `install.sh` and `bxos init`: system parts now, user parts recorded for first boot.
- [ ] The first-boot step: `FirstBoot`, its TUI pages, `bxos first-boot`, the service.
- [ ] `bxos update` in full OS mode: snapshot, packages, BxOS, as one step.
- [ ] The extension folders `bxos-try` needs: Hyprland, menu, hardware notes.
- [ ] Docs: the user-facing pages for full OS mode and first boot, the command contract entries.

## Phase 3: the guest image (`bx-os`)

- [ ] `try/factory/`: the monthly snapshot job, the lock file, the S3 copy.
- [ ] The image build for x86_64, then aarch64, with btrfs, snapper and Limine.
- [ ] `try/guest/`: `bxos-try` version 1 (status, clipboard, display, time zone, keyboard, shared folder, SSH).
- [ ] CI: package checks, protocol tests, the boot test, publishing to S3.

## Phase 4: Windows (`bx-os-try-windows`, `bx-os-try`)

- [ ] The Windows runtime: sources, patches and build from Try Omarchy for Windows; smoke tests; release to S3.
- [ ] The app's core: first run, start menu, settings, downloads and checks, starting and stopping the machine.
- [ ] The bridges from version 1, then audio devices, camera, battery, Windows Hello, open on host.
- [ ] Signing, installer, updates, release.

## Phase 5: macOS (`bx-os-try-mac`, `bx-os-try`)

- [ ] The macOS runtime: QEMU, VirGL and libslirp patches from Try Omarchy; entitlements; smoke tests; release to S3.
- [ ] The app on macOS: permissions, sleep, the Cocoa window.
- [ ] The bridges, then Touch ID.
- [ ] Signing, notarization, `.dmg`, updates, release.

## Phase 6: docs and release

- [ ] User manual: getting started, files and devices, updates and rollback, troubleshooting.
- [ ] `AGENTS.md` and task guides in each repository.
- [ ] A Try BxOS page on bxos.boxlang.io and a download page.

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
