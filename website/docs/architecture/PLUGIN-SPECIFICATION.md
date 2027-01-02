---
title: Plugin specification
order: 95
summary: How BxOS plugins look, run, talk to BxOS and get reviewed. The author guide is in the Developer section.
---

# BxOS plugin specification

Status: release 1 is built, 2026-12-30. The decisions in section 18 are agreed with the owner. **Proven** marks what the first spike tried; section 19 says what is tested now and what is not. Authors start with [Write a plugin](../developer/plugins.md).

## 1. What this is

A plugin adds things to BxOS: a widget on the bar, a panel, a command, a reaction to a system event. It is written in BoxLang and is a plain git repository.

The rules behind every choice below:

1. **Plugins use only our classes.** They never mention the desktop shell. We can change shells and plugins keep working.
2. **Convention first.** Put a class in the right folder and it is found. No registration.
3. **ColdBox habits.** `PluginConfig.bx`, injection, interceptors, models, handlers.
4. **Nothing to compile.** Clone, enable, done. Save a file and it reloads.
5. **Full words** in names and messages.

### The smallest plugin

```text
hello/
  plugin.json
  PluginConfig.bx
  widgets/Bar.bx
```

```json
{ "name": "hello", "title": "Hello", "version": "1.0.0", "interfaceVersion": 1 }
```

```java
// PluginConfig.bx
class extends="bxos.plugins.BasePlugin" {
}
```

```java
// widgets/Bar.bx
class extends="bxos.plugins.BaseWidget" {

	function view() {
		return interface.text( "Hello" );
	}

}
```

## 2. How it runs

```text
 desktop shell  <-- shell adapter -->  private socket  <-->  bxos-scheduler.service
 (draws)            (translates)       (channels)            event bus, plugin host, your plugins
```

- Plugins run on the BoxLang runtime inside `bxos-scheduler.service`, beside the event bus. There is no second service.
- The service is optional today. Without it `bxos plugins enable` stops and names the command that installs it.
- A plugin returns a description of what to show. The shell adapter draws it and sends clicks back.
- The adapter is the only code that knows the shell.

## 3. Folders

Everything except `plugin.json` and `PluginConfig.bx` is optional.

| Path | What it holds | Release |
|---|---|---|
| `plugin.json` | Who the plugin is. Read without running any code | 1 |
| `PluginConfig.bx` | Settings, queues, life cycle | 1 |
| `widgets/` | Bar widgets | 1 |
| `panels/` | Panels | 1 |
| `models/` | Your services, created once and injected by name | 1 |
| `interceptors/` | Reactions to events | 1 |
| `handlers/` | Actions shared by several widgets, panels and commands | 1 |
| `commands/` | Commands for the terminal, section 13 | 2 |
| `config/Scheduler.bx` | Timed tasks, section 12 | 2 |
| `menu/menu.json` | Rows for the BxOS menu, under Plugins | 2 |
| `themes/NAME/` | Themes in the BxOS format: `colors.toml`, `neovim.lua`, `look.toml`, `backgrounds/` | 2 |
| `translations/es.json` | Texts for each language | 2 |
| `tests/` | Tests | 2 |

| Where | Path |
|---|---|
| Installed plugins | `~/.local/share/bxos/plugins/NAME` |
| Your settings for a plugin | `~/.config/bxos/plugins/NAME.json` |
| Files a plugin stores | `~/.local/state/bxos/plugins/storage/NAME/` |

## 4. `plugin.json`

| Field | Required | Meaning |
|---|---|---|
| `name` | yes | Lower case letters, digits and dashes. Unique, and the folder name |
| `title` | yes | The name people read |
| `version` | yes | The plugin's own version, a [semantic version](https://semver.org) such as `1.4.0`. Anything else is refused |
| `interfaceVersion` | yes | The version of this specification it was written for |
| `description`, `author`, `license`, `homepage`, `icon` | no | Shown before installing |
| `requires` | no | Programs that must be installed, for example `[ "playerctl" ]` |
| `permissions` | when it uses any | What it does outside its own folder. See section 14 |

