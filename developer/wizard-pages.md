---
title: Wizard pages
order: 7
summary: Add a question to the setup wizard, turn the answer into a step, and replay it with --answers.
---

# Wizard pages

You will add one yes/no question to the setup wizard and make it run a command. The wizard only asks and saves answers. `bxos init` turns the answers into ordinary commands.

## Files you touch

| File | What for |
|---|---|
| `src/resources/wizard/pages-demo.json` | The install wizard's pages and questions (JSON): system, packages and files. |
| `src/resources/wizard/pages-welcome.json` | The pages of the Welcome setup panel (`bxos/setup`, first login): what you see and tune on your desktop. |
| `src/bxos/InitPlan.bx` | Turns an answer into a step: the command to run. |
| `tests/init_plan_test.bxs` | Checks the step for your answer. |
| `tests/wizard_app_test.bxs`, `tests/wizard_view_test.bxs` | Wizard logic and screens, run when you change page behaviour. |

## Install wizard or welcome wizard?

`bxos init` runs before the first login, so it can only do what needs no running desktop. Put a question in `pages-demo.json` when its step installs, writes files or sets up a tool. Put it in `pages-welcome.json` when the user should see the result on the desktop (theme, desktop feel, input extras, AI) or when the step needs Noctalia or Hyprland to be running. A question id must be in only one of the two files.

Then tell `InitPlan` which stage the step belongs to: add its id to `welcomeStepIds()` (an id that ends in a dash, like `wallpaper-pack-`, matches every step that starts with it). `InitPlan.plan( answers, current, stage )` returns the `"install"` steps, the `"welcome"` steps, or `"all"`. Packages a welcome answer needs go in the `welcome-apps` step, which runs first in the welcome stage. A page that only changes how the desktop looks can be applied the moment it is left: add its step ids to `livePages()` in `Welcome.bx`.

## How an answer travels

This diagram shows the path from a question to a command, and how the saved answers come back.

```mermaid
flowchart LR
  A["pages-demo.json + catalog pages"] --> B["bxos init: wizard"]
  B --> C["answers.json, saved"]
  C --> D["InitPlan: answers to steps"]
  D --> E["ordinary bxos commands"]
  C -. "next run, or --from, --answers" .-> B
```

The wizard itself (`bxos wizard`) changes nothing on the machine. Saved answers live in `~/.config/bxos/answers.json` (mode 600, no secrets).

## Steps

1. Add the question to the page it belongs to in `src/resources/wizard/pages-demo.json`, in that page's `questions` list. A yes/no question:

   ```json
   {
     "type": "confirm",
     "id": "stay_awake",
     "label": "Stay awake while plugged in",
     "default": false,
     "help": "The screen and the machine stay on while on mains power. Change it later from the BxOS menu."
   }
   ```

   The `id` is the answer key: it must be unique across all pages. Question types:

   | Type | Answer is | Extra keys |
   |---|---|---|
   | `choice` | a string | `options` (`value`, `label`, `description`, optional `group`) |
   | `multi` | an array of strings | `options` |
   | `text` | a string | `placeholder`, `emptyLabel` (the review's text when it is empty, default "not set") |
   | `secret` | "stored" once the sink took it, never the value | `env`, `placeholder`, `storedLabel` (default "stored in your keyring"), `emptyLabel` |
   | `number` | a number | `min`, `max` |
   | `confirm` | true or false | none |
   | `info` | no answer, just text | `label`, `help` |

2. Turn the answer into a step in `src/bxos/InitPlan.bx`, next to the similar ones. Nothing runs that the user did not choose, so an unanswered question must add no step. Look at `night_shift` there for the pattern:

   ```boxlang
   if ( pick( a, "stay_awake", false ) ) out.steps.append( { id: "stay-awake", title: "stay awake while plugged in", argv: [ "bxos", "toggle", "stay-awake" ], optional: true } );
   ```

   `argv[1]` of `"bxos"` means this program. `optional: true` means a failure is skipped instead of stopping the run.

3. Add a test in `tests/init_plan_test.bxs` (it follows the `power_setup` check):

   ```boxlang
   testkit.check( "stay_awake adds its step", cmd( ip.plan( { stay_awake: true } ), "stay-awake" ) == "bxos toggle stay-awake" );
   testkit.check( "no answer, no step", ip.plan( {} ).steps.len() == 0 );
   ```

## See it working

```bash
scripts/dev-build.sh
dist/bxos wizard --demo --out /tmp/answers.json     # your question is on its page
dist/bxos init --print-answers                      # includes stay_awake
echo '{"stay_awake": true}' > /tmp/a.json
dist/bxos init --answers=/tmp/a.json --dry-run      # the plan has your step
```

## Replay answers

| Command | Does |
|---|---|
| `bxos init --from=FILE` | Opens the wizard filled with the answers in FILE. |
| `bxos init --answers=FILE --yes` | Runs the answers without asking (`--dry-run` prints the plan). |
| `bxos init --export=FILE` | Copies your saved answers to take to another machine. |
| `bxos init --print-answers` | Prints the saved answers (`--from-system` adds what the machine has). |
| `bxos wizard --pages=P.json --answers=A.json --out=O.json` | The bare wizard with your own pages. |

An answer for a question this version does not ask is ignored.

## Test it

```bash
(cd src && matchbox ../tests/init_plan_test.bxs)
(cd src && matchbox ../tests/wizard_app_test.bxs)
(cd src && matchbox ../tests/wizard_view_test.bxs)
bash tests/wizard-test.sh dist/bxos       # end to end in a pseudo-terminal
bash tests/init-test.sh dist/bxos
```

## Common mistakes

- A duplicate question `id`: the second hides the first in the answers.
- A step that runs when nothing was answered. Use `pick( a, "id", false )` so a missing answer does nothing.
- An answer that is saved but no command uses: add it to `pendingKeys()` in `InitPlan` so the user is told.
- Putting app choices in the JSON by hand: the Customize pages per catalog group are generated from the catalog (`AppPages`). See [Add an app](add-an-app.md).

## Advanced

### Conditions

Any question may carry `"when": { "id": "other_question", "in": ["a", "b"] }` or `"equals": "a"`. It is shown only while that answer matches, and a hidden question is left out of the review and the answers file. `"when": { "any": [ {...}, {...} ] }` lists conditions where one is enough. A question with `"hidden": true` is never shown, it only carries a value (what the system detected) that other `when`s read, like `input_detected` on the Input page.

A whole page may carry `when` too: it is skipped by Next and Back and left out of the sidebar, step count, review and result.

### The wizard program

The wizard is a full-screen terminal form written in BoxLang on MatchBox's terminal canvas. It needs a 76x24 terminal. Exit codes: 0 answers written, 130 cancelled (nothing written), 2 usage, 4 unreadable pages or answers file.

| Class | Does |
|---|---|
| `WizardApp` | State and key handling, no drawing (unit tested). |
| `WizardView` | Draws a frame and records click regions. |
| `Wizard` | The run loop: events in, frames out. |
| `WizardCmd` | The `bxos wizard` command. |
| `WizardData` | The built-in pages (a resource). |

Keys: Up/Down (or j/k) move, Space selects, Enter finishes the question, Left/Right change a number, Tab or PageDown next page, Esc or Shift-Tab previous, Ctrl-C cancels. Clicks select options and jump to visited steps.

Record the wizard for the docs with `python3 tools/record-wizard.py --bin dist/bxos --out /tmp/rec` (needs Pillow, pyte and ffmpeg).

Next: [Add a command](add-a-command.md), [Tests](tests.md).
