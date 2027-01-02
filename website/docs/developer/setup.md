---
title: Set up your dev machine
order: 2
summary: From git clone to a working loop of edit, build and test.
---

# Set up your dev machine

You will clone the repository, build `dist/bxos`, and run the tests. The first run takes a while (it may build MatchBox); every run after that is quick.

## Quick start

1. Clone the repository.

   ```bash
   git clone https://github.com/ortus-boxlang/bx-os.git
   cd bxos
   ```

2. Run the setup script once. It asks which MatchBox to use, builds `dist/bxos`, runs a smoke test and sets up this machine.

   ```bash
   scripts/setup-local.sh
   ```

   To skip the question, name the choice:

   ```bash
   bash scripts/setup-local.sh --matchbox branch --matchbox-branch develop
   ```

3. Turn on the pre-commit hook so formatting never fails in CI.

   ```bash
   git config core.hooksPath .githooks
   ```

4. Check that everything works.

   ```bash
   dist/bxos version
   tests/run-all.sh
   ```

> **Note:** Building needs a MatchBox with the terminal UI (`bif-tui`) and the class-file sharing fix. The script probes both and stops with the reason if one is missing. For now use the `branch` choice.

## The everyday loop

Each time you change code, do this.

```bash
scripts/dev-build.sh                 # rebuild dist/bxos
dist/bxos COMMAND --dry-run         # try your command by hand
tests/run-all.sh dist/bxos NAME     # run the tests whose name contains NAME
bash scripts/format.sh               # tabs, LF, final newline (not BoxLang files)
bash scripts/format-boxlang.sh       # .bx and .bxs files with `boxlang format` (use the BoxLang snapshot, BOXLANG=/path/to/bin/boxlang)
bash tests/dry-test.sh               # the ratchet and the CI test list
```

| Script | What it does |
|---|---|
| `scripts/setup-local.sh` | Picks a MatchBox, saves it in `.cache/dev.env`, builds, smoke-tests, provisions the machine. |
| `scripts/dev-build.sh` | Rebuilds `dist/bxos` with the saved MatchBox. `MATCHBOX=/path/to/matchbox` overrides it. |
| `scripts/format.sh` | Formats the repository. `--check` lists what is unformatted and exits 1 (CI runs it first). |
| `scripts/format-boxlang.sh` | Formats the `.bx` and `.bxs` files with `boxlang format` and the rules in `.bxformat.json` (lines wrap at 115 columns); the output depends on the BoxLang version, so use the snapshot (`BOXLANG=/path/to/bin/boxlang`). `--check` and `--changed` work like in `scripts/format.sh`. Generated files and `src/resources` are left alone. CI checks it in job 1. |
| `tests/run-all.sh` | Runs every test. See [Tests](tests.md). |
| `tests/dry-test.sh` | The ratchet: banned patterns, the CI list and the format check. |

### Run from source, no build

The `.bxs` unit tests and one-off tries run straight from `src/`, so they need no build.

```bash
(cd src && matchbox ../tests/out_test.bxs)
```

`matchbox` is the one from `.cache/dev.env`, or the one on your `PATH`.

## Where things are

| Path | Contents |
|---|---|
| `src/bxos/Entry.bx` | The router: one `case` per command. |
| `src/bxos/` | One class per feature. |
| `src/bxos/util/` | Shared helpers: `Cli`, `Out`, `Exit`, `Mutation`, `Proc`, `Env`, `Text`, `Res`, ... |
| `website/docs/reference/cli.json` | The command registry: summaries, usage, flags. |
| `src/resources/` | Data files packed into the binary: catalog, templates, fonts, themes, wizard, skills, keys, emoji. No links to folders: MatchBox does not walk them. |
| `assets/` | Brand images, icon theme, wallpapers and icon sets. Not in the binary: they travel in the install bundle (`bootstrap/install.sh` copies them to `~/.local/share/bxos`). |
| `bootstrap/` | The installer and the `gen-*.sh` scripts. |
| `scripts/` | Developer scripts (setup, build, format). |
| `tests/` | `*-test.sh` with fake tools, `*_test.bxs` unit tests, `lib/` shared harness. |
| `docs/` | This site. `website/docs/architecture/` holds the design records. |

## Advanced

### Choose another MatchBox

Name a branch, tag, fork or full commit id. Your own `../matchbox` checkout is never touched.

```bash
scripts/setup-local.sh --matchbox-branch develop
scripts/setup-local.sh --matchbox-branch feature/x --matchbox-repo someone/matchbox
scripts/setup-local.sh --matchbox-branch v0.14.0 --release
```

`BXOS_MATCHBOX_BRANCH` and `BXOS_MATCHBOX_REPO` do the same; the flags win. `stable` and `snapshot` come from `mvm`; the script stops if they fail the probes (the snapshot lacks the class-sharing fix for now).

### Build without touching the machine

After the build, `setup-local.sh` also installs packages and toolchains and starts `bxos init`, like the web installer does. On a machine that is already set up, `scripts/setup-local.sh --local` rebuilds, installs the binary, wipes the BxOS and Noctalia config plus Noctalia's live state and caches, refreshes the installed plates and icon theme, re-runs the wizard and restarts the desktop. It is the way to see changed SVGs, layouts and settings locally.

| Flag | Effect |
|---|---|
| `--no-build` | Only probe and save the choice. |
| `--no-setup` | Build, but do not provision the machine. |
| `--local` | Skip provisioning: install the fresh binary where the system-wide installer puts it (`BXOS_BIN_DIR` if set, else `/usr/local/bin`), then reload a running desktop with `hyprctl reload` and `noctalia msg config-reload`. No packages, toolchains, PATH, core apps or wizard. |
| `--no-wizard` | Provision, but skip `bxos init`. |
| `--defaults` | Run `bxos init --defaults --yes` when there is no terminal. |

### Generated files

`Version.bx`, `WallpaperData.bx`, `CommandFlagData.bx`, `website/docs/reference/commands.md` and `command-flags.md` are generated. Change the source and run `bootstrap/gen-*.sh`; CI runs each with `--check`. `dev-build.sh` already runs `gen-assets.sh` and `gen-version.sh`.
