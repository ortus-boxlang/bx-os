"""The checks of plugin-host-test.sh. FOLDER is the scratch folder. Usage: plugin_host_test.py prepare|run"""
import http.server, json, os, pathlib, ssl, subprocess, sys, threading, time
from channel_client import Client, once, request

folder = pathlib.Path(os.environ["FOLDER"])
path = str(folder / "run/events.sock")
registry = folder / "config/plugins.json"
failures = 0


def check(name, good, seen=""):
	global failures
	if not good:
		failures += 1
		print("FAIL: %s %s" % (name, str(seen)[:700]))


def write(name, files, version=1):
	"""Writes a small plugin."""
	home = folder / "installed" / name
	manifest = {"name": name, "title": name.title(), "version": "1.0.0", "interfaceVersion": version}
	for file, text in {"plugin.json": json.dumps(manifest), "PluginConfig.bx": 'class extends="bxos.plugins.BasePlugin" {}', **files}.items():
		(home / file).parent.mkdir(parents=True, exist_ok=True)
		(home / file).write_text(text)
	return home


def fingerprint(home):
	return subprocess.run(["sh", str(folder / "bxos/manager/fingerprint.sh"), str(home)], capture_output=True, text=True, check=True).stdout.strip()


def register(name, home=None, **more):
	"""Puts a plugin in plugins.json as `bxos plugins enable` does."""
	known = json.loads(registry.read_text())["plugins"] if registry.exists() else {}
	home = home or folder / "installed" / name
	known[name] = {"enabled": True, "folder": str(home), "developed": False, "fingerprint": fingerprint(home), "allowed": list(json.loads((home / "plugin.json").read_text()).get("permissions", {})), **more}
	registry.write_text(json.dumps({"plugins": known}))


PRISONER = """
@Inject( "bxos:http" ) property name="web";
@Inject( "bxos:shell" ) property name="shell";
function load() { return { said : "nothing" }; }
function view() { return interface.text( state.said ); }
function attempt( what, words ) {
	try { state.said = toString( reach( what, words ) ); } catch ( any e ) { state.said = "failed " & e.message; }
}
function reach( what, words ) {
	switch ( what ) {
		case "read": return fileRead( words[ 1 ] );
		case "write": fileWrite( words[ 1 ], "x" ); return "written";
		case "environment": return server.system.environment[ words[ 1 ] ] ?: "nothing";
		case "system": return systemExecute( "sh", [ "-c", words[ 1 ] ] ).output;
		case "processes": return directoryList( "/proc", false, "name" ).filter( ( one ) => isNumeric( one ) ).len();
		case "connect": socketNew( "tcp" ).connect( "127.0.0.1", 22 ); return "connected";
		case "run": return shell.run( words[ 1 ], [ "hi" ] ).output;
		case "web": return web.get( words[ 1 ] ).text;
		case "secret": return setting( words[ 1 ] );
		case "crash": systemExecute( "sh", [ "-c", "kill -9 -1" ] ); sleep( 5000 ); return "alive";
	}
}
"""


def panel(body):
	return 'class extends="bxos.plugins.BasePanel" {\n%s\n}' % body