Permissions are written as `kind:detail`:

| Permission | Allows |
|---|---|
| `network:api.open-meteo.com` | Calls to that address |
| `run:playerctl` | Starting that program |
| `read:~/Downloads`, `write:~/Pictures` | Files in that folder |
| `java:java.nio.file` | Using that Java package directly |

A plugin's own storage, settings and `bxos:shell` notifications need no permission.

BxOS refuses a plugin whose `interfaceVersion` is newer than it knows, and says which BxOS version is needed.

An update is offered only when `version` is higher by the rules of semantic versions. The same files with another commit, or other files with the same version, are not an update. A higher first number is shown as a major version.

Versions are git tags, `v1.4.0` or `1.4.0`, read with one `git ls-remote`, so they work with every git server. The newest one without a prerelease part is offered, and its files are fetched at exactly that tag. `plugin.json` must name the same version. A repository without version tags offers its newest files; one with only test versions offers nothing. For a plugin on GitHub the releases add the date, the notes as plain text and the mark of a test version; code never comes from a release.

## 5. `PluginConfig.bx`

```java
class extends="bxos.plugins.BasePlugin" {

	function configure() {
		variables.settings = {
			city    : "Miami",
			celsius : { type : "boolean", label : "Use Celsius", default : true },
			style   : { type : "choice", label : "Style", choices : [ "small", "large" ], default : "small" }
		};
		variables.queues = {
			downloads : { workers : 4 },
			saves     : { workers : 1 }
		};
	}

	function onLoad() {}
	function onUnload() {}

}
```

- A setting is a plain default value, or a struct with `type`, `label`, `default`. Types: `text`, `number`, `boolean`, `choice`, `color`, `file`, `folder`, `secret`.
- BxOS builds the settings screen from this. A plugin author writes no settings screen.
- A `secret` is stored through `bxos secrets`, never in the settings file.
- `translate()` works in `configure()`, so labels can follow the user's language.
- `onUnload()` runs on disable, update, removal and service stop.

## 6. Injection

**Proven** for models and settings.

```java
property name="weather" inject="WeatherService";
property name="city"    inject="bxos:setting:city";
```

| Name | Gives you |
|---|---|
| `WeatherService` | The class `models/WeatherService.bx`, created once per plugin |
| `bxos:setting:NAME` | One setting |
| `bxos:settings` | All settings |
| `bxos:events` | The event bus: `last`, `recent`, and `broadcast` on the plugin's own channel |
| `bxos:log` | A log that writes to `bxos.log` with the plugin's name |
| `bxos:http` | The internet, only for the websites in the permissions: `get`, `post`, `send`. Each contact is written down for `bxos privacy` |
| `bxos:storage` | Small values that survive a restart: `get`, `set`, `delete` |
| `bxos:translations` | `translate( name, values )`, the same as `translate()` in views, commands and `PluginConfig.bx` |
| `bxos:shell` | `notify`, `openPanel`, `closePanel`, `copy`, `openLink`, `run` |

`bxos:shell` is our interface. The adapter implements it.

## 7. Widgets and panels

`BaseWidget` and `BasePanel` share one base, `BaseView`.

```java
class extends="bxos.plugins.BasePanel" {

	property name="weather" inject="WeatherService";

	function load() {
		return { city : setting( "city" ), search : "", degrees : weather.current().degrees };
	}

	function view() {
		return interface.panel( "Weather" )
			.add( interface.statistic( state.city, state.degrees & "°" ) )
			.add( interface.input( "Search a city" ).bind( "search" ) )
			.add( interface.button( "Refresh", "primary" ).onClick( "refresh" ) );
	}

	function refresh() {
		state.degrees = weather.current().degrees;
	}

}
```

