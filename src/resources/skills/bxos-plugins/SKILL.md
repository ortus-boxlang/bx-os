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
| `PluginConfig.bx` | `extends="bxos.plugins.BasePlugin"`. Settings are properties with `@Setting`. `configure()` sets `variables.queues`. Also `onLoad()`, `onUnload()` |
| `widgets/Bar.bx` | On the bar. `extends="bxos.plugins.BaseWidget"` |
| `panels/Main.bx` | Opens from a widget. `extends="bxos.plugins.BasePanel"` |
| `models/Counter.bx` | Your services, one object each. No base class |
| `interceptors/Usb.bx` | Answers events with functions such as `onUsbAdded( message )`. No base class |
| `commands/Add.bx` | `bxos plugins run NAME add`. `extends="bxos.plugins.BaseCommand"`, with `run()` |
| `menu/menu.json`, `translations/en.json` | Menu rows, and texts by name |
| `tests/specs/MainTest.bx` | `extends="bxos.plugins.BasePluginTest"`. Never installed on a user's computer |

A widget and a panel need different names. `version` is a semantic version (`1.0.0`): raise the last number for a repair, the middle one for something new, the first one when it works differently. Once the repository has tags such as `v1.4.0`, people only get tagged versions, so tag each one; the tag and `version` must be the same.

## A view

```java
@Size( "small" )                                    // small, medium or large
class extends="bxos.plugins.BasePanel" {
	@Inject( "Counter" ) property name="counter";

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
| of another plugin | Write `@Listen( { channel : "plugin:calendar", event : "event.added" } )` above the function | what it sends |
| `usb.added` and others | Something happened on the computer (`bxos events` lists them) | depends on the event |

So a timed task that brings new numbers stores them and calls `events.broadcast( "rates.arrived", { ... } )`. Every open view then shows them at once.

## A command

```java
class extends="bxos.plugins.BaseCommand" {           // commands/Convert.bx
	@Inject( "Rates" ) property name="rates";

	@Description( "Shows an amount in dollars" )
	@amount.description( "How much" )
	@amount.range( { min : 0 } )                       // also @NAME.options( [ "a", "b" ] )
	function run( required numeric amount, boolean short = false ) {
		return rates.dollars( arguments.amount );
	}
}
```

`bxos plugins run NAME convert 10 --short`: words fill the arguments in order, `--name=value` fills one by name, and a last `array` argument takes the rest. Return a text, a list or a struct. Every argument needs a type, or BoxLang misreads its annotations.

## What to inject

`@Inject( "bxos:http" ) property name="web";` and so on. In a class, use it by its name: `web.get( ... )`.

| Name | Functions |
|---|---|
| `Counter` | Your class in `models/` or `handlers/` |
| `bxos:setting:step` | One setting |
| `bxos:storage` | `get( name, otherwise )`, `set( name, value )`, `delete( name )`, `folder()` |
| `bxos:http` | `get( address, options )`, `post( address, body, options )`, `send( method, address, body, options )`. The answer has `status`, `ok`, `text`, `headers` and `data` (the JSON, or `{}` when it is not JSON). `options` has `headers` and `seconds`. No answer at all, as without internet, throws `bxos.unreachable` |
| `bxos:shell` | `notify( title, text, important )`, `openPanel( name )`, `copy( text )`, `openLink( address )`, `run( program, arguments )`, which gives `exitCode` and `output` |
| `bxos:translations`, `bxos:events`, `bxos:log` | `translate( name, values )`. `last( kind )`, `recent( kind )` and `broadcast( type, data )`. `info()` `warn()` `error()` |

Permissions in `plugin.json` are an object, each with the reason people read next to its switch, for example `"permissions": { "network:api.example.com": "Gets the forecast. Sends the name of your city." }`. Without a reason the switch starts off. The kinds: `network:api.example.com` for each website, `run:playerctl` for each program, `read:~/Folder` and `write:~/Folder`. The plugin runs in a sandbox: it sees only its own code and folder, and the user can refuse each permission. So use `bxos:http` for the internet, never `http()`, and `bxos:shell` for programs. Java does not work. What is not allowed throws `bxos.blocked`; the rest of the plugin must still work. Write addresses and program names as plain text in the code, so the review can read them.

Settings are properties of `PluginConfig.bx`, with the type `string`, `numeric` or `boolean`:

```java
@Setting( { label : "City" } ) property name="city" type="string" default="Miami";
@Setting( { label : "Style", options : [ "small", "large" ] } ) property name="style" type="string" default="small";
@Setting( { label : "Access key", kind : "secret" } ) property name="key" type="string";   // also color, file, folder
```

A number has no limits, so check it where you use it.

Timed tasks: `@Schedule( { everyMinutes : 30, startNow : true } )` above a function without required arguments, in a model, a handler or `PluginConfig.bx`. Use one of `everySeconds` (5 or more), `everyMinutes`, `everyHours` or `everyDayAt : "08:30"`, and optionally `on : [ "monday", "weekdays", "weekends" ]`. Its name is `Forecast.refresh`.

A click has 5 seconds. Slow work goes on a queue: `variables.queues = { downloads : { workers : 3 } }` in `configure()` (1 to 4 workers, one keeps the order), then `enqueue( "downloads", "Forecast.load" )`, and the view hears `onDownloadsDone( message )` with `message.getData().result`, or `onDownloadsFailed( message )`.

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
- Timed tasks never start by themselves in a test, also not with `startNow()`: use `runTask( "Forecast.refresh" )`.
- Each test starts the plugin again with nothing in it. The tests are TestBox: `expect( x ).toBe( y )`, `toInclude`, `toBeTrue`, `toHaveLength`.

## Mistakes to avoid

- Do not name your own function like a BoxLang function (`find`, `log`, `left`, `now`): inside a closure BoxLang's wins. `validate` warns about it.
- In a function, use `arguments.name` for its arguments. Inside a closure, `arguments` is the closure's own, so copy what you need to a `var` first.
- `validate` does not find a function that does not exist: only a test that runs the line does. A new line is `char( 10 )`, not `chr( 10 )`.
- `#` in a text starts an expression. Write `##` for the character.
- Wrap it when you test a default: `( value ?: false ) ? "a" : "b"`.
- Models are shared by all views and queues. Keep what belongs to one view in `state`.
