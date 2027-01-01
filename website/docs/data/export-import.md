---
title: Move to another machine
order: 6
summary: Export your settings, answers and keys, and import them elsewhere.
---

# Move to another machine

Use this page to carry your BxOS settings, wizard answers and keys to a new machine.

> To bring over everything at once, with your apps, plugins, themes and files, use [Restore your machine](backups.md#restore-your-machine).

## Try it

```bash
bxos settings export my-settings.tar.gz
bxos settings import my-settings.tar.gz --yes
```

```mermaid
flowchart LR
  A["Old machine"] --> B["settings export"]
  A --> C["secrets export (encrypted)"]
  B --> D["New machine"]
  C --> D
  D --> E["settings import"]
  D --> F["secrets import"]
```

The diagram shows that settings and keys travel as two separate files.

## Move your settings

Export bundles `~/.config/bxos` (answers, shortcuts, runner and update settings) **without secrets, backups or state**. Import backs up each existing file as `NAME.bak-STAMP` first and refuses archives with paths outside `bxos/`.

## Move your keys

Keys travel separately and encrypted:

```bash
bxos secrets export
bxos secrets import
```

## Set up a new machine from answers only

To set up a new machine without touching the old one, export only the wizard answers, then use them there:

```bash
bxos init --export answers.json
bxos init --from answers.json                  # on the new machine
bxos init --answers answers.json --yes         # or unattended
```

## Advanced

Your files are not part of an export. To move those, use [Backups](backups.md): `bxos backup export config ID --to=FILE` writes a config snapshot as one file, and `bxos backup data restore ID --to=DIR` restores your files from a place.

Next: [Backups](backups.md) · [AI agents and skills](../ai/agents.md)