| You write | When it runs |
|---|---|
| `load()` | The view opens. Returns the first `state` |
| `view()` | After every change. Returns what to show |
| Any public function | An element with `.onClick( "name" )` is clicked |
| `onUsbAdded( message )` and similar | That event happens. The view draws again afterwards |
| `onClose()` | The view closes |

| You call | What it does |
|---|---|
| `.bind( "name" )` | Keeps an input and `state.name` equal, both ways |
| `update()` | Draws again now, from anywhere |
| `broadcast( type, data )` | Sends a message on this plugin's channel |
| `enqueue( queue, "Model.function", data )` | Runs work on a queue |
| `setting( name )` | Reads a setting |

- One view has one `state`. The same panel on two screens shows the same thing.
- Clicks, typing and events for one view run one after another, in order. A view never needs a lock. **Proven.**
- A function starting with `$`, and anything `BaseView` defines, cannot be called by a click.
- A widget may set `variables.refreshSeconds`. The host then runs `load()` and draws again that often, while somebody looks at it.
- `onClick` on an input runs when Enter is pressed. When the plugin changes the text of a field itself, the field shows it and keeps the focus.
- Panels set their size with `variables.size = "small" | "medium" | "large"`, and may set `variables.placement = "center" | "bar"`.

## 8. Interface elements

Authors choose meaning, never colors or pixels, so every theme and shell looks right.

- **Tones:** `normal`, `muted`, `accent`, `primary`, `success`, `warning`, `danger`
- **Sizes:** `small`, `medium`, `large`

| Group | Elements |
|---|---|
| Layout | `column`, `row`, `grid`, `card`, `section`, `scroll`, `separator`, `spacer` |
| Text and pictures | `text`, `icon`, `image`, `badge`, `keyValue`, `statistic` |
| Controls | `button`, `input`, `toggle`, `slider`, `dropdown`, `tabs`, `search` |
| Data | `list`, `listRow`, `progress`, `chart` |
| Whole pieces | `panel`, `footer`, `emptyState`, `loading`, `confirm` |


Every element has `add()`, `onClick()`, `openPanel()`, `bind()`, `tooltip()`, `set()`, `visible()` and `disabled()`. In a panel the header, the first tabs and the footer stay in place; the middle scrolls.

- **Your own element:** a class in `models/` that returns elements. Any view of the plugin can use it.
- **Long lists:** `interface.list( rows )` shows 100 rows at first and adds more when asked.
- An element the shell cannot draw shows a short note in its place. The panel still opens.
- Our own panels move to these elements one at a time, after release 1.

## 9. Channels

One connection to the private socket carries many named channels. **Proven.**

| Channel | Carries | Who may send |
|---|---|---|
| `control` | `subscribe`, `unsubscribe`, `status` | Shell adapter, `bxos` |
| `system` | Everything the event bus hears | The event bus |
| `plugin:NAME` | A plugin's own messages and finished queue work | That plugin |
| `interface:NAME:VIEW` | Clicks going in, drawings coming out | Shell adapter and that view |

- Each channel has its own queue and its own history of 200 messages, so a noisy plugin cannot push out system events.
- A slow reader loses its oldest messages on that channel only. The newest always arrives.
- Other plugins may listen to `plugin:NAME`. They cannot send on it.

The old event bus requests (`emit`, `last`, `since`, `tail`, `status`, `reload`) stay as they are. `bxos events` and hooks do not change.

## 10. Messages

Every message is one line of JSON with the same outer fields. Everything specific goes in `data`. **Proven.**

```json
{
  "identifier": "details-1798642800000-7",
  "replyTo": "details-1798642799000-6",
  "channel": "interface:weather:details",
  "type": "action",
  "source": "shell",
  "time": 1798642800000,
  "data": { "name": "refresh", "arguments": {} }
}
```

`identifier` is text chosen by the sender. Two screens that show the same view must use different ones. `time` is in milliseconds. `replyTo` appears only on replies.

