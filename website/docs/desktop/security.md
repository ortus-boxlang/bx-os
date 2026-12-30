---
title: Security center
order: 9
summary: One panel for the firewall, profiles, App guard, exposure, encryption, scans, VPN, sign-in, secrets, privacy, team policy and compliance.
---

# Security center

The shield on the bar opens the Security center (so does `Super+Alt+S`). A sidebar lists its pages in three groups; the **Overview** shows a score out of 100, the checks that failed with a **Fix** button, and a tile per area that opens its page.

![The Overview page: the score out of 100, the failed checks with a Fix button, and the area tiles](../../assets/screenshots/security-overview.webp)

A walk through every page, at twice the real speed:

<video src="../../assets/clips/security-tour.webm" poster="../../assets/screenshots/security-overview.webp" autoplay loop muted playsinline width="100%"></video>

| Page | What it shows and does |
|---|---|
| Overview | The score, the profile in use, the failed checks and the area tiles (`bxos security overview`) |
| Boxy | Only when Boxy is set up: ask about your security; Boxy asks before it changes anything |
| Profiles | Home, Office, Travel and Lockdown; which Wi-Fi network uses which profile |
| Firewall | On or off, the default zone, what can reach you, allow a port for 1 hour, 1 day or always |
| App guard | OpenSnitch: on or off, the mode (ask, learn, block) and the rules |
| Agent guard | The hosts each coding agent may reach |
| Live traffic | The apps that talk to the network now, read every 10 seconds |
| Exposure | What listens on a port and who can reach it: share for an hour, make private, stop (this was the Developer panel's Ports tab) |
| Disk encryption | Whether the disk is encrypted, and the plan to encrypt it (running it is not available yet) |
| Malware and integrity | Scan Downloads, Projects or the system; the findings; the quarantine |
| VPN | The VPN list that used to be its own panel: profiles and apps, places, Tailscale machines ([VPN](vpn.md)) |
| Sign-in | Fingerprint (moved here from the System panel), face, security key, SSH server, passwordless sudo |
| Secrets | Vault keys, SSH keys, commit signing, keys in `.env` files and shell history: names only, never values |
| Privacy | DNS (Change DNS opens the Network panel, where the DNS list and its test now live), the Wi-Fi MAC address, what the AI agents send, apps using the camera, microphone or screen |
| Vulnerabilities | Installed packages with known issues, and Update now |
| Team policy | Apply a policy from a file or URL, turn on the recommended settings, export, forget |
| Timeline and rules | What happened, and which events become a notification |
| Compliance | The baseline, the company security agents found, and Export report |

## Every page at a glance

| | | |
| --- | --- | --- |
| ![Profiles: Home, Office, Travel and Lockdown, and which Wi-Fi uses which](../../assets/screenshots/security-profiles.webp)<br>**Profiles** | ![Firewall: on or off, and Turn on](../../assets/screenshots/security-firewall.webp)<br>**Firewall** | ![App guard: the mode (ask, learn, block) and the rules](../../assets/screenshots/security-guard.webp)<br>**App guard** |
| ![Agent guard: the hosts each coding agent may reach](../../assets/screenshots/security-agents.webp)<br>**Agent guard** | ![Live traffic: the apps that talk to the network now](../../assets/screenshots/security-traffic.webp)<br>**Live traffic** | ![Exposure: what listens on a port and who can reach it](../../assets/screenshots/security-exposure.webp)<br>**Exposure** |
| ![Disk encryption: the device chain and Show the plan](../../assets/screenshots/security-disk.webp)<br>**Disk encryption** | ![Malware and integrity: scan Downloads, Projects or the system](../../assets/screenshots/security-malware.webp)<br>**Malware and integrity** | ![Sign-in: fingerprint, security key, SSH server, passwordless sudo](../../assets/screenshots/security-signin.webp)<br>**Sign-in** |
| ![Secrets: vault keys, SSH keys, commit signing, keys found in files](../../assets/screenshots/security-secrets.webp)<br>**Secrets** | ![Privacy: DNS, the Wi-Fi MAC address, AI agents, camera and microphone](../../assets/screenshots/security-privacy.webp)<br>**Privacy** | ![Vulnerabilities: packages with known issues, and Update now](../../assets/screenshots/security-vulns.webp)<br>**Vulnerabilities** |
| ![Timeline and rules: which events become a notification](../../assets/screenshots/security-timeline.webp)<br>**Timeline and rules** | ![Compliance: the baseline checks and Export report](../../assets/screenshots/security-compliance.webp)<br>**Compliance** |  |

## Face sign-in

With an infrared (IR) camera, you can sign in at the login screen with your face. It is off by default and only for the login screen: never sudo, password prompts, the Security center's changes or the disk password, and your password always works. A plain webcam is refused, because a photo can fool it. The first set up downloads the face models (39 MB). The camera work is done by the bxos-face package. Turning face sign-in on installs it when it is missing, and the plan shows that step.

On the Sign-in page, the Face section comes after Fingerprint:

- Without an IR camera it is one muted row: "No infrared camera found".
- With one, it shows the camera and **Set up** when you have no face yet. Set up takes 5 poses while you look at the camera. It waits until bxos-face is installed.
- Each enrolled face shows its poses, **Test** and **Remove**. Test opens a terminal, because sudo asks for your password there.
- The switch **Use your face at the login screen** turns it on or off. It shows its plan first.
- Reading the enrolled faces needs your password. When it was not given, a note says so.

```bash
bxos security face status          # the camera, the models, the enrolled faces, login on or off
bxos security face enroll --yes    # downloads the models if needed, then takes 5 poses
bxos security face verify          # one test, nothing changes
bxos security face on --yes        # the login screen takes a face; installs bxos-face when missing (--dry-run shows the PAM line)
```

## The right click menu

A right click on the shield opens a short menu: the score and the profile in use at the top, then **Home**, **Office** and **Travel**, **Lockdown now**, **Connect** or **Disconnect** the profile's VPN (only when the profile names one), **Review waiting apps** (App guard), **Make all ports private** (Exposure), **Scan Downloads now**, **Ask Boxy about security** (only when Boxy is set up) and **Open Security center**. A profile switch or Lockdown opens the Profiles page with its plan, so you still confirm it there.

## Changes

Every change shows its plan first (the same lines `bxos security ...` prints without `--yes`); **Confirm** runs it. When a step needs sudo and sudo wants your password, the card asks for it and hands it to `bxos admin run` through a private file.

Open it on a page from a key or a script:

```bash
noctalia msg panel-toggle bxos/security:panel firewall
noctalia msg panel-toggle bxos/security:panel-window overview   # the detached window
```

## The apps it uses

The tools come from the app catalog's **Security** profile. `bxos init` installs its default apps, and a page's **Turn on** or **Install** button installs what that page needs through the catalog:

| App | In the profile | Used by |
|---|---|---|
| firewalld | default | Firewall, Profiles, Exposure |
| OpenSnitch | default | App guard, Agent guard |
| arch-audit | default | Vulnerabilities (Arch and CachyOS only) |
| ClamAV | optional | Malware: Downloads |
| gitleaks, OSV-Scanner | optional | Malware: Projects, Secrets |
| Lynis, rkhunter | optional | Malware: System |

```bash
bxos install --profile=security --optional
```

The page names are `overview`, `boxy`, `profiles`, `firewall`, `guard`, `agents`, `traffic`, `exposure`, `disk`, `malware`, `vpn`, `signin`, `secrets`, `privacy`, `vulns`, `policy`, `timeline` and `compliance`. The command line is [`bxos security`](../reference/commands.md#bxos-security).

## From the command line

Every page has a `bxos security` command behind it. Reads take `--json`; changes print their plan until you add `--yes`.

```bash
bxos security overview                       # the score and the failed checks
bxos security firewall status                # on or off, the zones, what each allows
bxos security firewall allow 8080 --for=1h --yes
bxos security exposure                       # what listens on a port and who can reach it
bxos security traffic --json                 # the apps that talk to the network now
bxos security profile use travel --yes
bxos security scan downloads                 # ClamAV on ~/Downloads
bxos security disk encrypt --dry-run         # the plan only: running it is refused for now
```

## Known limits

- The live map of the mockups is a list grouped by app.
- Encrypting the disk shows the plan only; the CLI does not run it yet.
- Only one page's data is read at a time, so a page can take a moment the first time you open it.
