---
title: Guest package
order: 3
summary: bxos-try, the one package that connects a Try BxOS machine to the Windows or macOS host. Its settings, ports, messages and versions.
---

# Guest package: `bxos-try`

Status: **design.**

## What it is for

A virtual machine is a computer inside a computer, and on its own the two cannot talk. Copy text on Windows and paste in the machine: nothing happens. Change the time zone on the Mac: the machine does not notice.

Each connection has two halves:

- **On the host,** the [Try BxOS app](host-app.md) watches the clipboard, the time zone, the battery, the camera and so on, and sends changes in.
- **Inside the machine,** something has to receive them and apply them to Linux: put the text on the Wayland clipboard, set the zone, show the battery in the bar.

`bxos-try` is that inside half: a pacman package of small services, scripts and rules. Only Try images install it. BxOS on real hardware never has it.

## Rules

- **One package.** Everything Try adds inside the machine is `bxos-try`. Nothing else in the image is changed for Try.
- **Edit nothing it does not own.** It installs under `/usr` and uses the mechanisms systemd, udev and BxOS provide: presets, drop-ins, rules, and BxOS's extension folders. It never edits a file of BxOS or another package.
- **Works offline.** Installing or upgrading it needs nothing from the network.
- **Every change is versioned,** so existing machines pick it up.
- **The guest is untrusted.** The host checks every message it receives. The guest checks the host's messages too, because a bug is enough to send a bad one.

## Where it lives

```text
bx-os/try/guest/
├── PKGBUILD             the package, for x86_64 and aarch64
├── bxos-try.install     install and upgrade hooks
├── files/               what the package installs, laid out as on disk (usr/...)
└── tests/               package checks and protocol tests
```

