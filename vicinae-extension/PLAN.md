# BxRig Vicinae extension: shelved plan

Status: shelved. The spike works (the BxRig Status command appears in Vicinae and shows real `bxrig` data). Nothing below is built yet.

## Decisions
- The extension is TypeScript and React, in `vicinae-extension/`. Everything else stays BoxLang.
- CI builds the bundle and attaches it to the release. The installer downloads it, so users need no Node.
- BxRig edits Vicinae's `settings.json` directly, with no backup (not launched yet).

## API (shapes only)

### `bxrig menu run ID [--json]`
- Runs one menu entry by the `id` that `bxrig menu level --json` returns.
- Kinds: `spawn` and `term` start the command, `tui` opens the TUI in a terminal, `sub` is refused with a hint to use `menu level`.
- Exit codes: 0 started, 2 no such id, 3 entry can't be run (a submenu).
- `--json` returns `{ ok, id, kind, started, error }`.
- Open question: should `tui` open in the user's terminal, or should the extension pick one? Default: the terminal the BxRig menu already uses.

### `bxrig launcher ai on|off|status [--json]`
- `on` writes `providers.ai.preferences.providers.bxrig` (type `openai-compatible`, fields `{ name, url }`) in `~/.config/vicinae/settings.json`. It sets `defaultModel` to `bxrig:<model>` only if none is set.
- `off` removes only the `bxrig` provider, and clears `defaultModel` if it pointed at it.
- `status` reports on or off plus the url and model.
- Other settings in the file are left untouched.
- Open question: should `on` overwrite a default the user already chose? Default: no.

## Tasks, in order
1. `menu run`: command, unit tests, docs.
2. `launcher ai`: command, unit tests on a temp `settings.json`, docs.
3. Extension commands: Control Center, Quick Settings, Overview, Boxy chat, Agents, AI Models, Themes, Toggles, Updates. Each lists entries with `menu level --json` and runs them with `menu run`.
4. CI: a job that builds the bundle and attaches it to the release.
5. Installer: a step that downloads the bundle into `~/.local/share/vicinae/extensions/bxrig`, and a step that runs `launcher ai on`.
6. Single-key dictation: a hotkey bound to `vicinae dictation toggle`, plus downloading the whisper model into `~/.local/share/vicinae/models` (check the exact file name first).

## Not yet verified
- Whether a TUI opens correctly when started from inside Vicinae.
- Where the BxRig AI server's url and model come from for `launcher ai on` (check the existing AI code first).
- The exact whisper model file name.

## Other things the extension could offer
- **Control:** natural scroll, keyboard layouts, workspaces, key style, gestures; a theme picker (also `vicinae://theme/set/<id>`); Bluetooth, AirPlay and dictation toggles.
- **AI:** installed local models with sizes, download and remove; start Boxy chat or an agent TUI; AI server on/off and status.
- **Maintenance:** check and run updates; a doctor with fix actions; re-run a setup step with undo; "Run setup again" for the welcome wizard.
- **Navigation:** the whole BxRig menu as a tree (needs `menu run`); favorites and recents; `vicinae://` deeplinks you can bind to a Hyprland hotkey.
- **Display:** detail views with each entry's `does` text and glyph; quick actions such as copy command, open docs, show log.
- Suggested first release: Control, the Menu mirror and Updates.

## Single-key dictation (shelved with the rest)
- One hotkey does the whole job: press to start recording, press again to stop and paste at the cursor. It replaces Vicinae's open launcher, search "dictate", press the green button flow.
- How: bind the hotkey to `vicinae dictation toggle`, set Vicinae's `dictationAction` to `paste`, and download the whisper model into `~/.local/share/vicinae/models` (verify the file name first).
- Optional second engine. BxRig's own Superwhisper dictation (free, offline, works anywhere) stays.
