---
title: Local AI
order: 2
summary: Models that run on your machine with llama.cpp, picked for your hardware, with OpenAI and Anthropic compatible APIs.
---

# Local AI

Use this page to run AI models on your own machine. BxOS looks at your hardware, offers the models that fit, downloads them, checks that they answer, and serves them all from one server. Nothing leaves your machine.

## Try it

```bash
bxos ai setup --yes              # the balanced pick and the embedding model
bxos ai ask "What is BoxLang?"
bxos ai status                   # hardware, engine, server, active model, models
```

![The AI page of the Control Center](../../assets/screenshots/ai-page-model.webp)

<video src="../../assets/clips/ai-cli.webm" poster="../../assets/screenshots/ai-pull.webp" autoplay loop muted playsinline width="100%"></video>

```mermaid
flowchart LR
  A["Your hardware"] --> B["Picks that fit"]
  B --> C["Download and verify"]
  C --> D["llama.cpp server 127.0.0.1:8089"]
  D --> E["Agents and apps"]
  D --> F["bxos ai ask"]
```

The diagram shows the path from your hardware to a model that apps and agents can call.

## Set it up

The wizard asks on its AI page (now or later). Later works the same way:

```bash
bxos ai setup                    # the plan: engine, models, server
bxos ai setup --yes              # the balanced pick and the embedding model
bxos ai setup --picks=all --tune --yes
```

`setup` installs llama.cpp when it is missing, downloads the models, starts the server, asks each model a test question and, with `--tune`, tunes them for your machine.

## Use it from your apps

Any app or agent that speaks one of these APIs can use your models:

| API | Address |
|---|---|
| OpenAI (chat, completions, tools) | `http://127.0.0.1:8089/v1` |
| Anthropic (messages) | `http://127.0.0.1:8089/v1/messages` |
| Embeddings | `http://127.0.0.1:8089/v1/embeddings` |

## See what fits

```bash
bxos ai hardware
bxos ai models recommend          # up to three picks for this machine
bxos ai models recommend --all    # everything that fits
```

BxOS works out a **budget** for models: the memory of a dedicated graphics card minus 1 GB, or half of your RAM when the graphics share it. From the budget it offers up to three chat models:

| Pick | What it is |
|---|---|
| **balanced** (the default) | the best score among models that answer in about 3 seconds |
| **fastest** | the quickest model that still does well |
| **capable** | the best score that fits |

Each model in BxOS's catalog was tested by BxOS on 20 tasks (following instructions, tool calls, JSON, reasoning); the score is shown next to it. Models BxOS has not tested are listed with `--all` but never picked. A small embedding model (EmbeddingGemma 300M) comes with every setup, for search over your own files.

## Get, switch and test models

```bash
bxos ai models                    # what you have, the active one marked
bxos ai models pull gemma-4-e4b qwen3.5-0.8b --yes
bxos ai models use qwen3.5-0.8b   # the active chat model
bxos ai models test               # ask each one a question, timed
bxos ai models tune --yes         # benchmark threads, batch size, flash attention
bxos ai models remove qwen3.5-0.8b --yes
```

Downloads run up to three at a time, continue where they stopped after an interruption, and are checked against the checksum in BxOS's catalog before they are used. A file that does not match is kept as `.part` and never served.

**Tune** runs llama.cpp's benchmark on each model (about a minute) with different thread counts, batch sizes and flash attention, and keeps the fastest settings for your machine. You can skip it at setup and run it any time.

## Discover more models

```bash
bxos ai discover                  # staff picks for this machine, then the most downloaded GGUF models
bxos ai discover qwen --fits      # search Hugging Face; only what fits here
bxos ai models pull hf:bartowski/SmolLM2-1.7B-Instruct-GGUF --yes
```

**Staff picks** are the models BxOS tested, picked for your hardware. The rest come from Hugging Face and are marked as not tested by BxOS. For each repository BxOS picks one file (a 4-bit quant first), shows its size and whether it fits, and checks the download against the SHA-256 that Hugging Face publishes. Only language models are listed (text, text with images, embeddings).

<video src="../../assets/clips/ai-discover-tui.webm" poster="../../assets/screenshots/ai-page-search.webp" autoplay loop muted playsinline width="100%"></video>

## Download in the background

```bash
bxos ai models pull gemma-4-e4b qwen3.5-4b --background --yes
bxos ai downloads                 # each one's share, queued, checking, done or failed
bxos ai downloads cancel qwen3.5-4b
bxos ai downloads clear           # forget the finished ones
```

Three download at a time; the rest wait in the queue. A background pull keeps going when you close the terminal or the Control Center.

