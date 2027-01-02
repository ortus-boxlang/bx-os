---
title: Plugins
order: 6
summary: Add widgets, panels and answers to system events from a git repository, with a review before anything runs.
---

# Plugins

A plugin adds something to BxOS: a widget on the bar, a panel, or an answer to an event such as a connected drive. It is a git repository written in BoxLang. There is no store and nothing to compile.

![The to-do example plugin: a count on the bar and a list in a panel](../../assets/screenshots/plugin-todo.webp)

## In the bar

Click the System icon in the bar and open the **Plugins** tab. Everything is there, without a terminal:

![The Plugins tab: a card for each plugin with its switch, and a field to add one](../../assets/screenshots/plugins-tab.webp)

- **Add** gets a plugin from `owner/repository` or a git address, or one version of it with `owner/repository@1.2.0`, checks its code and shows you the result. Nothing runs before you say so.
- The **switch** turns a plugin on or off. The first time you see its review and choose what it may use.
- Each card says whether the plugin runs and how much memory it uses.
- **Look** appears when a new version wants something more than before. That one thing stays blocked until you allow it.
- **Review** appears when a new version is ready. You see what changed for you, such as a new website, before it is updated.
- **Start** appears on a plugin you stopped. **Open log** and **Try again** appear when BxOS turned one off, with the reason. **Why** appears when the review blocked it.
- The **gear** has a switch for everything it may use, Stop and Restart, its settings, its versions, its log, the way back to the version before, and Remove. An access key goes into your keyring.
- **Restart all** starts every plugin again. It first says which ones are still working.
- **Turn all off** stops every plugin, also after a restart. It becomes **Turn back on**, which starts only the ones that were on.
- **Plugin checks** at the bottom decides whether Boxy reads the code and with which model, and whether BxOS looks for new versions once a day.

<video src="/assets/clips/plugins-turn-on.webm" poster="/assets/screenshots/plugins-review.webp" autoplay loop muted playsinline width="100%"></video>

A plugin that the review calls dangerous cannot be turned on here.

The [Control Center](../desktop/control-center.md) has the same as a page: `bxos tui plugins`.

## In a terminal

```bash
bxos plugins add owner/repository --yes     # get it; its code is not run
bxos plugins enable NAME                    # read the review and what it asks for
bxos plugins enable NAME --yes              # turn it on
```

Plugins run inside the BxOS scheduler service. Install it once with `bxos scheduler install --yes`.

## The review

BxOS reviews the files of a plugin before they run, and again before every update.

1. Fixed checks look for network calls, programs, files, Java, code made while it runs, and compiled or hidden files. They compare them with the permissions the plugin lists.
2. When AI checks are on, Boxy reads the code, says in plain words what it does, and gives a **yes** or a **no**.
3. The stricter result counts. A no from Boxy blocks the plugin. A yes never overrides the fixed checks, and you still turn the plugin on yourself. Boxy's small remarks beside a yes are shown as notes.

| Result | What happens |
|---|---|
| Looks fine, Be careful | You read the reasons and decide with `--yes` |
| Dangerous, or Boxy says no | Blocked. Only `bxos plugins enable NAME --force --yes` turns it on |

The review lowers the risk. It does not prove that a plugin is safe. That is why every plugin also runs in its own sandbox, see below. A review belongs to exactly the files it read: change one and the plugin does not start until it is reviewed again.

### What leaves your computer

The review lists every website the plugin asks for, with the reason, before you turn it on. It warns about a website in the code that the plugin does not ask for, and about an address that is only known while it runs. Both stay blocked.

An update that contacts a new website shows it first, marked as new, and the result is "be careful".

`bxos privacy` lists the same for all your plugins, with the last contact. A plugin has no connection of its own: every contact goes through BxOS, which blocks each website that you did not allow.

### Let Boxy check plugins

Setup asks about this right after Boxy's model. Change it any time:

```bash
bxos plugins checks                                  # what is on now
bxos plugins checks --ai=on --profile=bxos --yes     # the model on this computer
bxos plugins checks --ai=off --yes                   # only the fixed checks
```

| Profile | Who reads the code |
|---|---|
| `bxos` | The model on this computer (`bxos ai setup --yes`). The code stays here |
| `boxy-cloud` | Boxy's online model (`bxos boxy model cloud PROVIDER --yes`). The plugin's code is sent to that provider |

BxOS never changes from one profile to the other by itself. When the model does not answer, or a plugin is too large to read completely, that is not a yes: BxOS says so and you decide. Boxy can be wrong.

## What a plugin may use

Plugins work like apps on a phone. Each one runs in its own sandbox. It sees its own folder and nothing else: not your files, not your passwords, not the other plugins, no website and no program. What it needs, it asks for, and you decide.

**When you turn it on** you see each website, program and folder with the reason the author gives and a switch. Without a reason the switch starts off.

![Turning on a plugin: Boxy says yes, and a switch for a website, a program and a folder](../../assets/screenshots/plugins-review.webp)

**Later** you change it on the page of the plugin: the System panel, Plugins, the gear. The page also shows when each permission was last used.

![The page of a plugin: it runs, with Stop and Restart, and a switch for each website, program and folder](../../assets/screenshots/plugins-permissions.webp)

**When it needs something you turned off**, BxOS asks once: *Weather wants to use the website api.open-meteo.com*, with **Allow** and **Keep blocked**. The question always comes from BxOS, never from the plugin. Folders do not ask, because a closed folder looks empty to the plugin. Turn them on in its page.

