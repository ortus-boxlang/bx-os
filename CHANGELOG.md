# Changelog

All notable changes to BxOS are documented in this file. A merge to `main` releases what is under Unreleased (docs/developer/release-and-docs.md).

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **Restore my machine**: a window that brings your machine back on a new computer, without a terminal. Say where the backup is (a NAS, the cloud, a file or a USB drive), pick the day and what comes back, and see how far it is. It goes on after a stop, lists what could not come back, and has an Undo. Open it from the first page of Setup or the Backups tab.
- **Backups in the System panel**: set up, choose folders, see how far a save is, stop it, change how long old backups stay, run checks and repair, without a terminal. A save that failed says why and has the button to fix it.
- **Cloud backups with a few clicks**: sign in with your browser (Google Drive, OneDrive, Dropbox, pCloud, Box) or paste a key (Backblaze, Amazon S3, DigitalOcean, Wasabi, Microsoft Azure, Google Cloud, your own SSH or S3 server). A key is tried before it is kept. In a terminal: `bxos backup data places`, `connect` and `sign-in`.
- **BxTimeMachine window**: every backup on a line of time. See what changed, look inside a day, go back to it, undo that, and bring single files back. In a terminal: `bxos backup machine compare` and `bxos backup data bring-back`.
- **Progress of a save**: `bxos backup progress` and `bxos backup stop`.
- **Backups look after themselves**: old backups are deleted after a save that worked (`bxos backup cleanup`, with choices from *less space* to *keep everything*). Every backup is opened after the save, the place is checked every week, and every month part of the data is read and a few files are restored for practice (`bxos backup check`). `bxos backup repair` shows what can be saved of a damaged backup, and repairs it.
- **More in the machine backup**: Wi-Fi and VPN connections with their passwords, NAS folders, firewall, login screen, time zone and language, background services, fonts, icons, your own scripts, and the lists of VS Code extensions, Java and Node versions.
- **Boxy and AI in the machine backup**: `bxos backup machine` now saves your agents and what they remember, Boxy's settings, speech to text and the list of your AI models. A restore sets Boxy and the local AI up again and starts what was on. Models are downloaded again only when you choose them with `--models`, and the plan shows their size.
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
- **Backups**: a backup that failed now says why. restic writes its reason to the error output, which was not read.
- **Channels**: the bleeding-edge channel is now `snapshot` (it was `beta`) everywhere: `bxos update channel`, the installer's `--channel` and `--source`, the S3 folder `bxos/snapshot/`, and the `latest.json` key of the Try images and the ISO. `beta` is no longer accepted. The Mac package is `bxos-mac-VERSION.zip`.

### Fixed
- **Approvals on the desktop**: a request made by voice opens the Boxy panel with Approve and Reject; one whose answer took longer than two minutes still shows; waiting requests stay on screen when you send another message; a run that fails after Approve says so; and a request that a restart of Boxy dropped says it expired. `bxos ai agents pending` lists what waits.
- **"Approve in: Chat only" is gone**: with it every action that needed approval failed. Boxy settings that still have it are changed to Chat and web when you start, restart or set up Boxy, or on the first action it breaks, with a message and a copy of the old file.
- **Boxy settings window**: switches that turn something on are saved, folders Boxy may read no longer stop it from starting, a voice can be picked with Language on Automatic, the Spain accent works, Use this server keeps local speech until there is a server to use, Apply restarts Boxy with Voice changes pending too, and Ask before forgetting no longer turns notes on. A change that fails names what was not saved. The judge model switch is gone for now.
- **Live ISO installs**: installing over a partition that held another file system (the manual disk choice) no longer fails to mount the new system, and an install no longer asks the GitHub API for MatchBox: the ISO carries it.
- **Backups**: the ages of backups were wrong outside the time zone UTC.
- **Backups on Ubuntu 26.04**: files that nobody touched no longer show as maybe changed.
- **Backups**: a save with a key that the cloud refuses waited for many minutes. It now says so in seconds.
- **Backups**: the plan of `bxos backup repair` said that nothing was lost when files were.
- **Backups**: on a system without `cmp`, every file counted as changed when files came back.