def prepare():
	register("weather")
	write("calendar", {"panels/Day.bx": panel('function load() { return {}; }\nfunction view() { return interface.text( "day" ); }\nfunction meet() { broadcast( "meeting.started", { title: "Standup" } ); }')})
	write("broken", {"panels/Bad.bx": panel("function view() { return interface.text( ; }")})
	write("future", {}, version=9)
	write("unversioned", {"plugin.json": json.dumps({"name": "unversioned", "title": "Unversioned", "version": "1.0", "interfaceVersion": 1})})
	write("needy", {"plugin.json": json.dumps({"name": "needy", "title": "Needy", "version": "1.0.0", "interfaceVersion": 1, "requires": ["no-such-program"]})})
	write("tampered", {})
	write("sleeper", {"PluginConfig.bx": 'class extends="bxos.plugins.BasePlugin" {\n@Setting\nproperty name="size" type="elephant";\n}'})
	write("asker", {"panels/Ask.bx": panel('@Inject( "NoSuchModel" ) property name="x";')})
	write("spinner", {"panels/Spin.bx": panel('function view() { return interface.text( "spin" ); }\nfunction spin() { var n = 0; var until = getTickCount() + 60000; while ( getTickCount() < until ) n++; }')})
	write("surfer", {"plugin.json": json.dumps({"name": "surfer", "title": "Surfer", "version": "1.0.0", "interfaceVersion": 1, "permissions": {"network:127.0.0.1": "Opens the test page."}}), "panels/Web.bx": panel('@Inject( "bxos:http" ) property name="web";\nfunction view() { return interface.text( "x" ); }\nfunction ask( address ) { try { var a = web.post( address, { hello: "you" }, { headers: { "X-Key": "k1" } } ); broadcast( "answer", { text: a.status & " " & a.ok & " " & ( a.data.seen ?: a.text ) } ); } catch ( any e ) { broadcast( "answer", { text: e.type & " " & e.message } ); } }')})
	write("stubborn", {"PluginConfig.bx": 'class extends="bxos.plugins.BasePlugin" {\nfunction onLoad() { var n = 0; var until = getTickCount() + 90000; while ( getTickCount() < until ) n++; }\n}'})
	write("counter", {"models/Shared.bx": 'class { @Inject( "bxos:log" ) property name="log"; variables.ready = false; variables.mark = createUUID(); function onReady() { sleep( 300 ); variables.ready = true; } function say() { return variables.ready & " " & variables.mark; } }', **{"panels/%s.bx" % n: panel('@Inject( "Shared" ) property name="shared";\nfunction view() { return interface.text( "x" ); }\nfunction ask() { broadcast( "said", { text: shared.say() } ); }') for n in ["One", "Two"]}})
	write("forgetful", {"models/Work.bx": 'class {\n@Schedule( { startNow : true } )\nfunction go() {}\n}'})
	write("hasty", {"models/Work.bx": 'class {\n@Schedule( { everyMinutes : 5, on : [ "someday" ] } )\nfunction go() {}\n}'})
	# what a plugin in its sandbox may not do
	write("prisoner", {"plugin.json": json.dumps({"name": "prisoner", "title": "Prisoner", "version": "1.0.0", "interfaceVersion": 1, "permissions": {"run:echo": "Says <b>hello</b>.", "read:~/shared": "Reads.", "write:~/open": "Writes.", "read:~/refused": "", "network:127.0.0.1": ""}}), "panels/Cell.bx": panel(PRISONER)})
	write("listed", {"plugin.json": json.dumps({"name": "listed", "title": "Listed", "version": "1.0.0", "interfaceVersion": 1, "permissions": ["run:echo"]})})
	write("busy", {"PluginConfig.bx": 'class extends="bxos.plugins.BasePlugin" {\nfunction configure() { variables.queues = { maps : { workers : 1 } }; }\n}', "models/Maps.bx": 'class {\n@Description( "Saves the map" )\nfunction save() { sleep( 2500 ); }\nfunction draw() { sleep( 500 ); }\n}', "panels/Main.bx": panel('function view() { return interface.text( "x" ); }\nfunction go() { enqueue( "maps", "Maps.save" ); enqueue( "maps", "Maps.save" ); enqueue( "maps", "Maps.draw" ); }'), "commands/Wait.bx": '/** Waits. */\nclass extends="bxos.plugins.BaseCommand" {\n@Description( "Waits a little" )\nfunction run() { sleep( 1500 ); return "done"; }\n}'})
	write("lazy", {"commands/Now.bx": 'class extends="bxos.plugins.BaseCommand" {}'})
	for name in ["counter", "calendar", "broken", "future", "unversioned", "needy", "tampered", "sleeper", "asker", "spinner", "surfer", "forgetful", "hasty", "lazy", "listed", "busy"]:
		register(name)
	for name, text in {"shared": "a letter", "open": "a door", "refused": "a secret"}.items():
		(folder / name).mkdir()
		(folder / name / "file.txt").write_text(text)
	register("prisoner", allowed=["read:~/shared", "write:~/open"])
	(folder / "installed/tampered/extra.bx").write_text("class {}")


def find(tree, element, **wanted):
	"""The first element of a kind in a drawing."""
	if tree["element"] == element and all(tree["properties"].get(k) == v for k, v in wanted.items()):
		return tree
	for child in tree["children"]:
		found = find(child, element, **wanted)
		if found:
			return found
	return None


