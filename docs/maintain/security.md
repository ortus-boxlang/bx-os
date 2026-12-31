---
title: Security
order: 2
summary: What the installer and updater verify, and where secrets live.
---

# Security

Use this page to know what BxOS checks before it changes your machine, and how to turn on a fingerprint or security key.

## Try it

```bash
bxos security status
bxos security fingerprint on --dry-run   # prints the exact PAM line first
```

## What is verified

```mermaid
flowchart LR
  A["CI signs version info and install.sh (Ed25519)"] --> B["Public key in the program and installer"]
  B --> C["Installer or bxos update"]
  C --> D{"Signature and SHA-256 match?"}
  D -->|"yes"| E["Install or replace"]
  D -->|"no"| F["Stop, nothing changed"]
```

The diagram shows what happens at install and update time: nothing is applied unless the signature and checksums match.

- **Stable releases are signed.** CI signs each channel's `version-latest.properties` and `install.sh` with an Ed25519 key. The public key is built into the program and into the published installer. The installer and `bxos update` verify the signature and the SHA-256 of every file they download; any mismatch stops before anything changes.
- **Snapshot is checked, not signed, until the signing key reaches CI.** The snapshot channel is published with SHA-256 checksums only, and the installer says "unsigned development copy". A stable release is never published without a signature: CI fails the publish when the key is missing.
- **The first `curl | bash`** trusts the script it downloads (TLS and the bucket). For a stricter first install, download `install.sh` and `install.sh.sig` and check the signature yourself with `src/resources/keys/release.pub`.
- **Nothing runs without a plan.** Commands that change the system print a plan and need `--yes`.
- **Your files are yours.** BxOS keeps a config you changed and only rewrites files it wrote; every write is atomic, backed up and journaled.
- **Secrets** live in the desktop keyring (or a private file fallback), are typed hidden, and never appear in answers files, logs or shell history.
- **Skills** from the hub are audited; one that failed its audit is refused.

## Fingerprint

If your laptop has a fingerprint reader, `bxos security fingerprint` sets it up and manages it. The setup wizard asks about it only when a reader is found.

```bash
bxos security fingerprint status          # the reader, your fingers, and where a finger is accepted
bxos security fingerprint enroll --yes    # press and lift the same finger each time the sensor lights up
bxos security fingerprint enroll --finger=left-thumb --yes
bxos security fingerprint list
bxos security fingerprint delete --finger=left-thumb --yes     # or --all
bxos security fingerprint verify          # touch the sensor to test
bxos security fingerprint on --dry-run    # prints the exact lines first
bxos security fingerprint on --yes        # sudo, graphical password prompts and the lock screen
bxos security fingerprint on sudo --yes   # or just one of: sudo, polkit, lock
bxos security fingerprint off --yes
```

- **Where it works:** `sudo`, graphical password prompts (polkit: app installs, mounting disks) and the lock screen. **Never the login screen**: login always asks for the password, so your keyring unlocks and nothing about the login changes.
- **Your password always works.** The PAM lines are `auth sufficient`: if the reader is missing or does not recognise you, the password prompt follows.
- **sudo** is `/etc/pam.d/sudo`. A fingerprint line another tool added (CachyOS's `chwd`) is recognised and left alone; `off` only removes lines BxOS added. The first time, the original is kept as `/etc/pam.d/sudo.bxos-backup`.
- **Graphical prompts** use `/etc/pam.d/polkit-1`. Your system's own file only includes `system-auth` (which login uses too), so BxOS copies it to `/etc/pam.d/polkit-1` with one line added; `off` puts the system's file back.
- **The lock screen** asks the fingerprint service itself (not PAM). Noctalia offers it by default; `on` and `off` set `[lockscreen] fingerprint` in Noctalia's own settings layer.
- **In the bar:** the [Security center](../desktop/security.md)'s **Sign-in** page (it was the System panel's Fingerprint tab). With a reader it shows the reader with Enroll a finger, your fingers with Delete, and a switch for sudo, graphical prompts and the lock screen (a place a system tool set up, such as sudo on CachyOS, is shown locked). The Control Center's Fingerprint page and the menu entry also appear only with a reader; `bxos tui fingerprint` opens the page anyway.
- **Enrolling** needs your finger, so the wizard turns the fingerprint on and the summary tells you to run `bxos security fingerprint enroll --yes`.
- **A Goodix press sensor** like the one in many laptops needs several presses of the same finger, not a swipe.

## Security key, SSH server and passwordless sudo

```bash
bxos security status
bxos security fido2 register --yes       # touch the key; `fido2 on` refuses until one is registered
bxos security fido2 on --yes
bxos security ssh-server on --yes
bxos security passwordless-sudo on --yes
```

- **The security key** changes only `/etc/pam.d/sudo`, with an `auth sufficient` line and the same backup.
- **sudoers** is checked with `visudo -cf` before the file is installed, so a mistake cannot lock sudo out.

> **Warning:** Passwordless sudo means any program running as you gets root without a password. Use it only on a machine where you accept that.

> **Note:** Keep a root terminal open the first time you try PAM changes. The fingerprint commands are tested against the real `fprintd-list` output of a Goodix reader, but not on a live reader.

## Advanced

### A GitHub source is not a release

`install.sh --source github:OWNER/REPO@REF` (for testing a branch) skips the signed release: there is no signature and no checksum from the BxOS downloads, so it warns and needs `--yes` or the typed word `unsigned`. Use it only for sources you trust. `GITHUB_TOKEN` or `GH_TOKEN` (private repositories) goes to GitHub as a header from a curl config on standard input, never on a command line, in the log or on screen.

### Where MatchBox comes from

The stable and snapshot builds are downloaded by `mvm` (an external installer script that the installer shows with its URL and SHA-256 before it runs). `--matchbox-branch REF` clones that branch of the repository you name and runs `cargo build` on it, which executes the repository's build scripts as your user: name only repositories you trust. The branch build is verified to run and recorded in `~/.local/share/bxos/matchbox/build.info` (repo, branch, commit).

Next: [Updates and channels](updates.md) · [MCP and privacy](../ai/mcp-and-privacy.md) · [Backups](../data/backups.md)
