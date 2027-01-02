# Rules for anyone who writes code in this repository

## BoxLang scripts first, shell last

When a job can be done in BoxLang, write it in BoxLang: a `.bxs` script or a `.bx` class run with MatchBox. This covers build, release, CI, test, packaging and installer tooling, not only the product itself.

- Use shell only when BoxLang cannot do the job or cannot run yet:
  - a bootstrap that downloads and checks MatchBox, then hands off to a `.bxs`;
  - files another tool requires as shell, such as a `PKGBUILD`, a package hook or a CI `run:` step;
  - a few lines that only call other commands in order.
- Keep those shell scripts small. Once MatchBox is there, hand the work to BoxLang.
- Do not add new Python.
- If BoxLang or MatchBox lacks something you need (a crypto function, a download option, a system call), do not work around it in shell. Say so, and propose adding it to BoxLang and MatchBox. Both take the same function names, so a script runs on either.
- When you rewrite most of an existing shell script, move it to BoxLang in the same change, or say in the PR why it stays shell.
- BoxLang scripts follow the same rules as the rest of the code: DocBox on every function, spelled-out names, tabs, and a test.

CI parses every tracked shell script with `bash -n` (`scripts/check-shell-syntax.bxs`). It finds them with `git ls-files` (`*.sh`, `PKGBUILD`, `*.install` and files with a `sh` or `bash` shebang), so a new script needs no registration.

In this repository, `scripts/get-matchbox.sh DIR` fetches MatchBox. Run a script with `matchbox path/to/script.bxs`, and `.bxs` tests with `(cd src && matchbox ../tests/NAME.bxs)`. A new test goes in `tests/native-tests.txt`, which CI job 4t runs in 6 shards at once with `scripts/run-tests.bxs` (run it locally with `matchbox scripts/run-tests.bxs --candidate=dist/bxos`). A new `.bxs` test also goes in job 4b's list in `.github/workflows/ci.yml` (the aarch64 build).

## Every BoxLang function has DocBox docs

Every function in every BoxLang class (`.bx`) and script has a DocBox comment, **public or private**. So does every class. This holds for all new code and for every function you change.

```boxlang
/**
 * Splits a skipped step's reason into the text for people and the command to do it later.
 *
 * @param reason The reason a step was skipped, for example "could not run (exit 4): error: ...; do it later: bxos ...".
 *
 * @return A struct { why, fix }: the cleaned reason and the command ("" when there is none).
 */
function split( reason ) {
	...
}
```

- Start with a one-sentence summary of what the function does (not how). Add detail below it when the behaviour is not obvious: units, what an empty value means, side effects, exit codes.
- `@param NAME` for every argument (what it is, its unit or allowed values, its default when it has one) and `@return` for what comes back. Say when it returns an exit code, a struct and which keys, or nothing.
- Put a `/** ... */` block on the class too: what it is for and the commands or classes it works with.
- Keep the `//` comments for the *why* inside a function. The DocBox block says what the function is; it is not a place for notes to yourself.
- Tests (`*.bxs`) and generated classes are exempt; helper closures need no block.

`scripts/check-docbox.sh [FILE...]` lists every function or class without its block and every argument without an `@param`. CI runs it on all of `src/`, so a missing block fails the build.

## Names are spelled out

Do not abbreviate names of classes, functions, variables, files, folders or flags. Write `Command`, not `Cmd`; `configuration`, not `cfg`; `options`, not `opts`; `directory`, not `dir`.

- Well-known abbreviations are fine: `id`, `url`, `uri`, `json`, `api`, `cli`, `ui`, `os`, `cpu`, `gpu`, `dns`, `ssh`, `vpn`, `xdg`, `http`, `html`, `toml`, `yaml`, `iso`, `pdf`, `qr`, `tui`, `ai`, `gb`, `mb`, `kb`. When unsure, spell it out.
- This holds for all new code and for every name you add or rename. Existing short names (`Cmd`, `opts`, `cfg`) are renamed in the refactor that moves the code into feature packages, not one at a time.
- Short loop counters (`i`, `n`) and closure parameters are fine.

## Lines wrap at 115 columns

BoxLang files are formatted with `boxlang format` and `.bxformat.json`: lines wrap at 115 columns, and structs, arrays, long argument lists and call chains go one item per line, so a `describe()` reads top to bottom. Run `scripts/format-boxlang.sh` before you commit (`--changed` for only your files, `--check` is what CI runs). Use the BoxLang snapshot, because the output depends on the version: `BOXLANG=/path/to/snapshot/bin/boxlang scripts/format-boxlang.sh`. Do not wrap by hand; a long string or comment stays on one line and that is fine.

## Repository custom skills

Read the relevant skill before working in these areas:

- `.agents/custom-skills/bxos-development-workflow/SKILL.md` for build, install, generated-file, test, and safety workflow.
- `.agents/custom-skills/bxos-noctalia-development/SKILL.md` for Noctalia plugin manifests, panels, widgets, installation, and IPC.
- `.agents/custom-skills/bxos-ui-debugging/SKILL.md` for effective settings layers, stale panels, caches, and runtime diagnostics.
- `.agents/custom-skills/bxos-keyboard-menu/SKILL.md` for keyboard layouts, XKB catalog discovery, the Setup > Keyboard menu, Mac-style shortcuts, xremap, and shortcut debugging.
- `.agents/custom-skills/bxos-connect-plugin/SKILL.md` for the connect plugin (panels, store, admin prompt, bar widgets).
- `.agents/custom-skills/bxos-appearance-settings/SKILL.md` for bar, dock, island and theme settings and Noctalia config keys.
- `.agents/custom-skills/bxos-boxlang-gotchas/SKILL.md` for BoxLang pitfalls and the command, docs and test conventions.
- `.agents/custom-skills/bxos-session-testing/SKILL.md` for checking panels in a real Noctalia session.
- `.agents/custom-skills/bxos-power-panel/SKILL.md` for power, battery and charging.
- `.agents/custom-skills/bxos-site-captures/SKILL.md` for re-taking the website screenshots and clips from a real build at release time.

### BxOS-specific reminders

- Keep **Installer Wizard** (`bxos init`) distinct from **Welcome setup** (`bxos welcome`). The installer belongs under the Setup menu but is not the focused desktop-settings picker.
- A menu action that should remain in Noctalia must open a valid enabled panel; do not implement it as a terminal command merely because the CLI already has a picker.
- For keyboard layouts, use the system XKB catalog and preserve layout variants. Do not add one hard-coded language at a time.
- Before changing a shortcut, compare `bxos keys show`, the generated `~/.config/hypr/bxos.lua`, `hyprctl binds -j`, and `~/.config/xremap/config.yml`. Do not assume a displayed key is the key Hyprland receives.
- Do not overwrite drifted Noctalia or user config files without checking `bxos config diff` and preserving intentional user changes.
