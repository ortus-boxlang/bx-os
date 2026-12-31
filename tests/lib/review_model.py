"""A fake local model for plugins-test.sh. Answers with the text in FOLDER/model-answer; the text CUT means an answer that was cut short.
Writes its port to FOLDER/model-port and the last question to FOLDER/model-request, its path to model-path and its key to model-key. Usage: review_model.py FOLDER"""
import http.server, json, pathlib, sys

folder = pathlib.Path(sys.argv[1])


class Model(http.server.BaseHTTPRequestHandler):
	def reply(self, body):
		data = json.dumps(body).encode()
		self.send_response(200)
		self.send_header("Content-Type", "application/json")
		self.send_header("Content-Length", str(len(data)))
		self.end_headers()
		self.wfile.write(data)

	def do_GET(self):
		self.reply({"status": "ok"})

	def do_POST(self):
		(folder / "model-path").write_text(self.path)
		(folder / "model-key").write_text(self.headers.get("Authorization", ""))
		(folder / "model-request").write_bytes(self.rfile.read(int(self.headers["Content-Length"])))
		text = (folder / "model-answer").read_text().strip()
		cut = text == "CUT"
		self.reply({"choices": [{"finish_reason": "length" if cut else "stop", "message": {"role": "assistant", "content": '{"summary":"It' if cut else text}}]})

	def log_message(self, *arguments):
		pass


server = http.server.HTTPServer(("127.0.0.1", 0), Model)
(folder / "model-port").write_text(str(server.server_port))
server.serve_forever()
