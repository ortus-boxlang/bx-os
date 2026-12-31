"""The checks of channels-test.sh. Usage: channels_test.py SOCKET"""
import sys, time
from channel_client import Client, once, request

path = sys.argv[1]
failures = 0


def check(name, good, seen=""):
	global failures
	if not good:
		failures += 1
		print("FAIL: %s %s" % (name, str(seen)[:600]))


# the old requests work as before
check("an old status still answers", request(path, {"op": "status"})["running"])
emitted = request(path, {"op": "emit", "event": {"kind": "usb.added", "text": "Stick", "data": {"size": 5}}})
check("an old emit still answers", emitted["ok"] and request(path, {"op": "last", "kind": "usb.added"})["event"]["text"] == "Stick")

one = Client(path)
check("subscribe answers", one.subscribe("system", "plugin:*", "interface:test:*")["data"]["subscribed"] == ["system", "plugin:*", "interface:test:*"])

# system events, in both directions
request(path, {"op": "emit", "event": {"kind": "disk.added", "text": "Backup", "data": {"path": "/x"}}})
event = one.wait(lambda m: m["channel"] == "system")
check("an event arrives on the system channel", event["type"] == "disk.added" and event["data"]["text"] == "Backup" and event["data"]["details"] == {"path": "/x"}, event)
check("the envelope has its fields in order", list(event) == ["identifier", "channel", "type", "source", "time", "data"] and isinstance(event["time"], int), list(event))
check("a listener inside the service heard it", one.wait(lambda m: m["type"] == "heard" and m["data"]["text"] == "Backup")["data"]["type"] == "disk.added")

# refusals say why
for line, code, words in [
	("hello", "unreadable", "one JSON object"),
	('{"channel":"control","type":"status","city":"Miami"}', "invalid", "city"),
	('{"channel":"","type":"status"}', "invalid", "needs a channel"),
	('{"channel":"control"}', "invalid", "needs a type"),
	('{"channel":"control","type":"subscribe","data":{}}', "invalid", "data.channels"),
	('{"channel":"control","type":"subscribe","data":{"channels":"system"}}', "invalid", "a list"),
	('{"channel":"control","type":"subscribe","data":[1]}', "invalid", "an object"),
	('{"channel":"control","type":"dance"}', "unknown-type", "dance"),
	('{"channel":"plugin:weather","type":"forecast.arrived"}', "unknown-channel", "plugin:weather"),
	('{"channel":"system","type":"usb.added"}', "unknown-channel", "system"),
	('{"channel":"interface:test:a","type":"change","data":{"name":"city"}}', "invalid", "data.value"),
	('{"channel":"interface:test:a","type":"dance"}', "unknown-type", "dance"),
]:
	one.raw(line)
	error = one.wait(lambda m: m["type"] == "error")
	check("refused as %s: %s" % (code, line), error["data"]["code"] == code and words in error["data"]["message"], error)

# a view answers, in order, and a second view is not held up by a slow one
check("a read is answered", one.ask("interface:test:a", "read")["data"]["content"] == {"rows": [1, 2]})
sent = [one.send("interface:test:order", "change", {"name": "text", "value": n}) for n in range(60)]
values = [one.wait(lambda m: m["channel"] == "interface:test:order")["data"]["value"] for _ in sent]
check("sixty changes come back in order", values == list(range(60)), values)
failed = one.ask("interface:test:a", "action", {"name": "fail"})
check("a failing click says why", failed["type"] == "error" and failed["data"] == {"code": "failed", "message": "this one fails"}, failed)
started = time.time()
slow = one.send("interface:test:slow", "action", {"name": "sleep"})
one.ask("interface:test:a", "read")
check("a slow view does not hold up another", time.time() - started < 0.5, time.time() - started)
late = one.answer(slow)
check("a click over the limit is interrupted", late["data"]["code"] == "too-slow" and 0.8 < time.time() - started < 2.5, late)
check("the view works again afterwards", one.ask("interface:test:slow", "read")["type"] == "render")
one.answer(one.send("interface:test:spin", "action", {"name": "spin"}))
check("a job that ignores the interruption is noticed", one.ask("interface:test:a", "action", {"name": "stuck"})["data"]["stuck"] == 1)

# queues
started = time.time()
one.ask("interface:test:a", "action", {"name": "jobs", "arguments": {"queue": "four", "workers": 4, "count": 12, "pause": 200}})
for _ in range(12):
	one.wait(lambda m: m["type"] == "job.done")
spent = time.time() - started
check("twelve jobs of 200 ms on four workers run side by side", 0.55 < spent < 1.6, spent)
one.ask("interface:test:a", "action", {"name": "jobs", "arguments": {"queue": "tiny", "workers": 1, "limit": 2, "count": 6, "pause": 300}})
check("a full queue refuses a job", one.wait(lambda m: m["type"] == "job.refused")["channel"] == "plugin:test")
one.ask("interface:test:a", "action", {"name": "close"})
waiting = one.ask("control", "status")["data"]["waiting"]
check("closed queues are gone", not [name for name in waiting if name.startswith("queue:test:")], waiting)

# noise on one channel never pushes another channel's messages out, and the history is bounded
quiet = Client(path)
quiet.subscribe("system", "plugin:noise")
one.ask("interface:test:a", "action", {"name": "noise", "arguments": {"count": 3000}}, 20)
request(path, {"op": "emit", "event": {"kind": "wake", "text": "after the noise"}})
check("a system event gets through the noise", quiet.wait(lambda m: m["channel"] == "system")["type"] == "wake")
history = one.ask("control", "history", {"channel": "plugin:noise"})["data"]["messages"]
check("the history keeps the newest 200", len(history) == 200 and history[-1]["data"]["number"] == 3000, len(history))
check("a view keeps only its newest drawing", len(one.ask("control", "history", {"channel": "interface:test:order"})["data"]["messages"]) == 1)

# long lines in parts, whole again at the other end
parts = Client(path)
parts.subscribe("interface:test:large", partSize=16000)
whole = 'a"é😀' * 40000
parts.send("interface:test:large", "action", {"name": "large"})
drawing = parts.wait(lambda m: m["type"] == "render")
check("a long drawing arrives whole", drawing["data"]["text"] == whole, len(drawing["data"]["text"]))
check("no line is longer than 64 KB", max(parts.lines) < 65536 and len(parts.lines) > 10, max(parts.lines))

# a helper that sends one message and closes its side still gets its answer; unsubscribe stops
back = once(path, {"identifier": "alone", "channel": "interface:test:a", "type": "action", "data": {"name": "fail"}})
check("one message, then the end: the answer still comes", len(back) == 1 and back[0]["replyTo"] == "alone", back)
quiet.ask("control", "unsubscribe", {"channels": ["system"]})
request(path, {"op": "emit", "event": {"kind": "sleep"}})
time.sleep(0.3)
check("nothing arrives after unsubscribe", not [m for m in quiet.kept + list(quiet.arrived.queue) if m and m["type"] == "sleep"])
quiet.close()
parts.close()
time.sleep(0.3)
state = one.ask("control", "status")["data"]
check("clients that left are forgotten", state["connections"] == 1, state["connections"])
sys.exit(1 if failures else 0)
