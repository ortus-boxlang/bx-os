---
title: Plugin recipes
order: 11
summary: Three small pieces that most plugins need. Show something from a website, do something at a time, and keep an access key.
---

# Plugin recipes

Start with [Write a plugin](plugins.md). Each recipe is complete: copy the files into a plugin from `bxos plugins new`.

## Show something from a website

`plugin.json` lists the website:

```json
"permissions": {
	"network:api.open-meteo.com": "Gets the forecast. Sends the name of your city."
}
```

`models/Forecast.bx` asks for it, and keeps the last answer for when there is no internet:

```java
class {
	@Inject( "bxos:http" ) property name="web";
	@Inject( "bxos:storage" ) property name="storage";

	function latest() {
		return storage.get( "temperature", "" );
	}

	function refresh() {
		var answer = web.get( "https://api.open-meteo.com/v1/forecast?latitude=40.4&longitude=-3.7&current=temperature_2m" );
		if ( answer.ok ) storage.set( "temperature", answer.data.current.temperature_2m );
		return latest();
	}

}
```

`panels/Weather.bx` opens at once and asks on a queue, so nobody waits:

```java
@Size( "small" )
class extends="bxos.plugins.BasePanel" {
	@Inject( "Forecast" ) property name="forecast";

	function load() {
		enqueue( "downloads", "Forecast.refresh" );
		return { temperature : forecast.latest(), problem : "" };
	}

	function view() {
		return interface.panel( "Madrid", "sun" ).add( [
			len( state.temperature ) ? interface.statistic( "Now", state.temperature & " °C" ) : interface.loading( "Asking for the weather" ),
			interface.text( state.problem, "warning", "small" ).visible( len( state.problem ) > 0 )
		] );
	}

	function onDownloadsDone( message ) {
		state.temperature = message.getData().result;
	}

	function onDownloadsFailed( message ) {
		state.problem = "No internet. This is the last value.";
	}

}
```

The queue has a name in `PluginConfig.bx`:

```java
function configure() {
	variables.queues = { downloads : { workers : 1 } };
}
```

## Do something at a time

`models/Drink.bx`:

```java
class {
	@Inject( "bxos:shell" ) property name="shell";

	@Schedule( { everyHours : 2 } )
	function remind() {
		shell.notify( "Drink some water", "The last glass was two hours ago." );
	}

}
```

Do not wait for two hours to see it:

```java
it( "reminds you", () => {
	runTask( "Drink.remind" );
	expect( getNotifications()[ 1 ].title ).toBe( "Drink some water" );
} );
```

## Keep an access key

A setting of the kind `secret` is kept in the keyring of the desktop, never in a file. In `PluginConfig.bx`:

```java
@Setting( { label : "City" } )
property name="city" type="string" default="Miami";

@Setting( { label : "Access key", kind : "secret" } )
property name="key" type="string";
```

A model asks for it by name:

```java
class {
	@Inject( "bxos:http" ) property name="web";
	@Inject( "bxos:setting:city" ) property name="city";
	@Inject( "bxos:setting:key" ) property name="key";

	function rain() {
		if ( !len( key ) ) return "Add your access key first";
		return web.get( "https://api.rain.example/" & city, { headers : { "Authorization" : "Bearer " & key } } ).text;
	}

}
```

The user stores the key once. `bxos plugins settings NAME` shows the exact name:

```bash
bxos secrets set PLUGIN_MY_COUNTER_KEY
```

In a test, `setSetting( "key", "abc" )` gives a pretend key.
