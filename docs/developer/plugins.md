---
title: Write a plugin
order: 9
summary: Write a widget and a panel in BoxLang, with your own model, settings and storage, and see them on the bar on every save.
---

# Write a plugin

A plugin is a folder with BoxLang classes. BxOS finds them by folder, as ColdBox does. You never write code for the desktop shell: you return elements such as `interface.button( "Save" )`, and BxOS draws them.

You will make a counter, see it on the bar, and change it while it runs. The finished example in `examples/plugins/todo` is a to-do list.

![The to-do example plugin](../../assets/screenshots/plugin-todo.webp)

## Start

```bash
bxos scheduler install --yes          # once: plugins run in this service
bxos plugins new my-counter --yes
bxos plugins develop my-counter --yes
```

The widget is on the bar now. `develop` shows the log, and loads the plugin again whenever you save a file.

## Files

| Path | What it holds |
|---|---|
| `plugin.json` | Name, title, version, permissions. Read without running any code |
| `PluginConfig.bx` | Settings and queues, `onLoad()` and `onUnload()` |
| `widgets/` | One class for each widget on the bar |
| `panels/` | One class for each panel |
| `models/` | Your services, created once and injected by name |
| `interceptors/` | Classes that answer events |
| `handlers/` | Actions that several views share |
| `commands/` | One class for each command in the terminal |
| `config/Scheduler.bx` | Work at certain times |
| `menu/menu.json` | Rows in `bxos menu`, under Plugins |
| `themes/NAME/` | Themes: `colors.toml` and what else [a theme](../customize/themes.md) has |
| `translations/es.json` | Texts for each language |
| `tests/specs/` | [Tests](plugin-tests.md). They are not installed on other computers |

## A widget

```java
class extends="bxos.plugins.BaseWidget" {

	property name="counter" inject="Counter";

	function load() {
		return { count : counter.current() };
	}

	function view() {
		return interface.row( [ interface.icon( "plus", "accent" ), interface.text( state.count ) ] )
			.tooltip( "Clicks" )
			.openPanel( "Main" );
	}

	function onCountChanged( message ) {
		state.count = message.getData().count;
	}

}
```

- `load()` returns the first `state`. `view()` returns what to show, and runs again after every click and every event.
- `onCountChanged` hears the event `count.changed`. System events work the same way: `usb.added` is `onUsbAdded`. `bxos events` lists them.
- A widget that must look again by itself sets `variables.refreshSeconds = 60`. Then `load()` runs that often.

## A panel

```java
class extends="bxos.plugins.BasePanel" {

	property name="counter" inject="Counter";
	variables.size = "small";

	function load() {
		return { name : "", count : counter.current() };
	}

	function view() {
		return interface.panel( "Counter", "plus" )
			.add( interface.input( "Your name" ).bind( "name" ).onClick( "increase" ) )
			.add( interface.statistic( "Clicks", state.count ) )
			.add( interface.button( "Add", "primary" ).onClick( "increase" ) );
	}

	function increase() {
		counter.add( setting( "step" ) );
		state.count = counter.current();
		broadcast( "count.changed", { count : state.count } );
	}

}
```

- `.onClick( "increase" )` runs that public function. Give it values with `.onClick( "remove", { id : task.id } )`. On an input it runs when Enter is pressed.
- `.bind( "name" )` keeps the field and `state.name` equal.
- `broadcast()` tells the other views of your plugin. A model injects `bxos:events` and calls `events.broadcast()`.
- `variables.size` is `small`, `medium` or `large`. `variables.placement` is `center` or `bar`.

## Elements

| Group | Elements |
|---|---|
| Layout | `column`, `row`, `grid`, `card`, `section`, `scroll`, `separator`, `spacer` |
| Text and pictures | `text`, `icon`, `image`, `badge`, `keyValue`, `statistic` |
| Controls | `button`, `input`, `search`, `toggle`, `slider`, `dropdown`, `tabs` |
| Data | `list`, `listRow`, `progress`, `chart` |
| Whole pieces | `panel`, `footer`, `emptyState`, `loading`, `confirm` |