def run():
	# wait until every registered plugin has settled (running, or off with a reason); the host starts them one by one
	expected = set(json.loads(registry.read_text())["plugins"])
	for _ in range(100):
		state = {p["name"]: p for p in request(path, {"op": "plugins", "action": "status"})["plugins"]}
		if set(state) >= expected and all(state[n]["state"] == "running" or state[n]["error"] for n in expected):
			break
		time.sleep(0.2)
	settled = set(state) >= expected and all(state[n]["state"] == "running" or state[n]["error"] for n in expected)
	check("every plugin settles within 20 seconds", settled, {n: state.get(n, {}).get("state", "missing") for n in sorted(expected)})
	if not settled:
		sys.exit(1)  # the checks below read every plugin's state

	# loading: the good ones run, every bad one says why and stops nobody
	check("the good plugins run", [n for n, p in state.items() if p["state"] == "running"] == ["busy", "calendar", "counter", "prisoner", "spinner", "surfer", "weather"], {n: p["error"] for n, p in state.items()})
	for name, words in {"broken": "panels/Bad.bx", "future": "written for the plugin interface 9", "needy": "no-such-program", "unversioned": "1.0 is not a semantic version", "tampered": "changed since its review", "sleeper": "elephant", "asker": "NoSuchModel", "forgetful": "needs one of everySeconds", "hasty": "has the day someday", "lazy": "has no function run()", "listed": "must be an object"}.items():
		check("%s says why it is off" % name, words in state[name]["error"], state[name]["error"])
	weather = state["weather"]
	check("views are found by folder", [(v["name"], v["kind"], v["size"]) for v in weather["views"]] == [("bar", "widget", "medium"), ("details", "panel", "large")], weather["views"])
	check("events are found by name", weather["events"] == ["onDownloadsDone", "onDownloadsFailed", "onForecastArrived", "onUsbAdded", "showMeeting"], weather["events"])
	check("settings are described", {s["name"]: s["type"] for s in weather["settings"]} == {"city": "text", "celsius": "boolean", "style": "choice", "days": "number", "key": "secret"}, weather["settings"])

	check("commands are found by folder", [(c["name"], c["summary"], c["usage"]) for c in weather["commands"]] == [("now", "Shows the weather now.", "bxos plugins run weather now [CITY] [DAYS] [--all]"), ("show-cities", "Gives the words back.", "bxos plugins run weather show-cities FIRST [OTHERS]")], weather["commands"])

	def command(name, *words, **options):
		return request(path, {"op": "plugins", "action": "run", "name": "weather", "command": name, "words": list(words), "options": options})

	check("a command runs with its defaults", command("now").get("value") == {"city": "Oslo", "days": 1, "all": False, "from": "Miami", "title": "El tiempo", "unit": True}, command("now"))
	check("words and options fill the arguments", command("now", "Madrid", all=True, days="3")["value"] | {"days": 3} == command("now")["value"] | {"city": "Madrid", "all": True, "days": 3}, command("now", "Madrid", all=True, days="3"))
	check("the last list takes the rest", command("show-cities", "Ana", "b", "c")["value"] == ["Hola Ana", "2 more: b, c"], command("show-cities", "Ana", "b", "c"))
	check("a command may give nothing", command("show-cities", "nothing") == {"ok": True, "value": ""}, command("show-cities", "nothing"))
	for words, options, said in [(["show-cities"], {}, "first is missing"), (["now", "a", "2", "true", "x"], {}, "too many words"), (["now"], {"wind": "1"}, "does not take --wind"), (["now", "a", "b"], {}, "days must be a number"), (["now", "a", "10"], {}, "days must be 9 or less"), (["later"], {}, "has no command later")]:
		answer = command(*words, **options)
		check("usage: %s" % said, answer.get("code") == "usage" and said in answer["error"], answer)
	answer = command("show-cities", "fail")
	check("a command that fails says why", answer.get("code") == "failed" and "no such city" in answer["error"] and "commands/ShowCities.bx" in answer["error"], answer)
	answer = command("show-cities", "slow")
	check("a slow command is ended", answer.get("code") == "failed" and "more than 3 seconds" in answer["error"], answer)
	check("a command needs a running plugin", request(path, {"op": "plugins", "action": "run", "name": "broken", "command": "x"})["code"] == "precondition")

	tasks = {t["name"]: t for t in weather["tasks"]}
	check("tasks say when they run", {n: t["when"] for n, t in tasks.items()} == {"Places.count": "every 5 seconds", "Places.report": "at 08:30 on weekdays", "Places.weekly": "at 23:59 on Sunday", "Places.broken": "every 2 hours"}, tasks)
	check("the next times are right", time.strftime("%H:%M", time.localtime(tasks["Places.report"]["next"] / 1000)) == "08:30" and time.localtime(tasks["Places.report"]["next"] / 1000).tm_wday < 5 and time.localtime(tasks["Places.weekly"]["next"] / 1000).tm_wday == 6 and 0 < tasks["Places.weekly"]["next"] / 1000 - time.time() <= 7 * 86400, tasks)

	def now():
		return {t["name"]: t for t in next(p for p in request(path, {"op": "plugins", "action": "status"})["plugins"] if p["name"] == "weather")["tasks"]}

	storage = folder / "state/plugins/storage/weather"
	kept = lambda: max([json.loads(f.read_text()).get("count", 0) for f in storage.glob("*.json")] or [0])
	for _ in range(60):
		if kept() >= 4:
			break
		time.sleep(0.2)
	check("a task starts with the plugin and runs again", kept() >= 4, kept())
	check("a task that fails says why and the plugin stays", "the printer is on fire" in now()["Places.broken"]["last"]["problem"] and now()["Places.count"]["last"]["problem"] == "", now())

	details = "interface:weather:details"
	shell = Client(path)
	shell.subscribe(details, "interface:weather:bar", "log:weather")

	def draw(type, data=None):
		answer = shell.answer(shell.send(details, type, data))
		return answer["data"].get("content") or answer["data"]

	def click(name, **values):
		return draw("action", {"name": name, "arguments": values})

	def live(matches, seconds=6):
		return shell.wait(lambda m: m["channel"] == details and m["type"] == "render" and "replyTo" not in m and matches(m["data"]["content"]), seconds)["data"]["content"]

	# a view: load, view, bind, visible, click, injection in both directions
	tree = draw("open")
	check("a panel opens", tree["element"] == "panel" and tree["properties"]["title"] == "Weather" and find(tree, "statistic", label="Miami", text="25°"), tree)
	check("a hidden element is not sent", not find(tree, "text", text="hidden"))
	check("a handler is injected", find(tree, "keyValue", label="Note", text="Hello Miami"), tree)
	check("typing comes back in the state", find(draw("change", {"name": "search", "value": "Mad"}), "input")["properties"]["value"] == "Mad")
	check("a toggle keeps true and false", find(draw("change", {"name": "celsius", "value": False}), "toggle")["properties"]["value"] is False)
	check("a click runs a function with its arguments", find(click("choose", city="Madrid"), "statistic", label="Madrid"))
	check("two models that need each other, a number and a secret", find(click("inspect"), "keyValue", label="Note")["properties"]["text"] == "wired true, days 5, key s3cret", find(click("inspect"), "keyValue", label="Note"))
	for name in ["$draw", "load", "setting", "nothing", "size", "toString"]:
		check("a click cannot call %s" % name, click(name).get("code") == "unknown-type", click(name))
	listed = click("many", rows=25)
	check("a long list shows its first rows", len(find(listed, "list")["children"]) == 10 and find(listed, "list")["properties"]["total"] == 25)
	check("and more when asked", len(find(click("$more", list="list1"), "list")["children"]) == 20)

	# events, messages and queues reach the open panel by themselves
	request(path, {"op": "emit", "event": {"kind": "usb.added", "text": "Stick"}})
	live(lambda t: find(t, "keyValue", label="Drive", text="Stick"))
	storage = folder / "state/plugins/storage/weather/storage.json"
	for _ in range(20):
		if json.loads(storage.read_text()).get("drive"):
			break
		time.sleep(0.1)
	check("an interceptor hears the event and keeps a value", json.loads(storage.read_text())["drive"] == "Stick/Stick")
	click("announce")
	live(lambda t: find(t, "keyValue", label="Forecast", text="sunny"))
	calendar = Client(path)
	calendar.ask("interface:calendar:day", "read") if calendar.subscribe("interface:calendar:day") else None
	calendar.ask("interface:calendar:day", "action", {"name": "meet"})
	live(lambda t: find(t, "keyValue", label="Note", text="meeting Standup"))
	started = time.time()
	click("download", cities=["A", "B", "C", "D", "Nowhere"])
	check("jobs do not hold up the click", time.time() - started < 0.15, time.time() - started)
	done = live(lambda t: find(t, "keyValue", label="Finished", text="4"))
	done = done if find(done, "keyValue", label="Problem", text="no such city") else draw("read")
	check("a failed job says why", "no such city" in find(done, "keyValue", label="Problem")["properties"]["text"] and "for Nowhere" in find(done, "keyValue", label="Problem")["properties"]["text"], done)
	check("a full queue refuses", click("flood").get("code") == "queue-full")

	# the internet for plugins: only listed websites, also after a redirect, and each contact is written down
	class Site(http.server.BaseHTTPRequestHandler):
		def do_POST(self):
			sent = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
			if self.path in places:
				self.send_response(302)
				self.send_header("Location", places[self.path])
				self.send_header("Content-Length", "0")
				self.end_headers()
				return
			body = json.dumps({"seen": "%s %s %s %s" % (self.command, sent, self.headers.get("X-Key"), self.headers.get("Content-Type"))}).encode()
			self.send_response(200)
			self.send_header("Content-Length", str(len(body)))
			self.end_headers()
			self.wfile.write(body)
		do_GET = do_POST

		def log_message(self, *_):
			pass

	site = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site)
	port = site.server_address[1]
	neighbour = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site)
	secure = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site)
	certificate = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
	certificate.minimum_version = ssl.TLSVersion.TLSv1_2
	certificate.load_cert_chain(folder / "site.pem", folder / "site.key")
	secure.socket = certificate.wrap_socket(secure.socket, server_side=True)
	places = {"/away": "http://localhost:%d/x" % port, "/here": "/end", "/neighbour": "http://127.0.0.1:%d/end" % neighbour.server_address[1], "/open": "http://127.0.0.1:%d/end" % port}
	for one in (site, neighbour, secure):
		threading.Thread(target=one.serve_forever, daemon=True).start()
	surfer = Client(path)
	surfer.subscribe("interface:surfer:web", "plugin:surfer")
	surfer.ask("interface:surfer:web", "read")

	def surf(address):
		surfer.ask("interface:surfer:web", "action", {"name": "ask", "arguments": {"address": address}})
		return surfer.wait(lambda m: m["type"] == "answer", 8)["data"]["text"]

	answer = surf("http://127.0.0.1:%d/plain" % port)
	check("a listed website answers", answer == '200 true POST {"hello":"you"} k1 application/json', answer)
	answer = surf("http://127.0.0.1:%d/here" % port)
	check("a redirect on the same website is followed", answer.startswith("200 true GET  k1"), answer)
	answer = surf("http://127.0.0.1:%d/neighbour" % port)
	check("another port of the same computer does not get the key", answer.startswith("200 true GET  None"), answer)
	answer = surf("https://127.0.0.1:%d/here" % secure.server_address[1])
	check("a redirect with encryption is followed", answer.startswith("200 true GET  k1"), answer)
	answer = surf("https://127.0.0.1:%d/open" % secure.server_address[1])
	check("a redirect that drops the encryption is stopped", answer == "bxos.blocked 127.0.0.1 sends the request on without encryption, so it was stopped", answer)
	answer = surf("http://127.0.0.1:1/nobody")
	check("a website that does not answer", answer.startswith("bxos.unreachable 127.0.0.1 did not answer"), answer)
	for address in ["http://127.0.0.1:%d/away" % port, "http://localhost:%d/x" % port, "http://127.0.0.1@localhost:%d/x" % port]:
		answer = surf(address)
		check("a website that is not listed is blocked: " + address, answer.startswith("bxos.blocked localhost was blocked"), answer)
	check("only web addresses", surf("file:///etc/passwd").startswith("bxos.failed not a web address"))
	contacts = json.loads((folder / "state/plugins/contacts/surfer.json").read_text())
	check("the contacts are written down", contacts["127.0.0.1"]["times"] == 10 and contacts["localhost"]["blocked"] == 3 and contacts["localhost"]["times"] == 0 and abs(contacts["localhost"]["last"] - time.time()) < 60, contacts)
	time.sleep(0.3)
	told = [line for line in (folder / "calls").read_text().splitlines() if "Surfer" in line]
	check("the user is told once for each website", len(told) == 2 and "It contacts 127.0.0.1" in told[0] and "tried to contact localhost" in told[1], told)

	# the shell interface: programs are started without a shell in between
	told = click("tell")
	check("a program gets its arguments as they are", find(told, "keyValue", label="Note", text="a b $HOME"), find(told, "keyValue", label="Note"))
	time.sleep(0.3)
	calls = (folder / "calls").read_text()
	check("a notification and a panel", "notify-send -a Weather -u normal -- Rain Take an umbrella" in calls and "noctalia msg panel-open bxos-plugin/weather:details" in calls, calls)

	# settings
	wrong = request(path, {"op": "plugins", "action": "setting", "name": "weather", "key": "style", "value": "huge"})
	check("a wrong choice is refused", not wrong["ok"] and "small, large" in wrong["error"], wrong)
	check("a wrong number is refused", not request(path, {"op": "plugins", "action": "setting", "name": "weather", "key": "days", "value": "many"})["ok"])
	check("a secret is set elsewhere", "bxos secrets set PLUGIN_WEATHER_KEY" in request(path, {"op": "plugins", "action": "setting", "name": "weather", "key": "key", "value": "x"})["error"])
	hidden = request(path, {"op": "plugins", "action": "reset", "name": "weather", "key": "key"})
	check("a reset never gives a secret", not hidden["ok"] and "s3cret" not in json.dumps(hidden) and "bxos secrets unset" in hidden["error"], hidden)
	check("a text becomes a number", request(path, {"op": "plugins", "action": "setting", "name": "weather", "key": "days", "value": "7"}) == {"ok": True, "value": 7})
	request(path, {"op": "plugins", "action": "setting", "name": "weather", "key": "city", "value": "Rome"})
	live(lambda t: find(t, "statistic", label="Rome", text="24°"))
	check("the settings are a small file", json.loads((folder / "config/plugins/weather.json").read_text()) == {"days": 7, "city": "Rome"})
	check("a reset gives the default", request(path, {"op": "plugins", "action": "reset", "name": "weather", "key": "city"})["value"] == "Miami")

	# a widget loads itself again while it is on the bar
	first = shell.ask("interface:weather:bar", "open")["data"]["content"]["properties"]["loads"]
	shell.wait(lambda m: m["channel"] == "interface:weather:bar" and "replyTo" not in m and m["data"]["content"]["properties"]["loads"] >= first + 2, 5)

	# the same panel on a second screen shows the same state; the last one to close it closes it
	draw("change", {"name": "search", "value": "shared"})
	second = Client(path)
	second.subscribe(details, "plugin:weather")
	check("a second screen shows the same state", find(second.ask(details, "open")["data"]["content"], "input")["properties"]["value"] == "shared")
	second.send(details, "close")
	time.sleep(0.3)
	check("closing one screen keeps the other", find(draw("read"), "input")["properties"]["value"] == "shared")
	# a screen that leaves sends both at once: the one that stays keeps its panel, and coming back at once is not a close
	second.send(details, "open")
	second.send(details, "close")
	second.ask("control", "unsubscribe", {"channels": [details]})
	time.sleep(0.3)
	check("leaving with both messages keeps the other", find(draw("read"), "input")["properties"]["value"] == "shared")
	alone = once(path, {"identifier": "alone", "channel": details, "type": "read"})
	check("one that does not listen gets its drawing once", [(m["type"], m["replyTo"]) for m in alone] == [("render", "alone")], alone)
	shell.send(details, "close")
	second.wait(lambda m: m["type"] == "details.closed")
	check("opening again starts fresh", find(draw("open"), "input")["properties"]["value"] == "")

	# problems stay where they are
	failed = click("fail")
	check("a failing click says where", failed["code"] == "failed" and failed["message"].startswith("this click fails (panels/Details.bx, line "), failed)
	check("a failing view says why, and comes back", draw("change", {"name": "search", "value": "explode"})["message"].startswith("the view exploded") and draw("change", {"name": "search", "value": ""})["element"] == "panel")
	started = time.time()
	check("a slow click is interrupted", click("wait")["code"] == "too-slow" and time.time() - started < 3, time.time() - started)
	check("its author reads it in the log", shell.wait(lambda m: m["channel"] == "log:weather" and "this click fails" in m["data"]["text"])["data"]["level"] == "ERROR")
	for _ in range(3):
		click("fail")
	shell.wait(lambda m: m["channel"] == details and m["type"] == "error" and "turned off" in m["data"]["message"])
	off = json.loads((folder / "state/plugins/stopped.json").read_text())
	check("five failures in a minute turn it off", "failed 5 times" in off["weather"]["reason"], off)
	time.sleep(0.5)
	check("onUnload ran", (folder / "state/plugins/storage/weather/unloaded.txt").exists())
	check("the user is told", "notify-send -a BxOS -u critical -- Weather was turned off" in (folder / "calls").read_text())
	check("its panel says it is off", "is off" in draw("open")["message"], draw("open"))
	check("the others go on", {p["name"]: p["state"] for p in request(path, {"op": "plugins", "action": "status"})["plugins"]}.get("calendar") == "running")
	check("it stays off", "weather" not in [p["name"] for p in request(path, {"op": "plugins", "action": "apply"})["plugins"]])
	(folder / "state/plugins/stopped.json").write_text("{}")
	again = {p["name"]: p for p in request(path, {"op": "plugins", "action": "apply"})["plugins"]}
	check("and starts again when it is turned on", again["weather"]["state"] == "running" and json.loads(storage.read_text())["starts"] == 2, again["weather"])

	# two views that need a model for the first time at the same moment get the same one, ready to use
	pair = Client(path)
	pair.subscribe("plugin:counter")
	for view in ["one", "two"]:
		pair.send("interface:counter:" + view, "action", {"name": "ask"})
	said = [pair.wait(lambda m: m["type"] == "said")["data"]["text"] for _ in range(2)]
	check("a model is made once, also for two views at a time", said[0] == said[1] and said[0].startswith("true "), said)

	# an endless calculation is ended, and everything else goes on
	spinner = Client(path)
	spinner.subscribe("interface:spinner:spin")
	spinner.ask("interface:spinner:spin", "open")
	spinner.send("interface:spinner:spin", "action", {"name": "spin"})
	check("an endless calculation is ended", spinner.wait(lambda m: m["type"] == "error", 8)["data"]["code"] == "too-slow")
	check("and the same plugin goes on", spinner.ask("interface:spinner:spin", "read")["data"].get("content", {}).get("element") == "text")

	# the same in onLoad(): only this plugin stays off
	register("stubborn")
	started = time.time()
	answer = {p["name"]: p["state"] for p in request(path, {"op": "plugins", "action": "apply"})["plugins"]}
	stopped = json.loads((folder / "state/plugins/stopped.json").read_text())
	check("an onLoad() that never ends turns only itself off", "15 seconds" in stopped.get("stubborn", {}).get("reason", "") and answer["calendar"] == "running" and time.time() - started < 25, stopped)

	work()
	prison()

	# a linked folder reloads on save, also after a mistake, and only the changed code
	home = write("draft", {"panels/Page.bx": panel('function view() { return interface.text( helper() ); }\nfunction helper() { return "one"; }'), "models/Base.bx": 'class { function say() { return "base one"; } }', "models/Child.bx": 'class extends="Base" {}', "panels/Heir.bx": panel('@Inject( "Child" ) property name="child";\nfunction view() { return interface.text( child.say() ); }')})
	register("draft", home, developed=True, fingerprint="")
	request(path, {"op": "plugins", "action": "apply"})
	author = Client(path)
	author.subscribe("interface:draft:page", "interface:draft:heir")
	check("a linked folder runs without a review", author.ask("interface:draft:page", "open")["data"]["content"]["properties"]["text"] == "one")
	author.ask("interface:draft:heir", "open")
	page = home / "panels/Page.bx"
	good = page.read_text()
	page.write_text(good.replace('"one"', '"two"'))
	author.wait(lambda m: m["type"] == "render" and m["data"]["content"]["properties"]["text"] == "two", 8)
	page.write_text(good.replace('"one"', '"one'))
	check("a mistake shows in the open panel", "Page.bx" in author.wait(lambda m: m["channel"] == "interface:draft:page" and m["type"] == "error", 8)["data"]["message"])
	page.write_text(good.replace('"one"', '"three"'))
	author.wait(lambda m: m["type"] == "render" and m["data"]["content"]["properties"]["text"] == "three", 8)
	(home / "models/Base.bx").write_text('class { function say() { return "base two"; } }')
	author.wait(lambda m: m["channel"] == "interface:draft:heir" and m["type"] == "render" and m["data"]["content"]["properties"]["text"] == "base two", 8)

	# turning off and removing
	known = json.loads(registry.read_text())
	known["plugins"]["calendar"]["enabled"] = False
	registry.write_text(json.dumps(known))
	names = [p["name"] for p in request(path, {"op": "plugins", "action": "apply"})["plugins"]]
	check("a plugin that is turned off stops", "calendar" not in names and "weather" in names, names)
	check("the bus says so", request(path, {"op": "last", "kind": "plugin.disabled"})["event"]["text"] == "calendar")
	waiting = shell.ask("control", "status")["data"]["waiting"]
	check("nothing of it is left", not [q for q in waiting if ":calendar:" in q], waiting)


