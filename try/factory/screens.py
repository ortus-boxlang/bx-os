#!/usr/bin/env python3
# Screenshots of Setup on a real Try BxOS desktop, for CI (the job "Setup screenshots" in .github/workflows/ci.yml).
#
#   screens.py IMAGE OUTDIR
#
# Boots IMAGE (a Try image built with the screens phase of build-image.sh: first boot answers itself) under QEMU with KVM, waits for the Setup
# panel to open by itself at the first login, then clicks the green button of each page (Get started, Next, then Apply on the last page; on
# the Administrator password page it types SCREENS_PASSWORD and Enter instead) and
# saves a picture of every page: OUTDIR/NN-*.png. It also keeps a frame every 2 seconds and makes OUTDIR/setup.mp4 from them, and saves the
# serial console as OUTDIR/serial.log. After Setup, the image's tour (bxos-ci-tour) opens each Security center page and says in the serial
# log when a page is ready: its picture is OUTDIR/security-NAME.png, and the frames from the first page to the end make OUTDIR/security.mp4.
# Once the desktop is up it also checks BxOS as a VM guest (website/docs/try/vm-guests.md) through the QEMU guest agent: the agent answers (udev
# started it), `bxos vm guest status` says kvm with its tools installed, a 9p share is listed and mounts with the right content, the SPICE
# agent's socket is active when QEMU has SPICE, and the session hook ran. It also checks bxos-try (website/docs/try/guest-package.md) as the Try app
# would use it: the host settings arrive as the bxostry.host credential (SMBIOS type 11) and land in /run/bxos-try/host.json, and the
# status port says hello and sends the status report. The results go to OUTDIR/guest.json.
# Needs qemu-system-x86_64, OVMF, python3-pil and ffmpeg. Exit 0 when it got to the last page, every guest check passed and the
# recorded audio (OUTDIR/audio.wav) holds the startup sound, 1 otherwise.
import array, base64, json, os, re, shutil, socket, subprocess, sys, threading, time, wave
from PIL import Image, ImageChops, ImageStat

W, H = 1280, 800
PANEL = (48, 52, 70)  # the panel's background (bxos/setup)
GREEN = (0, 255, 120)  # a primary pill (Get started, Next, Apply)


class Qmp:
	"""A QMP connection: commands are sent one at a time, events are skipped."""

	def __init__(self, path):
		for _ in range(100):
			try:
				self.s = socket.socket(socket.AF_UNIX)
				self.s.connect(path)
				break
			except OSError:
				time.sleep(0.2)
		self.f = self.s.makefile("rw")
		self.lock = threading.Lock()
		json.loads(self.f.readline())
		self.cmd("qmp_capabilities")

	def cmd(self, name, **args):
		with self.lock:
			self.f.write(json.dumps({"execute": name, "arguments": args}) + "\n")
			self.f.flush()
			while True:
				r = json.loads(self.f.readline())
				if "return" in r or "error" in r:
					return r

	def shot(self, path):
		self.cmd("screendump", filename=path, format="png")
		for _ in range(50):
			if os.path.exists(path) and os.path.getsize(path) > 0:
				try:
					return Image.open(path).convert("RGB")
				except OSError:
					pass
			time.sleep(0.1)
		return None

	def tap(self, qcode):
		"""Presses and releases one key in a single event batch. send-key holds a key for 100 ms, and while the guest is busy a late
		release passes the compositor's repeat delay, so one key turns into several (the password page saw 26 characters for 20)."""
		key = {"type": "qcode", "data": qcode}
		self.cmd("input-send-event", events=[{"type": "key", "data": {"down": True, "key": key}}, {"type": "key", "data": {"down": False, "key": key}}])

	def type(self, text):
		"""Types lowercase letters and digits, then Enter, on the virtual keyboard."""
		for ch in text:
			self.tap(ch)
			time.sleep(0.08)
		self.tap("ret")

	def click(self, x, y):
		ax, ay = int(x * 32767 / (W - 1)), int(y * 32767 / (H - 1))
		self.cmd("input-send-event", events=[{"type": "abs", "data": {"axis": "x", "value": ax}}, {"type": "abs", "data": {"axis": "y", "value": ay}}])
		time.sleep(0.3)
		for down in (True, False):
			self.cmd("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": "left"}}])
			time.sleep(0.15)


