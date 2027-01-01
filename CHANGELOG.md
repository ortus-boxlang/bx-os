# Changelog

All notable changes to BxOS are documented in this file. A merge to `main` releases what is under Unreleased (docs/developer/release-and-docs.md).

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **Save and restore your whole machine**: `bxos backup machine` saves your settings, themes, wallpapers, plugins with their exact versions, the list of your apps (Flatpak too), and your passwords and keys, encrypted with one passphrase, every day, to a disk, a NAS or the cloud, or into one file. `bxos backup machine restore` brings it back on the same computer or a new one: it shows the plan, saves what you have first, goes on after a stop with `--continue`, and lists what it could not bring back.
- **Choose what is saved of your files**: `bxos backup data folders`, `tick` and `untick`, for folders and single files, hidden ones too.
- **Plugins**: `bxos plugins` adds widgets, panels and answers to system events from a git repository. They are written in BoxLang against BxOS's own classes and run in the scheduler service. Fixed checks and Boxy review every plugin and every update before it runs. `bxos plugins new`, `develop` and `validate` help to write one (docs/customize/plugins.md, docs/developer/plugins.md).
- **Plugin versions**: see all versions of a plugin with their release notes, get any one of them, newer or older, and stay on it. `bxos plugins versions`, `update NAME@VERSION`, `keep` and `add owner/repository@VERSION`, and **Versions** behind the gear in the System panel.
- **Event bus channels**: one connection to the event bus carries many named channels with fixed messages, and work runs on parallel queues.
- **bxos-face package**: face sign-in for the login screen with an IR camera: a socket-activated service (one native program, BoxLang with a Rust module for V4L2 capture, the IR light and ONNX Runtime), `pam_bxos_face.so`, liveness from IR light on/off frames, 5-failure lockout, root-only templates and the YuNet and SFace models downloaded on first use with pinned checksums (docs/desktop/face-sign-in.md).
- **Release flow**: development builds `1.0.0-snapshot+BUILD` for the snapshot channel; a merge to `main` releases `1.0.0` on the stable channel with tag `v1.0.0` and a GitHub release, then development moves to the next minor.
- **Build identity**: `bxos version` and `bxos about` show the build id, the commit and the build date; a Try image records its own build id, date and commit, and the bxos build it ships, in `/usr/lib/bxos/full-os.json`.
- **Try images**: built nightly when development changed, on the 1st of each month and by hand as `X.Y.Z-snapshot` (snapshot channel), and with every release as `X.Y.Z` (stable).
- **VM guests**: `bxos vm guest status|setup|folders|mount|session` for QEMU/KVM, UTM, VMware, VirtualBox, Hyper-V, Parallels and Apple Virtualization; Try images ship every hypervisor's guest tools (each runs only on its own hypervisor), and Hyprland starts the guest helper and turns animations off once inside a VM.
- **bxos-try, the Try guest package**: one native program (BoxLang with a small Rust I/O module, compiled by MatchBox) and bash one-shots that connect a Try BxOS machine to its host over virtio-serial ports: host settings at boot, newer-package install from the app, status report, clipboard (text, images, files), display layout, time zone, keyboard layout, battery, keep awake, sound devices, opening links and shared files, the host camera, opt-in `sudo` approval with Touch ID or Windows Hello, shared folder, SSH for one boot and root growth. It lives in `bx-os-try`, which publishes it as the `[bxos-try]` repository; the factory adds that repository to Try images and installs it.

### Changed
- **Channels**: the bleeding-edge channel is now `snapshot` (it was `beta`) everywhere: `bxos update channel`, the installer's `--channel` and `--source`, the S3 folder `bxos/snapshot/`, and the `latest.json` key of the Try images and the ISO. `beta` is no longer accepted. The Mac package is `bxos-mac-VERSION.zip`.### Fixed
- **Backups**: a backup that failed now says why. restic writes its reason to the error output, which was not read.log

All notable changes to BxOS are documented in this file. A merge to `main` releases what is under Unreleased (docs/developer/release-and-docs.md).

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **Save and restore your whole machine**: `bxos backup machine` saves your settings, themes, wallpapers, plugins with their exact versions, the list of your apps (Flatpak too), and your passwords and keys, encrypted with one passphrase, every day, to a disk, a NAS or the cloud, or into one file. `bxos backup machine restore` brings it back on the same computer or a new one: it shows the plan, saves what you have first, goes on after a stop with `--continue`, and lists what it could not bring back.
- **Choose what is saved of your files**: `bxos backup data folders`, `tick` and `untick`, for folders and single files, hidden ones too.
- **Plugins**: `bxos plugins` adds widgets, panels and answers to system events from a git repository. They are written in BoxLang against BxOS's own classes and run in the scheduler service. Fixed checks and Boxy review every plugin and every update before it runs. `bxos plugins new`, `develop` and `validate` help to write one (docs/customize/plugins.md, docs/developer/plugins.md).
- **Plugin versions**: see all versions of a plugin with their release notes, get any one of them, newer or older, and stay on it. `bxos plugins versions`, `update NAME@VERSION`, `keep` and `add owner/repository@VERSION`, and **Versions** behind the gear in the System panel.
- **Event bus channels**: one connection to the event bus carries many named channels with fixed messages, and work runs on parallel queues.
- **bxos-face package**: face sign-in for the login screen with an IR camera: a socket-activated service (one native program, BoxLang with a Rust module for V4L2 capture, the IR light and ONNX Runtime), `pam_bxos_face.so`, liveness from IR light on/off frames, 5-failure lockout, root-only templates and the YuNet and SFace models downloaded on first use with pinned checksums (docs/desktop/face-sign-in.md).
- **Release flow**: development builds `1.0.0-snapshot+BUILD` for the snapshot channel; a merge to `main` releases `1.0.0` on the stable channel with tag `v1.0.0` and a GitHub release, then development moves to the next minor.
- **Build identity**: `bxos version` and `bxos about` show the build id, the commit and the build date; a Try image records its own build id, date and commit, and the bxos build it ships, in `/usr/lib/bxos/full-os.json`.
- **Try images**: built nightly when development changed, on the 1st of each month and by hand as `X.Y.Z-snapshot` (snapshot channel), and with every release as `X.Y.Z` (stable).
- **VM guests**: `bxos vm guest status|setup|folders|mount|session` for QEMU/KVM, UTM, VMware, VirtualBox, Hyper-V, Parallels and Apple Virtualization; Try images ship every hypervisor's guest tools (each runs only on its own hypervisor), and Hyprland starts the guest helper and turns animations off once inside a VM.
- **bxos-try, the Try guest package**: one native program (BoxLang with a small Rust I/O module, compiled by MatchBox) and bash one-shots that connect a Try BxOS machine to its host over virtio-serial ports: host settings at boot, newer-package install from the app, status report, clipboard (text, images, files), display layout, time zone, keyboard layout, battery, keep awake, sound devices, opening links and shared files, the host camera, opt-in `sudo` approval with Touch ID or Windows Hello, shared folder, SSH for one boot and root growth. It lives in `bx-os-try`, which publishes it as the `[bxos-try]` repository; the factory adds that repository to Try images and installs it.

### Changed
- **Channels**: the bleeding-edge channel is now `snapshot` (it was `beta`) everywhere: `bxos update channel`, the installer's `--channel` and `--source`, the S3 folder `bxos/snapshot/`, and the `latest.json` key of the Try images and the ISO. `beta` is no longer accepted. The Mac package is `bxos-mac-VERSION.zip`.