def work():
	"""What the plugins work on, by name."""
	panel = Client(path)
	panel.subscribe("interface:busy:main")
	panel.ask("interface:busy:main", "open", {})

	def jobs():
		return next(p for p in request(path, {"op": "plugins", "action": "status"})["plugins"] if p["name"] == "busy")["jobs"]

	check("nothing runs", jobs() == {"count": 0, "names": []}, jobs())
	panel.ask("interface:busy:main", "action", {"name": "go", "arguments": {}})
	running = threading.Thread(target=lambda: request(path, {"op": "plugins", "action": "run", "name": "busy", "command": "wait"}))
	running.start()
	time.sleep(0.8)
	seen = jobs()
	check("the jobs have names", seen["count"] == 4 and sorted(seen["names"]) == ["Maps.draw", "Saves the map", "Waits a little"], seen)
	running.join()
	for _ in range(50):
		if jobs()["count"] == 0:
			break
		time.sleep(0.2)
	check("and are gone when they are done", jobs() == {"count": 0, "names": []}, jobs())


def asked():
	"""The questions about what is blocked: one for each, and only for what plugin.json lists."""
	def questions():
		return [line for line in (folder / "calls").read_text().splitlines() if "--action" in line]

	for _ in range(25):
		if len(questions()) == 2 and "bxos plugins allow" in (folder / "calls").read_text():
			break
		time.sleep(0.2)
	check("one question for each blocked permission", questions() == [
		"notify-send -a BxOS -u critical --wait --action=allow=Allow --action=keep=Keep blocked -- Prisoner wants to start the program echo It says: Says b hello /b .",
		"notify-send -a BxOS -u critical --wait --action=allow=Allow --action=keep=Keep blocked -- Prisoner wants to use the website 127.0.0.1 The plugin does not say what for."], questions())
	calls = (folder / "calls").read_text()
	check("Allow gives the program", "bxos plugins allow prisoner run:echo --yes" in calls, calls[-900:])
	check("closing the question gives nothing", "allow prisoner network:" not in calls)
	uses = json.loads((folder / "state/plugins/uses/prisoner.json").read_text())
	check("the questions are remembered", uses == {"run:echo": {"asked": True}, "network:127.0.0.1": {"asked": True}}, uses)
	used = json.loads((folder / "state/plugins/uses/surfer.json").read_text())
	check("the last use is written down", abs(used["network:127.0.0.1"]["last"] - time.time()) < 300, used)