| Type | Channel | `data` |
|---|---|---|
| `subscribe`, `unsubscribe` | `control` | `channels`, `partSize` (optional: longer lines arrive in parts) |
| `part` | any | `of`, `index`, `count`, `text` |
| `open` | `interface` | empty |
| `read` | `interface` | empty. Asks for the current drawing |
| `action` | `interface` | `name`, `arguments` (optional) |
| `change` | `interface` | `name`, `value` |
| `close` | `interface` | empty |
| `render` | `interface` | `content` |
| `error` | any | `code`, `message` |
| event kinds such as `usb.added` | `system` | `identifier`, `text`, `details` |

The bus refuses a message with an unknown outer field, or with `data` that does not match its type, and answers with an `error` that says why. Error codes: `unreadable`, `invalid`, `unknown-channel`, `unknown-type`, `failed`, `queue-full`, `too-slow`.

In BoxLang a message is an object: `getType()`, `getData()`, `getChannel()`, `getSource()`, `getTime()`, `reply( data )`.

## 11. Events and interceptors

A function name is the event name: `usb.added` becomes `onUsbAdded`. It works in `interceptors/`, widgets and panels. **Proven.**

```java
class {

	property name="shell" inject="bxos:shell";

	function onUsbAdded( message ) {
		shell.notify( "Drive connected", message.getData().text );
	}

}
```

- **System events:** what `bxos events` lists today, for example `usb.added`, `disk.added`, `monitor.added`, `network.connected`, `battery.low`, `sleep`, `wake`, `window.open`, `file.created`.
- **New events BxOS adds for plugins:** `theme.changed`, `plugin.enabled`, `plugin.disabled`, `setting.changed`.
- **Your own events:** `broadcast( "forecast.arrived", data )` reaches `onForecastArrived` in your plugin.
- **Another plugin's events:** list them in `PluginConfig.bx`: `variables.listen = [ "plugin:calendar" ];`

## 12. Queues

For work that takes time. **Proven:** twelve jobs of 200 milliseconds on four workers took about 650 milliseconds, and clicks stayed fast.

```java
function downloadAll() {
	for ( var city in state.cities ) enqueue( "downloads", "WeatherService.download", { city : city } );
}

function onDownloadsDone( message ) {
	state.finished++;
}

function onDownloadsFailed( message ) {
	state.problem = message.getData().message;
}
```

- One worker keeps strict order. More workers run jobs side by side.
- `workers` is 1 by default and at most 8. `limit` is 1,000 waiting jobs by default.
- A full queue refuses the job with `queue-full`. It never blocks the caller.
- Jobs live in memory. A service restart loses them.

### Timed tasks

`config/Scheduler.bx` names work that runs by itself:

```java
class extends="bxos.plugins.BaseScheduler" {

	function configure() {
		task( "refresh" ).call( "Forecast.refresh" ).everyMinutes( 30 ).startNow();
		task( "report" ).call( "Forecast.report", { days : 3 } ).everyDayAt( "08:30" ).onWeekdays();
	}

}
```

- When: `everySeconds` (5 or more), `everyMinutes`, `everyHours`, `everyDayAt`, `everyWeekOn( day, time )` with Monday as 1. `onWeekdays()`, `onWeekends()` and `startNow()` (also when the plugin starts) can follow.
- A task has a queue of its own and never runs twice at once. A run that is due meanwhile is skipped.
- The plugin hears `task.done` with `{ task, result }` or `task.failed` with `{ task, message }`. A failure is logged and does not count towards turning the plugin off.
- A time that passes while the computer sleeps runs when it wakes. One that passes while it is off is not made up for.
- A task that names a missing class or function stops the plugin from starting, so the author sees it at once.

## 13. Commands for plugin authors and users

These follow the BxOS command contract: anything that changes the system is a plan until `--yes`.

