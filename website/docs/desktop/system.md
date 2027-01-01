---
title: Displays, power and time
order: 7
summary: Monitors, laptop power, the time zone when you travel, DNS, kernels and stay awake.
---

# Displays, power and time

Set up your monitors, laptop power, time zone and network basics, and fix a stuck desktop piece, each with one command.

## Try it

```bash
bxos display list              # your screens and their names
bxos power status              # laptop charge, profile, lid actions
bxos time status               # the zone and clock
```

What each command family changes on your machine.

```mermaid
flowchart LR
  A["bxos display"] --> B["monitors.lua on Hyprland"]
  D["bxos power"] --> E["profiles, lid, charge limit"]
  F["bxos time"] --> G["zone, NTP, auto zone"]
```

## Displays

```bash
bxos display list
bxos display scale DP-2 1.5          # auto or 0.5 to 4
bxos display rotate DP-2 90
bxos display mode DP-2 2560x1440@144
bxos display position DP-2 2880x0
bxos display mirror on               # the laptop panel on every external monitor
bxos display laptop off              # refused when no other monitor would be on
bxos display brightness up           # down, or set 40
bxos display apply                   # push what is saved again
```

The starter `hyprland.lua` that `bxos setup hyprland` writes gives each connected screen a first scale from its resolution, so a high-density laptop panel does not start too big: it aims at the room of a 1200 pixel high screen (2880x1800 gets 1.5, 3840x2160 gets 2, 1920x1080 stays at 1) and only uses a scale that divides the resolution evenly; otherwise it leaves Hyprland's own `auto`. The file is yours after that. On a machine that already has a `hyprland.lua`, set it yourself: `bxos display scale eDP-1 1.5 --yes` (`bxos display list` shows the names).

On Hyprland the settings are one generated file, `~/.config/bxos/theme/monitors.lua`, loaded after your own `hyprland.lua`, and Hyprland reloads.

## Laptop power

CachyOS does not ship laptop power tools, so BxOS adds them.

```bash
bxos power status                    # charge, state, time left, watts, health, cycles, profile, lid actions
bxos power setup --yes               # power-profiles-daemon and upower; nothing happens on a desktop
bxos power profile saver             # performance, balanced, saver
bxos power lid lock --yes            # suspend, hibernate, lock or ignore when the lid closes (battery and AC)
bxos power lid battery hibernate --yes   # only on battery
bxos power lid ac lock --yes             # only on AC power
bxos power hibernate --yes           # save to disk and power off (exit 4 until swap and resume are ready)
bxos power charge-limit 80 --yes     # stop charging at 80 percent (laptops whose battery supports it)
bxos power charge-limit off --yes    # back to a full charge
bxos power doctor                    # daemons, the lid, zram, swap, resume and the kernel for hibernation, the charge limit
```

The lid setting is a logind drop-in and applies from the next login. Hibernation is not configured for you: `power hibernate` and `doctor` tell you what is missing (disk swap at least the size of RAM, zram does not count; `resume=` on the kernel command line, with `resume_offset=` for a swap file; a kernel without secure boot lockdown). The charge limit uses the kernel attribute `charge_control_end_threshold`, kept across reboots and suspends by a small systemd unit; many laptops (ThinkPad, ASUS, Framework and others) have it, some do not, and then the command exits 4. The charge limit and hibernation are not verified on real hardware yet.

The bar's battery widget (and `Super+Ctrl+P`) opens the Power panel with these settings (see Quick settings and Power in the appearance guide).

## Time zone and travel

```bash
bxos time status
bxos time zone Europe/Madrid --yes   # set it (bxos time zone --list shows them all)
bxos time sync --yes                 # after you land: set the zone from your IP address
bxos time auto on --yes              # or follow your location by itself
bxos time ntp on --yes
```

`time auto on` installs GeoClue and `automatic-timezoned`, writes the service and the GeoClue settings it needs, and enables it. **GeoClue looks your location up online (the Wi-Fi networks around you or your IP address)**, so the plan says so before you agree. `time auto off` removes everything it wrote. If the zone does not follow you, read `journalctl -u automatic-timezoned`.

## DNS, kernels and stay awake

```bash
bxos dns                              # the servers in use
bxos dns cloudflare --yes             # google, quad9, custom 9.9.9.10, dhcp
bxos dns bench                        # time each provider and see the fastest
bxos kernel list
bxos kernel install linux-cachyos-lts --yes
bxos toggle stay-awake                # keep the screen from idling (Noctalia)
```

`dns` changes the active NetworkManager connections. `dns bench` asks Cloudflare, Quad9, Google, your router and your own servers (when you use some) the same five names twice with `dig` and shows the median of the second round, the one in use marked; it needs `dig` (`bind` on Arch, `bind9-dnsutils` on Debian and Ubuntu, `bind-utils` on openSUSE). `kernel` installs or removes kernel packages with their headers; it never edits the bootloader, never removes the running or the last kernel, and you pick the kernel in the boot menu. Stay awake needs Noctalia (Hyprland); on Plasma use System Settings.

## When something is stuck

```bash
bxos system restart shell        # Noctalia
bxos system restart audio        # PipeWire and WirePlumber
bxos system restart wifi         # unblock the radio, Wi-Fi on, rescan
bxos system restart bluetooth    # unblock the radio, adapter on
```

Each shows a plan first; add `--yes` (the menu's Update > Restart does).

## Advanced

### Password, firmware and speed

```bash
bxos system password             # passwd, on this terminal
bxos system firmware             # firmware updates your vendors offer (fwupd, from LVFS)
bxos system firmware update --yes
bxos system speedtest network    # speedtest-cli: ping, download, upload
bxos system speedtest disk       # write and read 1 GiB in ~/.cache
bxos system speedtest dns        # the same as dns bench
bxos system speedtest last       # the last result of each
```

Only the last result of each test is kept (`~/.local/state/bxos/speedtest-last.json`), so the panels can show it when they open. On the bar, the Network panel (the Wi-Fi button, `Super+Ctrl+N`) has them: Share Wi-Fi on the Wi-Fi tab (a QR code a phone scans), the speed test on the Speed tab, and under its DNS button the DNS list to pick from with a Test that times each one. They moved there from the System panel, which now has Updates, Backups, Tasks, BoxLang and Plugins. The disk test runs from the menu or `bxos system speedtest disk`; the Quick panel has Share Wi-Fi and Control Center buttons at the top. The Control Center has the same on its Network page.

Firmware updates cover BIOS/UEFI, SSDs, docks and some keyboards and mice, from vendors that publish to LVFS (Dell, Lenovo, HP, Framework, Logitech and others). Many consumer laptops are not covered.

### Hardware switches

```bash
bxos input touchpad off          # and on, toggle, status (Hyprland); also touchscreen
bxos gpu mode                    # a laptop with two GPUs: the current mode
bxos gpu mode integrated --yes   # the dedicated GPU off (battery); hybrid turns it back on
bxos wifi qr                     # a QR code a phone scans to join your network
bxos share file report.pdf       # LocalSend: a file, a folder or the clipboard to a device nearby
bxos default editor neovim --yes # the app for text files, and EDITOR / VISUAL
```

`gpu mode` uses supergfxctl (supergfxd); log out or reboot after a switch. `share` needs LocalSend's command line, `localsend-cli` (LocalSend 1.18 and later); `bxos share receive` opens the LocalSend app.

Next: [Appearance](../customize/appearance.md), [Updates](../maintain/updates.md).
