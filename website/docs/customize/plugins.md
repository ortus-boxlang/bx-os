---
title: Plugins
order: 6
summary: Add widgets, panels and answers to system events from a git repository, with a review before anything runs.
---

# Plugins

A plugin adds something to BxOS: a widget on the bar, a panel, or an answer to an event such as a connected drive. It is a git repository written in BoxLang. There is no store and nothing to compile.

![The to-do example plugin: a count on the bar and a list in a panel](../../assets/screenshots/plugin-todo.webp)

## Try it

```bash
bxos plugins add owner/repository --yes     # get it; its code is not run
bxos plugins enable NAME                    # read the review
bxos plugins enable NAME --yes              # turn it on
```

Plugins run inside the BxOS scheduler service. Install it once with `bxos scheduler install --yes`.

## The review

**A plugin runs as you, with your rights.** So BxOS reviews its files before they run, and again before every update.

1. Fixed checks look for network calls, programs, files, Java, code made while it runs, and compiled or hidden files. They compare them with the permissions the plugin lists.
2. When AI checks are on, Boxy reads the code, says in plain words what it does, and gives a **yes** or a **no**.
3. The stricter result counts. A no from Boxy blocks the plugin. A yes never overrides the fixed checks, and you still turn the plugin on yourself. Boxy's small remarks beside a yes are shown as notes.

| Result | What happens |
|---|---|
| Looks fine, Be careful | You read the reasons and decide with `--yes` |
| Dangerous, or Boxy says no | Blocked. Only `bxos plugins enable NAME --force --yes` turns it on |

The review lowers the risk. It does not prove that a plugin is safe, and BxOS does not enforce the permissions while a plugin runs. A review belongs to exactly the files it read: change one and the plugin does not start until it is reviewed again.

### What leaves your computer

The review has its own box for this, before you turn a plugin on. It lists every website found in the code, and warns when the plugin does not list one itself, or when an address is only known while it runs.

An update that contacts a new website shows it first, marked as new, and the result is "be careful".

`bxos privacy` lists the same for all your plugins, with the last contact. This covers plugins that use the internet through BxOS. BxOS blocks those from every website they do not list. A plugin that opens its own connection goes around this, so read the review.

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

## Every day

| You want to | Command |
|---|---|
| See what is installed and whether it runs | `bxos plugins` |
| See what one contains and may use | `bxos plugins show NAME` |
| Change a setting | `bxos plugins settings NAME KEY VALUE --yes` |
| See its commands, then run one | `bxos plugins run NAME`, then `bxos plugins run NAME COMMAND` |
| See what is new, then update | `bxos plugins update`, then `bxos plugins update --yes` |
| Turn one off | `bxos plugins disable NAME --yes` |
| Remove one | `bxos plugins remove NAME --yes` (add `--settings` to forget its settings too) |

Nothing updates by itself.

A plugin can also bring:

- **Menu rows**, in `bxos menu` under Plugins. Your own [menu file](your-own-config.md) can hide or rename them.
- **Themes**, in the theme picker while the plugin is on. They never replace a theme you have. If you turn the plugin off while you use its theme, your colors stay until you pick another one.
- **Timed tasks**, such as a reminder in the morning. `bxos plugins show NAME` lists them.

## When a plugin misbehaves

- A click that fails shows the error in the panel. The plugin stays on.
- Five failures in a minute turn the plugin off, with a notification. Turn it on again with `bxos plugins enable NAME --yes`.
- `bxos plugins` shows the reason when a plugin is off or did not start.

Write your own: [Write a plugin](../developer/plugins.md).