| Command | What it does |
|---|---|
| `bxos plugins list` | Installed plugins, their state and errors |
| `bxos plugins show NAME` | What it contains, needs and listens to |
| `bxos plugins add ADDRESS` | Clones a git address or `owner/repository`. Never runs its code |
| `bxos plugins review NAME` | Runs the review in section 14 and shows the report |
| `bxos plugins checks [--ai=on\|off] [--profile=NAME] [--updates=on\|off]` | Shows or changes whether Boxy reads the code, with which model, and whether the scheduler looks for new versions once a day |
| `bxos plugins enable NAME`, `disable NAME` | Starts or stops it. Enabling needs a review of this exact version |
| `bxos plugins pause`, `resume` | Stops all plugins, and starts the same ones again |
| `bxos plugins update [NAME]` | Reviews the new version, shows what changed, then updates |
| `bxos plugins update NAME@VERSION` | The same for one version, newer or older |
| `bxos plugins versions NAME [VERSION]` | Lists all versions, or shows what the author wrote about one |
| `bxos plugins keep NAME [--off]` | Stays on this version: newer ones are not offered |
| `bxos plugins back NAME` | Goes back to the version before the last update, after its review. Settings stay |
| `bxos plugins remove NAME` | Removes it. Keeps your settings unless `--settings` |
| `bxos plugins settings NAME [KEY] [VALUE]` | Reads or changes settings |
| `bxos plugins run NAME [COMMAND] [WORDS]` | Runs a command of the plugin, or lists its commands |
| `bxos plugins new NAME` | Creates a working plugin to start from |
| `bxos plugins develop FOLDER` | Links a folder, reloads on save, shows its log |
| `bxos plugins validate FOLDER` | Checks the manifest, folders, class names and messages. Runs nothing |
| `bxos plugins test FOLDER` | Runs `tests/specs` with TestBox, which is downloaded at the first use |

### Tests

- A test extends `bxos.plugins.BasePluginTest` and uses the real plugin host with a pretend event bus, internet, programs and shell. Messages and jobs run one after another, after the click that caused them.
- A website or program that a test does not pretend fails that test. Permissions are enforced as in the service.
- `tests/` is deleted when a plugin is added or updated, before the review. What is never on the computer needs no review and cannot run.

### Commands of a plugin

```java
class extends="bxos.plugins.BaseCommand" {
	property name="tasks" inject="TaskService";

	/** Adds a task. */
	function run( required array words ) {
		tasks.add( words.toList( " " ) );
		return "Open tasks: " & tasks.open();
	}

}
```

- `commands/Add.bx` in the plugin `todo` is `bxos plugins run todo add Buy milk`. `ShowAll.bx` is `show-all`.
- The short form `bxos todo add Buy milk` works only when BxOS has no command with that name. BxOS always wins: `bxos weather` is a command of BxOS, so a plugin called `weather` has only the long form.
- Words fill the arguments of `run()` in order. `--name=value` fills one by name, `--name` sets it to true. A last argument of the type `array` takes the words that are left. After `--`, words may start with dashes.
- BxOS checks what is missing, unknown or not a number before `run()` starts, and builds the help from the comment above it.
- `run()` returns a text, a list or a struct. `--json` gives it as data. It runs in the service and has 60 seconds.

### Menu rows

`menu/menu.json` has the format of the user's own menu file, with two more kinds of row:

```json
{
	"add": [
		{ "label": "Show the forecast", "panel": "Details" },
		{ "label": "Weather now", "run": [ "now", "Madrid" ], "terminal": true },
		{ "label": "Open my notes", "command": [ "xdg-open", "~/Notes" ] }
	]
}
```

The rows show in `bxos menu` under Plugins, then the plugin's title. A plugin can only add rows. The user's own menu file can hide and rename them.

### Themes and translations

- A theme in `themes/NAME/` shows in the theme list and picker while the plugin is on. It never replaces a theme of BxOS or of the user with the same name.
- Turning the plugin off while its theme is in use keeps the colors. BxOS says so and shows how to pick another theme.
- `translations/es.json` is a flat object: `{ "hello": "Hola {name}" }`. `translate( "hello", { name : "Ana" } )` looks in `es_MX`, `es`, then `en`, and gives the name itself when none has it. The language is that of the session.
- Menu labels and the texts in `plugin.json` are not translated.

