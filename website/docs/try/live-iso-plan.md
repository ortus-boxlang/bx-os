---
title: Live ISO plan
order: 9
summary: The plan for installing BxOS on a bare computer from a USB stick, built on the Try image factory.
---

# Live ISO installer plan

Status: planned, decisions recorded (2026-12-26). The I0 spike passed; the `bxos installer` contract is written (COMMAND-CONTRACT.md 13.89). No installer code yet.

## Goal

Install BxOS as the whole OS on a bare computer from a USB stick. It reuses the Try image factory, so Try images and real installs are built by one recipe.

## Shape

```
USB stick (archiso: x86_64, and aarch64 built ourselves; Apple Silicon installs from macOS, see Hardware profiles)
  -> boots behind the BxOS splash into a full-screen graphical installer
  -> an entrance, then Try BxOS (the tour) or Install BxOS
  -> installer pages: Hardware check, Language, Accessibility, Network or Offline, Disk (erase, alongside, manual), Encryption, Account, Extras, Summary, Installing, Done or Failed
  -> bxos installer apply: partitions, formats, then runs the factory phases on the real disk
  -> reboot into BxOS (Setup opens at first login, as in Try)
```

The disk layout is the same as the Try image:
- the ESP mounted at `/boot`;
- btrfs subvolumes `@ @home @log @pkg @snapshots`;
- Limine with limine-snapper-sync.

With encryption on, only the root partition is encrypted (LUKS2, `sd-encrypt`). The kernel and initramfs sit on the ESP, which Limine can read, so the Limine setup doesn't change.

## API first

`bxos installer` (contract: COMMAND-CONTRACT.md section 13.89). `bxos install NAME` stays the app installer.

| Command | Does | Exit |
| --- | --- | --- |
| `bxos installer hardware [--json]` | CPU, UEFI, Secure Boot, TPM, GPU, Wi-Fi, Mac model, and the hardware profile. | 0 |
| `bxos installer disks [--json]` | Disks, partitions, free space and other OSes. The live USB, mounted disks and small disks are marked and refused. | 0 |
| `bxos installer plan --answers=FILE [--json]` | The partitions, packages and steps. Changes nothing. | 0, 2, 4 |
| `bxos installer apply --answers=FILE --yes [--json]` | Installs. With `--json` it streams one progress line per step for the pages. | 0, 2, 4, 6 |

One answers file (disk and mode, encryption and unlock methods, account, locale, hostname, profile) drives `plan` and `apply`. The pages write it; CI and scripted installs pass it in. Secrets are files under `/run/bxos-installer/`, never in the answers file.

