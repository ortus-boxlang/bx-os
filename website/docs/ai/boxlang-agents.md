---
title: BoxLang agents
order: 3
summary: Your own AI agents built with bx-agents, on your local model or any provider, running in the background and one key away.
---

# BoxLang agents

[bx-agents](https://bxagents.ai) builds AI agents in BoxLang: an `Agent.yml`, instructions, tools, skills, routines, a web chat and a terminal chat. It has its own full command line, `bxAgents`. BxOS installs it, keeps your agent projects in one folder, runs each agent in the background, and points them at your [local model](local-ai.md) when you want.

## Try it

```bash
bxos ai agents install --yes      # bx-agents, once
bxos ai agents setup --yes        # makes ~/Agents/Boxy, starts it, makes it your default agent
bxos ai agents ask how is my battery
```

<video src="/assets/clips/boxy-cli.webm" poster="/assets/screenshots/boxy-cli.webp" autoplay loop muted playsinline width="100%"></video>

```mermaid
flowchart LR
  U["You"] --> B["Boxy agent"]
  B --> M["Local model or provider"]
  B --> T["BxOS tools"]
  T --> A{"Changes something?"}
  A -->|"yes"| Q["You approve or reject"]
  A -->|"no"| R["Runs and answers"]
  Q --> R
```

The diagram shows how a request to Boxy turns into a BxOS command, with your approval before any change.

## Talk to Boxy

Boxy is BxOS's own agent: it knows this machine. Ask it how the battery is doing, what is on your agenda, to switch to a dark theme, add a reminder, install an app, start a database or take a screenshot. The setup wizard offers both steps above on its AI page. Then:

| Keys or command | What |
|---|---|
| `Super+Period` | a chat with your default agent (Boxy) in a terminal |
| `Super+Shift+Period` | its web page |
| `bxos ai agents chat` | the chat in this terminal |
| `bxos ai agents ask how is my battery` | one question, the answer printed |

![The BoxLang agents page of the Control Center](../../assets/screenshots/ai-boxlang-page.webp)

## Approve what it changes

Every tool that changes something waits for your OK: Approve, Reject, or approve for the rest of the conversation, in the chat, on the web page or in the bar. From a terminal:

```bash
bxos ai agents ask switch to the dawn theme
# Boxy wants to run theme_set {"theme":"dawn"}
bxos ai agents approve bxos-1f2e3d4c5b6a      # or: reject
bxos ai agents pending                        # what is waiting now
```

On the desktop, what waits shows in the Boxy panel (Super+Alt+B) and the bar's Boxy tab until you answer it, also when you asked by voice or the answer took long. A conversation holds one request at a time: when Boxy asks for something new in it, the panel says the earlier one will not run. A restart of Boxy drops what was waiting, and the panel says so.

Its tools run BxOS's own commands, so it can do only what BxOS does, through the same plans and checks. Other agents and editors can use the same tools: `bxos mcp link --yes` (see [MCP and privacy](mcp-and-privacy.md)).

## Make your own agent

```bash
bxos ai agents new Boxy                    # bx-agents' own wizard, in ~/Agents/Boxy
bxos ai agents new Boxy --model=openai-compatible/qwen3.5-0.8b --no-wizard
bxos ai agents                             # your agents: running or not, the address, the default one
```

<video src="/assets/clips/ai-agents-cli.webm" poster="/assets/screenshots/ai-agents-cli.webp" autoplay loop muted playsinline width="100%"></video>

`new` runs `bxAgents new` in your projects folder, so every question and flag is bx-agents' own. You can make one anywhere else with `bxAgents new` and tell BxOS about it: `bxos ai agents add ~/work/shop-support`.

Boxy is your project in `~/Agents/Boxy`: change its instructions (`instructions.md`) or its tools (`tools/BxOS.bx`), and `bxos ai agents start Boxy` rebuilds it. Its settings are in `Agent.yml`, which BxOS ships: run `bxos ai agents setup --yes` to bring the shipped files up to date (a copy of each file you changed is kept in `~/Agents/Boxy/backups/`).

Your own choices, such as the model, go in `~/.bxagents/Boxy/Agent.yml`, which wins over the shipped file. Change them with `bxos boxy model`, `bxos boxy settings` or `bxAgents settings`, and go back to the shipped values with `bxos boxy settings advanced reset --yes`. If your Boxy still has an `Agent.bx` from an older BxOS, remove `~/Agents/Boxy` and run setup again.

## Run agents in the background

```bash
bxos ai agents start Boxy      # builds it, then serves it on 127.0.0.1
bxos ai agents open Boxy       # its web page
bxos ai agents status Boxy
bxos ai agents stop Boxy
bxos ai agents default Boxy    # the agent your keyboard shortcut opens
```

Each agent runs as a user service (`bxos-agent-boxy.service`) on its own port, from 8790 up, and only on this machine. Routines and gateways run while it does. Its log: `journalctl --user -u bxos-agent-boxy.service`.

The **BoxLang agents** page (`bxos tui ai-boxlang`) lists your agents: `Enter` opens the chat in a new terminal, `o` the web page, `s` starts or stops it, `d` makes it the default, `l` shows its log and `i` installs or updates bx-agents.

The bar's Agents panel has a **Boxy** tab, for your default agent: Start or Stop, Chat, its web page, a box to ask it something with Approve and Reject when it wants to change something, and its new skills to review. The **BoxLang** tab lists every agent with Chat, its web page and Start or Stop.

## Review the skills it saves

After a task that took real steps, Boxy (or any agent) can save a skill, its own notes on how to do it again. bx-agents asks you to approve each save in the chat. BxOS flags the ones you have not reviewed since, and the bar shows how many:

```bash
bxos ai agents skills                       # Boxy's own skills: new or reviewed
bxos ai agents skills show morning-check    # read one
bxos ai agents skills approve morning-check # mark it reviewed (--all for every one)
bxos ai agents skills remove morning-check --yes
```

A skill stays active while it waits for your review. When the agent saves over one you reviewed, it is flagged again. Another agent: `bxos ai agents skills NAME ...`.

## Advanced

### What Boxy can do

| Area | Tools |
|---|---|
| This machine | status, updates waiting, battery and power profile, Wi-Fi, Bluetooth, sound, displays, backups |
| The look | the themes and switching them, light or dark, night light, do not disturb, staying awake, brightness, the power profile |
| Plans | the agenda from your calendars, reminders, the time zone |
| Apps | searching the catalog, installing and removing apps, finding a shortcut |
| Capture | a screenshot, a screen recording |
| Development | your databases and virtual machines (start and stop them), the local AI models |
| System | updating the system (a snapshot first), locking the screen, backing up your files now |

### A model that fits

Boxy has 36 tools. A very small model (Qwen3.5 0.8B) handles plain requests (list the themes, turn on the night light, a reminder in 30 minutes) but now and then proposes a change you did not ask for; the approval catches it. A 4B model (Qwen3.5 4B) answered every test request right. Pick a bigger one with `bxos ai models recommend` and `bxos ai models use ID`: the `bxos` profile follows. On a computer without a graphics card the first answer can take a minute or two, so the `bxos` profile gives the model 300 seconds.

### Install and update bx-agents

```bash
bxos ai agents install             # the plan
bxos ai agents install --yes       # the latest snapshot (the default for now)
bxos ai agents install --stable --yes
bxos ai agents update --yes        # the newest again, and restart the agents that run
```

bx-agents is installed for your whole machine with `bx-module` (into `~/.boxlang/modules`), like any BoxLang module. Install also offers your local model to every agent.

### Every bxAgents verb works

```bash
bxos ai agents Boxy chat                  # the terminal chat
bxos ai agents Boxy invoke --message="What is on my calendar today?"
bxos ai agents Boxy routines list
bxos ai agents Boxy skills find calendar
bxos ai agents Boxy logs agent
```

`bxos ai agents NAME VERB ...` is `bxAgents VERB --projectRoot=PROJECT ...`, with your words passed on exactly as you typed them. `bxAgents --help` lists the verbs.

### Your local model profile

Install writes a `bxos` profile into your bx-agents settings (`~/.bxagents/Agent.yml`): your active local model at BxOS's server. An agent uses it with one line in its `Agent.yml`:

```yaml
profile: bxos
```

When you change the active model (`bxos ai models use ID`), the profile follows. Only BxOS's own marked block in that file is written; your other settings stay. `bxos ai agents profile --off` removes it.

### Where things are

| What | Where |
|---|---|
| Your agent projects | `~/Agents/NAME` (`bxos ai agents dir PATH` moves the folder, `BXOS_AGENTS_DIR` overrides it) |
| Each agent's data: chats, notes, files, skills, logs | `~/.bxagents/NAME`, bx-agents' own place, outside the project, so a build never touches it |
| Your bx-agents settings, for every agent | `~/.bxagents/Agent.yml` |
| BxOS's list: ports, the default, projects added by path, the skills you reviewed | `~/.config/bxos/agents.json` |
| The service of each agent | `~/.config/systemd/user/bxos-agent-NAME.service` |

Each agent keeps its data by its name, so two agents can not share a name.

To back up your agents, keep `~/Agents` and `~/.bxagents`. `bxos ai agents Boxy backup` makes a zip of one agent's data.

Next: [Local AI](local-ai.md) · [MCP and privacy](mcp-and-privacy.md)
