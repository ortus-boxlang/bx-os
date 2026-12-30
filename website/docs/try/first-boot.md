---
title: First boot
order: 2
summary: Language, keyboard, time zone and the account, run once on the first boot of a full OS machine.
---

# First boot

Status: **built** (`bxos first-boot`), and the images the [factory](factory.md) builds run it.

A machine in [full OS mode](full-os-mode.md) starts with no account. On its first boot the BxOS installer TUI asks for the language, keyboard, time zone and the account, then the login screen opens. This follows Omarchy's flow: a few short pages on the console, then the desktop.

## Rules

- It runs only in full OS mode, and only while no regular account exists (no user with a uid of 1000 or more). The one exception is the account a stopped first boot made (see below).
- It always asks for a real account. There is no shared default account and no quick start.
- It runs once. When it finishes it writes `/var/lib/bxos/first-boot.json` and never starts again.
- It follows Omarchy's order: Language, Keyboard, Time zone, then the account. In the `try` edition the first three start at what the host said (from `/run/bxos-try/host.json`), so most people press Enter through them.
- Try has no network page: the VM gets its network from the host (QEMU user networking).
- An `iso` machine with a Wi-Fi device and no working connection gets a **Wi-Fi** page first: the networks in range (open, WPA2 and WPA3 personal), or Skip. The password goes into a root-only NetworkManager keyfile, never on a command line. Joining is optional: a wrong password never stops the account, and the panel joins later.
- The image already has everything installed and set up with the wizard's defaults (see [full OS mode](full-os-mode.md)). First boot does not run the wizard again and downloads nothing.
- Personal setup (git identity, SSH keys, AI keys, apps beyond the defaults) is not part of it. `bxos welcome` offers it on the desktop, and `bxos init` changes any choice.

## The flow

```mermaid
flowchart TD
  A[Boot] --> B{Full OS mode and no account?}
  B -- no --> L[Login screen]
  B -- yes --> C[bxos first-boot on tty1]
  C --> P1[Language]
  P1 --> P2[Keyboard]
  P2 --> P3[Time zone]
  P3 --> P4["Account: full name, username, password, git, SSH key"]
  P4 --> R[Review, Enter]
  R --> I[Create the account from the image's template home]
  I --> K[Login screen, then the BxOS desktop]
```

## The pages

Painless, easy and fast. They are wizard pages, with the same toolkit and look as `bxos init` (see [the wizard program](../developer/wizard-pages.md)).

| Page | Asks | Starts at |
| --- | --- | --- |
| Language | A list of common languages the system can use, then **Another language** (type a code such as `en_IE`) | `try`: the host's. Else US English |
| Keyboard | A list of common layouts with their names, then **Another layout** (type an XKB name such as `ch-fr`) | `try`: the host's. Else `us` |
| Time zone | A zone such as `America/Chicago` | `try`: the host's. Else `UTC` |
| Account | Full name, username, password and again | Empty; a blank username is made from the first name |
| Account (developer) | Git name, Git email, SSH key (create or not), key passphrase, sign commits | Git name empty (the full name is used), no email, a key, no passphrase, signing on |

Checks: the language is one the system can generate, the layout one XKB knows, the zone one in `/usr/share/zoneinfo`; the username follows the system's rules (lower case, starts with a letter, at most 32 characters, not reserved, not taken); the password is not empty and both entries match; the Git email looks like an address; a key passphrase is empty or at least 5 characters. When a check fails the pages come back with what was typed (not the password) and the reasons on the Account page.

## What Create does

0. If a stopped first boot left an account behind, `userdel -r` removes it, so every run starts clean. Then it writes the new account name to `/var/lib/bxos/first-boot.partial`.
1. `useradd -m -G wheel`: the account, with the template home from `/etc/skel` (the defaults, already applied).
2. Sets the password with `chpasswd`, from a root-only file deleted at once. The password is never on a command line, in a log or in `--json`.
3. Replaces `@BXOS_HOME@` with the new home and `@BXOS_USER@` with the account name in the files listed in `/usr/share/bxos/skel-paths.txt`.
4. Language: turns it on in `/etc/locale.gen`, runs `locale-gen`, then `localectl set-locale`.
5. Keyboard: `localectl set-keymap` (console) and `set-x11-keymap` (login screen), then `bxos input layouts` for the desktop when it is not `us`. These three may fail without stopping first boot.
5b. As the new user, and optional (none of them stops the account): `git config --global` for the name (the full name when empty) and the email; the SSH key `~/.ssh/id_ed25519` (ed25519, the email as its comment); then `bxos git signing on` when the key was made and an email was given. A passphrase reaches `ssh-keygen` through a forced `SSH_ASKPASS` helper in a folder only the user can read, removed at once: never on a command line.
6. `timedatectl set-timezone`, and `hostnamectl set-hostname` (`bxos` unless the host gave a name).
7. Writes `/var/lib/bxos/first-boot.json` (the time, the image version, the edition, the account name; never the password) and removes `first-boot.partial`.

Each step is logged to `/var/log/bxos/first-boot.log`. A step that fails stops first boot with the error; the service starts it again, and the account the stopped run made is removed first. Programs get 2 minutes each, except `useradd`, which gets an hour: it copies the whole template home, which is slow on a slow disk.

## The command

`bxos first-boot [--answers=FILE] [--dry-run] [--json]`, run as root.

- No arguments: the pages above on the console, then Create.
- `--answers=FILE`: no pages; the answers come from a JSON file (`{ full_name, username, password, locale, keyboard, timezone, hostname, git_name, git_email, ssh_key, ssh_passphrase, git_signing }`), for tests and unattended images. The file is deleted after it is read when it is under `/run/`.
- `--dry-run`: prints the plan (the commands Create would run, never the password) and changes nothing.
- Exit 0 when done or when there is nothing to do (not full OS mode, the done file exists, or an account exists); 1 when the pages are cancelled; 2 for answers that fail the checks (the errors are listed); 4 when it is not run as root or the answers file is missing; 5 when a step fails.

## Where the code is

- `src/bxos/models/onboarding/FirstBoot.bx`: facts, checks, the plan, running it, and the wizard spec. The pure parts are unit tested in `tests/first_boot_test.bxs`.
- `bxos first-boot`: the command the service runs.
- `bxos-first-boot.service`, shipped by the `bxos-full-os` package (`packaging/bxos-full-os/PKGBUILD`): runs on tty1 before the login screen, only while the done file is missing, and again when it fails or is cancelled.

## Testing

- Unit tests for the checks, the plan and the steps, with a fake runner (`useradd`, `chpasswd`, `localectl`, `timedatectl`).
- A boot test in the factory CI: an answers file in `/run` gives the answers, so the image boots unattended to the login screen.

## Open points

- The console renderer: a plain virtual terminal now, or kmscon for full Unicode and the BxOS colours (Omarchy ships kmscon).
- Signing in once automatically after first boot (a greetd `initial_session` for that one login), so the desktop opens without the login screen.
