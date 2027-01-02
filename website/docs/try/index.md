---
title: Try BxOS
order: 90
summary: BxOS in a virtual machine on Windows and macOS, as one app. The design, the decisions and the plan.
---

# Try BxOS

Status (2026-12-20): **being built.** Full OS mode, first boot and the image factory are built. The guest package, the app and the runtimes are not. [How Try BxOS works](developer.md) lists what is built today. These pages are the contract the work follows; where they and the code disagree later, the code wins and the page is fixed.

Try BxOS is a desktop app for Windows and macOS that runs the full BxOS desktop in a fast virtual machine and connects it to the computer it runs on: the clipboard, files, audio, camera, battery, time zone, keyboard and sign-in. People use it to try BxOS without repartitioning a disk, or as their daily Linux desktop next to Windows or macOS.

It follows two projects that do the same for Omarchy: [Try Omarchy for macOS](https://github.com/omacom/try-omarchy) and [Try Omarchy for Windows](https://github.com/omacom/try-omarchy-windows) (both MIT). We reuse their virtual machine runtimes, patches and bridge designs, and credit them in each repository's notices.

## Decisions

| Topic | Decision |
| --- | --- |
| Base system | Arch Linux on both: x86_64 Arch on Windows, Arch Linux ARM (aarch64) on Apple Silicon. One base keeps BxOS the same everywhere. CachyOS was ruled out because it has no ARM build. |
| What runs inside | Stock BxOS, the same program and catalog as on real hardware, plus one package, `bxos-try`, for everything the virtual machine needs. |
| Filesystem | btrfs with snapper, so system snapshots, rollback from the boot menu and BxTimeMachine work as on real hardware. |
| Package versions | A dated snapshot of the Arch repositories each month. Each month's images are built from it. An installed machine then updates itself with `bxos update`. |
| Apps in the image | The catalog's `default` tier, with the wizard's default answers applied at build time. |
| First boot | Full OS mode: the BxOS installer TUI asks for a real account (always; there is no shared default account), with keyboard and time zone filled in from the host. Then the BxOS desktop. |
| Host app | One app, built like BxLens Desktop: Tauri, a Lit interface, the app logic in BoxLang run by the MatchBox runtime, and Rust for what needs the operating system. |
| Virtual machine | QEMU. On macOS with Apple's Hypervisor framework, on Windows with the Windows Hypervisor Platform. Graphics through VirGL (and Venus Vulkan on Windows). |
| Order | Windows first, then macOS. |
| Downloads | The Ortus downloads S3 (`downloads.ortussolutions.com`), like every BxOS release. |
| Name | Try BxOS. |

## How the pieces fit

```text
Try BxOS app (Tauri + MatchBox, one source, built for Windows and macOS)
├── Interface: start menu, setup, settings, updates, diagnostics
├── BoxLang core: settings, downloads, manifests, the QEMU command line, update decisions
└── Rust shell: starts and watches QEMU, the bridge ports, the native bridges
    └── QEMU runtime (Windows: Hypervisor Platform + WINQ-EMU | macOS: Hypervisor framework + patched QEMU)
        └── the VM window (drawn by QEMU)
            └── Arch Linux (x86_64 | aarch64), btrfs + snapper, built by the factory
                └── stock BxOS in full OS mode
                    └── bxos-try (the guest side of every bridge)
```

## Repositories

| Repository | Holds |
| --- | --- |
| [`bx-os`](https://github.com/ortus-boxlang/bx-os) | These docs. Full OS mode and the first-boot step (in `src/`). The image factory and the monthly job (`try/factory/`). |
| [`bx-os-try`](https://github.com/ortus-boxlang/bx-os-try) | The host app: one source for both systems, its tests, and its release pipeline. The guest package `bxos-try` (`src/guest/`) and its `[bxos-try]` pacman repository. |
| [`bx-os-try-windows`](https://github.com/ortus-boxlang/bx-os-try-windows) | The Windows virtual machine runtime: QEMU for the Windows Hypervisor Platform, the WINQ-EMU graphics renderer, firmware, their patches and their build. |
| [`bx-os-try-mac`](https://github.com/ortus-boxlang/bx-os-try-mac) | The macOS virtual machine runtime: QEMU for Apple's Hypervisor framework, the patched VirGL renderer, firmware, their patches and their build. |

## Principles

- **BxOS stays stock.** The image runs the same BxOS as real hardware. Everything the virtual machine needs is in `bxos-try`, which edits no file that BxOS or another package owns.
- **Two places.** Everything inside the machine is `bxos-try`. Everything on the host is the app and its runtime.
- **Independent updates.** The machine updates itself with `bxos update`. The app updates itself, and brings a newer `bxos-try` with it. Every app version works with older and newer packages.
- **The guest is untrusted.** The app checks everything that comes from the machine.
- **Do the minimum.** Change only what BxOS needs to work well in a virtual machine. A fix that real hardware also needs goes into BxOS itself.

## Pages

- [Full OS mode](full-os-mode.md): BxOS as the whole system, for Try and for a future ISO.
- [First boot](first-boot.md): the account step in the installer TUI.
- [Guest package](guest-package.md): `bxos-try`, its host settings, ports and messages.
- [Image factory](factory.md): how the disk images are built each month.
- [Package mirror](mirror.md): our S3 copy of every package and file the builds download, and the ISO's offline copy.
- [Host app](host-app.md): the Try BxOS app.
- [Runtimes](runtimes.md): the QEMU runtimes for Windows and macOS.
- [VM guests](vm-guests.md): BxOS as a guest on QEMU/KVM, UTM, VMware, VirtualBox, Hyper-V and Parallels.
- [Plan](plan.md): phases, tasks, risks and open questions.
- [Live ISO plan](live-iso-plan.md): installing BxOS on a bare computer, the installer, and what makes it stand out.
- [How Try BxOS works](developer.md): for developers, the whole flow in diagrams, and what is built today.