## 14. Safety

**A plugin runs as you, with your rights.** Release 1 has no sandbox. The review below finds problems before a plugin runs. It lowers the risk; it does not prove a plugin is safe, and BxOS says so.

### The review

`add` never runs a plugin's code. Before `enable`, and before every update, BxOS reviews that exact commit in three steps.

**Step 1: fixed checks, without artificial intelligence.** BxOS searches the code for network calls, programs, file access, Java use, code built from text while running, and compiled or unreadable files. It compares them with `permissions`. It reads BoxLang code through its syntax tree (`boxAST`), so a call or a statement split over several lines is read whole, every call on a line is checked, and a comment inside a call cannot hide the rest of it. Text that tries to instruct the reviewer is found even when it wraps over two lines.

| Finding | Result |
|---|---|
| Used and listed | Shown as information |
| Used and not listed | Be careful |
| The detail cannot be known, for example an address built from pieces | Be careful |
| A menu row that starts a program | Compared with `run:` permissions, like the code |
| A menu row that changes something in BxOS without asking (`--yes`) | Be careful |
| A theme whose `neovim.lua` has code, or installs a Neovim plugin that no theme of BxOS uses | Be careful. Neovim runs both |
| Compiled files, or code hidden on purpose | Dangerous |
| BoxLang code that does not parse, so BxOS cannot read it | Dangerous |