class Qga:
	"""The QEMU guest agent: runs programs in the guest as root and returns their output."""

	def __init__(self, path, wait=300):
		self.s = None
		start = time.time()
		while time.time() - start < wait:
			try:
				s = socket.socket(socket.AF_UNIX)
				s.settimeout(10)
				s.connect(path)
				self.s, self.f = s, s.makefile("rw")
				if self.call("guest-sync", id=4242, timeout=10) == 4242:
					return
			except (OSError, ValueError):
				pass
			if self.s is not None:
				self.s.close()
			self.s = None
			time.sleep(5)

	def call(self, name, timeout=30, **args):
		self.s.settimeout(timeout)
		self.f.write(json.dumps({"execute": name, "arguments": args}) + "\n")
		self.f.flush()
		while True:
			r = json.loads(self.f.readline())
			if "return" in r:
				return r["return"]
			if "error" in r:
				raise ValueError(r["error"].get("desc", "error"))

	def run(self, argv, timeout=120):
		"""Runs argv in the guest; returns (exit code, stdout plus stderr)."""
		env = ["HOME=/root", "PATH=/usr/local/sbin:/usr/local/bin:/usr/bin", "TERM=dumb"]
		pid = self.call("guest-exec", path=argv[0], arg=argv[1:], env=env, **{"capture-output": True})["pid"]
		start = time.time()
		while time.time() - start < timeout:
			st = self.call("guest-exec-status", pid=pid)
			if st.get("exited"):
				text = "".join(base64.b64decode(st.get(k, "")).decode(errors="replace") for k in ("out-data", "err-data"))
				return st.get("exitcode", 1), text
			time.sleep(1)
		return 124, "timed out"


class TryPort:
	"""The host side of one bxos-try port (a QEMU socket chardev): JSON lines both ways."""

	def __init__(self, path, wait=120):
		self.s, self.buf = None, b""
		start = time.time()
		while time.time() - start < wait:
			try:
				s = socket.socket(socket.AF_UNIX)
				s.connect(path)
				self.s = s
				return
			except OSError:
				time.sleep(2)

	def read(self, kind, wait=120):
		"""The next message of this type from the guest, or None."""
		start = time.time()
		while time.time() - start < wait:
			while b"\n" in self.buf:
				line, self.buf = self.buf.split(b"\n", 1)
				try:
					m = json.loads(line)
				except ValueError:
					continue
				if isinstance(m, dict) and m.get("type") == kind:
					return m
			self.s.settimeout(max(1, wait - (time.time() - start)))
			try:
				chunk = self.s.recv(65536)
			except OSError:
				return None
			if not chunk:
				return None
			self.buf += chunk
		return None

	def send(self, msg):
		self.s.sendall((json.dumps(msg) + "\n").encode())


def try_checks(g, status_path, check):
	"""bxos-try: the credential reached host.json, and the status port talks."""
	code, text = g.run(["/usr/bin/pacman", "-Q", "bxos-try"])
	check("bxos-try is installed", code == 0, text)
	if code != 0:
		return
	code, text = g.run(["/usr/bin/cat", "/run/bxos-try/host.json"])
	try:
		host = json.loads(text)
	except ValueError:
		host = {}
	check("bxos-try host: the credential is in host.json", host.get("host") == "windows" and host.get("timezone") == "America/Chicago" and host.get("keyboard") == "us-intl", text)
	port = TryPort(status_path)
	hello = port.read("hello") if port.s else None
	check("bxos-try status port: the guest says hello", bool(hello) and hello.get("side") == "guest", json.dumps(hello))
	if hello:
		port.send({"v": 1, "type": "hello", "side": "host", "package": "screens", "protocols": {"status": [1]}})
		st = port.read("status")
		check("bxos-try status port: the report arrives", bool(st) and bool(st.get("kernel", {}).get("running")) and "status" in st.get("ports", []), json.dumps(st))
	code, text = g.run(["/usr/bin/bxos-try", "status", "--json"])
	check("bxos-try status --json lists the status port", code == 0 and '"status"' in text, text)


