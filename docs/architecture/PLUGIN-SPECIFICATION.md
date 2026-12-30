# BxOS plugin specification

Status: draft 1 for review, 2026-12-30. Nothing here is built yet, except where a section says **proven**: that part ran in the spike on the branch `spike-plugins`.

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

- Plugins run on the BoxLang runtime inside `bxos-scheduler.service`, beside the event bus. There is no second service. **Proven** with a copy of the event bus; not yet inside the real service.
- The service is optional today. Enabling the first plugin includes installing it in the plan.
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
| `commands/` | Commands for the terminal | 2 |
| `config/Scheduler.bx` | Timed tasks | 2 |
| `menu/menu.json` | Rows for the BxOS menu | 2 |
| `themes/` | Themes | 2 |
| `translations/` | Texts per language | 2 |
| `tests/` | Tests | 2 |

| Where | Path |
|---|---|
| Installed plugins | `~/.local/share/bxos/plugins/NAME` |
| Your settings for a plugin | `~/.config/bxos/plugins/NAME.json` |
| Files a plugin stores | `~/.local/state/bxos/plugins/NAME/` |

## 4. `plugin.json`

| Field | Required | Meaning |
|---|---|---|
| `name` | yes | Lower case letters, digits and dashes. Unique, and the folder name |
| `title` | yes | The name people read |
| `version` | yes | The plugin's own version |
| `interfaceVersion` | yes | The version of this specification it was written for |
| `description`, `author`, `license`, `homepage`, `icon` | no | Shown before installing |
| `requires` | no | Programs it needs, for example `[ "playerctl" ]` |

BxOS refuses a plugin whose `interfaceVersion` is newer than it knows, and says which BxOS version is needed.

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
| `bxos:events` | The event bus |
| `bxos:log` | A log that writes to `bxos.log` with the plugin's name |
| `bxos:storage` | Small values that survive a restart: `get`, `set`, `delete` |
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

**Proven in the spike:** `column`, `row`, `card`, `scroll`, `separator`, `text`, `icon`, `button`, `input`, `toggle`, `statistic`, `listRow`, `panel`. The rest match pieces our own panels already use, or are simple combinations.

Every element has `add()`, `onClick()`, `bind()`, `set()`, `visible()` and `disabled()`.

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

`identifier` is text chosen by the sender. `time` is in milliseconds. `replyTo` appears only on replies.

| Type | Channel | `data` |
|---|---|---|
| `subscribe`, `unsubscribe` | `control` | `channels` |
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

## 13. Commands for plugin authors and users

These follow the BxOS command contract: anything that changes the system is a plan until `--yes`.

| Command | What it does |
|---|---|
| `bxos plugins list` | Installed plugins, their state and errors |
| `bxos plugins show NAME` | What it contains, needs and listens to |
| `bxos plugins add ADDRESS` | Clones a git address or `owner/repository`. Never runs its code |
| `bxos plugins enable NAME`, `disable NAME` | Starts or stops it |
| `bxos plugins update [NAME]` | Shows what changed, then updates |
| `bxos plugins remove NAME` | Removes it. Keeps your settings unless `--settings` |
| `bxos plugins settings NAME [KEY] [VALUE]` | Reads or changes settings |
| `bxos plugins new NAME` | Creates a working plugin to start from |
| `bxos plugins develop FOLDER` | Links a folder, reloads on save, shows its log |
| `bxos plugins validate FOLDER` | Checks the manifest, folders, class names and messages |

From release 2, `commands/Now.bx` in the plugin `weather` becomes `bxos plugins run weather now`. The short form `bxos weather now` works only when BxOS has no command with that name. BxOS always wins.

## 14. Safety

**A plugin runs as you, with your rights.** It can read your files and use the network. There is no sandbox, and BxOS says so before enabling one.

- `add` never runs code. `enable` is a separate step that shows the address, the commit, the author, the programs it needs and what it adds.
- The commit is recorded. Nothing updates by itself.
- The socket is private to your user. There is no web port. **Proven.**

When a plugin misbehaves:

| Problem | What happens |
|---|---|
| It does not compile | It stays off. Others load normally. **Proven** |
| A click fails | The panel shows the error. The plugin stays on |
| It fails 5 times in a minute | It is turned off, with a notification |
| A click takes over 5 seconds | The panel says so, and the job is interrupted |
| A job ignores the interruption | The plugin is turned off and the service restarts |

The time and failure limits are proposals. The restart is there because an endless calculation cannot be stopped safely from inside the service.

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

- Receives on one live stream per view, and sends each message to the private socket through a small helper process. **Proven:** clicks 25 to 29 milliseconds, live updates 2 to 4.
- Noctalia drops any line over 64 kilobytes. The adapter asks for drawings in parts and joins them. Not tested yet.
- `bxos` itself becomes the helper process, in place of `nc`.
- Streams must end when the shell ends. The spike found leftovers and fixed them.

## 16. Naming rule found in the spike

A function named like a BoxLang built-in function, for example `find`, can be replaced by the built-in one when called inside a closure. `bxos plugins validate` warns about such names.

## 17. Releases and tasks

Each task is one pull request with tests, documentation and screenshots.

**Release 1: a plugin works from start to end**

1. Channels, messages and queues in the real event bus. All existing event tests must pass.
2. Plugin host: loading, injection, life cycle, limits, reload on save.
3. Interface elements and the Noctalia adapter, with drawings in parts.
4. `bxos plugins` commands, and settings.
5. `new`, `develop`, `validate`, the author guide, and one real example plugin.

**Release 2: everywhere else in BxOS**

6. Commands, timed tasks, menu rows, themes and translations.
7. Control Center page and System panel tab.
8. Test helpers, and an assistant skill that writes plugins.

**Later**

9. A public list of plugins on the BxOS site.
10. Moving our own panels to these elements.

## 18. Decisions needed

| # | Question | Recommendation |
|---|---|---|
| 1 | Does the same panel on two screens share one state? | Yes. It is simpler and always agrees |
| 2 | May a plugin add a short command such as `bxos weather`? | Yes, when BxOS has no command with that name |
| 3 | Is "no sandbox, with a clear warning" acceptable for release 1? | Yes. A real sandbox is a project of its own |
| 4 | May a plugin listen to another plugin's channel? | Yes, when it lists it in `PluginConfig.bx` |
| 5 | Do timed tasks and commands wait for release 2? | Yes. It gets a working release out sooner |

## 19. Not tested yet

Hyprland, the real scheduler service, many plugins at once, drawings in parts, the limits in section 14, and every element not marked proven in section 8.
