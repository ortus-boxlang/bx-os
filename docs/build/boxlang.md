---
title: BoxLang and MatchBox
order: 1
summary: Install, update and run BoxLang and MatchBox, manage modules, and start your BoxLang web apps from anywhere.
---

# BoxLang and MatchBox

Use this page to keep BoxLang and MatchBox current, manage modules and run your web apps.

The installer puts in Java 21, **bvm** (BoxLang Version Manager), **mvm** (MatchBox Version Manager), BoxLang and MatchBox. `bxos boxlang` sits on top of them.

## Try it

```bash
bxos boxlang status
bxos boxlang check                   # your BoxLang and modules against the latest
bxos boxlang update --yes
```

![bxos boxlang check](../../assets/screenshots/boxlang-check.webp)

## Pick a version

```bash
bxos boxlang use latest              # bvm: install if missing, then use
bxos boxlang use snapshot
bxos boxlang matchbox use latest     # mvm
bxos boxlang run hello.bxs           # the real boxlang, in this terminal
bxos boxlang repl
```

## Keep it up to date

```mermaid
flowchart LR
  A["bxos boxlang check"] --> B{"Anything behind?"}
  B -->|"no"| C["Exit 0"]
  B -->|"yes"| D["Exit 10"]
  D --> E["boxlang update --yes"]
  D --> F["modules update"]
```

The diagram shows how a check leads to an update.

```bash
bxos boxlang check                   # BoxLang against the latest release, and every module against ForgeBox
bxos boxlang update --yes            # bvm install latest + bvm use latest (or the quick installer when there is no bvm)
bxos boxlang modules outdated        # the bx-module table
bxos boxlang modules update          # every outdated module (bx-module update --force)
bxos boxlang modules remove bx-ftp --yes
bxos boxlang home --open             # ~/.boxlang (or BOXLANG_HOME): modules, config, logs
```

`check` reads the version from the jar next to `boxlang`, so the runtime is never started for it, and the latest from `version-latest.properties` on downloads.ortussolutions.com. It exits 10 when anything is behind, like `bxos update check`. A build number does not count: 1.19.0 and 1.19.0+67 are the same release.

## Install modules