def startup_sound(path):
	"""The startup sound check (setup sounds): the guest's audio, recorded by QEMU's wav backend, holds sound and not only silence.

	Returns (passed, detail)."""
	try:
		with wave.open(path, "rb") as w:
			if w.getsampwidth() != 2:
				return False, "the recording is not 16-bit (%d bytes a sample)" % w.getsampwidth()
			frames, rate = w.getnframes(), w.getframerate()
			samples = array.array("h", w.readframes(frames))
	except (OSError, EOFError, wave.Error) as e:
		return False, "no recording: %s" % e
	if sys.byteorder == "big":
		samples.byteswap()
	peak = max((abs(v) for v in samples), default=0)
	loud = sum(1 for v in samples if abs(v) > 1000)
	detail = "%.1f s recorded, peak %d, %d loud samples" % (frames / float(rate or 1), peak, loud)
	# startup.wav is about 2 s at -3 dB: well over a tenth of a second of samples above 1000 means it played
	return loud > rate * w.getnchannels() // 10, detail


def guest_checks(qga_path, token, spice, out, status_path=None):
	"""The VM guest checks; writes OUTDIR/guest.json and returns True when every one passed."""
	results = []

	def check(name, passed, detail=""):
		results.append({"check": name, "ok": bool(passed), "detail": detail[-400:]})
		print("guest: %s %s%s" % ("ok  " if passed else "FAIL", name, "" if passed else ": " + detail[-400:]))

	def data(text):
		try:
			return json.loads(text).get("data", {})
		except ValueError:
			return {}

	g = Qga(qga_path)
	check("the QEMU guest agent answers (udev started it)", g.s is not None)
	if g.s is not None:
		code, text = g.run(["/usr/local/bin/bxos", "vm", "guest", "status", "--json"])
		st = data(text)
		check("vm guest status: kvm", code == 0 and st.get("hypervisor") == "kvm", text)
		check("vm guest status: its tools are installed", bool(st.get("packages")) and all(p.get("installed") for p in st["packages"]), text)
		code, text = g.run(["/usr/local/bin/bxos", "vm", "guest", "folders", "--json"])
		check("vm guest folders: the 9p share is listed", {"name": "hostshare", "type": "9p"} in data(text).get("folders", []), text)
		code, text = g.run(["/usr/local/bin/bxos", "vm", "guest", "mount", "hostshare", "--at=/mnt/hostshare", "--yes", "--json"])
		check("vm guest mount: mounts the share", code == 0, text)
		code, text = g.run(["/usr/bin/cat", "/mnt/hostshare/hello.txt"])
		check("the mounted share has the host's file", code == 0 and text.strip() == token, text)
		if spice:
			code, text = g.run(["/usr/bin/systemctl", "is-active", "spice-vdagentd.socket"])
			check("the SPICE agent's socket is active (udev started it)", text.strip() == "active", text)
		code, text = g.run(["/usr/bin/sh", "-c", "ls /home/*/.local/state/bxos/vm-guest-animations"])
		check("the session hook ran at login (animations off once)", code == 0, text)
		if status_path:
			try_checks(g, status_path, check)
	with open(os.path.join(out, "guest.json"), "w") as f:
		json.dump(results, f, indent="\t")
	return bool(results) and all(r["ok"] for r in results)


def first_use(qga_path, out, part):
	"""The installs on first use (bxos-ci-first-use, try/factory/first-use-check.sh) as sam; adds to OUTDIR/first-use.txt.

	@param qga_path The QEMU guest agent's socket.
	@param out The output folder.
	@param part image (before Setup installs anything) or installs (after Setup).
	@return True when every check passed.
	"""
	g = Qga(qga_path)
	if g.s is None:
		text, code = "FAIL the QEMU guest agent does not answer\n", 1
	else:
		code, text = g.run(["/usr/local/sbin/bxos-ci-first-use", "sam", part], timeout=4800)
	with open(os.path.join(out, "first-use.txt"), "a") as f:
		f.write(text)
	print(text, end="")
	return code == 0


def has_spice():
	"""Tells whether this QEMU has SPICE (Ubuntu ships it in qemu-system-modules-spice)."""
	try:
		r = subprocess.run(["qemu-system-x86_64", "-machine", "none", "-display", "none", "-spice", "port=0,disable-ticketing=on", "-S", "-daemonize",
							"-pidfile", "/tmp/spice-probe.pid"], capture_output=True, timeout=20)
		if r.returncode == 0 and os.path.exists("/tmp/spice-probe.pid"):
			subprocess.run(["kill", open("/tmp/spice-probe.pid").read().strip()])
			return True
	except (OSError, subprocess.TimeoutExpired):
		pass
	return False


