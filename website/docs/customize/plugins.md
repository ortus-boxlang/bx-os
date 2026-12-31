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
2. Boxy reads the code and says in plain words what it does. Boxy uses the model on this computer (`bxos ai setup --yes`), so the code is not sent anywhere. Without a model the report says that Boxy did not review the plugin.
3. The stricter result counts. Boxy can block a plugin, never approve one.

| Result | What happens |
|---|---|
| Looks fine, Be careful | You read the reasons and decide with `--yes` |
| Dangerous | Blocked. Only `bxos plugins enable NAME --force --yes` turns it on |

The review lowers the risk. It does not prove that a plugin is safe, and BxOS does not enforce the permissions while a plugin runs. A review belongs to exactly the files it read: change one and the plugin does not start until it is reviewed again.

## Every day

| You want to | Command |
|---|---|
| See what is installed and whether it runs | `bxos plugins` |
| See what one contains and may use | `bxos plugins show NAME` |
| Change a setting | `bxos plugins settings NAME KEY VALUE --yes` |
| See what is new, then update | `bxos plugins update`, then `bxos plugins update --yes` |
| Turn one off | `bxos plugins disable NAME --yes` |
| Remove one | `bxos plugins remove NAME --yes` (add `--settings` to forget its settings too) |

Nothing updates by itself.

## When a plugin misbehaves

- A click that fails shows the error in the panel. The plugin stays on.
- Five failures in a minute turn the plugin off, with a notification. Turn it on again with `bxos plugins enable NAME --yes`.
- `bxos plugins` shows the reason when a plugin is off or did not start.

Write your own: [Write a plugin](../developer/plugins.md).
