---
title: Live ISO plan
order: 9
summary: The plan for installing BxOS on a bare computer from a USB stick, built on the Try image factory.
---

# Live ISO installer plan

Status: planned, decisions recorded (2026-12-26). No code yet.

## Goal

Install BxOS as the whole OS on a bare computer from a USB stick. It reuses the Try image factory, so Try images and real installs are built by one recipe.

## Shape

```
USB stick (archiso, x86_64 and aarch64)
  -> boots behind the BxOS splash into a full-screen graphical installer
  -> installer pages: Welcome, Language, Network, Disk (erase, alongside, manual), Encryption, Account, Summary, Installing, Done
  -> bxos install disk --apply: partitions, formats, then runs the factory phases on the real disk
  -> reboot into BxOS (Setup opens at first login, as in Try)
```

The disk layout is the same as the Try image:
- the ESP mounted at `/boot`;
- btrfs subvolumes `@ @home @log @pkg @snapshots`;
- Limine with limine-snapper-sync.

With encryption on, only the root partition is encrypted (LUKS2, `sd-encrypt`). The kernel and initramfs sit on the ESP, which Limine can read, so the Limine setup doesn't change.

## API first

`bxos install disk` (a new command family; contract in COMMAND-CONTRACT.md before code):

| Command | Does | Exit |
| --- | --- | --- |
| `bxos install disk list [--json]` | Disks that can be wiped: model, size, transport. The live USB and mounted disks are marked and refused. | 0 |
| `bxos install disk plan --disk D [--encrypt] [--json]` | The partitions and steps it would run. Changes nothing. | 0, 2 bad input |
| `bxos install disk apply --disk D --answers F [--encrypt] --yes` | Wipes D and installs. `--answers` is the first-boot answers file (the same JSON CI uses for screenshots). Without `--yes` it refuses. | 0, 1 failed, 2 bad input, 4 refused |

The factory refactor behind it:
- `try/factory/build-image.sh` gets a target: `TARGET=image` (today's loop devices on a sparse file) or `TARGET=/dev/X` (a real disk).
- The phases (base, install, skel, finish) stay the same. The edition decides the extras:
  - `try`: guest tools and `bxos-try`.
  - `iso`: microcode, `linux-firmware`, GPU drivers by detection; no guest tools.

## Tasks

| # | Task |
| --- | --- |
| I0 | Spike: an archiso profile built in CI (Arch container), booted under QEMU UEFI. Measure its size, and check whether Limine and LUKS2 with `sd-encrypt` boot together. |
| I1 | Contract: `bxos install disk` commands, JSON and exits, plus the answers file. |
| I2 | Factory refactor: target image or disk, editions try and iso. The Try image build must stay identical (job 9 proves it). |
| I3 | `bxos install disk list/plan/apply` in BoxLang, with tests against a fake disk tool (no real wiping in tests). |
| I4 | Encryption: LUKS2 root, crypttab and `sd-encrypt`, and the passphrase asked once at boot. This also covers the S5 follow-up ("encrypt on reboot") for new installs. |
| I5 | Hardware: microcode (Intel or AMD), firmware, NVIDIA or Mesa by detection; aarch64 base (Arch Linux ARM, UEFI machines). |
| I5b | Disk modes: erase, alongside (shrink plus an existing ESP plus a Limine entry for the other OS), manual (the visual editor backed by `sfdisk` and the resize tools). Tests on loop-device disks with Windows-like and Linux-like layouts. |
| I5c | Boot look: hidden Limine menu (hold Shift), silent kernel, Plymouth from the first frame, Esc for the console; on the ISO, installs and Try images. |
| I6 | The graphical installer (UI technology open, see above): mockups first, for review; then the pages. |
| I6b | Stand-out features 1 to 11 and the Done card, each behind its existing bxos command; spike Howdy (face, IR camera) and TPM2/FIDO2 unlock with Limine. |
| I7 | CI: build the ISO, then install it under QEMU UEFI onto a blank virtual disk with an answers file. Reboot, reach the desktop and take screenshots (the job 9 tooling). |
| I8 | Release: the ISO on S3 `bxos/iso/` with latest.json, the same snapshot and vX.Y.Z flow. Docs: install guide and the full-os-mode page. |

## Decisions (owner, 2026-12-26)

1. Engine: our own `bxos install disk`. For reference, Omarchy's ISO runs its "Configurator", a front end to `archinstall` (Python), which lays down base Arch; then the Omarchy installer adds its packages from a mirror bundled on the ISO, in a chroot.
2. Online first: a small ISO that downloads packages. Offline later.
3. Encryption on by default (LUKS2 root, off one click away).
4. Disks, three ways on one page, the easy one first:
   - **Erase the disk** (default): the whole disk, our layout.
   - **Install alongside** (dual boot): uses free space, or shrinks the largest partition (NTFS with `ntfsresize`, ext4 with `resize2fs`, btrfs with `btrfs filesystem resize`). Reuses an existing ESP, and Limine gets a "Windows" or "Other OS" entry.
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

## Later

- Face sign-in in BoxLang: replace Howdy (Python) with our own. A small Rust PAM module, built with MatchBox's Rust crates, asks a `bxos` face service; recognition with an ONNX face model (the `ort` crate) and IR camera frames. Spike first: accuracy, speed, and IR anti-spoofing.
