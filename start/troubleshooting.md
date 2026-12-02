---
title: Troubleshooting
order: 6
summary: Doctors that print a fix for each problem.
---

# Troubleshooting

Start with `bxrig status` and the doctors; each prints a fix next to every failed check.

| Problem | Run |
|---|---|
| Something is missing after setup | `bxrig status`, then `bxrig init` |
| `bxrig: command not found` after the install | open a new terminal; if it is still missing run `bxrig setup path --yes` (it adds the folders to your shell files and the GUI session). If panels or the launcher say command not found, log out and back in (the GUI session picks up the new PATH on next login) |
| Installer failed | read `~/.cache/bxrig/install.log`; a wizard install also has its own log, `~/.local/state/bxrig/logs/init-*.log` (send it when asking for help) |
| GPU or drivers | `bxrig gpu doctor` |
| Magic Mouse, Trackpad, Bluetooth | `bxrig input doctor`, `bxrig input apple` |
| Logitech mouse or keyboard | `bxrig input logitech`, `bxrig input offer` |
| Dolphin "Open with" is empty | `bxrig dolphin doctor --fix` |
| App launcher or menu | `bxrig runner doctor` |
| Containers | `bxrig containers doctor` |
| Shortcuts clash | `bxrig keys conflicts` |

## Exit codes

| Code | Meaning |
|---|---|
| 0 | done |
| 2 | a plan was printed (add `--yes`) or the usage was wrong |
| 4 | a precondition failed (a tool is missing, bad input) |
| 5, 6, 7 | a step failed (7: some steps done, some failed) |
| 9 | an internal error |
| 10 | `update check`: an update is available |

Add `--json` to any command for machine-readable output.
