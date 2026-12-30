"""A small client for the channels of the BxOS event bus, for the tests."""
import json, queue, socket, threading, time


class Client:
	"""One connection. Messages arrive on a thread of their own; parts are joined."""

	def __init__(self, path):
		self.socket = socket.socket(socket.AF_UNIX)
		self.socket.connect(path)
		self.arrived = queue.Queue()
		self.kept = []
		self.lines = []
		self.pieces = {}
		self.number = 0
		threading.Thread(target=self._read, daemon=True).start()

	def _read(self):
		for line in self.socket.makefile("r", encoding="utf-8"):
			self.lines.append(len(line.encode("utf-8")))
			message = json.loads(line)
			if message["type"] == "part":
				part = message["data"]
				pieces = self.pieces.setdefault(part["of"], [])
				pieces.append(part["text"])
				if len(pieces) < part["count"]:
					continue
				message = json.loads("".join(self.pieces.pop(part["of"])))
			self.arrived.put(message)
		self.arrived.put(None)

	def raw(self, text):
		self.socket.sendall((text + "\n").encode("utf-8"))

	def send(self, channel, type, data=None, **more):
		self.number += 1
		identifier = "test-%d" % self.number
		self.raw(json.dumps({"identifier": identifier, "channel": channel, "type": type, "data": data or {}, **more}))
		return identifier

	def wait(self, matches, seconds=10):
		"""The first message that matches; the ones that do not are kept for a later wait."""
		for message in list(self.kept):
			if matches(message):
				self.kept.remove(message)
				return message
		until = time.time() + seconds
		while time.time() < until:
			try:
				message = self.arrived.get(timeout=max(0.01, until - time.time()))
			except queue.Empty:
				break
			if message is None:
				break
			if matches(message):
				return message
			self.kept.append(message)
		raise AssertionError("nothing matched in %s s; kept: %s" % (seconds, json.dumps(self.kept[-5:])[:1500]))

	def answer(self, identifier, seconds=10):
		return self.wait(lambda m: m.get("replyTo") == identifier, seconds)

	def ask(self, channel, type, data=None, seconds=10):
		return self.answer(self.send(channel, type, data), seconds)

	def subscribe(self, *channels, **more):
		return self.ask("control", "subscribe", {"channels": list(channels), **more})

	def close(self):
		self.socket.shutdown(socket.SHUT_RDWR)
		self.socket.close()


def request(path, fields):
	"""One old request: one JSON line there, one back."""
	with socket.socket(socket.AF_UNIX) as s:
		s.connect(path)
		s.sendall((json.dumps(fields) + "\n").encode())
		return json.loads(s.makefile("r").readline())


def once(path, message):
	"""Sends one message, closes the sending side, and gives everything that came back (what a helper program does)."""
	with socket.socket(socket.AF_UNIX) as s:
		s.connect(path)
		s.sendall((json.dumps(message) + "\n").encode())
		s.shutdown(socket.SHUT_WR)
		return [json.loads(line) for line in s.makefile("r")]
