---
title: Test a plugin
order: 10
summary: Write tests that use your plugin the way a person does, without the internet and without your desktop.
---

# Test a plugin

```bash
bxos plugins test my-counter
```

This runs every `*Test.bx` in `tests/specs`. A new plugin from `bxos plugins new` has one to start from.

The tests are [TestBox](https://testbox.ortusbooks.com) specifications. BxOS downloads TestBox the first time and keeps it in `~/.cache/bxos/testbox`.

## A test

```java
class extends="bxos.plugins.BasePluginTest" {

	function run() {
		describe( "The panel", () => {
			it( "adds a task", () => {
				var panel = openPanel( "Tasks" )
					.type( "What needs doing?", "Buy milk" )
					.click( "Add" );
				expect( panel.text() ).toInclude( "1 open, 0 done" );
			} );
		} );
	}

}
```

You use the words on the screen: the text of a button, the hint of a field, the title of a row. When the words are not there, the message lists what you can click.

Each test starts the plugin again with nothing in it. It never touches your settings, your storage or your desktop. `examples/plugins/todo/tests` tests a whole plugin.

## Use a view

`openPanel( "Tasks" )` and `openWidget( "Open" )` give you a view.

| Function | What it does |
|---|---|
| `text()` | Every word on the screen, one line for each |
| `click( label )` | Clicks a button, a row, a tab or an icon. On a field it is the Enter key |
| `type( hint, words )` | Types in a field |
| `choose( label, value )` | Changes a switch, a slider or a list of choices |
| `find( element )` | All elements of one kind, such as `listRow`, with what they hold |
| `isEnabled( label )` | False when it is greyed out |
| `refresh()`, `close()` | What its timer does, and closing it |

## Use the rest

| Function | What it does |
|---|---|
| `runCommand( "add", [ "Buy", "milk" ] )` | Runs a command and gives its result |
| `runTask( "Reminder.show" )` | Runs a function with `@Schedule` now. In a test they never start by themselves |
| `sendEvent( "usb.added", { name : "Keyboard" } )` | Lets something happen on the computer |
| `getModel( "TaskService" )` | One of your models |
| `setSetting( "city", "Madrid" )` | Changes a setting, also a secret |

## Pretend the outside

| Function | What it does |
|---|---|
| `pretendWebsite( address, answer, status )` | What a website answers. A `*` at the end of the address stands for anything |
| `pretendNoInternet()` | Requests fail as they do without internet: `bxos:http` throws `bxos.unreachable` |
| `pretendProgram( "playerctl", "Playing" )` | What a program prints |

```java
it( "says when the website is down", () => {
	pretendWebsite( "https://api.open-meteo.com/*", "", 503 );
	expect( openPanel( "Details" ).text() ).toInclude( "No forecast" );
} );
```

A website or program that you do not pretend fails the test and says so. The permissions in `plugin.json` count too: a website that is not listed is blocked, as on a real computer. Only `bxos:http` and `bxos:shell` are pretended. Code that opens its own connection really opens it.

## See what it did

`getNotifications()`, `getRequests()`, `getPrograms()` and `getOpenedPanels()` give what happened in this test. A notification has `title`, `text` and `important`. A request has `method`, `address`, `headers` and `text`.

## Good to know

- `bxos plugins validate` never runs your tests, because it never runs your code.
- The `tests` folder is not installed on other computers, so the plugin cannot use a class in it.
- The exit code is 0 when every test passes, so it works on a build server. `--json` gives each test as data.
