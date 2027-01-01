---
title: How Try BxOS works
order: 8
summary: For developers. How a Try BxOS machine is built, published, started and updated, with diagrams, and what is built today versus only designed.
---

# How Try BxOS works

Try BxOS is BxOS in a virtual machine: a disk image with BxOS already installed, run by QEMU, started by a small desktop app on Windows or macOS. This page shows how the parts fit and where each one lives. The design pages ([factory](factory.md), [first boot](first-boot.md), [guest package](guest-package.md), [host app](host-app.md), [runtimes](runtimes.md)) hold the details.

## What is built today (2026-12-20)

| Part | Where | State |
| --- | --- | --- |
| Full OS mode (`full-os.json`, `bxos.util.FullOs`, the `bxos-full-os` package) | `bx-os` | Built and tested |
| First boot (`bxos first-boot`, `bxos-first-boot.service`) | `bx-os` | Built and tested |
| `bxos` for aarch64, ghostty and xremap packages for aarch64 | `bx-os` CI, `packaging/` | Built |
| The image factory (`try/factory/build-image.sh`) | `bx-os` | Built. x86_64 tested in CI under KVM up to the desktop and Setup. aarch64 not tested |
| The image job (`.github/workflows/try-images.yml`) to S3 | `bx-os` | Nightly when development moved, monthly, by hand, and with every release ([Releases](../developer/release-and-docs.md)) |
| Setup and Security screenshots of a booted image (workflow `setup-screenshots.yml`) | `bx-os` | Built, runs by hand only (Actions, Setup screenshots, Run workflow) |
| Monthly package copy and lock file, image signatures | `bx-os` | Designed only |
| The guest package `bxos-try` (bridges inside the machine) | `bx-os-try/src/guest/` | Built and tested |
| The host app | `bx-os-try` | Designed only (README) |
| The QEMU runtimes | `bx-os-try-windows`, `bx-os-try-mac` | Designed only (README) |

Today you can build an image and boot it with plain QEMU. There is no app yet.

## The big picture

```mermaid
flowchart LR
  subgraph CI["bx-os CI (GitHub Actions)"]
    B["bxos binary<br/>x86_64 + aarch64"]
    P["BxOS packages<br/>[bxos] pacman repo"]
    F["Image factory<br/>build-image.sh"]
    B --> F
    P --> F
  end
  S3[("downloads.ortussolutions.com<br/>try/images/latest.json<br/>*.img.zst + .json")]
  F -->|"try-images.yml, monthly"| S3
  subgraph Host["Your computer (Windows or macOS)"]
    A["Try BxOS app<br/>Tauri + MatchBox"]
    Q["QEMU runtime<br/>WHPX or HVF"]
    A -->|starts| Q
  end
  S3 -->|"first run: download image"| A
  subgraph VM["The virtual machine"]
    G["Arch Linux + BxOS<br/>full OS mode"]
    T["bxos-try<br/>guest side of the bridges"]
  end
  Q --> VM
  A <-->|"virtio-serial ports<br/>clipboard, time zone, keyboard..."| T
```

Solid parts on the left exist. The app, the runtimes and `bxos-try` on the right are designs.

## Repositories

| Repository | Holds |
| --- | --- |
| `bx-os` | BxOS itself, full OS mode, first boot, the image factory, the image job, these docs |
| `bx-os-try` | The host app, one source for Windows and macOS, and the guest package `bxos-try` |
| `bx-os-try-windows` | QEMU for the Windows Hypervisor Platform, its graphics renderer and firmware |
| `bx-os-try-mac` | QEMU for Apple's Hypervisor framework, patched VirGL and firmware |

## How an image is built

`build-image.sh` runs as root in a privileged Arch container, on a CI runner of the target CPU. It works in phases on one disk file, so a failed phase can be run again alone.

```mermaid
flowchart TD
  subgraph base
    B1["Sparse disk, 48 GiB"] --> B2["GPT: 2 GiB ESP + btrfs"]
    B2 --> B3["Subvolumes @ @home @log @pkg @snapshots"]
    B3 --> B4["pacstrap from the Arch Archive snapshot<br/>(aarch64: Arch Linux ARM mirror)"]
    B4 --> B5["Limine boot loader"]
  end
  subgraph install
    I1["[bxos] repo + its signing key in pacman.conf"] --> I2["install.sh stages"]
    I2 --> I3["bxos init --defaults --yes<br/>as a temporary build user"]
    I3 --> I4["bxos-full-os package<br/>writes /usr/lib/bxos/full-os.json"]
  end
  subgraph skel
    K1["Build user's home becomes /etc/skel"] --> K2["Its path and name become<br/>@BXOS_HOME@ and @BXOS_USER@"]
  end
  subgraph finish
    N1["Remove the build user and any proxy CA"] --> N2["Enable bxos-first-boot.service"]
    N2 --> N3["Clear caches, generic initramfs, write the ESP"]
  end
  base --> install --> skel --> finish
  finish -. "CI only, never published" .-> S["screens: first boot answers itself,<br/>autologin, Security tour"]
```

Everything the default answers install is in the image, so first boot only creates the account. Build it yourself from a `bx-os` checkout with a built `dist/bxos`:

```bash
docker run --rm --privileged -v /dev:/dev -v "$PWD/out:/out" -v "$PWD:/src:ro" -v "$PWD/dist/bxos:/bxos:ro" archlinux:latest bash /src/try/factory/build-image.sh
```

