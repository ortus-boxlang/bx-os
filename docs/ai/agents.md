---
title: AI agents and skills
order: 1
summary: Coding agents, API keys in your keyring, and skills shared by every agent.
---

# AI agents and skills

Use this page to install and launch coding agents, keep their API keys safe and share skills between them.

## Try it

```bash
bxos ai list
bxos ai default claude-code --yes
bxos ai launch                   # the default agent, with its keys loaded
```

![The Agents page of the Control Center](../../assets/screenshots/ai-agents.webp)

## Install and launch agents

BxOS installs and launches coding agents (Pi, Claude Code, Codex, Gemini CLI, OpenCode, Kilo Code, GitHub Copilot CLI, Cursor Agent, Amp, Crush, Goose, Kiro, Qwen Code, Grok Build) and orchestrators.

```bash
bxos ai list
bxos ai default claude-code --yes
bxos ai launch                   # the default agent, with its keys loaded
bxos ai shell                    # a pull-down terminal (Super+`)
bxos ai session start            # a persistent tmux session
```

Give any of them BxOS's own tools, and see what leaves your machine: [MCP and privacy](mcp-and-privacy.md).

## Keep API keys safe

```mermaid
flowchart LR
  A["bxos secrets set"] --> B["Desktop keyring"]
  B --> C["bxos secrets run"]
  B --> D["bxos ai launch"]
  C --> E["Your command"]
  D --> F["Your agent"]
```

The diagram shows how a key goes from you into the keyring and only then into the program that needs it.

Keys are stored in your desktop keyring (BxOS installs one if you have none), never in files or shell history.

```bash
bxos secrets set ANTHROPIC_API_KEY     # typed hidden
bxos secrets list
bxos secrets run ANTHROPIC_API_KEY -- some-command
```

Each key is marked as an AI key or another kind, and agents declare which providers they accept (OpenCode can use several). Exporting keys globally is opt-in. Move keys between machines with `bxos secrets export` (encrypted with age).

## Use skills with every agent

**Skills** are small `SKILL.md` files that teach an agent how to do one thing well. BxOS stores them once in `~/.agents/skills` and links each one into the skills folder of every agent you have (Claude Code, Codex, Gemini CLI, OpenCode). A folder of your own with the same name is never replaced.

```bash
bxos skills install bxos boxlang matchbox --yes
bxos skills status
bxos skills search matchbox            # the skills.boxlang.io hub
bxos skills update --yes
```

The hub ([skills.boxlang.io](https://skills.boxlang.io)) audits every skill. A skill that failed its audit is refused. Skills are optional in the wizard (AI page).

## Go local

BxOS runs models on your machine with llama.cpp, picked for your hardware, with OpenAI and Anthropic compatible APIs on `127.0.0.1:8089`. Start with `bxos ai setup`. See [Local AI](local-ai.md).

Your own agents, built with bx-agents (Boxy and the rest), run in the background with `bxos ai agents`. See [BoxLang agents](boxlang-agents.md).

## Advanced

### Skills BxOS knows

| Name | What it is |
|---|---|
| `bxos` | Five skills about BxOS itself, shipped inside the program |
| `boxlang` | BoxLang language fundamentals, from the hub |
| `matchbox` | The MatchBox runtime, from the hub |

Install one from the hub by its path:

```bash
bxos skills install ortus-boxlang/skills/boxlang-developer~language-fundamentals --yes
```

Next: [Local AI](local-ai.md) · [BoxLang agents](boxlang-agents.md) · [MCP and privacy](mcp-and-privacy.md)
