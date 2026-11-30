---
title: Install
order: 2
summary: One command installs BxRig and starts the setup wizard.
---

# Install

One command turns a fresh Linux install into your dev rig. It takes a few minutes and asks once.

```bash
curl -fsSL {{ installUrl }} | bash
```

![The setup wizard starts when the install is done](../assets/screenshots/wizard-welcome.webp)

## Before you start

| You need | Notes |
|---|---|
| A supported distribution | CachyOS, Arch Linux, openSUSE Tumbleweed or Slowroll, Ubuntu 26.04 LTS or Debian 13. See [Distributions](distributions.md). |
| x86_64 hardware | Other architectures are not supported. |
| A normal user with `sudo` | The installer refuses to run as root. |
| A network connection | Everything is downloaded and verified on the way. |

## What happens

```mermaid
flowchart LR
    A["Check the machine"] --> B["Download and verify the release"]
    B --> C["Install packages and toolchains"]
    C --> P["Put BxRig on PATH"]
    P --> D["Install the core apps"]
    D --> E["Setup wizard"]
    E --> F["Your rig"]
```

1. **Check.** It looks at your distribution and shows you the plan, then asks once.
2. **Download and verify.** The program and the install bundle for your [channel](../maintain/updates.md) are checked against a signature and a SHA-256 before anything is installed. See [Security](../maintain/security.md).
3. **Install.** Packages, then the toolchains (Java 21, `bvm`, `mvm`, BoxLang, MatchBox, Rust) and the program itself. On plain Arch, where `yay` is not in the repositories, it builds `yay` from the AUR first.
4. **PATH.** It puts `bxrig` and the toolchain folders on your `PATH` with one marked block in your shell files (`~/.bashrc`, `~/.zshrc`, fish's `conf.d`), so a new terminal finds them. Your files keep their content and a backup is kept. Then the core apps.
5. **Wizard.** The [setup wizard](wizard.md) asks for your choices and shows exactly what it will run before it does.

> **Tip:** The install log is `~/.cache/bxrig/install.log`. Send it when you ask for help.

> **Note:** Until the first stable release the installer uses the **beta** channel, and `bxrig update` follows the channel you installed from. Beta builds are checked by SHA-256 only. Stable releases are signed. See [Install options](install-advanced.md) and [Security](../maintain/security.md).

## When it is done

You land in the wizard. When it ends, try the [first hour](first-hour.md).

| Do this | With |
|---|---|
| See what is set up | `bxrig status` |
| Change your choices | `bxrig init` |
| Open the control center | `Super+Alt+Space` or `bxrig menu` |
| See every shortcut | `Super+K` or `bxrig keys sheet` |
| Check for updates | `bxrig update check` |

## Other ways to install

Unattended installs, the beta channel, a specific MatchBox or a branch you want to test are on [Install options](install-advanced.md). Something went wrong? See [Troubleshooting](troubleshooting.md).

## Next

- [Your first hour](first-hour.md)
- [The setup wizard](wizard.md)
