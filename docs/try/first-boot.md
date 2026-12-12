---
title: First boot
order: 2
summary: The account step of the BxOS installer TUI, run once on the first boot of a full OS machine.
---

# First boot

Status: **design.**

A machine in [full OS mode](full-os-mode.md) starts with no account. On its first boot the BxOS installer TUI asks for one, then opens the BxOS desktop signed in. This is the same flow as Omarchy's: a short form on the console, then the desktop.

## Rules

- It runs only in full OS mode, and only while no regular account exists (no user with a uid of 1000 or more).
- It always asks for a real account. There is no shared default account and no quick start.
- It runs once. When it finishes it writes `/var/lib/bxos/first-boot.json` and never starts again.
- It never asks for anything the host already knows. In the `try` edition keyboard, language and time zone are filled in from the host, and the person can change them.
- The image already has everything installed and set up with the wizard's defaults (see [full OS mode](full-os-mode.md)). First boot does not run the wizard again and downloads nothing.
- Personal setup (git identity, SSH keys, AI keys, apps beyond the defaults) is not part of it. `bxos welcome` offers it on the desktop, and `bxos init` changes any choice.

## The flow

```mermaid
flowchart TD
  A[Boot] --> B{Full OS mode and no account?}
  B -- no --> L[Login screen]
  B -- yes --> C[bxos-first-boot.service on the console]
  C --> D[Welcome]
  D --> E[Language and keyboard]
  E --> F[Time zone]
  F --> G[Account]
  G --> H[Confirm]
  H --> I[Create the account from the image's template home]
  I --> J[Sign in once through the login screen]
  J --> K[BxOS desktop, then bxos welcome]
```

## The screens

They are pages of the installer TUI (`bxos init`), built with the same toolkit and look (see [the wizard program](../developer/wizard-pages.md)).

| Screen | Asks | Filled in from |
| --- | --- | --- |
| Welcome | Nothing. The BxOS logo, the edition and the image version | `full-os.json` |
| Language and keyboard | Language, keyboard layout and variant (the system XKB catalog, with variants kept) | `try`: the host's language and layout. `iso`: none |
| Time zone | A zone, or **Same as host** (`try` only, the default there) | `try`: the host's zone |
| Account | Full name, username, password, password again | Nothing. The username is suggested from the full name |
| Confirm | A summary, then **Create** | |

Checks: the username follows the system's rules (lower case, starts with a letter, at most 32 characters, not taken); the password is not empty and both entries match. Errors show on the field, as in the wizard.

## What Create does

1. Creates the account with `useradd`, in the `wheel` group, and sets the password.
2. Writes the locale, keyboard (console and XKB) and time zone. With **Same as host**, the guest package keeps the zone following the host.
3. `useradd -m` copies the template home from `/etc/skel` (the defaults, already applied); the step then replaces `@BXOS_HOME@` with the new home in the files listed in `/usr/share/bxos/skel-paths.txt`.
4. Sets the hostname to `bxos` unless the host gave one.
5. Writes `/var/lib/bxos/first-boot.json` (the time, the image version, the account name; never the password).
6. Asks the login manager (SDDM) to sign in that account once, then the desktop opens. Later boots show the normal login screen.

Each step is logged to `/var/log/bxos/first-boot.log`. A step that fails shows the error and a **Try again** button; the form keeps what was typed (except the password).

## The command

`bxos first-boot [--answers FILE] [--dry-run] [--json]`, hidden from help, run as root.

- No arguments: the pages above on the console, then Create.
- `--answers FILE`: no pages; the answers come from a JSON file (`{ full_name, username, password, keyboard, locale, timezone, hostname }`), for tests and unattended images. The file is deleted after it is read when it is under `/run`.
- `--dry-run`: prints the plan (the commands Create would run, the password never shown) and changes nothing.
- Exit 0 when done or when there is nothing to do (not full OS mode, the done file exists, or an account exists); 2 for answers that fail the checks (the errors are listed); 4 when it is not run as root; 5 when a step fails.

## Where the code goes

- `src/bxos/FirstBoot.bx`: the step's logic (checks, the plan of what Create does, running it), testable without a console.
- `src/bxos/FirstBootView.bx`: the pages, with the TUI toolkit.
- `bxos first-boot` (hidden from help): the command the service runs. It exits 0 without doing anything outside full OS mode or when an account exists.
- `templates/systemd/bxos-first-boot.service`: runs before the login manager, on the console, and only when the done file is missing.

## Testing

- Unit tests for the checks and the plan, with fake tools (`useradd`, `localectl`, `timedatectl`).
- A boot test in the factory CI: a credential (`bxos.first_boot`) gives the answers, so the image boots unattended to the desktop. It is read only in a test image.

## Open points

- The console renderer for the form: a plain virtual terminal, or kmscon for full Unicode and the BxOS colours (Omarchy ships kmscon for its form).
- Whether to offer automatic sign-in later as a setting (off by default).
