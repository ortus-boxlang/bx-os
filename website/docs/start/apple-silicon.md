---
title: Install on an Apple Silicon Mac
order: 6
summary: Install Asahi Alarm next to macOS, then BxOS on top with the one-line installer.
---

# Install on an Apple Silicon Mac

BxOS runs natively on M1 and M2 Macs. It goes on top of [Asahi Alarm](https://asahi-alarm.org/), the Arch Linux ARM distribution for Apple Silicon, which brings the kernel, the GPU driver and the boot chain. macOS stays on the Mac and you choose at startup.

The BxOS USB installer cannot start on these Macs: they only boot Linux through Asahi's chain.

## What works

| Chip | Asahi support | BxOS |
|---|---|---|
| M1, M1 Pro, Max, Ultra | Full | Supported |
| M2, M2 Pro, Max, Ultra | Full | Supported |
| M3 family | Partial: the GPU and some devices are in progress | Installs, expect gaps |
| M4 and newer | Not yet | Not supported |

`bxos doctor` shows your chip and its support level in the **Apple Silicon** row.

On every chip, Asahi has no TPM, no Touch ID, and external displays over USB-C are still in progress. Disk encryption is a passphrase only.

## Steps

1. **Back up macOS.** Asahi's installer shrinks the macOS partition.
2. **Install Asahi Alarm.** In the macOS Terminal:

   ```bash
   curl https://asahi-alarm.org/installer-bootstrap.sh | sh
   ```

   Choose **minimal** (or its BTRFS variant, which BxOS uses for snapshots). Follow the installer and the manual steps the Asahi Alarm site gives for a minimal install: a user with `sudo` and a network connection.
3. **Start the Mac into Asahi Alarm** and sign in as your user.
4. **Install BxOS** with the same command as any other machine:

   ```bash
   curl -fsSL {{ installUrl }} | bash
   ```

   The check shows `platform: apple-silicon (Asahi Alarm)`. Then the [setup wizard](wizard.md) runs as usual.

## What is different

| | On an Apple Silicon Mac |
|---|---|
| Boot | GRUB, from Asahi Alarm. BxOS keeps it: the boot splash and snapshot boot entries use GRUB. |
| Kernel | `linux-asahi`. BxOS never removes it, `m1n1`, `uboot-asahi` or the `asahi-*` packages. |
| Apps | A few catalog apps are built for x86_64 only (Steam, Slack, Spotify and others). The catalog skips them. |
| Gaming | The CachyOS gaming bundle is x86_64 only, so Setup leaves it out. |
| GPU | `bxos gpu doctor` names the Apple GPU from the device tree. Its driver comes with the Asahi kernel and Mesa. |

## If the installer refuses

`This Apple Silicon Mac does not run Asahi Alarm` means the system is another distribution, or plain Arch Linux ARM without the `[asahi-alarm]` repository. Install Asahi Alarm as above, then run the BxOS command again.

## Not tested yet

These parts are written and tested with fake hardware, not yet on a real Mac: the boot splash and snapshot entries in GRUB, and the BxOS desktop on the Asahi GPU driver. Report what you see with `bxos about report`.