The factory refactor behind it:
- `try/factory/build-image.sh` gets a target: `TARGET=image` (today's loop devices on a sparse file) or `TARGET=disk` with `ESP_DEV` and `ROOT_DEV` (partitions `apply` made and opened; the factory never partitions a real disk). Done (I2).
- `bxos installer apply` runs the plan: sfdisk, the new ESP formatted, the factory's four phases with `TARGET=disk EDITION=iso`, then the account written straight into the new system (first boot's account screen turned off). Done (I3); the shrink and manual modes came in I5; tested with a recording runner, a real disk run comes with the ISO job (I7).
- Encryption (I4): the root as LUKS2 opened as `bxos-root`, the factory's `LUKS_DEV`, `LUKS_OPTIONS` and `KEYMAP` (crypttab.initramfs, sd-encrypt hooks, the console keyboard before the initramfs), the TPM bound to PCR 7 and a recovery key saved root-only for the pages. A security key (FIDO2) is added after the install. Done (I4); a real encrypted boot is checked in I7.
- Disk modes and boot look (I5): `installer disks` measures how far NTFS, ext4 and btrfs can shrink (real tool output as test fixtures) and finds the other systems on each EFI partition; alongside always makes BxOS its own 4 GiB ESP and can shrink a partition first; manual takes keep, delete, shrink, format (as the root) and create; apply shrinks the file system before the partition; the firmware gets a `BxOS` entry and Limine an entry per other system. The boot menu is hidden (any key shows it) unless another system is there, then it shows for 5 seconds. A real disk run comes with the ISO job (I7).
- `bxos installer auto` (I7-1): the unattended install for CI and scripted installs. Answers from QEMU fw_cfg on x86_64, or a FAT disk labelled `BXOS-AUTO` (aarch64, whose kernel has no fw_cfg driver, decided 2026-12-28, and a USB stick on real machines), or `--source`. It prints `bxos-auto: ok` or `bxos-auto: failed STEP` and powers off; with no answers it does nothing. Done (I7-1); the ISO job runs it in I7-3.
- The live ISO (I7-2): `try/iso/build-iso.sh [host profile build]` builds it on its own CPU in an Arch container (Arch Linux ARM on aarch64). It is archiso's releng plus `try/iso/profile`: the packages in `packages.any` (the installer's tools, Hyprland, Noctalia, foot; a missing one stops the build, releng's own names the CPU lacks are dropped), the `[bxos]` repository, the live user on tty1 and `bxos-installer-auto.service` turned on, `bxos` in `/usr/local/bin`, the factory and its `installer.env` in `/usr/share/bxos/factory`, the files it installs from in `/usr/share/bxos/src`, and with `PKG_DIR` the packages too (an install then reads them, not the network). With `MATCHBOX_BINARY` it also carries MatchBox in `/usr/share/bxos/factory/matchbox` and names it in `installer.env` as `MATCHBOX_FILE`, so an install never asks the GitHub API for it (CI fetches the newest stable release and checks its SHA-256). Every boot entry ends with `cow_spacesize=1G console=tty0 console=SERIAL,115200`, so the serial console gets the `bxos-auto:` lines. `tests/iso-profile-test.sh` checks the profile on a fake releng; CI job 11 builds the ISO on both CPUs when the ISO, the factory or the installer change (advisory, build only until I7-3).
- The install test (I7-3): `try/iso/test/scenario.sh ARCH ISO NAME OUTDIR` installs from the ISO under QEMU UEFI with swtpm and a blank 40 GiB disk, the answers in `try/iso/test/scenarios/NAME.json` and a fresh password (and passphrase) in fw_cfg. It waits for `bxos-auto: ok` on the serial console, boots the disk alone (no `bootindex`, so the firmware's `BxOS` entry must start it; an encrypted root must open with the TPM), powers it off, then reads the disk on the host: the account's home, `limine.conf`, and the installed system's journal, which must reach the graphical target. Scenarios: `erase-plain` and `erase-encrypted` (TPM and passphrase, a recovery key); `alongside-windows` (encrypted), `alongside-ubuntu` and `alongside-fedora` shrink an NTFS, ext4 or btrfs partition to 24 GiB first; `alongside-free` uses free space; `manual` keeps a 1 GiB ESP with a Windows loader as BxOS's ESP, deletes an ext4 partition and makes the root there. Those five start from a 64 GiB disk the harness prepares from the scenario's `test` block (never handed to the installer): real file systems with a marker file of random bytes, and the other system's loader files on its ESP (stand-ins: nothing there boots). After the install it checks that the kept partitions still have their file system and marker, the shrunk size, that a deleted partition's file system is gone, and that Limine's menu has an entry for the other system. `try/iso/test/sets.json` says which scenarios run where: CI job 12 runs the erase pair on x86_64 under KVM after job 11 (advisory), the nightly all seven on x86_64 and the erase pair on aarch64 (decided 2026-12-28: each emulated install takes hours). `tests/iso-scenario-test.sh` checks the harness with a fake QEMU, and `installer_auto_test.bxs` checks that every scenario passes the installer's own answers check.
- aarch64 installs (I7-4): `scenario.sh aarch64 ...` runs the same scenarios on QEMU's `virt` machine with AAVMF, the TPM as `tpm-tis-device`, and the CD on virtio-scsi (no IDE there). Arch Linux ARM's kernel has no fw_cfg driver, so the answers, password and passphrase go on a small FAT disk labelled `BXOS-AUTO` on the same SCSI bus (the target stays `/dev/vda`), removed when the install ends. The installed system's journal is read in the Arch Linux ARM container (`scripts/alarm-container.sh`). GitHub's arm runners have no KVM, so the CPU is emulated: the install may take 4.5 h and the boot 15 min (`INSTALL_SECONDS` and `BOOT_SECONDS` change them). Decided 2026-12-28: both scenarios, nightly and by hand in the live ISO workflow (I7-5), never on a pull request. The first run measures the time, Limine on AAVMF and the TPM unlock.
- The phases (base, install, skel, finish) stay the same. The edition decides the extras:
  - `try`: guest tools and `bxos-try`.
  - `iso`: microcode, `linux-firmware`, the hardware profile's packages; no guest tools.

## Hardware profiles (decided 2026-12-26)

| Profile | Machines | Route |
| --- | --- | --- |
| `pc` | x86_64 UEFI PCs and laptops | The ISO. Microcode, firmware, Mesa or NVIDIA by detection. |
| `intel-mac` | Intel Macs without the T2 chip | The ISO, plus the Broadcom Wi-Fi driver when found. |
| `intel-mac-t2` | Intel Macs with the T2 chip (2018 to 2020) | The ISO, with the `linux-t2` kernel and T2 pieces from the t2linux project, mirrored and signed by us. Needs Startup Security Utility set to "No Security" and external boot allowed. The internal keyboard, trackpad and Wi-Fi only work once the T2 kernel runs, so the live ISO ships that kernel; Wi-Fi firmware comes from macOS. |
| `arm-uefi` | aarch64 UEFI machines and VMs | An aarch64 ISO. archiso is not in the Arch Linux ARM repositories (I0), so we build it ourselves. |
| `apple-silicon` | M-series Macs | Not the ISO: these Macs boot through Asahi's chain (m1n1, U-Boot, GRUB) and install from macOS. |

### Apple Silicon (research, 2026-12-26)

- How it installs: Asahi's installer runs from macOS and makes a stub partition plus the Linux system; U-Boot gives a UEFI that loads `/EFI/BOOT/BOOTAA64.EFI` from the ESP. A distribution can host its own installer data and images. https://asahilinux.org/docs/alt/boot-process-guide/ and https://github.com/AsahiLinux/asahi-installer
- Arch base: asahi-alarm (Arch Linux ARM for Apple Silicon) is maintained (PKGBUILDs updated 2026-12-22) and already offers Hyprland and btrfs installs. https://asahi-alarm.org/ and https://github.com/asahi-alarm
- Chips: M1 and M2 supported; M3 partly (GPU in progress); M4 not installable yet. https://asahilinux.org/fedora/#device-support
- Asahi's policy for distributions: package the Asahi kernel, m1n1, U-Boot and the audio pieces, ship upstream updates within 2 weeks, run their own hosting and support. https://asahilinux.org/docs/alt/policy/
- Encryption: no TPM, and Asahi's installer has no LUKS option yet (https://github.com/AsahiLinux/asahi-installer/issues/137). A passphrase is the only unlock.
- Gaps: no Touch ID, external displays over USB-C still in progress.
- Limine on Apple Silicon is untested; GRUB is the default there.
- Route proposed (not decided): BxOS for Apple Silicon as a layer on asahi-alarm, with our own installer data and a BxOS aarch64 image, GRUB kept, encryption as a later step. A separate project from the x86_64 ISO. Hardware to test on is needed.
- Decided (2026-12-31): BxOS installs on Asahi Alarm with the any-machine installer, GRUB kept. A BxOS entry in Asahi's own installer and encryption are later steps. See [Install on an Apple Silicon Mac](../start/apple-silicon.md).

## I0 findings (2026-12-26, PR 178)

- ISO A (stock archiso releng): 1226 MiB, built in 8 min. ISO B (plus Hyprland, Quickshell, Plymouth, Limine, TPM2 and FIDO2 tools): 1426 MiB, built in 12 min.
- Live boot of B under QEMU UEFI with swtpm: ready in 30 s.
- Install onto a blank disk (GPT, 1 GiB ESP, LUKS2 plus btrfs, Limine 12.12, `quiet: yes`, `timeout: 2`): 59 s, 134 packages, 1.2 GB.
- TPM2 enrolled to PCR 7 plus a recovery key. The installed disk booted to its login prompt in 12 s with no passphrase typed: Limine plus `sd-encrypt` plus TPM2 works.
- aarch64: archiso is not in the Arch Linux ARM repositories.
- Not covered: FIDO2 (no key in CI), the live desktop, Plymouth, screenshots.

- Nightly ISO and publish (I7-5): `.github/workflows/iso.yml` builds both ISOs from a BxOS CI run's bxos and packages (the Try images' `try/factory/plan.sh`, with its own nightly), installs each in its scenarios from `sets.json` (x86_64 under KVM, all seven; aarch64 emulated, the erase pair, with `-cpu max,pauth-impdef=on` so pointer authentication is cheap to emulate), then `try/iso/publish.sh` applies the publish rule and lays out `ortussolutions/bxos/iso/VERSION/` (the ISO, its `.sha256`, a manifest and the install reports) and `latest.json` (the newest ISO of each CPU on `snapshot` and `stable`, with `install`: `pass` or `untested`). Decided 2026-12-28: an ISO is published only when all its installs pass; the aarch64 ISO goes out marked `untested` until an aarch64 install has passed once. A held ISO keeps the last published one and makes the run red. Nightly 05:17 UTC (an hour after the Try images: both use the arm runners), skipped when `development` has not moved; a release (BxOS CI on `main`) publishes the stable ISO. BxOS CI keeps jobs 11 and 12 (x86_64) for pull requests that touch the ISO and for runs by hand. `tests/iso-publish-test.sh` checks the rule and the layout. The I7-0 spike (`try/iso/spike`, `iso-spike.yml`) is deleted; its findings stay below.

