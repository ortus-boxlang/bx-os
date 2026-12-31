"""The checks of plugin-adapter-test.sh. Usage: plugin_adapter_test.py ROOT SCRATCH_FOLDER"""
import json, os, pathlib, queue, re, signal, subprocess, sys, threading, time

root, folder = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
adapter = (root / "src/resources/templates/plugin-adapters/noctalia/adapter.luau").read_text()
failures = 0


def check(name, good, seen=""):
	global failures
	if not good:
		failures += 1
		print("FAIL: %s %s" % (name, str(seen)[:500]))


# every element the interface can make is drawn, and every tone and size has a look
elements = (root / "src/resources/templates/events/bxos/plugins/Elements.bx").read_text()
made = set(re.findall(r'return make\( "(\w+)"', elements))
drawn = set(re.findall(r"^function ELEMENTS\.(\w+)\(", adapter, re.M))
check("elements are found", len(made) > 25, made)
check("every element is drawn", made == drawn, made ^ drawn)
for name, table in {"tone": "TONE", "size": "TEXT_SIZE"}.items():
	allowed = set(re.findall(r'"(\w+)"', re.search(r'"%s": \[([^\]]*)\]' % name, elements).group(1)))
	known = set(re.findall(r"(\w+) =", re.search(r"^local %s = \{(.*)\}" % table, adapter, re.M).group(1)))
	check("every %s has a look" % name, allowed == known, allowed ^ known)

# Noctalia keeps the text of a focused field, so a field that the plugin emptied needs a new key and the focus (seen in the real shell)
for name in ("input", "search"):
	body = re.search(r"^function ELEMENTS\.%s\(.*?^end" % name, adapter, re.M | re.S).group(0)
	check("the plugin can empty a field: %s" % name, "fieldKey(" in body and "key = name" in body, body)
check("changed fields are noted before drawing", re.search(r"noteFields\(tree\)\n\s*options\.show\(tree, nil\)", adapter))


# two screens with the same view: identifiers of their own, and what the other one did is drawn too
check("every screen has its own identifiers", "own = options.view" in adapter and "shell%-(%d+)%.pipe$" in adapter and "identifier = own .. count" in adapter)
check("only an old answer to this screen is dropped", re.search(r"if isOwn then\n\s*if replyTo ~= waiting then", adapter))
# without XDG_RUNTIME_DIR the socket is where the service puts it: /tmp/bxos-USER (bxos.util.Env.runtime)
places = re.search(r'^D=.*?(?=; S=)', adapter, re.M).group(0)
for wanted, settings in {"/tmp/bxos-ana": {"USER": "ana"}, "/tmp/bxos-eva": {"LOGNAME": "eva"}, "/run/user/7/bxos": {"XDG_RUNTIME_DIR": "/run/user/7", "USER": "ana"}}.items():
	place = subprocess.run(["sh", "-c", places + '; printf %s "$D"'], env={"PATH": os.environ["PATH"], **settings}, capture_output=True, text=True).stdout
	check("the socket is found in %s" % wanted, place == wanted, place)

# the loop that keeps the connection
sockets = folder / "run/bxos"


def service():
	settings = {**os.environ, "FOLDER": str(folder)}
	text = (folder / "classes/service.bxs").read_text().replace('"/run/events.sock"', '"/run/bxos/events.sock"')
	(folder / "classes/service.bxs").write_text(text)
	return subprocess.Popen(["boxlang", "service.bxs"], cwd=folder / "classes", env=settings, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


lines = queue.Queue()


def wait(matches, seconds=15):
	seen = []
	until = time.time() + seconds
	while time.time() < until:
		try:
			line = json.loads(lines.get(timeout=max(0.01, until - time.time())))
		except queue.Empty:
			break
		seen.append(line)
		if matches(line):
			return line
	raise AssertionError("nothing matched; saw %s" % json.dumps(seen)[:600])


def say(pipe, *messages):
	"""As the adapter does it: a short program writes the lines into the pipe."""
	text = "\n".join(json.dumps(m) for m in messages)
	subprocess.run(["sh", "-c", 'printf "%s\\n" "$1" 1<>"$2"', "sh", text, pipe], check=True)


(folder / "loop.sh").write_text(re.search(r"^local LOOP = \[\[\n(.*?)\]\]", adapter, re.M | re.S).group(1))
(sockets / "shell-999999.pipe").unlink(missing_ok=True)
os.mkfifo(sockets / "shell-999999.pipe")
# the shell that starts the loop, as Noctalia does: a parent that can die
parent = subprocess.Popen([sys.executable, "-c", "import subprocess,sys,time\nsubprocess.Popen(['sh', sys.argv[1]])\ntime.sleep(1000)", str(folder / "loop.sh")], env={**os.environ, "XDG_RUNTIME_DIR": str(folder / "run")}, stdout=subprocess.PIPE, text=True)
threading.Thread(target=lambda: [lines.put(line) for line in parent.stdout], daemon=True).start()
running = None
try:
	check("it says that the service is not there", wait(lambda m: m.get("adapter") == "down"))
	check("the pipe of a dead loop is removed", not (sockets / "shell-999999.pipe").exists())
	running = service()
	pipe = wait(lambda m: m.get("adapter") == "up")["file"]
	channel = "interface:test:view"
	say(pipe, {"identifier": "s", "channel": "control", "type": "subscribe", "data": {"channels": [channel], "partSize": 16000}}, {"identifier": "o", "channel": channel, "type": "read"})
	check("a view is read", wait(lambda m: m.get("replyTo") == "o")["type"] == "render")
	for number in range(40):
		say(pipe, {"identifier": "c%d" % number, "channel": channel, "type": "change", "data": {"name": "x", "value": number}})
	order = [wait(lambda m: m.get("type") == "render")["data"]["value"] for _ in range(40)]
	check("what the user does stays in order", order == list(range(40)), order)
	say(pipe, {"identifier": "big", "channel": channel, "type": "action", "data": {"name": "large"}})
	parts = [wait(lambda m: m["type"] == "part")]
	while len(parts) < parts[0]["data"]["count"]:
		parts.append(wait(lambda m: m["type"] == "part"))
	whole = json.loads("".join(p["data"]["text"] for p in sorted(parts, key=lambda p: p["data"]["index"])))
	check("a large drawing arrives whole", whole["replyTo"] == "big" and len(whole["data"]["text"]) > 150000)
	os.killpg(running.pid, signal.SIGKILL)
	wait(lambda m: m.get("adapter") == "down")
	running = service()
	pipe = wait(lambda m: m.get("adapter") == "up")["file"]
	say(pipe, {"identifier": "s2", "channel": "control", "type": "subscribe", "data": {"channels": [channel]}}, {"identifier": "again", "channel": channel, "type": "read"})
	check("it comes back after a restart of the service", wait(lambda m: m.get("replyTo") == "again")["type"] == "render")
	parent.kill()
	parent.wait()
	for _ in range(40):
		if not os.path.exists(pipe):
			break
		time.sleep(0.1)
	check("it ends with the shell and leaves nothing", not os.path.exists(pipe))
except AssertionError as problem:
	print("FAIL: %s" % problem)
	failures += 1
finally:
	parent.kill()
	if running:
		os.killpg(running.pid, signal.SIGKILL)
sys.exit(1 if failures else 0)
