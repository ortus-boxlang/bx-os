---
title: Runtimes
order: 6
summary: The QEMU virtual machine runtimes for Windows and macOS. What they contain, where they are built and how the app uses them.
---

# Runtimes

Status: **design.**

## What a runtime is

The runtime is the virtual machine engine the app ships: QEMU, built from source with our patches, plus the graphics renderer, the UEFI firmware and the libraries they need. The app only starts it and talks to it. Each runtime is built on its own system, takes a long time to build, and changes rarely, so it lives in its own repository and is published as a versioned archive.

| | Windows | macOS |
| --- | --- | --- |
| Repository | [`bx-os-try-windows`](https://github.com/ortus-boxlang/bx-os-try-windows) | [`bx-os-try-mac`](https://github.com/ortus-boxlang/bx-os-try-mac) |
| Host | Windows 10 or 11, x86_64 | macOS 15 or newer, Apple Silicon |
| Hypervisor | Windows Hypervisor Platform (WHPX) | Apple's Hypervisor framework (HVF) |
| Guest | x86_64 | aarch64 |
| Graphics | WINQ-EMU's renderer: VirGL (OpenGL) and Venus (Vulkan), CPU rendering as a fallback | Patched VirGL on Apple's OpenGL |
| Display | QEMU's SDL window | QEMU's Cocoa window, patched |
| Firmware | edk2 for x86_64 | edk2 for aarch64 |
| Starting point | [Try Omarchy for Windows](https://github.com/omacom/try-omarchy-windows), `runtime-build/` | [Try Omarchy](https://github.com/omacom/try-omarchy), `macos/` (QEMU, VirGL and libslirp patches) |

## What each repository holds

```text
runtime/
├── sources.lock.json    every source: URL, version, SHA-256
├── patches/             one patch per change, each with its reason and upstream link
├── build.sh             the build, the same on a laptop and in CI
└── tests/               smoke tests: start, display, input, audio, network, the bridge ports
```

Each patch says why it exists and links the upstream discussion. A patch that upstream accepts is removed at the next update.

## Output

```text
https://downloads.ortussolutions.com/ortussolutions/bxos/try/runtime/
└── windows-x64/1.0.0/bxos-try-runtime-windows-x64-1.0.0.zip (.sha-256, .sig, .json)
└── macos-arm64/1.0.0/bxos-try-runtime-macos-arm64-1.0.0.tar.zst (.sha-256, .sig, .json)
```

The `.json` manifest lists the QEMU, renderer and firmware versions, the patches applied and the source commit.

## How the app uses it

- `bx-os-try` pins one runtime version per system in `runtime.lock.json`.
- The app's CI downloads that version, checks it, and puts it in the installer (or the app downloads it on first run; see the open point in [host app](host-app.md)).
- Updating QEMU means: a runtime release, then an app release that pins it.

## Licenses

QEMU is GPL-2.0. Shipping its binaries means offering their source: the runtime repositories are public and hold the exact sources, patches and build, which covers it. Each runtime and the app list every component and its license in `THIRD_PARTY_NOTICES.md`, including the Try Omarchy projects (MIT) whose patches and build scripts we start from.

## Signing

- macOS: QEMU needs the hypervisor entitlement, and every binary and library is signed with the app's Developer ID before notarization.
- Windows: the executables and DLLs are signed with the Ortus code-signing certificate.

Signing uses the same credentials and CI pattern as BxLens Desktop.
