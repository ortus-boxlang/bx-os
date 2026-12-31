---
title: Host app
order: 5
summary: The Try BxOS app for Windows and macOS. Built like BxLens Desktop, with Tauri, a Lit interface, a BoxLang core run by MatchBox, and a Rust shell.
---

# Host app

Status: **design.** Source: [`bx-os-try`](https://github.com/ortus-boxlang/bx-os-try).

The app is what people download and open. It sets up the machine, starts and stops it, connects it to the host, and updates itself and its parts. The BxOS desktop itself appears in the VM window, which QEMU draws.

## Stack

It follows BxLens Desktop, so both apps share one way of building, testing, signing and publishing.

| Layer | Built with | Holds |
| --- | --- | --- |
| Interface | Vite and Lit (`ui/`) | Every screen |
| Core | BoxLang (`bx/`), compiled to bytecode and run inside the app by the MatchBox runtime (`matchbox_vm`) | Settings and their checks, image and runtime manifests, checksums, the QEMU command line, the host settings line, update decisions |
| Shell | Rust on Tauri 2 (`src-tauri/`) | Starting and watching QEMU, the QEMU control socket (QMP), the virtio-serial bridge ports, the native bridges, host sleep, the keychain |
| Runtime | From [`bx-os-try-windows`](https://github.com/ortus-boxlang/bx-os-try-windows) or [`bx-os-try-mac`](https://github.com/ortus-boxlang/bx-os-try-mac) | QEMU and its libraries (see [runtimes](runtimes.md)) |

As in BxLens Desktop, the interface calls one `bx` command with a function name, and the shell runs that function of the compiled core. What needs the operating system is Rust. Unlike BxLens Desktop, the Rust side is large here, because of the bridges.

## Screens

| Screen | Does |
| --- | --- |
| First run | Checks the host (virtualization turned on, disk space, system version), turns on the Windows Hypervisor Platform if needed (one restart), lets the person choose where the machine lives, downloads and checks the runtime and the image |
| Start menu | **Start BxOS**, the machine's state, the versions from the `status` report, and the permissions the host asks for (macOS: Accessibility, Microphone, Camera) |
| Settings | Resources (CPUs, memory, disk), display, shared folder, ports and SSH, devices (camera, microphone, USB), keyboard, the bridges that are opt in (Touch ID or Windows Hello for `sudo`), updates and channel |
| Updates | The app, the runtime and the guest package (see below) |
| Diagnostics | Collects logs and the `status` report into one file, with personal data removed, to attach to an issue |
| Reset and delete | Make a fresh machine or remove it, each after a confirmation that names what is lost |

The app also lives in the Windows tray and the macOS menu bar while the machine runs.

## Where it keeps things

| | Windows | macOS |
| --- | --- | --- |
| App settings | `%LOCALAPPDATA%\TryBxOS\settings.json` | `~/Library/Application Support/Try BxOS/settings.json` |
| The machine (default, can be moved) | `%LOCALAPPDATA%\TryBxOS\machine\` | `~/Library/Application Support/Try BxOS/machine/` |

The machine folder holds `disk.img`, the firmware variables, `machine.json` (its settings, versioned) and `shell/` (the last `status` report). Settings are versioned files, not system preferences, so they move with the folder.

## Starting the machine

1. The core checks the settings and builds the QEMU command line and the host settings line (`bxostry.host`).
2. The shell starts QEMU from the runtime, with the bridge ports as local sockets (Unix sockets on macOS, named pipes on Windows) and the control socket.
3. It waits for QMP, then connects the bridges as their ports open.
4. Before the host sleeps it pauses the machine through QMP, and resumes it after wake.
5. When QEMU exits it reports how (shut down, crashed, host error) and offers diagnostics after a crash.

## Bridges

The guest half of each bridge is in [the guest package](guest-package.md), with the ports and messages. The host halves:

| Bridge | Windows | macOS |
| --- | --- | --- |
| Clipboard | Windows clipboard | `NSPasteboard` |
| Time zone, keyboard, language | Windows settings, followed live | macOS settings, followed live |
| Battery | Windows power API | IOKit power sources |
| Audio devices | WASAPI endpoints | Core Audio devices |
| Camera | Media Foundation | AVFoundation |
| `sudo` approval (opt in) | Windows Hello | Touch ID, with a Secure Enclave key |
| Open on host | Allowed apps and link types | Allowed apps and link types |
| Shared folder | QEMU virtio-9p | QEMU virtio-9p |

Every message from the guest is checked before it is used, and no message can change the host's power, files outside the shared folder, or security settings.

## Updates

| Part | How it updates |
| --- | --- |
| The app | Itself, like BxLens Desktop: checks at start and every few hours, downloads, checks the signature, restarts. Stable and snapshot channels |
| The runtime | With the app: each app release pins one runtime version per system |
| The guest package | With the app: each app release carries the matching `bxos-try`, installed at the next boot when newer |
| The image | Only for new machines. An existing machine updates itself with `bxos update` |

## Release

The same pipeline as BxLens Desktop: CI builds each system on its own, signs the Windows installer and the macOS app (notarization behind the same switch), and publishes to `downloads.ortussolutions.com/ortussolutions/bxos/try/app/` with properties files, SHA-256 checksums and update manifests for both channels.

## Testing

| Where | What |
| --- | --- |
| BoxLang core | TestBox specs on the JVM, and a MatchBox runtime script, as in BxLens Desktop |
| Interface | bx-playwright, against a demo backend |
| Rust shell | Unit tests for the bridges with recorded messages, and the QEMU supervisor with a fake QEMU |
| End to end | On a real Windows PC and a real Apple Silicon Mac: boot, bridges, sleep, a second boot. Run before each release |

## Open points

- Bundle the runtime in the installer (simple, larger download) or download it on first run (smaller installer, as Try Omarchy for Windows does). Proposed: bundle on macOS (signing and notarization cover it), download on Windows.
- Whether the start menu is the main window or only the tray and menu bar.