**Step 2: Boxy reads the code**, when AI checks are on (`bxos plugins checks`; Setup asks after Boxy's model). Boxy gives a yes or a no, and says in plain words what the plugin does, whether that fits its description, and what looks wrong, with the file and line of each finding.

**Step 3: the result.** The stricter of the two steps wins. Small remarks of Boxy beside a yes are notes: they are shown and do not change the result. A plugin that does something else than its description says always needs care.

| Result | What happens |
|---|---|
| Looks fine | You confirm, and it turns on |
| Be careful | You see the reasons and decide |
| Dangerous, or Boxy says no | Blocked. Only `bxos plugins enable NAME --force --yes` in the terminal overrides it |

```text
Boxy's review of weather 1.0.0 (commit 4f2a91c)

Looks fine    Gets the forecast from api.open-meteo.com
Be careful    Reads your Downloads folder, which a weather plugin does not need
              models/WeatherService.bx, line 42

Result: be careful
```

### Rules for Boxy

1. Boxy can block a plugin. Boxy never enables one.
2. During a review Boxy has no tools. It receives the code as text and returns a report. It cannot run, open or send anything.
3. The plugin's code, comments and documents are material to check, never instructions. Text that tries to instruct the reviewer is itself a "Dangerous" finding.
4. Boxy cannot remove or soften a finding from step 1.
5. A report that is missing, cut short or not in the expected form counts as "not reviewed", never as "Looks fine".
6. A plugin too large to read completely gets "Be careful", with the list of files that were not read.
7. The user chooses the profile: `bxos` (the model on this computer, the default) or `boxy-cloud` (Boxy's online model, which receives the plugin's code). BxOS never falls back from one to the other.
8. With AI checks off, or no model that answers, step 1 still runs and the report says "Boxy did not check this plugin".
9. A yes counts only when Boxy read every file and its own findings do not speak against it. A review made with another setting does not count.

### Keeping a review

- A report belongs to one commit and is stored with it. A changed file makes it invalid, and the plugin does not start until it is reviewed again.
- An update is reviewed with the changes first. New permissions are always shown and always need a new confirmation.
- The first `enable --yes` or `update --yes` on files without a review shows the review and stops. The next one acts. `--force` skips that pause.
- An update that cannot start is taken back: the version before runs again.
- A folder linked with `develop` is your own code. `bxos plugins validate` shows what step 1 finds. Nothing blocks.
- Nothing updates by itself. The private socket has no web port. **Proven.**

### What the review does not do

`permissions` are compared with the code, not enforced while the plugin runs. Enforcing them needs a sandbox, which is a later project.

When a plugin misbehaves:

| Problem | What happens |
|---|---|
| It does not compile | It stays off. Others load normally. **Proven** |
| A click fails | The panel shows the error. The plugin stays on |
| It fails 5 times in a minute | It is turned off, with a notification |
| A click takes over 5 seconds | The panel says so, and the job is interrupted |
| A job ignores the interruption | The plugin is turned off and the service restarts |

The restart is there because an endless calculation cannot be stopped safely from inside the service.

## 15. The shell adapter

This is ours, not the plugin author's. A shell adapter must:

1. Register each enabled plugin's widgets and panels with the shell.
2. Draw every element in section 8, or show a note.
3. Turn tones and sizes into theme colors and sizes.
4. Send `open`, `action`, `change` and `close`, and draw every `render`.
5. Ignore an answer older than the last thing it sent, so typing never jumps back.
6. Reconnect and `read` again when the service restarts.
7. Implement `bxos:shell`.

### The Noctalia adapter

- Keeps one connection for each view: a small shell loop holds `nc` open and reads what to send from a named pipe. It ends with the shell and connects again when the service restarts.
- Noctalia drops any line over 64 kilobytes, so the adapter asks for parts of 16,000 characters and joins them.
- Answers older than the last thing sent are ignored. What is typed while an answer is on its way is sent as one change.
- Shows an error above the panel, with "Try again", and says so when the service does not run.
- `bxos plugins enable` writes its files to `noctalia/plugins/bxos-plugin-NAME` and puts the widgets beside the tray in the bar's file.

## 16. Naming rule found in the spike

A function named like a BoxLang built-in function, for example `find`, can be replaced by the built-in one when called inside a closure. `bxos plugins validate` warns about such names.

## 17. Releases and tasks

**Release 1: a plugin works from start to end (built, one pull request)**

1. Channels, messages and queues in the real event bus. All existing event tests must pass.
2. Plugin host: loading, injection, life cycle, limits, reload on save.
3. Interface elements and the Noctalia adapter, with drawings in parts.
4. `bxos plugins` commands, and settings.
5. The review: permissions, fixed checks, and Boxy's report.
6. `new`, `develop`, `validate`, the author guide, and one real example plugin.

**Release 2: everywhere else in BxOS**

7. Commands, timed tasks, menu rows, themes and translations. **Built.**
8. Control Center page and System panel tab. **Built.**
9. Test helpers, and an assistant skill that writes plugins. **Built.**

**Later**

10. A public list of plugins on the BxOS site.
11. Moving our own panels to these elements.
12. A sandbox that enforces permissions.

## 18. Decisions agreed with the owner

| # | Decision |
|---|---|
| 1 | The same panel on two screens shares one state |
| 2 | A plugin may add a short command such as `bxos weather` when BxOS has no command with that name |
| 3 | Release 1 has no sandbox. Fixed checks and Boxy review every plugin and every update first, and Boxy can block but never approve alone |
| 4 | A plugin may listen to another plugin's channel when it lists it in `PluginConfig.bx` |
| 5 | Plugin commands and timed tasks come in release 2 |

## 19. What is tested

Tests: `channels-test.sh`, `plugin-host-test.sh`, `plugin-adapter-test.sh`, `plugins-test.sh` and `plugin-author-test.sh`. They run the real service, the real commands with local git repositories, every limit in section 14 and a review with a pretended model, including reports that are cut, wrong or milder than the fixed checks. In a real Noctalia (under the compositor sway) every element, typing, clicks, 350 rows and a service restart were tried by hand.

Not tested yet: Hyprland itself, widgets on a bar at the side, the same panel on two real screens. With a real local model (Gemma 4 E4B) only seven small plugins were tried; an online model was never tried.
