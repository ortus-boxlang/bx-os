---
title: Guest package
order: 3
summary: bxos-try, the one package that connects a Try BxOS machine to the Windows or macOS host. Its settings, ports, messages and versions.
---

# Guest package: `bxos-try`

Status: **built** (version 1.0.0-1). The Try BxOS app, the host half, is not built yet; CI plays the host (see [Testing](#testing)).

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
├── VERSION              pkgver-pkgrel, read by the build and the PKGBUILD
├── build.sh             compiles the bxos-try binary with MatchBox
├── src/                 the binary: BoxLang (bxtry/) plus a small Rust I/O module (native/io.rs)
├── files/               what the package installs, laid out as on disk (usr/...)
└── tests/               BoxLang tests with a fake host, the binary against a fake host, the bash one-shots
bx-os/packaging/bxos-try/
├── PKGBUILD             the package, for x86_64 and aarch64
└── bxos-try.install     install and upgrade hooks
```

The `bx-os` CI compiles and tests the binary on both architectures (jobs 4 and 4b), packages it into the `[bxos]` repository (job 7), and the factory installs it into each image (with `v4l2loopback-dkms` for the camera). The host app also carries the current one (see [updates](#updates)).

## How it is built

Everything is one native program, `bxos-try`, compiled from BoxLang with MatchBox like `bxos` itself. Bridges must wait on several things at once (the port, a child like `wl-paste --watch`, Hyprland's event socket, a local socket), and MatchBox's own file reads block the whole program, so a small Rust module compiled into the binary (MatchBox Native Fusion) adds non-blocking descriptors with `poll(2)`: ports and unix sockets, child processes with pipes, line and frame buffering, and the three V4L2 calls the camera needs. Protocol, checks and policy are all BoxLang. The one-shots that only run system commands are bash.

| Part | What it is |
| --- | --- |
| `bxtry.Wire` | The message format: lines, `hello`, versions, field checks |
| `bxtry.Port` | One port: open, hello, version, framed payloads, bad input |
| `bxtry.bridges.Bridge` | The event loop every bridge shares, with retry while the host is away |
| `bxtry.Io` | Every system call, so tests swap in a fake |
| `native/io.rs` | `poll`, non-blocking reads and writes, spawn, unix sockets, V4L2 |

### Commands

| Command | Does |
| --- | --- |
| `bxos-try host [--from FILE]` | Reads the credential, writes `host.json` (boot, root) |
| `bxos-try host get KEY` | Prints one setting (the bash one-shots use it) |
| `bxos-try package-install` | Installs a newer package from the app (boot, root) |
| `bxos-try status [--json]` | The status report |
| `bxos-try bridge NAME [--port PATH]` | Runs one bridge; systemd starts them. `PATH` may be `unix:SOCKET` |
| `bxos-try open TARGET` | Opens a link or a shared file on the host |
| `bxos-try audio [list \| use output\|input ID]` | The host's sound devices |
| `bxos-try timezone follow on\|off` | Follow the host's zone or not (root) |
| `bxos-try auth on\|off\|status` | `sudo` approval on the host (root, opt in) |

Exit codes: 0 ok, 1 failed, 2 usage.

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

- One JSON object per line, UTF-8, at most 1 MiB per line.
- A message may carry `bytes`: exactly that many raw bytes follow its line (clipboard images and files, camera frames). Each port allows payloads only on the messages that need them, up to a size it sets; anything else closes the port, because the stream cannot be read past an unknown payload.
- Every message has `v` (the port's protocol version) and `type`.
- Both sides ignore fields and types they do not know, so either side can be newer.
- The first message on every port, from each side, is `hello`:

```json
{"v":1,"type":"hello","side":"guest","package":"1.2.0-1","protocols":{"clipboard":[1],"status":[1,2]}}
```

Each side then uses the highest version both list. A port with no common version stays closed and the `status` report says so.

The `status` report, sent at boot and after each change:

```json
{"v":1,"type":"status","bxos":"1.4.0","package":"1.2.0-1","image":"1.0.0","snapshot":"2026-12-01","kernel":{"running":"6.18.3-arch1-1","installed":"6.18.3-arch1-1"},"install":{"result":"ok","at":"2026-12-11T10:02:00Z"},"desktop":"ready"}
```

The app shows it on the start menu and in diagnostics. It also lists `ports` (the bxos-try ports this machine has) and is sent again whenever it changes.

### Messages by port

| Port | Messages |
| --- | --- |
| `status` | guest: `status` (above) |
| `clipboard` | both: `text` {text}; `image` {mime: image/png} + bytes (32 MiB); `file` {name, index, count} + bytes, one per file (32 files, 64 MiB). What the host just set is not sent back |
| `display` | guest: `outputs` {outputs: [{name, x, y, width, height, scale, focused}]}, on hello and on Hyprland's monitor events |
| `timezone` | host: `zone` {zone}; set with `timedatectl` when it is an installed zone and following is on |
| `keyboard` | host: `layout` {layout, variant, model}; applied with `hyprctl eval`, the saved config untouched |
| `battery` | host: `battery` {present, percent, charging, ac}; written into the kernel's `test_power` module, loaded only when the host has a battery |
| `awake` | guest: `awake` {on}, true while a logind idle inhibitor blocks |
| `audio-devices` | host: `devices` {outputs, inputs: [{id, name, default}]}; guest: `use` {kind, id} |
| `camera` | guest: `start` {width, height, format: nv12} when an app opens Host Camera, `stop` when the last closes; host: `frame` {width, height} + one NV12 frame, moved to `/dev/video42` without passing through BoxLang |
| `auth` | guest: `request` {id, user, service, tty}; host: `result` {id, ok}. Remote logins are never sent; anything but an approval falls back to the password |
| `open` | guest: `open` {url} (http, https, mailto) or {path} (relative to the shared folder) |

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
| `bxos-try-keyboard.service` | user | Follows the host's layout |
| `bxos-try-awake.service` | user | Keeps the host awake while the machine is |
| `bxos-try-audio-devices.service` | user | The host's sound devices |
| `bxos-try-open.service` | user | Opens links and shared files on the host |
| `bxos-try-folder-link.service` | user | Links `~/NAME` to the shared folder |
| `bxos-try-camera.service` | user | Feeds frames to the loopback camera while it is in use |

Each bridge unit starts only when its port exists (`ConditionPathExists`), so on real hardware or another hypervisor nothing runs. Presets turn the units on at install; udev rules (`70-bxos-try.rules`) give root the system ports and the logged-in user the desktop ones. The battery uses the kernel's own `test_power` module instead of a DKMS module. The shared folder is the 9p tag `bxostry.share`; the app's package folder is `bxostry.packages`.

`sudo` approval is the one change to a file the package does not own: `bxos-try auth on` adds one line to `/etc/pam.d/sudo` on request, `bxos-try auth off` (or removing the package) takes it out.

## Testing

- **BoxLang tests** (`try/guest/tests/*_test.bxs`, run from `try/guest/src`): the protocol, every bridge and the commands against a fake host and a fake system, both ways, with bad input (junk lines, wrong versions, oversized or unexpected payloads, paths and strings that try to escape).
- **The binary against a fake host** (`native-test.sh`): the compiled `bxos-try` on both CPUs, talking over a unix socket: hello, the status report, a local request through a bridge, a refused payload, and `sudo` approval both ways.
- **The bash one-shots** (`oneshots-test.sh`) with every system command faked.
- **A boot test** in CI job 9: the image boots under KVM with the credential and a status port, `host.json` has the settings, the status port says hello and sends the report.

## Credits

The shape of this package (one virtio-serial port per bridge, a credential for host settings, a loopback camera, `pam_exec` for `sudo` approval) follows [Try Omarchy](https://github.com/omacom/try-omarchy) (MIT). No code was copied: `bxos-try` is BoxLang with a small Rust module, written for BxOS.
