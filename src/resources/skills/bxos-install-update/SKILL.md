---
name: bxos-install-update
description: "Use this skill when installing BxOS, running it without human input, choosing the stable or snapshot update channel, updating BxOS or the system, turning update notifications on or off, or moving settings to another machine."
---

# BxOS: install, update, move

## Install

```bash
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash
```

It checks the machine (CachyOS or Arch, normal user, sudo), downloads the binary and the install bundle for the channel, verifies the signature of the release information and the SHA-256 of both files, runs the stages (packages, toolchains, binary, core apps) and then the wizard.

No human input: `... | bash -s -- --yes [--answers answers.json] [--channel stable|snapshot] [--no-wizard]`. `--yes` needs passwordless sudo. Without `--answers` the wizard's default answers are applied (`bxos init --defaults --yes`).

## Update

- `bxos update check [--notify]`: exit 10 means an update is available. `bxos update apply --yes` replaces the binary after verifying it.
- Channels: `bxos update channel stable|snapshot`. stable is tagged releases; snapshot is a build of every push to development (bleeding edge).
- `bxos update notifications on|off|status`: a daily user timer that shows a desktop notification.
- `bxos system updates [--json]`: what is waiting (repo and AUR counts, the package list, restart needed, last upgrade). Read only.
- `bxos system update [--repo|--aur|--all] --yes`: snapshot first (snapper or timeshift), then `pacman -Syu` (`--repo`), the AUR helper `-Sua` (`--aur`) or both (default).

## Move to another machine

- `bxos settings export FILE.tar.gz` and `bxos settings import FILE.tar.gz --yes` (secrets are not included: `bxos secrets export`).
- `bxos init --export=FILE` and `bxos init --from=FILE` move only the wizard answers.