def prison():
	"""What a plugin can and cannot reach from its sandbox."""
	cell = Client(path)
	cell.subscribe("interface:prisoner:cell", "plugin:prisoner")

	def attempt(name, *words):
		answer = cell.ask("interface:prisoner:cell", "action", {"name": "attempt", "arguments": {"what": name, "words": list(words)}})
		return answer["data"]["content"]["properties"]["text"] if "content" in answer["data"] else answer["data"]["message"]

	def state():
		return next(p for p in request(path, {"op": "plugins", "action": "status"})["plugins"] if p["name"] == "prisoner")

	home = str(folder)
	check("an allowed folder can be read", attempt("read", home + "/shared/file.txt") == "a letter", attempt("read", home + "/shared/file.txt"))
	check("but not changed", attempt("write", home + "/shared/new.txt").startswith("failed") and not (folder / "shared/new.txt").exists())
	attempt("write", home + "/open/new.txt")
	check("a folder allowed for writing can be changed", (folder / "open/new.txt").exists())
	# what a broken sandbox would show never goes to the log: only that it could be read
	for closed in [home + "/refused/file.txt", home + "/config/plugins.json", "/etc/passwd", str(registry), "/proc/%d/environ" % os.getpid()]:
		check("cannot read " + closed, attempt("read", closed).startswith("failed"), "it could")
	check("cannot change its own code", attempt("write", "/app/code/panels/Cell.bx").startswith("failed"))
	check("has nothing of the user's environment", attempt("environment", "FOLDER") == "nothing", attempt("environment", "FOLDER"))
	check("a program runs inside the sandbox only", attempt("system", "cat " + home + "/refused/file.txt").find("a secret") < 0, attempt("system", "cat " + home + "/refused/file.txt"))
	check("sees no other programs", int(attempt("processes")) < 8, attempt("processes"))
	check("has no internet of its own", attempt("connect").startswith("failed"), attempt("connect"))
	check("a program of the user needs its permission", "echo was blocked" in attempt("run", "echo"), attempt("run", "echo"))
	check("a website needs its permission", "127.0.0.1 was blocked" in attempt("web", "http://127.0.0.1:1/"), attempt("web", "http://127.0.0.1:1/"))
	check("another plugin's secret is not given", "no setting PLUGIN_WEATHER_KEY" in attempt("secret", "PLUGIN_WEATHER_KEY"), attempt("secret", "PLUGIN_WEATHER_KEY"))
	asked()
	check("the status lists what is allowed", state()["permissions"] == [{"permission": "run:echo", "allowed": False}, {"permission": "read:~/shared", "allowed": True}, {"permission": "write:~/open", "allowed": True}, {"permission": "read:~/refused", "allowed": False}, {"permission": "network:127.0.0.1", "allowed": False}], state()["permissions"])
	check("and the memory", 1000000 < state()["memory"] < 900000000, state()["memory"])

	# the user changes a permission: a program at once, a folder after a restart of this plugin
	register("prisoner", allowed=["run:echo", "read:~/refused"])
	request(path, {"op": "plugins", "action": "apply"})
	check("a program that is allowed later runs", attempt("run", "echo") == "hi", attempt("run", "echo"))
	check("a folder that is allowed later is there", attempt("read", home + "/refused/file.txt") == "a secret")
	check("and one that is taken back is gone", attempt("read", home + "/shared/file.txt").startswith("failed"))

	# a crash ends and restarts only this plugin
	cell.send("interface:prisoner:cell", "action", {"name": "attempt", "arguments": {"what": "crash", "words": []}})
	cell.wait(lambda m: m["type"] == "error" and "stopped" in m["data"]["message"], 8)
	for _ in range(40):
		if state()["state"] == "running":
			break
		time.sleep(0.2)
	check("a crash starts the plugin again", state()["state"] == "running", state())
	check("with its panel", attempt("read", home + "/refused/file.txt") == "a secret")
	check("the others did not notice", all(p["state"] == "running" for p in request(path, {"op": "plugins", "action": "status"})["plugins"] if p["name"] in ["calendar", "surfer"]))

	# stop until somebody starts it
	request(path, {"op": "plugins", "action": "stop", "name": "prisoner"})
	said = cell.wait(lambda m: m["type"] == "error", 8)["data"]
	check("who looks at it hears that the user stopped it", said["code"] == "stopped", said)
	said = cell.ask("interface:prisoner:cell", "open", {})["data"]
	check("and hears it again when a bar opens", said.get("code") == "stopped", said)
	check("stop keeps it stopped", state()["state"] == "stopped")
	request(path, {"op": "plugins", "action": "apply"})
	check("also after another change", state()["state"] == "stopped")
	request(path, {"op": "plugins", "action": "restart", "name": "prisoner"})
	check("until it is started", state()["state"] == "running", state())


if sys.argv[1] == "prepare":
	prepare()
else:
	try:
		run()
	except AssertionError as problem:
		import traceback
		traceback.print_exc()
		failures += 1
	sys.exit(1 if failures else 0)