Modules come from [ForgeBox](https://forgebox.io) and install with `bx-module`.

```bash
bxos boxlang modules list            # the live ForgeBox list
bxos boxlang modules search ai
bxos boxlang modules install bx-ai bx-sites
bxos boxlang vscode                  # the BoxLang extension and developer pack
```

VS Code is a default app; the wizard offers to add the BoxLang extension (`ortus-solutions.vscode-boxlang`) and the developer pack.

<video src="../../assets/clips/boxlang-modules-page.webm" poster="../../assets/screenshots/modules-page.webp" autoplay loop muted playsinline width="100%"></video>

The **Control Center** has a Modules page (`bxos tui modules`): `u` updates a module (or all outdated, on the first row), `x` removes one, `i` installs one. The **System panel** has a BoxLang tab: the version you run and the latest, an Update button, the modules with the ForgeBox version of each outdated one, Update modules, Open home folder and the Modules page. It asks ForgeBox at most every 10 minutes.

## Run your web apps

Register your BoxLang and CFML web apps once, then start, stop and open them from anywhere: the command line, the Control Center's Servers page (`bxos tui servers`) or the BoxLang tab of the Developer panel.

```bash
bxos boxlang servers scan ~/code --yes     # every folder with a miniserver.json or server.json (3 levels deep; --depth=N)
bxos boxlang servers add ~/code/shop-api   # or one folder
bxos boxlang servers start shop-api
bxos boxlang servers open shop-api         # in the browser
```

<video src="../../assets/clips/servers-cli.webm" poster="../../assets/screenshots/servers-cli.webp" autoplay loop muted playsinline width="100%"></video>

![The Servers page](../../assets/screenshots/servers-page.webp)

More verbs:

```bash
bxos boxlang servers                       # what is registered, and what runs
bxos boxlang servers log shop-api --follow
bxos boxlang servers folder shop-api       # in the file manager
bxos boxlang servers stop shop-api
bxos boxlang servers remove shop-api       # forgets it; the folder stays
```

What listens on this machine (your dev servers, databases and apps) is the Security center's **Exposure** page, with who can reach each port and a stop button; the Developer panel's footer opens it.

## Compile to a native binary

```bash
matchbox script.bxs
```

[MatchBox](https://matchbox.boxlang.io) compiles BoxLang to bytecode on a Rust runtime and can build standalone native binaries. BxOS itself is built this way.

## Advanced

### How BxOS drives a web app

| The folder has | It runs on | How BxOS drives it |
|---|---|---|
| `miniserver.json` | BoxLang MiniServer | `boxlang-miniserver miniserver.json` in the folder, detached; its output in `~/.local/state/bxos/servers/NAME.log` |
| `server.json` | CommandBox | `box server start`, `stop` and `log` with `directory=` the folder |

The port, host and web root are read from that file every time, so editing it is enough. An app runs when its port is listening. A CommandBox app without `web.http.port` gets a port from CommandBox, so BxOS cannot tell it runs or open it: set the port in `server.json`. The registry is `~/.config/bxos/servers.json`.

### The MatchBox home, `.env` files and logs

MatchBox follows the BoxLang CLI. On its first run it creates `~/.matchbox` (move it with `MATCHBOX_HOME`) holding `config/boxlang.json` and `logs/`. BxOS does not use that home: the `bxos` command is a small launcher script that sets `MATCHBOX_HOME` to `~/.local/share/bxos/home` (fixed) and runs the compiled program `bxos-native` next to it, so your own MatchBox scripts keep `~/.matchbox`. A copy of `bxos-native` run without the launcher falls back to `~/.matchbox`. Every run also reads two `.env` files: `~/.matchbox.env` (yours) and `.env` in the directory you run from, where the project file wins. Scripts read the values with `getSystemSetting()`. BxOS is a MatchBox program, so it reads them too.

```bash
bxos boxlang matchbox status         # the MatchBox home, config, .env files and logs
bxos boxlang matchbox log-level info --yes
bxos boxlang matchbox env list       # the names in ~/.matchbox.env, never the values
bxos boxlang matchbox env set OPENAI_API_KEY sk-... --yes
bxos boxlang matchbox log-level debug --yes
```

`log-level` changes `logging.rootLevel` in the home config and leaves its comments alone. `env set` writes one line to `~/.matchbox.env` (mode 600) and `env unset` removes it. The first command to change something prints a plan, and `--yes` applies it. Values are never printed.

BxOS writes the result of every command to its own MatchBox log, `~/.local/share/bxos/home/logs/bxos.log`, as `[bxos] boxlang exit 4`. MatchBox keeps warnings and errors by default, so a normal run writes nothing and a failed precondition (exit 4) or a failure (exit 5 or 6) is recorded. To see every command, set the level of the `bxos` logger in `~/.local/share/bxos/home/config/boxlang.json`:

```json
{ "logging": { "loggers": { "bxos": { "level": "INFO" } } } }
```

Exit 0 is written at `INFO`, a usage error or plan (2) and an update notice (10) at `DEBUG`, and exits 1, 3 and 4 as warnings. Nothing is written with an older MatchBox that has no runtime home.

These files and folders belong to MatchBox releases that have a runtime home. With an older MatchBox the commands still work on the files, but nothing reads them.

### Other commands

```bash
bxos boxlang links                   # docs and sites
bxos boxlang welcome                 # a getting-started page
```

[Try BoxLang](https://try.boxlang.io) · [Docs](https://boxlang.ortusbooks.com) · [BoxLang AI](https://ai.boxlang.io) · [BoxLang Agents](https://bxagents.ai) · [BoxLang Sites](https://bxsites.io) · [ForgeBox](https://forgebox.io) · [Skills](https://skills.boxlang.io)

Next: [Developer tools](developer-tools.md) · [Databases and virtual machines](databases-and-vms.md) · [Scheduler](../data/scheduler.md)