## Work on selected text

Select text anywhere and press **Super+Alt+E**: a panel shows the text on the left and six actions on the right: Summarize, Rewrite clearly, Fix spelling and grammar, Explain, Translate (Left and Right change the language) and Draft a reply. Enter runs the action, the result appears below, and F2 copies it. F4 switches the text between the selection and the clipboard. Without Noctalia the key opens a menu instead and the result goes to the clipboard and a notification.

```bash
bxos ai text summarize                      # the selection, else the clipboard
bxos ai text translate --lang=Spanish
bxos ai text fix --text="teh cat" --to=stdout
bxos ai text menu
bxos ai text source --json                  # the text the panel would work on, and the actions
```

## Point coding agents at your model

```bash
bxos ai link                              # which agents use the local server
bxos ai link opencode --yes               # add BxOS's server to OpenCode
bxos ai link opencode --default --yes     # and make the active model its default
bxos ai link crush --yes
bxos ai link opencode --off --yes
```

Only BxOS's own part of each agent's config is written (a provider called `bxos`); everything else stays, and the old file is kept as `.bxos-backup`. OpenCode gets a provider in `~/.config/opencode/opencode.json` with your chat models; Crush gets a `llamacpp` provider block in `~/.config/crush/crushrc` and finds the models itself. A config with comments (JSONC) is not rewritten. While the server listens on your network it needs an API key, so agents are linked only while it listens on 127.0.0.1.

## In the Control Center and the bar

The **AI** page of the Control Center (`bxos tui ai`) shows your machine, the engine, the server, your models and the picks you do not have yet. `Enter` downloads a pick or makes a model active, `t` tests, `u` tunes, `h` opens the model on Hugging Face, `x` removes it, `p` asks a question and `s` sets everything up.

**Discover** (`bxos tui ai-discover`) shows downloads in progress, the staff picks and Hugging Face: `/` searches, `Enter` queues a download, `c` cancels one, `h` opens the model on Hugging Face. **Agents** (`bxos tui ai-agents`) lists your coding agents: the default one, which use the local server (`l` switches), their sessions; `Enter` starts a session and `d` makes one the default. On the AI page, `b` runs the bench on the model under the cursor.

The bar's Agents panel has a **Local** tab: the server with Start and Stop, your models with Use, downloads in progress, and a box to try a question.

## Advanced

### The engine

```bash
bxos ai engine                    # installed? which build?
bxos ai engine install --yes      # the official installer (llama.app)
bxos ai engine install --source=aur --yes   # Arch: llama.cpp-vulkan-bin
bxos ai engine update --yes
```

The official installer checks your machine and installs the matching build: CUDA on NVIDIA, ROCm on AMD cards, Vulkan for other graphics, or the CPU build. It goes to `~/.local/bin/llama`.

### The server

```bash
bxos ai serve                     # running? where?
bxos ai serve start
bxos ai serve stop
bxos ai serve --listen=0.0.0.0 --yes   # also on your network
```

The server is a user service (`bxos-ai.service`) running llama.cpp in router mode: every model you downloaded is available by its id, loaded when it is first asked for. Listening on your network (`0.0.0.0`) needs an API key: BxOS makes one, shows it once and keeps it in `~/.config/bxos/ai-api-key` (only you can read it). Send it as `Authorization: Bearer KEY`.

### How well a model does here

```bash
bxos ai bench                     # the active model
bxos ai bench qwen3.5-0.8b
```

`bench` runs BxOS's 20 tool-calling tasks (setting a theme, a reminder, an agenda, installing an app, two actions at once, and requests that need no tool) against your own server and reports the score, the median reply time and the tasks it missed. These are the same tasks behind the scores in BxOS's catalog, so you can compare a model you found on Hugging Face with the tested ones. The result is kept with the model and shown in `bxos ai models`.

You can also pull a specific quant: `bxos ai models pull hf:OWNER/REPO/FILE.gguf --yes`.

### Files

| File | What it holds |
|---|---|
| `~/.local/share/bxos/models/` | the model files |
| `~/.config/bxos/ai.json` | your models, the active one, tuned settings, measured speed, where the server listens |
| `~/.config/bxos/ai-models.ini` | the server's model list, written from `ai.json` |
| `~/.config/systemd/user/bxos-ai.service` | the server |
| `~/.local/state/bxos/ai-downloads/` | the download queue, one record per model |

Other local AI apps (LM Studio, Jan, Ollama and others) are still in the app catalog if you prefer them.

Next: [BoxLang agents](boxlang-agents.md) · [MCP and privacy](mcp-and-privacy.md) · [AI agents and skills](agents.md)