**When an update wants something new**, that one thing stays blocked. The list shows **Wants something new** with **Look**, which shows the reason and the line of code.

<video src="/assets/clips/plugins-allow.webm" poster="/assets/screenshots/plugins-new-permission.webp" autoplay loop muted playsinline width="100%"></video>

**What is not on its list** stays blocked, and cannot be allowed. The author has to add it in an update.

```bash
bxos plugins show NAME                                     # what it may use, and when it last did
bxos plugins deny NAME network:api.example.com --yes       # block one
bxos plugins allow NAME network:api.example.com --yes      # allow it again
bxos plugins enable NAME --without=run:playerctl --yes     # turn it on without one of them
```

### One bad plugin cannot slow your computer

| Limit | One plugin | All together |
|---|---|---|
| Memory | 128 MB | 512 MB, or 256 MB on a computer with 8 GB or less |
| Programs and threads | 32 | 512 |
| Processor | One | A quarter of your processors |

A plugin that fails is started again by itself. The others do not notice. After five failures in a minute BxOS turns it off and says why.

**Stop** and **Restart** are on the page of the plugin, and **Restart all** is under the list. When a plugin is still working, BxOS first shows what would be interrupted:

![Restart all plugins: Weather is still working on two jobs](../../assets/screenshots/plugins-restart.webp)

A stopped plugin keeps its place on the bar, grey, and starts again when you log in the next time. To keep one off, use its switch.

## Every day

| You want to | Command |
|---|---|
| See what is installed and whether it runs | `bxos plugins` |
| See what one contains and may use | `bxos plugins show NAME` |
| See what it wrote, and why it stopped | `bxos plugins log NAME` |
| Change a setting | `bxos plugins settings NAME KEY VALUE --yes` |
| See its commands, then run one | `bxos plugins run NAME`, then `bxos plugins run NAME COMMAND` |
| Set everything back to its default (not the secrets) | `bxos plugins settings NAME --reset --yes` |
| Look for new versions | `bxos plugins update --check` |
| Read what changes, then update | `bxos plugins update`, then `bxos plugins update --yes` |
| See all versions, or what the author wrote about one | `bxos plugins versions NAME`, `bxos plugins versions NAME 1.3.0` |
| Get one version, newer or older | `bxos plugins update NAME@1.2.0`, then the same with `--yes` |
| Stay on a version, then get new ones again | `bxos plugins keep NAME --yes`, `bxos plugins keep NAME --off --yes` |
| Go back to the version before the last update | `bxos plugins back NAME`, then the same with `--yes` |
| Stop one until the next login, or start it again | `bxos plugins stop NAME --yes`, `bxos plugins restart NAME --yes` |
| Start all of them again | `bxos plugins restart --yes` |
| Turn one off | `bxos plugins disable NAME --yes` |
| Turn all off, then the same ones on again | `bxos plugins pause --yes`, `bxos plugins resume --yes` |
| See which ones have a problem | `bxos doctor` |
| Remove one | `bxos plugins remove NAME --yes` (add `--settings` to forget its settings too) |

Nothing updates by itself. An update is offered when the plugin has a higher version. When the first number is higher, such as `1.5.0` to `2.0.0`, something may work differently, and BxOS says so.

### New versions

Once a day BxOS looks for new versions and shows one notice for each. It asks only the places your plugins came from, and for a plugin on GitHub also `api.github.com`, which has the release notes. `bxos privacy` lists them. Turn it off in **Plugin checks**, or with `bxos plugins checks --updates=off --yes`.

The review of an update also shows what is new, in the author's words:

![The review of an update: what is new, and a website that stays blocked until you allow it](../../assets/screenshots/plugins-update.webp)

### Choose a version

Click the gear, then **Versions**. Click a version to read its notes, then review it:

![All versions of a plugin with their notes, and the switch that keeps the version you have](../../assets/screenshots/plugins-versions.webp)

- You can choose any version, newer or older. Each one goes through the review first.
- **Keep this version** stops the offers and notices for this plugin. You can still choose another version yourself.
- After you choose an older version, the one you left is not offered again, only a higher one.
- A **test version** is never offered. You can choose it in the list.
- The notes come from the author. BxOS shows them as plain text and does not check them.
- A plugin that is not on GitHub has versions without notes. When its author marks no versions, there are only the newest files.

### Go back a version

BxOS keeps the version before the last update. Click the gear, then **Go back**:

![Going back: the review of the older version, and that your settings stay](../../assets/screenshots/plugins-back.webp)

- You see the review of the older version first, and what it may do that the newer one does not.
- Your settings stay. The older version may not understand a setting that is new.
- The version you left is not offered again, only a higher one. `bxos plugins update NAME` still gets it.
- When an update does not start, BxOS puts the version you had back by itself.

A plugin can also bring:

- **Menu rows**, in `bxos menu` under Plugins. Your own [menu file](your-own-config.md) can hide or rename them.
- **Themes**, in the theme picker while the plugin is on. They never replace a theme you have. Its Neovim colors are copied for Neovim, and deleted again when you turn the plugin off. If you turn the plugin off while you use its theme, your colors stay until you pick another one.
- **Timed tasks**, such as a reminder in the morning. `bxos plugins show NAME` lists them.

## When a plugin misbehaves

- A click that fails shows the error in the panel. The plugin stays on.
- Five failures in a minute turn the plugin off, with a notification. Turn it on again with `bxos plugins enable NAME --yes`.
- `bxos plugins` shows the reason when a plugin is off or did not start.

Write your own: [Write a plugin](../developer/plugins.md).
