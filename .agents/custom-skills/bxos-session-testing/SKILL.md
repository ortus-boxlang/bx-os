---
name: bxos-session-testing
description: Check a Noctalia panel or widget in a real Noctalia session with fake system tools, and what to do when typing or the daemon is not available.
---

# Testing panels in a test session

Unit tests cannot show a panel. Run the real shell: a container with sway, Noctalia and wayvnc, reached over VNC, with `grim` for screenshots.

1. Copy the built binary in (`docker cp dist/bxos <container>:/usr/local/bin/bxos`) and the plugin (`src/resources/templates/noctalia-plugins/<plugin>` to `~/.local/share/noctalia/plugins/<plugin>`, owned by the desktop user), then restart Noctalia and wait about 14 seconds.
2. Open a panel with `noctalia msg panel-toggle bxos/<plugin>:<panel>`. Click with `vncdo move X Y click 1`.
3. Put fakes first on `PATH` for tools the container lacks: `nmcli`, `bluetoothctl`, `pactl`, `cliphist`, a `sudo` that accepts one known password, fake power files under a temp dir. Fake data files (clipboard text and a PNG) make the panels show real rows.
4. Screenshot with `grim` and look at it. A green test is not a verified panel.

Known limits: typing into Noctalia panels over VNC is unreliable (often only the first key lands), so the admin prompt is checked through the CLI. `bxos admin status` needs `XDG_RUNTIME_DIR` when run through `docker exec`. If the container daemon is unavailable, say the UI was not re-checked; do not claim it was.

Restore the session after a probe: remove test values from the state layer, re-enable plugins in config.toml, and compare with `bxos config diff`.