Each one has `add()`, `onClick()`, `bind()`, `openPanel()`, `tooltip()`, `visible()` and `disabled()`. Choose a tone (`normal`, `muted`, `accent`, `primary`, `success`, `warning`, `danger`) and a size (`small`, `medium`, `large`), never a color or pixels, so every theme fits. Icon names are the [Tabler](https://tabler.io/icons) names.

An element of your own is a class in `models/` that returns elements.

## What you can inject

| Name | Gives you |
|---|---|
| `Counter` | Your class `models/Counter.bx` |
| `bxos:setting:step`, `bxos:settings` | One setting, or all |
| `bxos:storage` | Values that survive a restart: `get`, `set`, `delete`, and `folder()` for files |
| `bxos:http` | The internet: `get`, `post`, `send`. Only the websites in your permissions |
| `bxos:shell` | `notify`, `openPanel`, `closePanel`, `copy`, `openLink`, `run` |
| `bxos:translations` | `translate( name, values )` for models |
| `bxos:events` | The event bus: `last( kind )`, `recent( kind )`, and `broadcast( type, data )` to tell your views something |
| `bxos:log` | `info`, `warn`, `error` lines, shown by `develop` and kept in `bxos.log` |

## The internet

List each website in `plugin.json`, then ask for `bxos:http`:

```json
"permissions": [ "network:api.open-meteo.com" ]
```

```java
class {
	property name="web" inject="bxos:http";

	function now() {
		var answer = web.get( "https://api.open-meteo.com/v1/forecast?latitude=25&longitude=-80" );
		return answer.ok ? answer.data : {};
	}
}
```

- `web.get( address, options )`, `web.post( address, body, options )` and `web.send( method, address, body, options )`. `options` has `headers` and `seconds` (how long to wait, 10).
- The answer has `status`, `ok`, `text`, `data` (the parsed JSON) and `headers`.
- A struct or array as the body is sent as JSON.
- No answer at all, as without internet, throws the error type `bxos.unreachable`.
- A website you did not list is blocked, also when a listed one redirects to it. The error type is `bxos.blocked`.
- A redirect from `https://` to `http://` is stopped too. Your headers are sent on only to the same protocol, website and port, so a key stays where it belongs.
- The user gets one notice for each new website, and `bxos privacy` shows when you contacted it last.

## Settings

```java
function configure() {
	variables.settings = {
		city  : "Miami",
		style : { type : "choice", label : "Style", choices : [ "small", "large" ], default : "small" },
		key   : { type : "secret", label : "Access key" }
	};
}
```

Types are `text`, `number`, `boolean`, `choice`, `color`, `file`, `folder` and `secret`. People change them with `bxos plugins settings NAME KEY VALUE --yes`. A secret is stored with `bxos secrets set PLUGIN_NAME_KEY`. After a change, open views load again and the plugin hears `onSettingChanged`.

## Slow work

A click has 5 seconds. Put slow work on a queue, so the panel stays quick:

```java
variables.queues = { downloads : { workers : 4 } };          // PluginConfig.bx

enqueue( "downloads", "WeatherService.download", { city : "Miami" } );   // a view

function onDownloadsDone( message ) { state.finished++; }
function onDownloadsFailed( message ) { state.problem = message.getData().message; }
```

One worker keeps the order. Jobs live in memory, so a restart loses them.

## A command

`commands/Add.bx` is `bxos plugins run todo add Buy milk`:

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

- Words fill the arguments in order, `--name=value` fills one by name. A last `array` argument takes the rest.
- Return a text, a list or a struct. `--json` gives it as data.
- `bxos todo add Buy milk` works too, when BxOS has no command with the plugin's name.

## Timed tasks

```java
class extends="bxos.plugins.BaseScheduler" {                // config/Scheduler.bx

	function configure() {
		task( "refresh" ).call( "Forecast.refresh" ).everyMinutes( 30 ).startNow();
		task( "report" ).call( "Forecast.report" ).everyDayAt( "08:30" ).onWeekdays();
	}

}
```

Also `everySeconds`, `everyHours`, `everyWeekOn( 1, "08:30" )` (Monday) and `onWeekends`. The plugin hears `onTaskDone` and `onTaskFailed`. `bxos plugins show NAME` lists the tasks and the last problem of each.

## Menu rows

```json
{
	"add": [
		{ "label": "Show the forecast", "panel": "Details" },
		{ "label": "Weather now", "run": [ "now" ], "terminal": true }
	]
}
```

A row opens a `panel`, runs a command of the plugin (`run`), a program (`command`, which needs a `run:` permission) or a BxOS command (`bxos`). Add `"terminal": true` to see what it prints.

## Translations

`translations/en.json` and `translations/es.json` hold texts by name:

```json
{ "open": "Tareas abiertas: {count}" }
```

`translate( "open", { count : 3 } )` works in widgets, panels, commands and `PluginConfig.bx`. A model asks for `bxos:translations`. A missing text falls back to English.

## Permissions

List what the plugin does outside its own storage. The review compares the list with the code.

```json
"permissions": [ "network:api.open-meteo.com", "run:playerctl", "read:~/Downloads", "java:java.nio.file" ]
```

Write addresses, program names and paths as plain text in the code. The review marks one that is put together while running as "Be careful", because nobody can read it there.

## Check and publish

```bash
bxos plugins validate my-counter     # mistakes, and what the review would say
bxos plugins test my-counter         # your tests
```

Push the folder to a git repository, with `plugin.json` at its root. Anyone can add it with `bxos plugins add owner/repository --yes`.

### Versions

`version` in `plugin.json` must be a [semantic version](https://semver.org): three numbers, such as `1.4.2`. BxOS refuses a plugin with anything else.

| You changed | Raise | Example |
|---|---|---|
| A repair | The last number | `1.4.2` to `1.4.3` |
| Something new, the rest works as before | The middle one | `1.4.3` to `1.5.0` |
| Something works differently or is gone | The first one | `1.5.0` to `2.0.0` |

- **An update is offered only when the version is higher.**
- People see it when a version is a major one, before they update.

Mark each version with a git tag, so that people can choose one:

```bash
git tag v1.4.3
git push origin v1.4.3
```

- The tag is the version, with or without a `v` in front. `plugin.json` must have the same version in that commit, or BxOS refuses it.
- From the first tag on, people get the highest tag. What you push in between reaches nobody, so tag every version from then on.
- Without tags people get the newest files of the default branch, when the version in them is higher.
- `2.0.0-beta.1` is a test version. Nobody is offered it, but people can choose it. When you mark only test versions, people must choose one to add your plugin.
- On GitHub, make a release from the tag. People see its date and its text before they update. Tick **Set as a pre-release** for a test version. BxOS never uses files attached to a release.


## Rules worth knowing

- Do not give a function the name of a BoxLang function, such as `find` or `log`. Inside a closure the BoxLang one wins. `validate` warns about it.
- Clicks and events of one view run one after another, so a view needs no lock. Models are shared by all views and queues.
- The same panel on two screens shows the same state.

More: [Test a plugin](plugin-tests.md) and [Plugin recipes](plugin-recipes.md).

## Let an assistant write it

```bash
bxos skills install bxos --yes
```

This gives your coding assistant the skill `bxos-plugins`. Ask it for a plugin in your own words. It writes the plugin and its tests, runs `validate` and `test`, and leaves turning it on to you. An assistant made this one from one request:

![A plugin with the euro rate on the bar, and a panel that converts an amount](../../assets/screenshots/plugin-rates.webp)


The complete description is the [plugin specification](../architecture/PLUGIN-SPECIFICATION.md).