The `bx-os` CI builds it for both architectures, publishes it with the BxOS release, and the factory installs it into each image. The host app also carries the current one (see [updates](#updates)).

## BxOS extension points it needs

BxOS has to offer these so `bxos-try` can add to it without editing BxOS files. Each one is a small BxOS change, useful beyond Try:

| Extension point | What `bxos-try` adds |
| --- | --- |
| A system Hyprland folder that BxOS's generated config includes (`/usr/share/bxos/hypr.d/*.lua`) | Input for the virtual touchpad, output rules for the VM display |
| A system menu folder for `bxos menu` (`/usr/share/bxos/menu.d/*.json`) | A **Try BxOS** section: host settings, shared folder, about |
| Hardware notes per edition | Power, battery and display say "follows the host" instead of failing |

## Host settings

The app passes settings for each boot as a systemd credential named `bxostry.host`, over SMBIOS type 11. It works the same with QEMU on both hosts, needs no kernel command line and has no length limit. The value is one line of `key=value` tokens:

```text
bxostry.host=windows bxostry.keyboard=us bxostry.keyboard_variant=intl bxostry.locale=en_US.UTF-8 bxostry.timezone=America/Chicago bxostry.shared_folder=V29yaw bxostry.gpu=virgl bxostry.ssh=1 bxostry.package=bxos-try-1.2.0-1-x86_64.pkg.tar.zst
```

| Key | Values | Used for |
| --- | --- | --- |
| `bxostry.host` | `windows`, `macos` | Host-specific behaviour |
| `bxostry.host_version` | The host system's version | Diagnostics |
| `bxostry.app_version` | The app's version | The version handshake |
| `bxostry.keyboard` | An XKB layout | First boot, and the layout while the host's follows |
| `bxostry.keyboard_variant` | An XKB variant, may be empty | Same |
| `bxostry.keyboard_model` | For example `applealu_ansi`, `applealu_iso`, `applealu_jis`, `pc105` | Correct keys on Mac keyboards |
| `bxostry.locale` | A locale | First boot |
| `bxostry.timezone` | An IANA zone | First boot, and **Same as host** |
| `bxostry.shared_folder` | The folder's name, base64url | Mounting and linking it into the home folder |
| `bxostry.gpu` | `virgl`, `venus`, `cpu` | Graphics defaults (animations off on `cpu`) |
| `bxostry.ssh` | `0`, `1` | Start `sshd` for this boot and open port 22 |
| `bxostry.package` | The file name of the package the app carries | [Updates](#updates) |

`bxos-try-host.service` checks the line and writes it to `/run/bxos-try/host.json`. Every other unit and script reads that file. Unknown keys are kept and ignored.

## Ports

Each bridge has its own virtio-serial port, named `io.bxos.try.NAME`. It shows in the guest as `/dev/virtio-ports/io.bxos.try.NAME`; udev rules give each one to the user or service that uses it.

| Port | Direction | Carries | Hosts |
| --- | --- | --- | --- |
| `status` | guest to host | Versions, kernel, last package install, desktop ready | both |
| `clipboard` | both | Text, images (PNG), file lists | both |
| `display` | guest to host | Each output's position and size, for the pointer | both |
| `timezone` | host to guest | Live zone changes while **Same as host** is on | both |
| `keyboard` | host to guest | Live layout changes | both |
| `battery` | host to guest | Battery and power snapshots | both |
| `awake` | guest to host | The Stay Awake toggle | both |
| `audio-devices` | host to guest | The host's outputs and inputs, for the sound menu | both |
| `camera` | host to guest | Camera frames, only while an app reads the camera | both |
| `auth` | both | `sudo` approval with Touch ID or Windows Hello (opt in) | both |
| `open` | guest to host | Open a link or a shared file in a host app (allowed list) | both |

Files and folders use a shared folder (virtio-9p), not a port. Audio uses QEMU's audio device. The `camera` port also needs a v4l2loopback device in the guest.

## Messages

- One JSON object per line, UTF-8, at most 1 MiB per line (the `camera` and `clipboard` ports use framed binary payloads, defined with those bridges).
- Every message has `v` (the port's protocol version) and `type`.
- Both sides ignore fields and types they do not know, so either side can be newer.
- The first message on every port, from each side, is `hello`:

```json
{"v":1,"type":"hello","side":"guest","package":"1.2.0-1","protocols":{"clipboard":[1],"status":[1,2]}}
```

Each side then uses the highest version both list. A port with no common version stays closed and the `status` report says so.

The `status` report, sent at boot and after each change:

```json
{"v":1,"type":"status","bxos":"1.4.0","package":"1.2.0-1","image":"2026.12.1","snapshot":"2026-12-01","kernel":{"running":"6.18.3-arch1-1","installed":"6.18.3-arch1-1"},"install":{"result":"ok","at":"2026-12-11T10:02:00Z"},"desktop":"ready"}
```

The app shows it on the start menu and in diagnostics.

## Updates

- The machine updates itself, package included, with `bxos update`.
- The app carries the `bxos-try` package matching its own release. On every boot it shares the package's folder read-only (virtio-9p) and names the file in `bxostry.package`.
- Before the login screen, `bxos-try-package-install.service` installs that file with `pacman -U` only when it is newer than the installed one (`vercmp`). A machine that already has the same or a newer package keeps it.
- So a new app brings new integrations to old machines, and a machine that is newer than the app keeps working.

## Units

| Unit | Kind | Does |
| --- | --- | --- |
| `bxos-try-host.service` | system | Reads the credential, writes `/run/bxos-try/host.json` |
| `bxos-try-package-install.service` | system | Installs a newer package from the app |
| `bxos-try-status.service` | system | Sends the status report |
| `bxos-try-timezone.service` | system | Follows the host's zone while **Same as host** is on |
| `bxos-try-battery.service` | system | Feeds host battery snapshots to a small power-supply module (DKMS) |
| `bxos-try-shared-folder.service` | system | Mounts the shared folder at `/mnt/host` |
| `bxos-try-ssh.service` | system | Starts `sshd` for this boot when `bxostry.ssh=1` |
| `bxos-try-grow-root.service` | system | Grows the root filesystem to the disk's size on first boot |
| `bxos-try-clipboard.service` | user | The clipboard bridge (wl-clipboard) |
| `bxos-try-display.service` | user | Reports the outputs from Hyprland |
| `bxos-try-folder-link.service` | user | Links `~/NAME` to the shared folder |
| `bxos-try-camera.service` | user | Feeds frames to the loopback camera while it is in use |

## Testing

- Package checks: installs on a clean image, owns no file another package owns, upgrades and removes cleanly, works offline.
- Protocol tests: each bridge's guest side against a recorded host, both ways, with bad input.
- A boot test in the factory CI: the image boots, the units start, the `status` report arrives.

## Open points

- The exact framing of the binary payloads (clipboard images, files, camera).
- Which bridges ship in version 1 (proposed: status, clipboard, display, timezone, keyboard, shared folder, SSH; the rest follow).