def near(p, c, d=30):
	return all(abs(a - b) <= d for a, b in zip(p, c))


def panel_open(im):
	"""True when the middle of the screen is mostly the panel's background."""
	sm = im.resize((64, 40))
	box = [sm.getpixel((x, y)) for x in range(12, 52) for y in range(8, 32)]
	return sum(near(p, PANEL, 12) for p in box) > len(box) * 0.45


def password_pill(im):
	"""The centre of Setup's password page Continue (a green pill centred under the field, higher than the page buttons), or None."""
	pill = green_pill(im, top=200)
	return pill if pill is not None and abs(pill[0] - W // 2) < 80 and pill[1] < 430 else None


def green_pill(im, top=430):
	"""The center of the lowest, rightmost solid green pill below `top` (the page's primary button), or None."""
	px = im.load()
	seen = set()
	best = None
	for y in range(top, H, 3):
		for x in range(0, W, 3):
			if (x, y) in seen or not near(px[x, y], GREEN, 40):
				continue
			stack, pts = [(x, y)], []
			seen.add((x, y))
			while stack:
				cx, cy = stack.pop()
				pts.append((cx, cy))
				for nx, ny in ((cx + 3, cy), (cx - 3, cy), (cx, cy + 3), (cx, cy - 3)):
					if 0 <= nx < W and top <= ny < H and (nx, ny) not in seen and near(px[nx, ny], GREEN, 40):
						seen.add((nx, ny))
						stack.append((nx, ny))
			xs, ys = [p[0] for p in pts], [p[1] for p in pts]
			w, h = max(xs) - min(xs), max(ys) - min(ys)
			if len(pts) > 150 and 60 <= w <= 320 and 20 <= h <= 70:
				c = ((min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2)
				if best is None or (c[1], c[0]) > (best[1], best[0]):
					best = c
	return best


def blank(im):
	"""True for a screen of one flat color (a frame caught while the screen changes, or a blanked screen)."""
	return im is None or max(ImageStat.Stat(im.resize((160, 100))).stddev) < 6


def same(a, b):
	if a is None or b is None:
		return False
	diff = ImageChops.difference(a.resize((320, 200)), b.resize((320, 200))).convert("L")
	return sum(1 for v in diff.getdata() if v > 24) < 40


def tour_lines(path, pos):
	"""Reads the tour's lines (bxos-ci-tour) that reached the serial log since pos.

	@param path The serial log.
	@param pos Where the last read stopped: a byte offset just after a whole line.
	@return (lines, pos): each new tour line without its color codes and prefix ("page: firewall"), and the offset to read from next.
	"""
	try:
		with open(path, "rb") as f:
			f.seek(pos)
			data = f.read()
	except OSError:
		return [], pos
	cut = data.rfind(b"\n")
	if cut < 0:
		return [], pos
	lines = []
	for raw in data[:cut].split(b"\n"):
		line = re.sub(r"\x1b\[[0-9;]*m", "", raw.decode("utf-8", "replace"))
		m = re.search(r"bxos-ci-tour\[\d+\]: (.*)", line)
		if m:
			lines.append(m.group(1).strip())
	return lines, pos + cut + 1


def tour(q, tmp, out, count):
	"""Follows the Security center tour after Setup through its lines in the serial log, and takes a picture of each page when it says so.

	The tour (bxos-ci-tour in the image) logs "page: NAME" when it opens a page and "shot: NAME" once the page has had time to load; the
	picture is OUTDIR/security-NAME.png. Its "setup:" lines say how Setup's final run is going while the tour waits for it.

	@param q The QMP connection.
	@param tmp A path for the current screen.
	@param out The output folder.
	@param count The frame counter of the recorder (a one-item list).
	@return (first, last): the frame numbers of the first page and of the tour's end, or (None, None) when it never started.
	"""
	# Setup ends on its Done page: click Finish (its green pill) so welcome-done is written and the tour starts about 20 seconds later
	t0 = time.time()
	while time.time() - t0 < 900:
		cur = q.shot(tmp)
		pill = green_pill(cur) if cur is not None else None
		if pill is not None:
			cur.save(os.path.join(out, "14-done.png"))
			q.click(*pill)
			print("clicked Finish %d s after Apply" % (time.time() - t0))
			break
		time.sleep(5)
	else:
		print("no Finish button within 15 minutes")
	serial, pos, first, last, shots, start = os.path.join(out, "serial.log"), 0, None, None, 0, time.time()
	while time.time() - start < 2700:
		time.sleep(1)
		lines, pos = tour_lines(serial, pos)
		for line in lines:
			if line.startswith("page: ") and first is None:
				first = max(0, count[0] - 2)
				print("tour started %d s after Apply" % (time.time() - t0))
			elif line.startswith("shot: "):
				name = re.sub(r"[^a-z0-9-]", "", line[6:])
				cur = q.shot(tmp)
				if cur is not None and name:
					cur.save(os.path.join(out, "security-%s.png" % name))
					shots += 1
					print("security page: %s" % name)
			elif line.startswith("setup: "):
				print(line)
			elif line == "done":
				last = count[0]
				print("tour done: %d pages" % shots)
				return first, last
	print("the Security center tour did not finish within 45 minutes (%d pages)" % shots)
	return first, last


def main():
	image, out = sys.argv[1], sys.argv[2]
	os.makedirs(out, exist_ok=True)
	work = os.path.join(out, "work")
	frames = os.path.join(work, "frames")
	os.makedirs(frames, exist_ok=True)
	vars_fd = os.path.join(work, "vars.fd")
	shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", vars_fd)
	qmp_path = os.path.join(work, "qmp.sock")
	# BxOS as a VM guest: the QEMU guest agent's port, a 9p share with one file, and the SPICE agent's port when this QEMU has SPICE
	qga_path = os.path.join(work, "qga.sock")
	share = os.path.join(work, "share")
	os.makedirs(share, exist_ok=True)
	token = base64.b16encode(os.urandom(8)).decode().lower()
	with open(os.path.join(share, "hello.txt"), "w") as f:
		f.write(token + "\n")
	spice = has_spice()
	print("SPICE: " + ("yes" if spice else "no (the SPICE agent check is skipped)"))
	# bxos-try as the Try app drives it: the host settings as a credential, and the status port
	status_path = os.path.join(work, "try-status.sock")
	creds = "bxostry.host=windows bxostry.keyboard=us bxostry.keyboard_variant=intl bxostry.timezone=America/Chicago bxostry.ssh=0"
	guest = ["-device", "virtio-serial-pci", "-chardev", f"socket,path={qga_path},server=on,wait=off,id=qga0",
			 "-device", "virtserialport,chardev=qga0,name=org.qemu.guest_agent.0",
			 "-chardev", f"socket,path={status_path},server=on,wait=off,id=trystatus",
			 "-device", "virtserialport,chardev=trystatus,name=io.bxos.try.status",
			 "-smbios", "type=11,value=io.systemd.credential:bxostry.host=" + creds,
			 "-virtfs", f"local,path={share},mount_tag=hostshare,security_model=none,readonly=on,id=hs0"]
	if spice:
		guest += ["-spice", "addr=127.0.0.1,port=5930,disable-ticketing=on", "-chardev", "spicevmc,id=vdagent0,name=vdagent",
				  "-device", "virtserialport,chardev=vdagent0,name=com.redhat.spice.0"]
	qemu = subprocess.Popen([
		"qemu-system-x86_64", "-machine", "q35,accel=kvm", "-cpu", "host", "-smp", "4", "-m", "8192",
		"-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd", "-drive", f"if=pflash,format=raw,file={vars_fd}",
		"-drive", f"file={image},format=raw,if=virtio,snapshot=on", "-device", "virtio-vga", "-display", "none",
		"-device", "qemu-xhci", "-device", "usb-tablet", "-netdev", "user,id=n0", "-device", "virtio-net-pci,netdev=n0",
		"-serial", f"file:{os.path.join(out, 'serial.log')}", "-qmp", f"unix:{qmp_path},server=on,wait=off",
		# a sound card whose output QEMU writes to a WAV, for the startup sound check
		"-audiodev", f"wav,id=snd0,path={os.path.join(out, 'audio.wav')}", "-device", "intel-hda", "-device", "hda-output,audiodev=snd0",
	] + guest)
	q = Qmp(qmp_path)
	stop = threading.Event()

	count = [0]

	def record():
		while not stop.is_set():
			q.shot(os.path.join(frames, "f%05d.png" % count[0]))
			count[0] += 1
			stop.wait(2)

	threading.Thread(target=record, daemon=True).start()
	tmp = os.path.join(work, "now.png")
	ok = False
	guest_ok = False
	image_ok = False
	first_ok = False
	tour_from, tour_to = None, None
	try:
		# the first boot, the login and Setup opening by itself (no clicks: this is the first-login path)
		start = time.time()
		im = None
		while time.time() - start < 900:
			im = q.shot(tmp)
			if im is not None and panel_open(im) and green_pill(im) is not None:
				break
			time.sleep(5)
		else:
			if im is not None:
				im.save(os.path.join(out, "00-no-setup.png"))
			print("Setup did not open within 15 minutes of the boot")
			return 1
		print("Setup opened %d s after the boot" % (time.time() - start))
		try:
			guest_ok = guest_checks(qga_path, token, spice, out, status_path)
		except (OSError, ValueError, KeyError) as e:
			print("guest: FAIL the checks stopped: %s" % e)
		# before the first click: Setup installs some of the apps that the image leaves out
		try:
			image_ok = first_use(qga_path, out, "image")
		except (OSError, ValueError, KeyError) as e:
			print("first use: FAIL the checks stopped: %s" % e)
		time.sleep(5)
		im = q.shot(tmp)
		im.save(os.path.join(out, "00-welcome.png"))
		# each page: click its green button, wait for the next screen to settle, keep its picture
		password = os.environ.get("SCREENS_PASSWORD", "")
		for i in range(1, 25):
			pill = green_pill(im) or password_pill(im)
			if pill is None:
				break
			# Setup's password page (its Continue is the only green pill centered under a field, after the first page): type sam's password
			if i > 1 and abs(pill[0] - W // 2) < 80 and password:
				print("the password page: typing the password")
				q.type(password)
			else:
				q.click(*pill)
			before, t0, prev = im, time.time(), None
			while time.time() - t0 < 300:
				time.sleep(3)
				cur = q.shot(tmp)
				if not same(cur, before) and same(cur, prev):
					break
				prev = cur
			im = cur
			im.save(os.path.join(out, "%02d-page.png" % i))
			print("page %d (%d s)" % (i, time.time() - t0))
			if same(im, before):
				print("the screen did not change after the click: stopping")
				break
			# the password page is mostly an empty box, so it can fail the panel check: its centred Continue says the panel is open
			if not panel_open(im) and password_pill(im) is None:
				break
			# the final run has no button until it ends; the password page has none low down either, only its centred Continue
			if green_pill(im) is None and password_pill(im) is None:
				ok = True
				time.sleep(60)
				q.shot(tmp).save(os.path.join(out, "%02d-applying.png" % (i + 1)))
				break
		if ok:
			tour_from, tour_to = tour(q, tmp, out, count)
			first_ok = first_use(qga_path, out, "installs")
	finally:
		stop.set()
		time.sleep(1)
		q.cmd("quit")
		qemu.wait(timeout=60)
		subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "4", "-i", os.path.join(frames, "f%05d.png"),
						"-vf", "format=yuv420p", "-c:v", "libx264", os.path.join(out, "setup.mp4")])
		if tour_from is not None:
			# the clip ends a few frames after the tour's last page change, not after the idle desktop that follows
			length = ["-frames:v", str(tour_to - tour_from + 3)] if tour_to is not None else []
			subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "2", "-start_number", str(tour_from), "-i", os.path.join(frames, "f%05d.png")] + length +
							["-vf", "format=yuv420p", "-c:v", "libx264", os.path.join(out, "security.mp4")])
		shutil.rmtree(work, ignore_errors=True)
	sound_ok, detail = startup_sound(os.path.join(out, "audio.wav"))
	print("startup sound: %s %s" % ("ok  " if sound_ok else "FAIL", detail))
	return 0 if ok and guest_ok and sound_ok and image_ok and first_ok else 1


if __name__ == "__main__":
	sys.exit(main())