Boot it with QEMU as shown in [try/factory/README.md](https://github.com/ortus-boxlang/bx-os/blob/development/try/factory/README.md). `snapshot=on` keeps the disk clean, so every boot is a first boot.

## How images are published

```mermaid
flowchart LR
  T["release, nightly, monthly<br/>or a manual run"] --> PL["plan: CI run, version,<br/>channel, snapshot"]
  PL --> X["build x86_64<br/>ubuntu-latest"]
  PL --> A["build aarch64<br/>ubuntu-24.04-arm"]
  X --> Z1["zstd + manifest .json"]
  A --> Z2["zstd + manifest .json"]
  Z1 --> U["upload to S3<br/>try/images/VERSION/"]
  Z2 --> U
  U --> L["latest.json<br/>snapshot or stable"]
```

The job takes `bxos` and the packages from a finished BxOS CI run, so it never rebuilds them. The image version is the BxOS version it ships: `1.0.0` from a release, `1.0.0-snapshot` from development.

## What happens at first boot

```mermaid
sequenceDiagram
  participant Boot as Limine + kernel
  participant FB as bxos-first-boot.service (tty1)
  participant BX as bxos first-boot
  participant GD as greetd login screen
  participant DE as Hyprland + Noctalia
  Boot->>FB: full-os.json present, no first-boot.json yet
  FB->>BX: run the pages
  BX->>BX: language, keyboard, time zone, account, git and SSH key
  BX->>BX: useradd from /etc/skel, fill @BXOS_HOME@ and @BXOS_USER@
  BX->>BX: locale, keymap, time zone, hostname, write first-boot.json
  FB->>GD: done, the login screen starts
  GD->>DE: you log in
  DE->>DE: Setup opens once (theme, tools, AI), asks the admin password once
```

A failed step stops first boot; the service runs it again after removing the half made account. Details: [first boot](first-boot.md).

## How BxOS knows it is a full OS

```mermaid
flowchart LR
  F["/usr/lib/bxos/full-os.json<br/>owned by bxos-full-os"] --> C["bxos.util.FullOs"]
  C --> A["bxos about"]
  C --> S["bxos status"]
  C --> D["bxos doctor"]
  C --> FB["bxos first-boot"]
```

Only `bxos.util.FullOs` reads the file. Without it, every command behaves as on a normal install. Tests point at another file with `BXOS_FULL_OS_FILE`. Details: [full OS mode](full-os-mode.md).

## Inside the running machine (designed)

The app talks to the guest over virtio-serial ports; each bridge has a host half (in the app's Rust shell) and a guest half (in `bxos-try`). Host settings reach the guest at boot as a systemd credential over SMBIOS, so the kernel command line stays stock. The plan's spike proved both on a stock Arch guest.

```mermaid
flowchart LR
  subgraph HA["Host app"]
    R["Rust shell"]
  end
  subgraph Guest
    T["bxos-try"]
    BX["bxos commands"]
  end
  R -- "SMBIOS credential at boot<br/>host, keyboard, time zone, locale" --> T
  T -- "status: versions, desktop ready" --> R
  R <-- "clipboard" --> T
  R -- "timezone, keyboard, battery,<br/>audio devices, camera" --> T
  T -- "display, awake, open on host" --> R
  T --> BX
```

The guest is untrusted: the app checks every message, and no message can change the host's power, files outside the shared folder, or security settings. Ports and messages: [guest package](guest-package.md).

## Starting the machine (designed)

```mermaid
sequenceDiagram
  participant UI as App interface (Lit)
  participant Core as BoxLang core (MatchBox)
  participant Shell as Rust shell
  participant Q as QEMU runtime
  participant G as Guest (bxos-try)
  UI->>Core: Start BxOS
  Core->>Core: check settings, build the QEMU command line and host settings
  Core->>Shell: start with this command line
  Shell->>Q: launch, with QMP and the bridge sockets
  Q->>G: boot the disk
  G->>Shell: hello on the status port
  Shell->>UI: running, versions
  Note over Shell,Q: host sleep: pause through QMP, resume after wake
```

## How each part updates

```mermaid
flowchart TD
  APP["App release"] -->|pins| RT["Runtime version"]
  APP -->|carries| GP["bxos-try package"]
  GP -->|installed at next boot when newer| VM["Running machine"]
  VM -->|"bxos update all: snapper snapshot, packages, then BxOS"| VM
  VM -->|"a bad update: boot the snapshot from the Limine menu"| VM
  IMG["New monthly image"] -->|only for new machines| NEW["New machine"]
```

A machine never replaces its disk. After creation it is an ordinary Arch system: `bxos update all` (the Update buttons) takes a snapper snapshot, updates the packages, then BxOS. The boot partition is `/boot`, so a new kernel reaches Limine, and `limine-snapper-sync` lists each snapshot in the boot menu to boot a bad update away. `bxos update rollback` puts back the previous BxOS program on its own.

## Testing

| What | How |
| --- | --- |
| Full OS mode, first boot | Unit tests (`tests/full_os_test.bxs`, `tests/first_boot_test.bxs`) in CI |
| The image boots to the desktop and Setup works | the `setup-screenshots.yml` workflow boots an x86_64 image under KVM, clicks through Setup with `try/factory/screens.py`, and keeps screenshots and videos (artifact `setup-screens`) |
| aarch64 image | Not tested yet |
| App, runtimes, bridges | Not built yet; the plan is in [host app](host-app.md) |