## I7-0 findings (2026-12-27, PR 191)

- x86_64 (ubuntu-latest, KVM works): the desktop ISO (releng plus Hyprland 0.57, `noctalia` 5.8 from Arch's own repositories, Quickshell, foot, Plymouth, Limine, TPM2, NTFS and btrfs tools, sbctl) is 1459 MiB, built in 12 min.
- Live boot under OVMF with swtpm: the probe runs at 23 s, Hyprland at 32 s, Noctalia right after (its first-run welcome shows), about 750 MiB used of 4 GiB. Rendering is llvmpipe (no glamor), fine for CI.
- fw_cfg: `-fw_cfg name=opt/bxos/answers,string=...` reads back from `/sys/firmware/qemu_fw_cfg/by_name/opt/bxos/answers/raw`. `/dev/tpmrm0` and the EFI variables are there.
- `efibootmgr --create` works on OVMF. With a QEMU boot order (any `bootindex`, even one on the disk), OVMF drops Boot#### entries whose path is not in that order, and efibootmgr's short `HD(...)` path never is: the entry is gone on the next boot. So the harness sets no `bootindex`: the first boot finds a blank disk and falls through to the ISO, the second has no ISO and must start the `BxOS` entry (OVMF logs `BdsDxe: starting BootNNNN "BxOS"` on the serial port).
- Hyprland 0.55+ reads `hyprland.lua` only; the live session needs the Lua config (BxOS's template form).
- Serial reports: write each line to the serial port, opened again per line (the serial login prompt hangs the port up once).
- aarch64 (ubuntu-24.04-arm): no `/dev/kvm`, so TCG. archiso 92 and mkinitcpio-archiso (arch `any`) install on Arch Linux ARM from Arch's own mirror; with `linux-aarch64` and a hook that copies `/boot/Image` to `/boot/vmlinuz-linux`, the ISO builds in 11 min (1350 MiB). `ghostty-terminfo` and `stubble` are not in Arch Linux ARM. The kernel boots in about 30 s under TCG.
- Second boots: the entry survives a reboot on both CPUs once there is no `bootindex`. AAVMF started `BxOS-spike` from the disk. OVMF kept it and tried it first, then failed to load it ("Not Found"), also with the right file (`systemd-bootx64.efi`, 189 KB, on a 256 MiB FAT32 ESP on virtio-blk). Open: I7-3 checks the same with the real install (4 GiB ESP, Limine) and digs in if OVMF still cannot read the disk.
- aarch64 under TCG: live ready at about 220 s, Hyprland at 232 s, Noctalia at 262 s, about 520 MiB used. Slow but usable for CI.
- aarch64 fw_cfg: Arch Linux ARM's kernel is built without `CONFIG_FW_CFG_SYSFS` (x86_64: `=m`, module `qemu_fw_cfg`), so `/sys/firmware/qemu_fw_cfg` never appears there, though QEMU offers the device (`QEMU0002:00`). The answers need another way in on aarch64.
- aarch64 first boot panicked: releng packs the image with `-Xbcj x86,arm64` and Arch Linux ARM's kernel cannot decode the x86 blocks. The spike now uses `-Xbcj arm64` there, and the image reads fine.
- The codeberg 429 block (ghostty's Zig dependencies) can fail job 7 on aarch64; it passed on a later run.

## Decisions (owner, 2026-12-26)

1. Engine: our own `bxos installer`. For reference, Omarchy's ISO runs its "Configurator", a front end to `archinstall` (Python), which lays down base Arch; then the Omarchy installer adds its packages from a mirror bundled on the ISO, in a chroot.
2. Online first: a small ISO that downloads packages. Offline later.
3. Encryption on by default (LUKS2 root, off one click away).
4. Disks, three ways on one page, the easy one first:
   - **Erase the disk** (default): the whole disk, our layout.
   - **Install alongside** (dual boot): uses free space, or shrinks the largest partition (NTFS with `ntfsresize`, ext4 with `resize2fs`, btrfs with `btrfs filesystem resize`). BxOS gets its own 4 GiB ESP (the other system's is left alone), and Limine gets an entry for each other system it finds.
   - **Choose partitions** (manual): a visual partition editor of our own, a disk bar plus a list. Pick or make the ESP and the root partition, shrink, delete, create. It shows the plan and changes nothing until Install. GParted is not embedded: it's an X11 app with another look.
5. A beautiful graphical installer (see "Look" below).
6. x86_64 and aarch64 together.

## Look

- **Boot, Apple style:**
  - No loader menu, with a key that brings it back for snapshots and other OSes. How Limine does this (`timeout`, its quiet mode, which key) is checked in I0, not assumed.
  - A silent kernel: `quiet splash loglevel=3 rd.udev.log_level=3 systemd.show_status=auto vt.global_cursor_default=0`.
  - The BxOS Plymouth splash (it exists: `bxos setup boot`) from the first frame to the login screen. Esc shows the console messages, Esc again hides them.
  - The same on the ISO, the installed system and Try images. Plymouth has never been checked on a real boot, so that becomes a CI check (I7 screenshots during boot).
- **Installer:** a full-screen graphical app on the live ISO, in the BxOS palette and design (the same design language as Setup and the Try app):
  - Welcome
  - Language and keyboard
  - Network (Wi-Fi)
  - Disk (the three ways)
  - Encryption
  - Account
  - Summary
  - Installing (a progress bar with step names and a "Show details" log)
  - Done (Restart)

## What makes it stand out (security and AI first, all in)

Security:
1. Security check before install: Secure Boot, TPM, CPU vulnerabilities, firmware updates (fwupd), scored like the Security center's Overview, with what BxOS will turn on.
2. Disk unlock: a passphrase, plus a YubiKey (FIDO2) or TPM2 (`systemd-cryptenroll`), and a recovery key shown as a QR code. Limine with TPM2 and Secure Boot is checked in I0, not assumed.
3. A security profile at install (Home, Office, Travel, Lockdown), with the firewall and App guard on from the first boot.
4. Company install: a QR code or policy link applies the team policy and compliance baseline.
5. A signed install receipt: the signatures and checksums checked, every package and version.
6. Sign-in methods: password, fingerprint (fprintd; `bxos security fingerprint` exists, the installer adds an enroll page), face (see below), security key.

AI:
7. Local AI ready at first login: the hardware-fit model (`bxos ai`) downloads during the install, so it works offline from minute one.
8. One AI privacy switch: Local only, Local first or Cloud allowed. It sets agent guard, MCP privacy and telemetry.
9. Coding agents installed with Agent guard on from day one.
10. "Tell it who you are": a sentence fills in the choices (profile, toolchains, apps), and the person reviews them.
11. Boxy in the installer: a side panel that explains each choice. Needs a model that runs on the live USB, so it comes last.

Finish: a "Secure and AI-ready" card on Done (encrypted, firewall, App guard, sign-in methods, local AI, telemetry off).

### Face sign-in

- Engine: Howdy (an open source PAM module for face sign-in on Linux). Caveats to check in a spike:
  - It's a Python project (only as a system package, none of our code).
  - It's safe only with an IR camera (the Windows Hello kind). A plain webcam can be fooled by a photo.
- Rules:
  - Offered only when an IR camera is found.
  - Face unlocks the login and lock screens only. sudo, the Security center's changes and disk unlock still need the password, fingerprint or key.
  - Off by default, with a clear note on what it protects.
- Fingerprint and face can't unlock the encrypted disk (no driver before boot). That's the passphrase, YubiKey or TPM.

## Installer UI (decided 2026-12-26)

A: the live ISO runs Hyprland and Noctalia, and the installer is a full-screen Noctalia panel (Luau) on Setup's page framework, so it has one look with Setup. B (a Tauri app in cage) stays the fallback if the live desktop makes the ISO too big or slow.

## I6: the live entrance, the tour and the installer pages (mockups approved 2026-12-28)

The mockups (a canvas of 21 boards) were approved by the owner on 2026-12-28. The live desktop opens on an entrance, then asks: Try BxOS or Install BxOS. Try opens the tour; the tour is the same one an installed system shows after Setup (Setup first, then the tour). Install opens the installer pages: Hardware check, Language and keyboard, Accessibility, Network (or Offline), Disk, Encryption, Account, Extras (fingerprint, face, local AI, security profile, team policy), Summary, Installing, Done or Failed. A Help and About panel replaces the fastfetch About.

Decisions (owner, 2026-12-28):
- Minimum hardware: 4 GB of memory and a 40 GB disk. UEFI is required.
- Secure Boot on: warn and allow the install.
- After a failed install: start over, keeping the answers.
- Offline install and the extra accessibility switches are in I6-1.
- Offline install copies the live system and finishes the rest of BxOS online at the first sign-in (not a full system on the ISO, which would add several GB).

Steps:
- **I6-0** mockups (done).
- **I6-1** the APIs the pages call, in one PR (built 2026-12-28; COMMAND-CONTRACT 13.89, 13.91, 13.92): `installer hardware` checks, battery, fingerprint reader and infrared camera; `installer locales`, `check` and `log`; answers version 2 (extras, accessibility, offline) and the handoff file Setup reads; the offline install (the factory's `copy` phase and the live-only file list); `bxos tour`; `bxos live status`; the live sudo rule; `accessibility text-size`, `screen-reader`, `keyboard` and `pointer-size`. The ISO gains sudo, libfprint, NetworkManager, snapper, git, Orca and squeekboard: 75 packages with their dependencies, 240 MiB installed (measured 2026-12-28 with pactree against releng and the old list; the squashfs compresses it).
- **I6-2** the live desktop and what Setup does after a live install, in one PR (built 2026-12-28; COMMAND-CONTRACT 13.92, 13.93): the live look built into the ISO (`bxos live home` into `/usr/share/bxos/live-home`, copied into `/home/live` at boot: the BxOS palette, wallpaper, logo and a short bar); the Noctalia plugin `bxos/live` with the Welcome card (Try BxOS or Install BxOS, the keyboard, accessibility, the network dot) that opens once per boot, and the Install BxOS bar button; `live welcome` and `live install` (a terminal with `installer hardware` until I6-4); `welcome handoff` (the installer's accessibility, security profile and team policy at the first sign-in; fingerprint and local AI pick Setup answers); `welcome finish-online` and the Setup panel's Finishing BxOS. The BxOS Plymouth splash on the ISO's boot (board 1 of the mockups): the theme `bxos setup boot` installs, the plymouth hook after udev in archiso's initramfs, `quiet splash` on every boot entry but the speech one. After the review: the live ISO on NetworkManager (with iwd), an offline install boots a minimal first desktop with Setup (`live home --first-login`), the handoff keeps the steps it could not do for Finishing BxOS, and Finishing BxOS survives Noctalia reloads. The ISO install test keeps a video of each run (`install.mp4`, `boot.mp4`) and a sheet of the first frames.
- **I6-3** the tour, in one PR (built 2026-12-29; COMMAND-CONTRACT 13.91): the Noctalia plugin `bxos/tour`, on the live ISO and on every installed BxOS. Seven pages (the desktop with the key style chip, the launcher, Boxy, Security center, the developer tools, updates and rollback, Control Center and look), each a drawn picture and a few lines, with Show me doing what the key does (hidden where its panel is not on the computer, so on the live USB only the launcher shows), then an end card (Install BxOS on the live system, Done or Replay once installed). New API: `tour open [--step] [--unless-done] [--demo] [--cycle]`. Ways in: Try BxOS on the Welcome card, While you wait on the installer's Installing page, once after Setup, and the launcher entry BxOS Tour. Job 12's `tour` leg boots the ISO with fw_cfg `opt/bxos/demo=tour` for a picture of every page and a video. The same PR fixes the installer pages' width (a third of the card stayed empty) and the Failed page's step list running over its footer.
- **I6-4** the installer pages, in one PR (built 2026-12-29; COMMAND-CONTRACT 13.89, 13.92; mockups approved 2026-12-28): the panel `installer` of the plugin `bxos/live`, opened by `live install` and the Install BxOS button (during an install it shows how far it is). Hardware, Language (the time zone and keyboard guessed from the language, no network lookup), Accessibility, Network (Offline offers wired, a phone or Install without internet), Disk (erase, alongside with a slider between the other system and BxOS, and manual partitions), Encryption (passphrase, TPM, a recovery key always), Account, Extras, Summary (Battery when it should plug in first), Installing, Done (the recovery key as text and a QR code) and Failed (Try again, Save the log to the live home folder, Report the problem and Get help as QR codes, as the live system has no browser). The answers are checked as they change (`installer check`); Install hands the secrets to `installer auto --source --remove-secrets --no-poweroff`, which stages them root-only. New API: `installer recovery-key [--qr]`, `installer locales --language`, `log --save` owned by the live user, `auto --source` with `policy.json`, and `live install --page --demo --cycle`. The ISO gains `qrencode`. Job 12's `pages` leg boots the ISO with fw_cfg `opt/bxos/demo=pages` (nothing installed) for a picture of every page and a video.
- **I6-5** the Help and About panel, in one PR (built 2026-12-29; COMMAND-CONTRACT 13.94; mockup boards 14 and 15): the Noctalia plugin `bxos/help` (on the live ISO and every installed BxOS) with the panel (About: version, update channel, the computer; Ask Boxy; Help tiles; Support BxOS) and the start button menu its right click opens; `about open [--menu]`, `about report [--open]` (a report with personal details replaced, and a new GitHub issue) and the `computer` block in `about --json`. The launcher's About entry opens the panel. CI pictures come from the tour leg.
- I7 adds an `offline` scenario to the ISO install test, so an offline install is booted in CI. Built with the package mirror (2027-01, [Package mirror](mirror.md)): the ISO carries its week of the mirror at `/opt/bxos/offline`, an offline answer on that ISO installs the whole of BxOS from it, and the `offline` scenario runs with no network card.

## Later

- Face sign-in in BoxLang: replace Howdy (Python) with our own. A small Rust PAM module, built with MatchBox's Rust crates, asks a `bxos` face service; recognition with an ONNX face model (the `ort` crate) and IR camera frames. Spike first: accuracy, speed, and IR anti-spoofing.
