---
name: bxos-plugins
description: "Use this skill when the user wants a BxOS plugin made, changed, tested or repaired: a widget on the bar, a panel, a command, a timed task, menu rows or a reaction to something on the computer, written in BoxLang."
---

# Write a BxOS plugin

A plugin is a folder with BoxLang classes, found by folder as in ColdBox. You never write code for the desktop shell: a view returns elements, and BxOS draws them. The guide: https://bxos.ai/docs/developer/plugins/

## Work in this order

1. Ask what it must show and do, if that is not clear. Choose the name: lower case letters, digits and dashes.
2. `bxos plugins new NAME --folder=FOLDER --yes` writes a small plugin that works. Read its files, then change them.
3. Write the plugin and its tests in `tests/specs`. Cover each thing the user asked for.
4. `bxos plugins validate FOLDER`, then `bxos plugins test FOLDER`. Repair and repeat until both are clean.
5. Tell the user what the plugin does, which permissions it needs and why, and give the command that turns it on: `bxos plugins develop FOLDER --yes`.

**Never turn a plugin on yourself**: do not run `develop`, `enable` or `add`. The user reads it first. Never write a key or password in a file.

## Files

| Path | What it holds |
|---|---|
| `plugin.json` | `name`, `title`, `version`, `interfaceVersion` (1), `description`, `permissions` |
| `PluginConfig.bx` | `extends="bxos.plugins.BasePlugin"`. `configure()` sets `variables.settings` and `variables.queues`. Also `onLoad()`, `onUnload()` |
| `widgets/Bar.bx` | On the bar. `extends="bxos.plugins.BaseWidget"` |
| `panels/Main.bx` | Opens from a widget. `extends="bxos.plugins.BasePanel"` |
| `models/Counter.bx` | Your services, one object each. No base class |
| `interceptors/Usb.bx` | Answers events with functions such as `onUsbAdded( message )`. No base class |
| `commands/Add.bx` | `bxos plugins run NAME add`. `extends="bxos.plugins.BaseCommand"`, with `run()` |
| `config/Scheduler.bx` | Timed tasks. `extends="bxos.plugins.BaseScheduler"` |
| `menu/menu.json`, `translations/en.json` | Menu rows, and texts by name |
| `tests/specs/MainTest.bx` | `extends="bxos.plugins.BasePluginTest"`. Never installed on a user's computer |

A widget and a panel need different names. `version` is a semantic version (`1.0.0`): raise the last number for a repair, the middle one for something new, the first one when it works differently. Once the repository has tags such as `v1.4.0`, people only get tagged versions, so tag each one; the tag and `version` must be the same.

## A view

```java
class extends="bxos.plugins.BasePanel" {
	property name="counter" inject="Counter";
	variables.size = "small";                       // small, medium or large

	function load() {                               // the first state
		return { name : "", count : counter.current() };
	}

	function view() {                               // drawn again after every click and event
		return interface.panel( "Counter", "plus" )
			.add( interface.input( "Your name" ).bind( "name" ).onClick( "increase" ) )
			.add( interface.statistic( "Clicks", state.count ) )
			.add( interface.button( "Add", "primary" ).onClick( "increase", { step : 1 } ) );
	}

	function increase( step = 1 ) {                 // a public function is what a click can run
		counter.add( arguments.step );
		state.count = counter.current();
		broadcast( "count.changed", { count : state.count } );   // others hear onCountChanged( message )
	}
}
```

- Elements: `column( children )`, `row( children )`, `grid( children, columns )`, `card( children )`, `section( title, children )`, `scroll( children )`, `separator()`, `spacer()`, `text( value, tone, size )`, `icon( name, tone, size )`, `image( path, size )`, `badge( text, tone )`, `keyValue( label, value, tone )`, `statistic( label, value, note )`, `button( label, tone, icon )`, `input( hint )`, `search( hint )`, `toggle( label )`, `slider( minimum, maximum, step, label )`, `dropdown( choices, label )`, `tabs( choices )`, `list( rows )`, `listRow( title, note, icon, value )`, `progress( value, maximum, label, tone )`, `chart( values, label, tone )`, `panel( title, icon )`, `footer( children )`, `emptyState( title, text, icon )`, `loading( text )`, `confirm( title, text, label )`.
- On each: `add()`, `onClick( functionName, values )`, `bind( stateName )`, `openPanel( Name )`, `tooltip()`, `visible( yes )`, `disabled( yes )`. `confirm` has `onCancel()` too.
- Tones: normal, muted, accent, primary, success, warning, danger. Sizes: small, medium, large. Never colors or pixels. Icons are Tabler names.
- A widget returns one short row with `.openPanel( "Main" )`. `variables.refreshSeconds = 60` runs `load()` again that often, in a widget or an open panel. Because `load()` makes the whole state again, prefer messages for a panel where people type: `return { amount : state.amount ?: "1" }` keeps what they typed.
- In a view: `setting( name )`, `translate( name, values )`, `broadcast( type, data )`, `enqueue( queue, "Model.function", data )`, `update()`.

## Who hears what

A function `onForecastArrived( message )` in a view, an interceptor or `PluginConfig.bx` hears the message `forecast.arrived`. `message.getData()` is what it says.

