---
title: VPN
order: 9
summary: One VPN panel for Tailscale, NordVPN, NordLayer, Mullvad and saved WireGuard or OpenVPN profiles, with settings, locations and Taildrop.
---

# VPN

The VPN page of the [Security center](security.md) (the shield on the bar, then VPN) is one list of every VPN you can use: your saved WireGuard and OpenVPN profiles (NetworkManager) and the VPN apps you installed. The shield shows a lock while one is connected. Open it straight with `noctalia msg panel-toggle bxos/security:panel vpn`.

<video src="../../assets/clips/vpn-panel.webm" poster="../../assets/screenshots/vpn-tailscale.webp" autoplay loop muted playsinline width="100%"></video>

![The VPN list](../../assets/screenshots/vpn-list.webp)

Each row has a switch to connect, a pin to pick a place, and a sliders button that opens the page of that app. Choosing one disconnects the other first, unless you turn on "Allow more than one at the same time" at the bottom (two VPNs can clash on routes and DNS).

## NordVPN, Mullvad, NordLayer

The app page shows the state, the **Location** (a searchable list of countries, cities or gateways) and the app's own **Settings**: kill switch, auto-connect, firewall, LAN discovery for NordVPN, lockdown mode and auto-connect for Mullvad. A switch is shown only when the installed version of the app reports it, because the vendors change their commands between versions (NordVPN 6 removed some).

![NordVPN: location and settings](../../assets/screenshots/vpn-nordvpn.webp)

![Searching the places](../../assets/screenshots/vpn-places.webp)

![Connected to Germany](../../assets/screenshots/vpn-nordvpn-connected.webp)

## Tailscale

The Tailscale page lists the machines of your tailnet: this one first, then the ones that are online, then the rest, with address and system. Each row has:

- **Copy** the address (the IPv4 one).
- **Send** files with Taildrop: the system file chooser opens, you pick the files.
- **Exit node** (only on machines that offer it): use it, or click again to stop. The row in use is highlighted and the header says "exit node NAME".

![Tailscale machines](../../assets/screenshots/vpn-tailscale.webp)

![An exit node in use](../../assets/screenshots/vpn-tailscale-exit.webp)

Tailscale needs `sudo tailscale set --operator=$USER` once, so your user can change it.

## From the terminal

```
bxos vpn settings nordvpn
bxos vpn setting nordvpn killswitch on
bxos vpn tailscale machines
bxos vpn tailscale exit-node home-server
bxos vpn tailscale exit-node none
bxos vpn tailscale send report.pdf --to=laptop
```

`send` without a file opens the file chooser. All of them take `--json`, and the ones that change something take `--dry-run`. See [the command reference](../reference/commands.md).

## Notes

- The Mullvad and NordVPN switch commands come from each vendor's documentation and are marked partly verified in `src/resources/catalog/vpn-providers.json`; the panel lists a switch only when the app answers it.
- NordLayer has no switches here: its settings command is not documented well enough yet.
- Add or change a provider in `~/.config/bxos/vpn-providers.json`.