| Message | When | Data |
|---|---|---|
| your own | `broadcast( type, data )` in a view, command or `PluginConfig.bx`. In a model: inject `bxos:events`, then `events.broadcast( type, data )` | what you send |
| `task.done`, `task.failed` | A timed task ended | `task`, and `result` or `message` |
| `QUEUE.done`, `QUEUE.failed` | A job on a queue ended | `result` or `message`, and `data` |
| `setting.changed` | The user changed a setting. Open views also run `load()` again | `name`, `value` |
| `usb.added` and others | Something happened on the computer (`bxos events` lists them) | depends on the event |

So a timed task that brings new numbers stores them and calls `events.broadcast( "rates.arrived", { ... } )`. Every open view then shows them at once.

## A command

```java
class extends="bxos.plugins.BaseCommand" {           // commands/Convert.bx
	property name="rates" inject="Rates";

	/** Shows an amount in dollars. */
	function run( required numeric amount, boolean short = false ) {
		return rates.dollars( arguments.amount );
	}
}
```

`bxos plugins run NAME convert 10 --short`: words fill the arguments in order, `--name=value` fills one by name, and a last `array` argument takes the rest. Return a text, a list or a struct.

## What to inject

`property name="web" inject="bxos:http";` and so on. In a class, use it by its name: `web.get( ... )`.

| Name | Functions |
|---|---|
| `Counter` | Your class in `models/` or `handlers/` |
| `bxos:setting:step` | One setting |
| `bxos:storage` | `get( name, otherwise )`, `set( name, value )`, `delete( name )`, `folder()` |
| `bxos:http` | `get( address, options )`, `post( address, body, options )`, `send( method, address, body, options )`. The answer has `status`, `ok`, `text`, `headers` and `data` (the JSON, or `{}` when it is not JSON). `options` has `headers` and `seconds`. No answer at all, as without internet, throws `bxos.unreachable` |
| `bxos:shell` | `notify( title, text, important )`, `openPanel( name )`, `copy( text )`, `openLink( address )`, `run( program, arguments )`, which gives `exitCode` and `output` |
| `bxos:translations`, `bxos:events`, `bxos:log` | `translate( name, values )`. `last( kind )`, `recent( kind )` and `broadcast( type, data )`. `info()` `warn()` `error()` |

Permissions in `plugin.json`: `network:api.example.com` for each website, `run:playerctl` for each program, `read:~/Folder` and `write:~/Folder`, `java:package`. Use `bxos:http` for the internet, never `http()`. Write addresses and program names as plain text in the code, so the review can read them.

Settings: `{ city : "Miami", style : { type : "choice", label : "Style", choices : [ "small", "large" ], default : "small" }, key : { type : "secret", label : "Access key" } }`. Types: text, number, boolean, choice, color, file, folder, secret. A number has no limits, so check it where you use it.

Timed tasks: `task( "refresh" ).call( "Forecast.refresh" ).everyMinutes( 30 ).startNow()`; also `everySeconds`, `everyHours`, `everyDayAt( "08:30" )`, `everyWeekOn( 1, "08:30" )`, `onWeekdays()`, `onWeekends()`. `call()` takes the name of a function in a model as text, never a function itself.

A click has 5 seconds. Slow work goes on a queue: `variables.queues = { downloads : { workers : 2 } }`, then `enqueue( "downloads", "Forecast.load" )`, and the view hears `onDownloadsDone( message )` with `message.getData().result`, or `onDownloadsFailed( message )`.

## Tests

```java
class extends="bxos.plugins.BasePluginTest" {
	function run() {
		describe( "The panel", () => {
			it( "shows the weather", () => {
				pretendWebsite( "https://api.example.com/now*", { degrees : 21 } );
				setSetting( "city", "Madrid" );
				var panel = openPanel( "Main" ).type( "Your name", "Ana" ).click( "Add" );
				expect( panel.text() ).toInclude( "21" );
			} );
		} );
	}
}
```

- Views: `openPanel( Name )`, `openWidget( Name )`, then `text()`, `click( label )`, `type( hint, words )`, `choose( label, value )`, `find( element )`, `isEnabled( label )`, `refresh()`, `close()`.
- The rest: `runCommand( name, words, options )`, `runTask( name )`, `sendEvent( "usb.added", data )`, `getModel( Name )`.
- Pretend: `pretendWebsite( address, answer, status )` (a `*` at the end stands for anything), `pretendNoInternet()`, `pretendProgram( name, output, exitCode )`, `setSetting( key, value )`. A website or program you do not pretend fails the test.
- What happened: `getNotifications()` (each has `title`, `text`, `important`), `getRequests()` (`method`, `address`, `headers`, `text`), `getPrograms()` and `getOpenedPanels()` (texts).
- Timed tasks never start by themselves in a test, also not with `startNow()`: use `runTask( name )`.
- Each test starts the plugin again with nothing in it. The tests are TestBox: `expect( x ).toBe( y )`, `toInclude`, `toBeTrue`, `toHaveLength`.

## Mistakes to avoid

- Do not name your own function like a BoxLang function (`find`, `log`, `left`, `now`): inside a closure BoxLang's wins. `validate` warns about it.
- In a function, use `arguments.name` for its arguments. Inside a closure, `arguments` is the closure's own, so copy what you need to a `var` first.
- `validate` does not find a function that does not exist: only a test that runs the line does. A new line is `char( 10 )`, not `chr( 10 )`.
- `#` in a text starts an expression. Write `##` for the character.
- Wrap it when you test a default: `( value ?: false ) ? "a" : "b"`.
- Models are shared by all views and queues. Keep what belongs to one view in `state`.
