--!nonstrict
-- The installer pages of the live USB (COMMAND-CONTRACT 13.92, mockups approved by the owner 2026-12-28). One panel, one page at a time:
-- Hardware, Language, Accessibility, Network (Offline when there is no connection), Disk (erase, alongside, manual), Encryption, Account,
-- Extras, Summary (Battery when it should plug in first), Installing, Done and Failed. The panel holds no installer logic: it fills in a v2
-- answers file and runs `bxos installer` (13.89).
--   - Every change writes the answers (no secrets) to $XDG_RUNTIME_DIR/bxos/installer/answers.json and runs `installer check` on it; its
--     errors show on the page they name.
--   - Hardware, disks, plan, the install, the recovery key and the log run as root through the live sudo rule (`sudo -n /usr/local/bin/bxos
--     installer ...`). Locales and check run as the live user.
--   - Install writes answers.json, password, passphrase and policy.json into the private folder run/ (700, files 600) and runs `installer auto
--     --source=run --remove-secrets --no-poweroff --json` in a shell that outlives the panel, its lines in install.jsonl. auto stages the
--     secrets root-only and deletes them from run/ at once. A reload of Noctalia comes back to Installing (progress.json).
--   - `bxos live install --page=ID --demo` writes installer-open.json: the page to open and, in a demo, made-up data and no commands that
--     change anything (the CI screenshots). In a demo the panel follows that file every second.
-- The password and passphrase stay in memory only, until the install starts; Try again after a reload asks for them again.
local kit = require("./kit.luau")
local bxos = require("./bxos.luau")

-- The main column's width with the side list: the panel's 1000, less the 200 side list and 40 for the padding and frame.
local MAIN_WIDTH = 760

local str = kit.str

local BXOS_ROOT = "/usr/local/bin/bxos"
local REPORT_URL = "https://github.com/ortus-boxlang/bx-os/issues/new"
local HELP_URL = "https://bxos.boxlang.io"
local GIB = 1024 * 1024 * 1024
local ROOT_MIN = 31 * GIB -- alongside needs 31 GiB in one gap: the 4 GiB ESP and a 27 GiB root

-- The side list: the steps, and which page ids belong to each.
local STEPS = {
	{ title = "Language", glyph = "world", pages = { language = true } },
	{ title = "Network", glyph = "wifi", pages = { network = true, offline = true } },
	{ title = "Disk", glyph = "database", pages = { disk = true, ["disk-alongside"] = true, ["disk-manual"] = true } },
	{ title = "Encryption", glyph = "lock", pages = { encryption = true } },
	{ title = "Account", glyph = "user", pages = { account = true, extras = true } },
	{ title = "Summary", glyph = "list-check", pages = { summary = true, battery = true } },
	{ title = "Install", glyph = "download", pages = { installing = true, done = true, failed = true } },
}
-- Next from each page (states go on from their page's place).
local NEXT = { language = "network", network = "disk", offline = "disk", disk = "encryption", ["disk-alongside"] = "encryption", ["disk-manual"] = "encryption", encryption = "account", account = "extras", extras = "summary" }
local BACK = { network = "language", offline = "language", disk = "network", ["disk-alongside"] = "network", ["disk-manual"] = "network", encryption = "disk", account = "encryption", extras = "account", summary = "extras", battery = "extras" }
-- The page an answers field belongs to (the first part of `installer check`'s field).
local FIELD_PAGE = { disk = "disk", encryption = "encryption", account = "account", hostname = "account", locale = "language", extras = "extras", accessibility = "accessibility", offline = "network" }
-- The install's steps, in the words of the mockups.
local STEP_TITLES = {
	shrink = "Make room for BxOS", delete = "Delete partitions", partition = "Make the partitions", format = "Format the partitions",
	encrypt = "Encrypt the disk", mount = "Prepare the disk", base = "Install the base system", copy = "Copy the live system",
	install = "Install the BxOS desktop", skel = "Set up your home folder", bootloader = "Set up the boot menu", enroll = "Set up unlocking",
	account = "Create your account", finish = "Finish the install", unmount = "Close the disk", auto = "Start the install",
}
local PROFILES = { { "home", "Home" }, { "office", "Office" }, { "travel", "Travel" }, { "lockdown", "Lockdown" } }
local PROFILE_HINTS = {
	home = "Home: firewall on, app guard asks before new apps go online.",
	office = "Office: firewall on, sharing only on networks you trust.",
	travel = "Travel: nothing shared, MAC address randomized, app guard asks.",
	lockdown = "Lockdown: only the apps you allowed can go online.",
}
local LOCAL_AI_MODEL = "llama3.2:3b"

-- ---- state ----
local rt = nil -- $XDG_RUNTIME_DIR, read once
local page = "hardware" -- the page on screen
local fromPage = nil -- where Accessibility goes back to
local demo = false -- made-up data, nothing changes
local requestAt = nil -- the open request's time, to follow it in a demo
local hw = nil -- `installer hardware`
local hwError = nil
local disks = nil -- `installer disks`
local diskError = nil
local locales = nil -- `installer locales`
local netStatus = nil -- `network status`
local nets = nil -- `network list`
local plan = nil -- `installer plan`
local planError = nil
local errors = {} -- `installer check` errors: { field, message }
local dirty = false -- the answers changed since the last check
local note = "" -- a short line under the page
local openKey = nil -- the open dropdown
local search = { language = "", timezone = "" }
local touched = { keyboard = false, timezone = false, user = false, hostname = false }
local secret = { password = "", password2 = "", passphrase = "", passphrase2 = "" }
local join = nil -- the network being joined: { ssid, password, busy }
local manual = {} -- manual mode: device -> { action, to_bytes }; plus createEsp, createRoot
local manualCreate = { esp = true, root = true }
local alongsidePart = nil -- the partition alongside shrinks
local policyPath = "" -- the work policy file the person named
local launching = false
local restored = false -- the saved answers were read once (a later open keeps what is in memory)
local restoreManual -- defined with start() -- an install was started and its shell has not written its exit line yet (no second launch)
local batteryAnyway = false
local install = nil -- { steps = { { id, state, progress, message } }, order, done, ok, failed, message, details }
local recovery = nil -- { key, qr, busy }
local qrShown = nil -- { title, url, path }
local logNote = ""
local tick = 0

local answers = nil

-- The answers a fresh install starts from (no secrets: auto fills password_file and passphrase_file).
local function freshAnswers()
	return {
		version = 2,
		disk = { device = "", mode = "erase", partitions = {} },
		encryption = { enabled = true, unlock = { "passphrase" }, passphrase_file = "/run/bxos-installer/disk-pass", recovery_key = true },
		account = { name = "", user = "", password_file = "/run/bxos-installer/user-pass" },
		locale = { language = "en_US.UTF-8", keyboard = "us", timezone = "UTC" },
		hostname = "",
		profile = "auto",
		extras = { fingerprint = false, face = false, local_ai = nil, security_profile = nil, policy_file = nil },
		accessibility = { text_size = 100, contrast = "off", reduce_motion = false, zoom = false, screen_reader = false, keyboard = false, pointer_size = 24 },
		offline = false,
	}
end
answers = freshAnswers()

local function dir()
	return str(rt) .. "/bxos/installer"
end

local function runDir()
	return dir() .. "/run"
end

local function file(name)
	return dir() .. "/" .. name
end

local function gb(bytes)
	local n = tonumber(bytes) or 0
	if n >= 1000 * GIB then
		return string.format("%.1f TB", n / (1024 * GIB))
	end
	return tostring(math.floor(n / GIB + 0.5)) .. " GB"
end

local function contains(list, value)
	for _, v in ipairs(list or {}) do
		if tostring(v) == tostring(value) then
			return true
		end
	end
	return false
end

-- Decodes a `bxos ... --json` answer as it is, ok or not (check answers ok false with its errors, exit 2).
local function envelope(res)
	local decoded = noctalia.json.decode(res.stdout or "")
	if type(decoded) ~= "table" then
		local why = noctalia.string.trim(res.stderr or "")
		return nil, why ~= "" and why:match("^[^\n]*") or ("exited with code " .. tostring(res.exitCode))
	end
	return decoded, nil
end

-- Runs `sudo -n bxos ARGS --json` (the live sudo rule): callback(data, err).
local function rootJson(args, callback, timeoutMs)
	local argv = { "sudo", "-n", BXOS_ROOT }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--json")
	local started = noctalia.runAsync(argv, function(res)
		if res.timedOut then
			callback(nil, "timed out")
			return
		end
		local d, err = envelope(res)
		if d == nil then
			callback(nil, err)
		elseif d.ok ~= true then
			local why = type(d.data) == "table" and d.data.error or d.error
			callback(type(d.data) == "table" and d.data or nil, str(why ~= nil and why or "it reported an error"))
		else
			callback(type(d.data) == "table" and d.data or {}, nil)
		end
	end, timeoutMs or 60000)
	if not started then
		callback(nil, "could not start sudo")
	end
end

-- ---- made-up data for the demo ----
local DEMO = {
	hardware = {
		arch = "x86_64", firmware = "uefi", secure_boot = true, tpm2 = true, ram_mb = 16000, profile = "pc", offline_available = true, installable = true,
		cpu = { vendor = "AMD", model = "Ryzen 7 7840U" },
		battery = { present = true, percent = 23, charging = false },
		fingerprint_reader = { present = true, supported = true, id = "27c6:6594" },
		ir_camera = { present = true, name = "Integrated IR Camera", verified = false },
		checks = {
			{ id = "cpu", state = "ok", have = "Ryzen 7 7840U, 64-bit", need = "x86_64 or aarch64" },
			{ id = "memory", state = "ok", have = "16 GB", need = "Needs 4 GB" },
			{ id = "disk", state = "ok", have = "1 TB disk", need = "Needs 40 GB" },
			{ id = "uefi", state = "ok", have = "Yes", need = "Required" },
			{ id = "secure_boot", state = "warn", have = "On", need = "Turn it off before BxOS can start", message = "Secure Boot is on: turn it off in the firmware" },
			{ id = "power", state = "warn", have = "23%, on battery", need = "Plug in before you install" },
		},
	},
	disks = {
		disks = {
			{
				device = "/dev/nvme0n1", model = "Example NVMe disk", size_bytes = 1000 * GIB, transport = "nvme", usable = true,
				partitions = {
					{ device = "/dev/nvme0n1p1", number = 1, size_bytes = 100 * 1024 * 1024, fstype = "vfat", label = "SYSTEM", esp = true, os = "", resizable_to_bytes = 0 },
					{ device = "/dev/nvme0n1p2", number = 2, size_bytes = 16 * 1024 * 1024, fstype = "", label = "", os = "", resizable_to_bytes = 0 },
					{ device = "/dev/nvme0n1p3", number = 3, size_bytes = 999 * GIB, fstype = "ntfs", label = "Windows", os = "windows", resizable_to_bytes = 210 * GIB },
				},
				free = {},
			},
		},
	},
	locales = {
		languages = { { id = "de_DE.UTF-8", name = "Deutsch (Deutschland)" }, { id = "en_GB.UTF-8", name = "English (United Kingdom)" }, { id = "en_US.UTF-8", name = "English (United States)" }, { id = "es_ES.UTF-8", name = "Español (España)" }, { id = "fr_FR.UTF-8", name = "Français (France)" }, { id = "pt_BR.UTF-8", name = "Português (Brasil)" } },
		keyboards = { { id = "us", name = "English (US)" }, { id = "us-intl", name = "English (US, intl., with dead keys)" }, { id = "gb", name = "English (UK)" }, { id = "de", name = "German" }, { id = "es", name = "Spanish" } },
		timezones = { "America/Chicago", "America/New_York", "Europe/Berlin", "Europe/Madrid", "UTC" },
		guess = { language = "en_US.UTF-8", timezone = "America/New_York", keyboard = "us" },
	},
	network = { radio = "enabled", ssid = "Home Wi-Fi", signal = 82, ethernet = { plugged = false } },
	nets = {
		{ ssid = "Home Wi-Fi", signal = 82, security = "WPA2", active = true, saved = true },
		{ ssid = "Office", signal = 64, security = "WPA2", active = false },
		{ ssid = "Cafe Guest", signal = 51, security = "open", active = false },
		{ ssid = "Neighbor 5G", signal = 30, security = "WPA3", active = false },
	},
	plan = {
		profile = "pc", mode = "alongside", encrypted = true, warnings = {},
		steps = { { id = "shrink" }, { id = "partition" }, { id = "format" }, { id = "encrypt" }, { id = "mount" }, { id = "base" }, { id = "install" }, { id = "skel" }, { id = "bootloader" }, { id = "enroll" }, { id = "account" }, { id = "finish" }, { id = "unmount" } },
	},
	recoveryKey = "48213-90577-13362-71820-55901-24687-30419-86052",
}

-- Fills the answers as a person might have for the demo (Sam Demo, alongside Windows).
local function demoAnswers()
	answers = freshAnswers()
	answers.disk = { device = "/dev/nvme0n1", mode = "alongside", shrink = { device = "/dev/nvme0n1p3", to_bytes = 360 * GIB }, partitions = {} }
	answers.encryption.unlock = { "passphrase", "tpm2" }
	answers.account = { name = "Sam Demo", user = "sam", password_file = "/run/bxos-installer/user-pass" }
	answers.hostname = "sam-bxos"
	answers.locale = { language = "en_US.UTF-8", keyboard = "us", timezone = "America/New_York" }
	answers.extras = { fingerprint = true, face = true, local_ai = LOCAL_AI_MODEL, security_profile = "home", policy_file = nil }
	secret = { password = "demo-password", password2 = "demo-password", passphrase = "correct horse battery", passphrase2 = "correct horse battery" }
	alongsidePart = "/dev/nvme0n1p3"
	touched = { keyboard = true, timezone = true, user = true, hostname = true }
end

-- ---- helpers on what was loaded ----
local function currentDisk()
	for _, d in ipairs(disks ~= nil and disks.disks or {}) do
		if d.device == answers.disk.device then
			return d
		end
	end
	return nil
end

local function usableDisks()
	local out = {}
	for _, d in ipairs(disks ~= nil and disks.disks or {}) do
		if d.usable == true then
			table.insert(out, d)
		end
	end
	return out
end

-- The partitions alongside can shrink: measured, not blocked, with room left for BxOS.
local function shrinkable(d)
	local out = {}
	for _, p in ipairs(d ~= nil and d.partitions or {}) do
		local min = tonumber(p.resizable_to_bytes) or 0
		if min > 0 and (tonumber(p.size_bytes) or 0) - min >= ROOT_MIN then
			table.insert(out, p)
		end
	end
	return out
end

local function partitionOf(d, device)
	for _, p in ipairs(d ~= nil and d.partitions or {}) do
		if p.device == device then
			return p
		end
	end
	return nil
end

local function osName(p)
	local names = { windows = "Windows", macos = "macOS", linux = "Linux" }
	if p == nil then
		return "the other system"
	end
	return names[str(p.os)] or (str(p.label) ~= "" and str(p.label) or str(p.device))
end

local function online()
	if demo then
		return true
	end
	return netStatus ~= nil and (str(netStatus.ssid) ~= "" or (type(netStatus.ethernet) == "table" and netStatus.ethernet.plugged == true))
end

-- The page for the network step: Network while connected or while Wi-Fi networks are in range (to join one), else Offline.
local function networkPage()
	if demo or online() or nets == nil or #nets > 0 then
		return "network"
	end
	return "offline"
end

local function onBattery()
	if hw == nil or type(hw.battery) ~= "table" or hw.battery.present ~= true then
		return false
	end
	return hw.battery.charging ~= true and (tonumber(hw.battery.percent) or 100) < 50
end

local function pageErrors(id)
	local out = {}
	local want = id
	if id == "offline" then
		want = "network"
	elseif id == "disk-alongside" or id == "disk-manual" then
		want = "disk"
	end
	for _, e in ipairs(errors) do
		local head = str(e.field):match("^([a-z_]+)") or ""
		if FIELD_PAGE[head] == want then
			table.insert(out, str(e.message))
		end
	end
	return out
end

-- What the page itself knows is missing before check would say it (passwords never reach check).
local function localProblems(id)
	local out = {}
	if id == "encryption" and answers.encryption.enabled then
		if #secret.passphrase < 8 then
			table.insert(out, "The passphrase needs at least 8 characters.")
		elseif secret.passphrase ~= secret.passphrase2 then
			table.insert(out, "The two passphrases are not the same.")
		end
	elseif id == "account" then
		if str(answers.account.name) == "" then
			table.insert(out, "Type your name.")
		end
		if secret.password == "" then
			table.insert(out, "Choose a password.")
		elseif secret.password ~= secret.password2 then
			table.insert(out, "The two passwords are not the same.")
		end
	elseif (id == "disk" or id == "disk-alongside" or id == "disk-manual") and str(answers.disk.device) == "" then
		table.insert(out, "Pick a disk.")
	elseif id == "extras" and answers.extras.policy_file ~= nil and (policyPath == "" or not noctalia.fileExists(policyPath)) then
		table.insert(out, "Name your company's policy file, or turn off This is a work computer.")
	end
	return out
end

-- ---- files ----
local function saveAnswers()
	if rt == nil then
		return nil
	end
	noctalia.mkdirAll(dir())
	noctalia.writeFile(file("answers.json"), noctalia.json.encode(answers))
	return file("answers.json")
end

local function writeProgress(t)
	if rt ~= nil then
		noctalia.writeFile(file("progress.json"), noctalia.json.encode(t))
	end
end

local function readProgress()
	if rt == nil then
		return nil
	end
	local p = noctalia.json.decode(noctalia.readFile(file("progress.json")) or "")
	return type(p) == "table" and p or nil
end

-- The answers changed: check them at the next tick.
local function changed()
	dirty = true
	plan = nil
end

local function render() end -- set below
local loadRecovery -- set below

-- ---- loading ----
local function loadHardware(done)
	if demo then
		hw = DEMO.hardware
		if done then
			done()
		end
		return
	end
	rootJson({ "installer", "hardware" }, function(d, err)
		hw = d
		hwError = err
		if done then
			done()
		end
		render()
	end, 30000)
end

local function loadDisks()
	if demo then
		disks = DEMO.disks
		return
	end
	diskError = nil
	rootJson({ "installer", "disks" }, function(d, err)
		disks = d
		diskError = err
		if d ~= nil and str(answers.disk.device) == "" then
			local first = usableDisks()[1]
			if first ~= nil then
				answers.disk.device = first.device
				changed()
			end
		end
		render()
	end, 120000)
end

-- Loads the languages; with a language, the guess for its time zone and keyboard (unless the person picked those).
local function loadLocales(language)
	if demo then
		locales = DEMO.locales
		return
	end
	local args = { "installer", "locales", "--json" }
	if language ~= nil then
		table.insert(args, 3, "--language=" .. language)
	end
	bxos.json(args, function(d, _err)
		if type(d) ~= "table" then
			return
		end
		if locales == nil or language == nil then
			locales = d
		end
		local g = d.guess
		if type(g) == "table" then
			if not touched.timezone and str(g.timezone) ~= "" then
				answers.locale.timezone = g.timezone
			end
			if not touched.keyboard and str(g.keyboard) ~= "" and g.keyboard ~= answers.locale.keyboard then
				answers.locale.keyboard = g.keyboard
				-- what is typed (the test field, the passwords) follows the layout shown and installed
				if not demo then
					bxos.run({ "input", "layouts", g.keyboard })
				end
			end
			if language == nil and str(g.language) ~= "" then
				answers.locale.language = g.language
			end
			changed()
		end
		render()
	end, 30000)
end

local function loadNetwork()
	if demo then
		netStatus = DEMO.network
		nets = DEMO.nets
		return
	end
	bxos.json({ "network", "--json" }, function(d, _err)
		if type(d) == "table" then
			netStatus = d
			if page == "network" and networkPage() == "offline" then
				page = "offline"
			elseif page == "offline" and online() then
				page = "network"
			end
		end
		render()
	end, 20000)
	bxos.json({ "network", "list", "--json" }, function(d, _err)
		if type(d) == "table" then
			nets = d.networks or {}
			if page == "network" and networkPage() == "offline" then
				page = "offline"
			end
		end
		render()
	end, 30000)
end

local function loadAccess()
	if demo then
		return
	end
	bxos.json({ "accessibility", "--json" }, function(d, _err)
		if type(d) == "table" then
			local a = answers.accessibility
			a.text_size = tonumber(d.text_size) or a.text_size
			a.contrast = str(d.contrast ~= nil and d.contrast or a.contrast)
			a.pointer_size = tonumber(d.pointer_size) or a.pointer_size
			-- accessibility status gives "on" or "off" for these (booleans are taken too)
			for _, k in ipairs({ "reduce_motion", "zoom", "screen_reader", "keyboard" }) do
				if d[k] ~= nil then
					a[k] = d[k] == true or d[k] == "on"
				end
			end
		end
		render()
	end, 20000)
end

local function loadPlan()
	if demo then
		plan = DEMO.plan
		return
	end
	planError = nil
	local f = saveAnswers()
	if f == nil then
		return
	end
	rootJson({ "installer", "plan", "--answers=" .. f }, function(d, err)
		if err ~= nil then
			plan = nil
			planError = err
		else
			plan = d
		end
		render()
	end, 120000)
end

-- Runs `installer check` on the saved answers (no secrets in them); its errors go to the pages they name.
local function check()
	dirty = false
	if demo then
		errors = {}
		return
	end
	local f = saveAnswers()
	if f == nil then
		return
	end
	noctalia.runAsync({ bxos.command(), "installer", "check", "--answers=" .. f, "--json" }, function(res)
		local d = envelope(res)
		if type(d) == "table" and type(d.data) == "table" then
			errors = d.data.errors or {}
		end
		render()
	end, 20000)
end

-- ---- moving between pages ----
local function go(id)
	openKey = nil
	note = ""
	qrShown = nil
	if id == "network" or id == "offline" then
		loadNetwork()
		if not demo then
			id = networkPage()
		end
	elseif id == "disk" or id == "disk-alongside" or id == "disk-manual" then
		if disks == nil then
			loadDisks()
		end
		if id == "disk-alongside" then
			answers.disk.mode = "alongside"
		elseif id == "disk-manual" then
			answers.disk.mode = "manual"
		end
	elseif id == "summary" or id == "battery" then
		loadPlan()
	elseif id == "done" then
		if recovery == nil and answers.encryption.enabled then
			loadRecovery()
		end
	elseif id == "accessibility" then
		if page ~= "accessibility" then
			fromPage = page
		end
		loadAccess()
	end
	page = id
	render()
end

local function nextPage()
	local problems = localProblems(page)
	local errs = pageErrors(page)
	if not demo and (#problems > 0 or #errs > 0) then
		note = problems[1] or errs[1]
		render()
		return
	end
	local n = NEXT[page]
	if n ~= nil then
		go(n)
	end
end

-- ---- the install ----
local function readInstall()
	if install == nil or rt == nil then
		return
	end
	local text = noctalia.readFile(file("install.jsonl")) or ""
	local byId = {}
	local order = {}
	for _, s in ipairs(install.order or {}) do
		table.insert(order, s)
	end
	local plain = ""
	for line in text:gmatch("[^\n]+") do
		local d = noctalia.json.decode(line)
		if type(d) ~= "table" then
			plain = noctalia.string.trim(line)
		elseif d.event == "exit" then
			-- the shell removed the secrets and ended: a new install may start
			launching = false
			if not install.done then
				-- auto never printed its answer: sudo refused, or it was killed
				install.done = true
				install.ok = false
				install.data = {}
				install.message = plain ~= "" and plain or ("The installer stopped (exit " .. str(d.code) .. ").")
			end
		else
			if d.event == "step" and str(d.id) ~= "" and d.id ~= "auto" then
				if not contains(order, d.id) then
					table.insert(order, d.id)
				end
				byId[d.id] = d
				if str(d.message) ~= "" then
					install.last = str(d.message)
				end
			elseif d.ok ~= nil and d.event == nil and not install.done then
				install.done = true
				install.ok = d.ok == true
				install.data = type(d.data) == "table" and d.data or {}
				install.message = str(install.data.error ~= nil and install.data.error or d.error)
			end
		end
	end
	install.order = order
	install.byId = byId
	if install.done then
		noctalia.removeFile(file("progress.json"))
		if install.ok then
			go("done")
		else
			for _, id in ipairs(order) do
				local s = byId[id]
				if s ~= nil and s.state == "failed" then
					install.failed = id
					if install.message == "" then
						install.message = str(s.message)
					end
				end
			end
			go("failed")
		end
	end
end

-- Fills install with a made-up run for the demo: a few steps done, one running (Installing) or failed (Failed).
local function demoInstall(failed)
	local order = {}
	for _, s in ipairs(DEMO.plan.steps) do
		table.insert(order, s.id)
	end
	local byId = {}
	for i, id in ipairs(order) do
		if i <= 6 then
			byId[id] = { id = id, state = "done", progress = 1 }
		elseif i == 7 then
			byId[id] = { id = id, state = failed and "failed" or "running", progress = 0.46, message = failed and "pacman: failed retrieving file 'bxos-desktop-1.0.0-1-x86_64.pkg.tar.zst' from mirror (Operation timed out)" or "Installing bxos-desktop (412 of 890)" }
		end
	end
	install = { order = order, byId = byId, done = failed, ok = false, failed = failed and "install" or nil, message = failed and byId.install.message or "", last = byId.install.message }
end

-- Writes the secrets and the answers into run/ and starts auto in a shell that outlives the panel.
local function startInstall()
	if demo then
		demoInstall(false)
		go("installing")
		return
	end
	-- one install at a time: a second launch would share (and remove) the first one's files
	if launching then
		return
	end
	if answers.extras.policy_file ~= nil and #localProblems("extras") > 0 then
		note = localProblems("extras")[1]
		go("extras")
		return
	end
	if secret.password == "" or (answers.encryption.enabled and secret.passphrase == "") then
		note = "Type the password and the passphrase again: they are not kept after a reload."
		go(answers.encryption.enabled and "encryption" or "account")
		return
	end
	local rd = runDir()
	launching = true
	render()
	noctalia.runAsync({ "sh", "-c", 'umask 077; mkdir -p "$1" && chmod 700 "$1"', "_", rd }, function(res)
		if res.exitCode ~= 0 then
			launching = false
			note = "Could not make the private folder for the install."
			render()
			return
		end
		local ok = noctalia.writeFile(rd .. "/answers.json", noctalia.json.encode(answers))
		ok = ok and noctalia.writeFile(rd .. "/password", secret.password .. "\n")
		if answers.encryption.enabled then
			ok = ok and noctalia.writeFile(rd .. "/passphrase", secret.passphrase .. "\n")
		end
		if answers.extras.policy_file ~= nil then
			local policy = noctalia.readFile(policyPath)
			ok = ok and policy ~= nil and noctalia.string.trim(policy) ~= "" and noctalia.writeFile(rd .. "/policy.json", policy)
		end
		if not ok then
			launching = false
			noctalia.runAsync({ "sh", "-c", 'rm -f -- "$1/password" "$1/passphrase" "$1/policy.json"', "_", rd })
			note = "Could not write the install's files."
			render()
			return
		end
		noctalia.removeFile(file("install.jsonl"))
		install = { order = {}, byId = {}, done = false }
		if plan ~= nil then
			for _, s in ipairs(plan.steps or {}) do
				table.insert(install.order, s.id)
			end
		end
		writeProgress({ phase = "installing", order = install.order, encrypted = answers.encryption.enabled })
		-- after auto (or a sudo that refused) the secrets are removed and an exit line closes the file, so the page never waits forever
		local cmd = [[chmod 600 "$1"/*; sudo -n ]] .. BXOS_ROOT .. [[ installer auto --source="$1" --remove-secrets --no-poweroff --json > "$2" 2>&1; code=$?; rm -f -- "$1/password" "$1/passphrase" "$1/policy.json"; printf '{"event":"exit","code":%s}\n' "$code" >> "$2"]]
		noctalia.runAsync({ "setsid", "-f", "sh", "-c", cmd, "_", rd, file("install.jsonl") })
		-- the panel keeps the password and passphrase for Try again until it closes or reloads
		go("installing")
	end, 10000)
end

-- Reads the recovery key the install made and a QR code of it (the Done page); a demo makes one of a made-up key.
loadRecovery = function()
	recovery = { busy = true }
	noctalia.mkdirAll(dir())
	if demo then
		local png = dir() .. "/demo-recovery.png"
		noctalia.runAsync({ bxos.command(), "qr", DEMO.recoveryKey, "--out=" .. png, "--json" }, function(_res)
			recovery = { key = DEMO.recoveryKey, qr = png }
			render()
		end, 20000)
		return
	end
	rootJson({ "installer", "recovery-key", "--qr=" .. dir() .. "/recovery.png" }, function(d, err)
		recovery = { key = d ~= nil and str(d.key) or "", qr = d ~= nil and str(d.qr) or "", present = d ~= nil and d.present == true, error = err }
		render()
	end, 30000)
end

-- Shows a link as a QR code (the live system has no browser).
local function showQr(title, url)
	noctalia.mkdirAll(dir())
	local png = dir() .. "/qr-" .. tostring(noctalia.nowMs()) .. ".png"
	qrShown = { title = title, url = url, path = nil }
	render()
	noctalia.runAsync({ bxos.command(), "qr", url, "--out=" .. png, "--json" }, function(res)
		if qrShown ~= nil and qrShown.url == url then
			qrShown.path = res.exitCode == 0 and png or nil
			render()
		end
	end, 20000)
end

-- ---- small views ----
local function card(kids, opts)
	opts = opts or {}
	return ui.column({ key = opts.key, gap = opts.gap or 10, flexGrow = opts.flexGrow, padding = 16, radius = 16, fill = opts.tone and (opts.tone .. "/0.10") or "on_surface/0.06" }, kids)
end

local function h3(text, glyph)
	local kids = {}
	if glyph then
		table.insert(kids, ui.glyph({ name = glyph, size = 16, color = "on_surface_variant" }))
	end
	table.insert(kids, ui.label({ text = text, fontSize = 15, fontWeight = "bold" }))
	return ui.row({ gap = 8, align = "center" }, kids)
end

local function muted(text, size)
	return ui.label({ text = text, fontSize = size or 12, color = "on_surface_variant", wrap = true })
end

local function plate(glyph, tone, size)
	size = size or 40
	return ui.column({ width = size, height = size, radius = math.floor(size / 3.5), fill = tone .. "/0.16", align = "center", justify = "center" }, {
		ui.glyph({ name = glyph, size = math.floor(size / 2), color = tone }),
	})
end

-- A field: its label, the input, a hint under it. opts { key, label, value, placeholder, password, hint, hintTone, onChange }
local function field(opts)
	local kids = {
		ui.label({ text = opts.label, fontSize = 12, fontWeight = "bold", color = "on_surface_variant" }),
		ui.input({ key = opts.key, value = str(opts.value), placeholder = opts.placeholder or "", password = opts.password == true, fontSize = 13, onChange = opts.onChange }),
	}
	if opts.hint and opts.hint ~= "" then
		table.insert(kids, ui.label({ text = opts.hint, fontSize = 11, color = opts.hintTone or "on_surface_variant", wrap = true }))
	end
	return ui.column({ gap = 5, flexGrow = opts.flexGrow }, kids)
end

-- A row to pick from a list. opts { key, glyph, title, sub, on, trailing, onClick, enabled }
local function pickRow(opts)
	local mid = { ui.label({ text = opts.title, fontSize = 13, fontWeight = opts.on and "bold" or "normal", maxLines = 1 }) }
	if opts.sub and opts.sub ~= "" then
		table.insert(mid, ui.label({ text = opts.sub, fontSize = 11, color = "on_surface_variant", wrap = true }))
	end
	local kids = {}
	if opts.glyph then
		table.insert(kids, ui.glyph({ name = opts.glyph, size = 18, color = opts.on and "primary" or "on_surface_variant" }))
	end
	table.insert(kids, ui.column({ gap = 2, flexGrow = 1 }, mid))
	if opts.trailing then
		table.insert(kids, opts.trailing)
	elseif opts.on then
		table.insert(kids, ui.glyph({ name = "check", size = 16, color = "primary" }))
	end
	return ui.row({ key = opts.key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 12, fill = opts.on and "primary/0.12" or "on_surface/0.04", onClick = opts.enabled ~= false and opts.onClick or nil }, kids)
end

-- A radio choice card: a dot, a title, a line, and what shows under it when chosen.
local function option(opts)
	local kids = {
		ui.row({ gap = 12, align = "center" }, {
			ui.glyph({ name = opts.on and "circle-dot" or "circle", size = 20, color = opts.on and "primary" or "on_surface_variant" }),
			ui.column({ gap = 2, flexGrow = 1 }, {
				ui.label({ text = opts.title, fontSize = 14, fontWeight = "bold", color = opts.enabled == false and "on_surface_variant" or "on_surface" }),
				muted(opts.text),
			}),
		}),
	}
	if opts.on and opts.body then
		table.insert(kids, opts.body)
	end
	return ui.column({ key = opts.key, gap = 12, padding = 14, radius = 14, fill = opts.on and "primary/0.10" or "on_surface/0.05", onClick = opts.enabled ~= false and opts.onClick or nil }, kids)
end

-- A filterable list in a fixed-height box. opts { key, placeholder, query, onQuery, items = { { id, label } }, current, onPick, height }
local function searchList(opts)
	local rows = {}
	local q = string.lower(str(opts.query))
	local shown = 0
	for _, it in ipairs(opts.items or {}) do
		if q == "" or string.find(string.lower(it[2]), q, 1, true) or string.find(string.lower(str(it[1])), q, 1, true) then
			shown = shown + 1
			if shown <= 60 then
				table.insert(rows, pickRow({ key = opts.key .. "-" .. str(it[1]), title = it[2], on = str(it[1]) == str(opts.current), onClick = function()
					opts.onPick(it[1])
				end }))
			end
		end
	end
	if shown == 0 then
		table.insert(rows, muted("Nothing matches."))
	end
	return ui.column({ gap = 8 }, {
		ui.input({ key = opts.key .. "-q", value = str(opts.query), placeholder = opts.placeholder, fontSize = 13, onChange = opts.onQuery }),
		ui.column({ height = opts.height or 220 }, { ui.scroll({ key = opts.key .. "-list", flexGrow = 1, gap = 3 }, rows) }),
	})
end

local function toggleLine(opts)
	local mid = { ui.label({ text = opts.title, fontSize = 13, fontWeight = "bold", color = opts.enabled == false and "on_surface_variant" or "on_surface" }) }
	if opts.sub then
		table.insert(mid, muted(opts.sub, 11))
	end
	local kids = { plate(opts.glyph, opts.checked and "primary" or (opts.tone or "secondary"), 38), ui.column({ gap = 2, flexGrow = 1 }, mid) }
	if opts.meta and opts.meta ~= "" then
		table.insert(kids, kit.badge(opts.meta, opts.metaTone))
	end
	if opts.enabled ~= false then
		table.insert(kids, ui.toggle({ key = opts.key, checked = opts.checked == true, onChange = opts.onChange }))
	end
	return ui.row({ gap = 12, align = "center", paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.04" }, kids)
end

local function strength(p)
	local n = string.len(p)
	local classes = 0
	for _, pat in ipairs({ "%l", "%u", "%d", "[^%w]" }) do
		if p:find(pat) then
			classes = classes + 1
		end
	end
	local words = select(2, p:gsub("%s+", " ")) + 1
	if n == 0 then
		return "", nil
	elseif n < 8 then
		return "Too short", "error"
	elseif n >= 16 or (n >= 12 and (classes >= 3 or words >= 3)) then
		return "Strong", "primary"
	elseif n >= 10 then
		return "Good", "primary"
	end
	return "Weak: add a word or two", "warning"
end

-- ---- the pages ----
local function hardwareView()
	if hw == nil then
		return {
			card({ ui.row({ gap = 12, align = "center" }, { plate("cpu", "secondary", 44), ui.column({ gap = 2 }, { h3("Checking this computer"), muted(hwError ~= nil and ("Could not read the hardware: " .. hwError) or "From bxos installer hardware.") }) }) }),
		}
	end
	local fails, warns = 0, 0
	local rows = {}
	local titles = { cpu = "Processor", memory = "Memory", disk = "Disk space", uefi = "Starts with UEFI", secure_boot = "Secure Boot", power = "Power" }
	for _, c in ipairs(hw.checks or {}) do
		local tone = c.state == "ok" and "primary" or (c.state == "warn" and "warning" or "error")
		local glyph = c.state == "ok" and "check" or (c.state == "warn" and "alert-triangle" or "x")
		if c.state == "fail" then
			fails = fails + 1
		elseif c.state == "warn" then
			warns = warns + 1
		end
		table.insert(rows, ui.row({ key = "hc-" .. str(c.id), gap = 12, align = "center", paddingH = 12, paddingV = 8, radius = 12, fill = c.state == "ok" and "on_surface/0.04" or (tone .. "/0.10") }, {
			ui.glyph({ name = glyph, size = 18, color = tone }),
			ui.label({ text = titles[c.id] or str(c.id), fontSize = 13, fontWeight = "bold", width = 170 }),
			ui.label({ text = str(c.have), fontSize = 13, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = str(c.need), fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
		}))
	end
	local lead = fails > 0 and "Something on this computer stops the install." or (warns == 1 and "One thing needs your attention before you install." or (warns > 1 and (tostring(warns) .. " things need your attention before you install.") or "This computer can run BxOS."))
	local kids = {
		ui.row({ gap = 14, align = "center" }, { plate("cpu", fails > 0 and "error" or (warns > 0 and "warning" or "primary"), 52), ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "Checking this computer", fontSize = 22, fontWeight = "bold" }), muted(lead, 13) }) }),
		ui.column({ gap = 6 }, rows),
	}
	for _, n in ipairs(hw.notes or {}) do
		table.insert(kids, muted("• " .. str(n)))
	end
	if hw.profile == "apple-silicon" then
		table.insert(kids, card({ ui.row({ gap = 10, align = "center" }, { ui.glyph({ name = "brand-apple", size = 20, color = "secondary" }), muted("On a Mac with an Apple chip? BxOS can't install there. Run it in the Try BxOS app on your Mac instead.", 13) }) }, { tone = "secondary" }))
	end
	return kids
end

local function languageView()
	local l = locales or { languages = {}, keyboards = {}, timezones = {} }
	local langItems = {}
	for _, x in ipairs(l.languages or {}) do
		table.insert(langItems, { x.id, str(x.name) ~= "" and x.name or x.id })
	end
	local kbOptions = {}
	for _, k in ipairs(l.keyboards or {}) do
		table.insert(kbOptions, { k.id, str(k.name) })
	end
	local tzItems = {}
	for _, z in ipairs(l.timezones or {}) do
		table.insert(tzItems, { z, (z:gsub("_", " ")) })
	end
	return {
		ui.row({ gap = 16, flexGrow = 1, align = "start" }, {
			card({
				h3("Language", "language"),
				searchList({ key = "lang", placeholder = "Search languages", query = search.language, items = langItems, current = answers.locale.language, height = 330, onQuery = function(v)
					search.language = v or ""
					render()
				end, onPick = function(id)
					answers.locale.language = id
					changed()
					loadLocales(id)
					render()
				end }),
			}, { flexGrow = 1 }),
			ui.column({ gap = 16, flexGrow = 1 }, {
				card({
					h3("Keyboard", "keyboard"),
					kit.dropdown({ key = "kb", label = "Layout", value = answers.locale.keyboard, options = kbOptions, open = openKey == "kb", onToggle = function(o)
						openKey = o and "kb" or nil
						render()
					end, onSelect = function(id)
						answers.locale.keyboard = id
						touched.keyboard = true
						changed()
						if not demo then
							bxos.run({ "input", "layouts", id })
						end
						render()
					end }),
					openKey ~= "kb" and ui.input({ key = "kb-test", value = "", placeholder = "Type here to test it", fontSize = 13 }) or ui.spacer({}),
				}),
				openKey ~= "kb" and card({
					h3("Time zone", "clock"),
					muted("Guessed from your language. You can change it here or later in Control Center.", 11),
					searchList({ key = "tz", placeholder = answers.locale.timezone, query = search.timezone, items = tzItems, current = answers.locale.timezone, height = 120, onQuery = function(v)
						search.timezone = v or ""
						render()
					end, onPick = function(id)
						answers.locale.timezone = id
						touched.timezone = true
						changed()
						render()
					end }),
				}) or ui.spacer({}),
			}),
		}),
	}
end

local function accessibilityView()
	local a = answers.accessibility
	local function set(key, verb, value, answer)
		a[key] = answer
		changed()
		if not demo then
			bxos.run({ "accessibility", verb, value })
		end
		render()
	end
	local function line(o)
		return toggleLine(o)
	end
	return {
		ui.row({ gap = 14, align = "center" }, { plate("accessible", "secondary", 52), ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "Accessibility", fontSize = 22, fontWeight = "bold" }), muted("These stay on in the installer and carry over to your installed BxOS.", 13) }) }),
		ui.column({ gap = 6 }, {
			line({ key = "a-text", glyph = "text-size", title = "Larger text", sub = a.text_size > 100 and ("All text at " .. tostring(a.text_size) .. "%") or "Makes all text 125%", checked = a.text_size > 100, onChange = function(v)
				set("text_size", "text-size", v and "125" or "100", v and 125 or 100)
			end }),
			line({ key = "a-contrast", glyph = "contrast", title = "High contrast", sub = "Stronger colors and borders", checked = a.contrast ~= "off", onChange = function(v)
				set("contrast", "contrast", v and "dark" or "off", v and "dark" or "off")
			end }),
			line({ key = "a-reader", glyph = "volume", title = "Screen reader", sub = "Reads the screen aloud", checked = a.screen_reader, onChange = function(v)
				set("screen_reader", "screen-reader", v and "on" or "off", v)
			end }),
			line({ key = "a-motion", glyph = "player-pause", title = "Reduce motion", sub = "Turns off animations", checked = a.reduce_motion, onChange = function(v)
				set("reduce_motion", "reduce-motion", v and "on" or "off", v)
			end }),
			line({ key = "a-osk", glyph = "keyboard", title = "On-screen keyboard", sub = "Type with a mouse or touch", checked = a.keyboard, onChange = function(v)
				set("keyboard", "keyboard", v and "on" or "off", v)
			end }),
			line({ key = "a-pointer", glyph = "pointer", title = "Bigger pointer", sub = "Easier to see the mouse", checked = a.pointer_size > 24, onChange = function(v)
				set("pointer_size", "pointer-size", v and "32" or "24", v and 32 or 24)
			end }),
			line({ key = "a-zoom", glyph = "zoom-in", title = "Zoom", sub = "Super+Alt+8 turns it on and off", checked = a.zoom, onChange = function(v)
				set("zoom", "zoom", v and "on" or "off", v)
			end }),
		}),
	}
end

local action -- a big clickable row (defined after the network view, which uses it)

local function networkView()
	local rows = {}
	for _, n in ipairs(nets or {}) do
		local secured = str(n.security) ~= "open" and str(n.security) ~= ""
		local sub = n.active and "Connected" or (secured and "Secured" or "Open")
		table.insert(rows, pickRow({ key = "net-" .. str(n.ssid), glyph = "wifi", title = str(n.ssid), sub = sub, on = n.active == true, trailing = n.active and ui.glyph({ name = "check", size = 16, color = "primary" }) or (secured and ui.glyph({ name = "lock", size = 14, color = "on_surface_variant" }) or nil), onClick = function()
			if n.active or demo then
				return
			end
			if secured and not n.saved then
				join = { ssid = n.ssid, password = "", busy = false }
				render()
				return
			end
			bxos.run({ "network", "join", n.ssid, "--yes" }, function(ok, msg)
				note = ok and "" or str(msg)
				loadNetwork()
			end, 45000)
		end }))
		if join ~= nil and join.ssid == n.ssid then
			table.insert(rows, ui.row({ gap = 8, align = "center", paddingH = 12 }, {
				ui.input({ key = "join-pw", value = join.password, placeholder = "Password for " .. str(n.ssid), password = true, focus = true, fontSize = 13, flexGrow = 1, onChange = function(v)
					join.password = v or ""
				end }),
				ui.button({ key = "join-go", text = join.busy and "Joining…" or "Join", variant = "primary", controlSize = "sm", enabled = not join.busy, onClick = function()
					join.busy = true
					render()
					local f = dir() .. "/wifi-" .. tostring(noctalia.nowMs()) .. ".pw"
					noctalia.mkdirAll(dir())
					noctalia.writeFile(f, join.password .. "\n")
					bxos.run({ "network", "join", join.ssid, "--password-file=" .. f, "--yes" }, function(ok, msg)
						noctalia.removeFile(f)
						note = ok and "" or str(msg)
						join = nil
						loadNetwork()
					end, 45000)
				end }),
			}))
		end
	end
	if #rows == 0 then
		table.insert(rows, muted("Looking for networks…"))
	end
	local wired = netStatus ~= nil and type(netStatus.ethernet) == "table" and netStatus.ethernet.plugged == true
	return {
		ui.row({ gap = 16, flexGrow = 1, align = "start" }, {
			card({ h3("Wi-Fi", "wifi"), ui.column({ height = 330 }, { ui.scroll({ key = "nets", flexGrow = 1, gap = 3 }, rows) }) }, { flexGrow = 3 }),
			ui.column({ gap = 16, flexGrow = 2 }, {
				not online() and action({ key = "net-offline", glyph = "wifi-off", title = "Other ways to connect", sub = "A cable, your phone, or install without internet", onClick = function()
					page = "offline"
					render()
				end }) or ui.spacer({}),
				card({ h3("Wired", "network"), ui.row({ gap = 8, align = "center" }, { ui.glyph({ name = wired and "check" or "x", size = 16, color = wired and "primary" or "on_surface_variant" }), muted(wired and "Connected by cable" or "No cable plugged in", 13) }) }),
				card({ ui.row({ gap = 12, align = "start" }, { ui.glyph({ name = "download", size = 22, color = "secondary" }), ui.column({ gap = 4, flexGrow = 1 }, { ui.label({ text = "Why the installer needs the internet", fontSize = 13, fontWeight = "bold" }), muted("BxOS downloads its newest packages during the install, so your system starts up to date.") }) }) }),
			}),
		}),
	}
end

action = function(opts)
	return ui.row({ key = opts.key, gap = 12, align = "center", padding = 14, radius = 14, fill = "on_surface/0.05", onClick = opts.onClick }, {
		plate(opts.glyph, opts.tone or "secondary", 40),
		ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = opts.title, fontSize = 13, fontWeight = "bold" }), muted(opts.sub, 11) }),
		ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }),
	})
end

local function offlineView()
	local kids = {
		card({ h3("Wi-Fi", "wifi"), ui.row({ gap = 10, align = "center" }, { ui.glyph({ name = "wifi-off", size = 20, color = "warning" }), ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "No networks found", fontSize = 13, fontWeight = "bold" }), muted("Check that Wi-Fi is turned on. Some laptops have a switch or an Fn key for it.") }) }), ui.button({ key = "rescan", text = "Search again", glyph = "refresh", variant = "secondary", controlSize = "sm", onClick = function()
			if not demo then
				bxos.run({ "network", "list", "--rescan", "--json" }, function()
					loadNetwork()
				end, 30000)
			end
		end }) }, { flexGrow = 3 }),
	}
	local right = {
		action({ key = "off-cable", glyph = "plug", title = "Plug in a network cable", sub = "BxOS connects by itself, no setup needed", onClick = function()
			loadNetwork()
		end }),
		action({ key = "off-phone", glyph = "device-mobile", title = "Use your phone", sub = "Turn on its hotspot or USB tethering", onClick = function()
			loadNetwork()
		end }),
	}
	if hw ~= nil and hw.offline_available == true then
		table.insert(right, action({ key = "off-usb", glyph = "usb", tone = "primary", title = "Install without internet", sub = "Uses only what is on the USB stick. Updates come later.", onClick = function()
			answers.offline = true
			changed()
			go("disk")
		end }))
	end
	table.insert(kids, ui.column({ gap = 10, flexGrow = 2 }, right))
	return { ui.row({ gap = 16, align = "start" }, kids) }
end

-- A bar of the disk: segments of { bytes, label, sub, fill }.
local function diskBar(segments, total)
	local kids = {}
	for i, s in ipairs(segments) do
		local share = math.max(1, math.floor((tonumber(s.bytes) or 0) * 1000 / math.max(1, total)))
		table.insert(kids, ui.column({ key = "seg-" .. tostring(i), flexGrow = share, height = 44, radius = 8, fill = s.fill, paddingH = 8, justify = "center" }, share > 80 and {
			ui.label({ text = str(s.label), fontSize = 12, fontWeight = "bold", maxLines = 1 }),
			ui.label({ text = str(s.sub), fontSize = 10, maxLines = 1 }),
		} or {}))
	end
	return ui.row({ gap = 3 }, kids)
end

local function alongsideBody(d)
	local parts = shrinkable(d)
	if #parts == 0 then
		return muted("No partition on this disk can make room: it needs " .. gb(ROOT_MIN) .. " free after the shrink, and a partition BxOS can measure.")
	end
	if partitionOf(d, alongsidePart) == nil then
		alongsidePart = parts[1].device
		for _, p in ipairs(parts) do
			if p.os == "windows" then
				alongsidePart = p.device
			end
		end
	end
	local p = partitionOf(d, alongsidePart)
	local size = tonumber(p.size_bytes) or 0
	local minG = math.ceil((tonumber(p.resizable_to_bytes) or 0) / GIB)
	local maxG = math.floor((size - ROOT_MIN) / GIB)
	local shrink = type(answers.disk.shrink) == "table" and answers.disk.shrink.device == p.device and tonumber(answers.disk.shrink.to_bytes) or nil
	local keepG = shrink ~= nil and math.floor(shrink / GIB) or math.max(minG, math.floor((minG + maxG) / 2))
	if keepG < minG then
		keepG = minG
	elseif keepG > maxG then
		keepG = maxG
	end
	if shrink == nil then
		answers.disk.shrink = { device = p.device, to_bytes = keepG * GIB }
		changed()
	end
	local total = tonumber(d.size_bytes) or 1
	local other = total - size
	local name = osName(p)
	local kids = {
		ui.row({ gap = 10, align = "center" }, { ui.label({ text = "Now", fontSize = 11, fontWeight = "bold", color = "on_surface_variant", width = 44 }), ui.column({ flexGrow = 1 }, { diskBar({ { bytes = other, label = "", sub = "", fill = "on_surface/0.16" }, { bytes = size, label = name, sub = str(p.fstype) .. " · " .. gb(size), fill = "secondary/0.55" } }, total) }) }),
		ui.row({ gap = 10, align = "center" }, { ui.label({ text = "After", fontSize = 11, fontWeight = "bold", color = "on_surface_variant", width = 44 }), ui.column({ flexGrow = 1 }, { diskBar({ { bytes = other, label = "", sub = "", fill = "on_surface/0.16" }, { bytes = keepG * GIB, label = name, sub = gb(keepG * GIB), fill = "secondary/0.55" }, { bytes = size - keepG * GIB, label = "BxOS", sub = gb(size - keepG * GIB), fill = "primary/0.55" } }, total) }) }),
		ui.slider({ key = "share", min = minG, max = maxG, step = 1, value = keepG, onChange = function(v)
			answers.disk.shrink = { device = p.device, to_bytes = math.floor(tonumber(v) or keepG) * GIB }
			changed()
			render()
		end }),
		muted(name .. " keeps " .. gb(keepG * GIB) .. " (it needs at least " .. gb(minG * GIB) .. "). BxOS gets " .. gb(size - keepG * GIB) .. " and its own boot partition.", 11),
	}
	if #parts > 1 then
		local opts = {}
		for _, q in ipairs(parts) do
			table.insert(opts, { q.device, osName(q) .. " (" .. q.device .. ", " .. gb(q.size_bytes) .. ")" })
		end
		table.insert(kids, 1, kit.dropdown({ key = "along-part", label = "Make room on", value = p.device, options = opts, open = openKey == "along-part", onToggle = function(o)
			openKey = o and "along-part" or nil
			render()
		end, onSelect = function(id)
			alongsidePart = id
			answers.disk.shrink = nil
			changed()
			render()
		end }))
	end
	return ui.column({ gap = 10 }, kids)
end

-- Turns the manual choices into disk.partitions.
local function manualAnswers(d)
	local out = {}
	for _, p in ipairs(d ~= nil and d.partitions or {}) do
		local m = manual[p.device]
		if m ~= nil and m.action ~= "keep" then
			local e = { device = p.device, action = m.action }
			if m.action == "shrink" then
				e.to_bytes = m.to_bytes
			elseif m.action == "format" then
				e.role = "root"
			end
			table.insert(out, e)
		elseif m ~= nil and m.esp then
			table.insert(out, { device = p.device, action = "keep", role = "esp" })
		end
	end
	if manualCreate.esp then
		table.insert(out, { action = "create", role = "esp" })
	end
	if manualCreate.root then
		table.insert(out, { action = "create", role = "root" })
	end
	answers.disk.partitions = out
	changed()
end

local function manualBody(d)
	local rows = {}
	for _, p in ipairs(d ~= nil and d.partitions or {}) do
		local m = manual[p.device] or { action = "keep" }
		local function pick(actionId, extra)
			local on = m.action == actionId and (actionId ~= "keep" or not m.esp) or (actionId == "esp" and m.esp == true)
			return ui.button({ key = "m-" .. p.device .. "-" .. actionId, text = extra, variant = on and "primary" or "ghost", controlSize = "sm", onClick = function()
				local n = { action = actionId == "esp" and "keep" or actionId, esp = actionId == "esp" }
				if actionId == "shrink" then
					n.to_bytes = math.max(tonumber(p.resizable_to_bytes) or 0, math.floor((tonumber(p.size_bytes) or 0) / 2 / (1024 * 1024)) * 1024 * 1024)
				end
				manual[p.device] = n
				if actionId == "esp" then
					manualCreate.esp = false
				elseif actionId == "format" then
					manualCreate.root = false
				end
				manualAnswers(d)
				render()
			end })
		end
		local buttons = { pick("keep", "Keep"), pick("delete", "Delete") }
		if (tonumber(p.resizable_to_bytes) or 0) > 0 then
			table.insert(buttons, pick("shrink", "Shrink"))
		end
		if p.esp == true then
			table.insert(buttons, pick("esp", "Use for booting"))
		elseif (tonumber(p.size_bytes) or 0) >= 27 * GIB then
			table.insert(buttons, pick("format", "Install BxOS here"))
		end
		local kids = {
			ui.row({ gap = 10, align = "center" }, {
				ui.glyph({ name = p.esp and "bolt" or "database", size = 16, color = "on_surface_variant" }),
				ui.column({ gap = 1, flexGrow = 1 }, { ui.label({ text = str(p.device) .. "  " .. (str(p.label) ~= "" and str(p.label) or osName(p)), fontSize = 13, fontWeight = "bold", maxLines = 1 }), muted(gb(p.size_bytes) .. (str(p.fstype) ~= "" and (" · " .. str(p.fstype)) or ""), 11) }),
				ui.row({ gap = 4 }, buttons),
			}),
		}
		if m.action == "shrink" then
			local minG = math.ceil((tonumber(p.resizable_to_bytes) or 0) / GIB)
			local maxG = math.max(minG, math.floor((tonumber(p.size_bytes) or 0) / GIB) - 1)
			table.insert(kids, kit.sliderRow({ key = "ms-" .. p.device, glyph = "arrows-horizontal", label = "Shrink to", value = math.floor((tonumber(m.to_bytes) or 0) / GIB), min = minG, max = maxG, suffix = " GB", onChange = function(v)
				m.to_bytes = math.floor(tonumber(v) or minG) * GIB
				manualAnswers(d)
				render()
			end }))
		end
		table.insert(rows, ui.column({ key = "mp-" .. p.device, gap = 8, padding = 10, radius = 12, fill = "on_surface/0.04" }, kids))
	end
	table.insert(rows, kit.toggleRow({ label = "Make a new 4 GB boot partition (EFI)", hint = "BxOS keeps its kernels there", checked = manualCreate.esp, onChange = function(v)
		manualCreate.esp = v
		manualAnswers(d)
		render()
	end }))
	table.insert(rows, kit.toggleRow({ label = "Make the BxOS partition in the free space", hint = "It takes the largest gap left after the deletes and shrinks", checked = manualCreate.root, onChange = function(v)
		manualCreate.root = v
		manualAnswers(d)
		render()
	end }))
	return ui.column({ height = 250 }, { ui.scroll({ key = "manual", flexGrow = 1, gap = 6 }, rows) })
end

local function diskView()
	if disks == nil then
		return { card({ ui.row({ gap = 10, align = "center" }, { ui.glyph({ name = diskError ~= nil and "alert-circle" or "loader", size = 20, color = diskError ~= nil and "error" or "on_surface_variant" }), muted(diskError ~= nil and ("Could not read the disks: " .. diskError) or "Reading the disks. Measuring the partitions takes a moment.", 13) }) }) }
	end
	local options = {}
	for _, d in ipairs(disks.disks or {}) do
		table.insert(options, { d.device, str(d.model) .. " · " .. gb(d.size_bytes) .. " · " .. str(d.device) .. (d.usable ~= true and (" (" .. str(d.reason) .. ")") or "") })
	end
	local d = currentDisk()
	local hasOs = false
	for _, p in ipairs(d ~= nil and d.partitions or {}) do
		if str(p.os) ~= "" then
			hasOs = true
		end
	end
	local otherName = "another system"
	for _, p in ipairs(shrinkable(d)) do
		otherName = osName(p)
	end
	local mode = answers.disk.mode
	local function setMode(m)
		answers.disk.mode = m
		if m ~= "alongside" then
			answers.disk.shrink = nil
		end
		if m == "manual" then
			manualAnswers(d)
		else
			answers.disk.partitions = {}
		end
		changed()
		render()
	end
	local kids = {
		kit.dropdown({ key = "disk", label = "Disk", value = answers.disk.device, options = options, open = openKey == "disk", onToggle = function(o)
			openKey = o and "disk" or nil
			render()
		end, onSelect = function(id)
			answers.disk.device = id
			answers.disk.shrink = nil
			manual = {}
			manualCreate = { esp = true, root = true }
			if answers.disk.mode == "manual" then
				manualAnswers(currentDisk())
			else
				answers.disk.partitions = {}
			end
			changed()
			render()
		end }),
	}
	if openKey ~= "disk" then
		table.insert(kids, option({ key = "o-erase", on = mode == "erase", title = "Erase the disk and install BxOS", text = "Everything on this disk is deleted. Best for a computer that is only for BxOS.", onClick = function()
			setMode("erase")
		end }))
		table.insert(kids, option({ key = "o-along", on = mode == "alongside", title = "Install alongside " .. otherName, text = "Keep " .. otherName .. " and choose which one to start when the computer turns on. Drag to share the space.", enabled = hasOs or #shrinkable(d) > 0, body = mode == "alongside" and alongsideBody(d) or nil, onClick = function()
			setMode("alongside")
		end }))
		table.insert(kids, option({ key = "o-manual", on = mode == "manual", title = "Choose partitions", text = "For experts: pick, shrink, delete or create partitions yourself.", body = mode == "manual" and manualBody(d) or nil, onClick = function()
			setMode("manual")
		end }))
	end
	return { ui.scroll({ key = "disk-page", flexGrow = 1, gap = 10 }, kids) }
end

local function encryptionView()
	local e = answers.encryption
	local s, tone = strength(secret.passphrase)
	local kids = {
		card({ ui.row({ gap = 12, align = "center" }, {
			plate("lock", "primary", 44),
			ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "Encrypt BxOS", fontSize = 14, fontWeight = "bold" }), muted("If this computer is lost or stolen, nobody can read your files without the passphrase.") }),
			ui.toggle({ key = "enc-on", checked = e.enabled, onChange = function(v)
				e.enabled = v
				changed()
				render()
			end }),
		}) }),
	}
	if e.enabled then
		table.insert(kids, ui.row({ gap = 12 }, {
			field({ key = "pass1", label = "Passphrase", value = secret.passphrase, password = true, flexGrow = 1, hint = s ~= "" and (s .. " · Use a few words you can remember") or "Use a few words you can remember", hintTone = tone, onChange = function(v)
				secret.passphrase = v or ""
				render()
			end }),
			field({ key = "pass2", label = "Type it again", value = secret.passphrase2, password = true, flexGrow = 1, hint = (secret.passphrase2 ~= "" and secret.passphrase2 ~= secret.passphrase) and "Not the same yet" or "", hintTone = "error", onChange = function(v)
				secret.passphrase2 = v or ""
				render()
			end }),
		}))
		local tpm = hw ~= nil and hw.tpm2 == true
		table.insert(kids, card({
			h3("Unlocking at startup"),
			ui.row({ gap = 12, align = "center" }, {
				ui.glyph({ name = "shield-lock", size = 20, color = "secondary" }),
				ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "Unlock with this computer's security chip (TPM)", fontSize = 13, fontWeight = "bold" }), muted(tpm and "Found on this computer. You only type the passphrase if something about the computer changes." or "No TPM found on this computer: you type the passphrase at every start.", 11) }),
				tpm and ui.toggle({ key = "enc-tpm", checked = contains(e.unlock, "tpm2"), onChange = function(v)
					e.unlock = v and { "passphrase", "tpm2" } or { "passphrase" }
					changed()
					render()
				end }) or ui.spacer({}),
			}),
			ui.row({ gap = 12, align = "center" }, {
				ui.glyph({ name = "key", size = 20, color = "secondary" }),
				ui.column({ gap = 2, flexGrow = 1 }, { ui.label({ text = "Security key (YubiKey)", fontSize = 13, fontWeight = "bold" }), muted("Add one after the install, in the Security center.", 11) }),
			}),
		}))
		table.insert(kids, card({ ui.row({ gap = 12, align = "center" }, { ui.glyph({ name = "key", size = 20, color = "warning" }), muted("A recovery key is made for you. The last page shows it as a QR code. Keep it somewhere safe: it opens the disk if you forget the passphrase.") }) }, { tone = "warning" }))
	end
	return { ui.scroll({ key = "enc-page", flexGrow = 1, gap = 12 }, kids) }
end

local function initials(name)
	local out = ""
	for w in str(name):gmatch("%S+") do
		if #out < 2 then
			out = out .. string.upper(w:sub(1, 1))
		end
	end
	return out ~= "" and out or "?"
end

local function userFrom(name)
	local first = string.lower(str(name):match("^%s*(%S+)") or "")
	first = first:gsub("[^a-z0-9_-]", "")
	if first:match("^[0-9-]") then
		first = "u" .. first
	end
	return first:sub(1, 32)
end

local function accountView()
	local a = answers.account
	local userOk = str(a.user) == "" or str(a.user):match("^[a-z_][a-z0-9_-]*$") ~= nil
	local userTone = nil
	if not userOk then
		userTone = "error"
	end
	return {
		ui.row({ gap = 24, align = "start", flexGrow = 1 }, {
			ui.column({ width = 120, align = "center", gap = 8 }, {
				ui.column({ width = 96, height = 96, radius = 48, fill = "primary/0.20", align = "center", justify = "center" }, { ui.label({ text = initials(a.name), fontSize = 32, fontWeight = "bold", color = "primary" }) }),
			}),
			ui.column({ gap = 12, flexGrow = 1 }, {
				field({ key = "acc-name", label = "Your name", value = a.name, placeholder = "Sam Demo", onChange = function(v)
					a.name = v or ""
					if not touched.user then
						a.user = userFrom(a.name)
					end
					if not touched.hostname and str(a.user) ~= "" then
						answers.hostname = a.user .. "-bxos"
					end
					changed()
					render()
				end }),
				field({ key = "acc-user", label = "Username", value = a.user, placeholder = "sam", hint = userOk and "Lowercase, used for your home folder" or "Lowercase letters, digits, - and _ only", hintTone = userTone, onChange = function(v)
					a.user = v or ""
					touched.user = true
					changed()
					render()
				end }),
				ui.row({ gap = 12 }, {
					field({ key = "acc-pw1", label = "Password", value = secret.password, password = true, flexGrow = 1, hint = "You type it to sign in and to make changes", onChange = function(v)
						secret.password = v or ""
						render()
					end }),
					field({ key = "acc-pw2", label = "Type it again", value = secret.password2, password = true, flexGrow = 1, hint = (secret.password2 ~= "" and secret.password2 ~= secret.password) and "Not the same yet" or "", hintTone = "error", onChange = function(v)
						secret.password2 = v or ""
						render()
					end }),
				}),
				field({ key = "acc-host", label = "Computer name", value = answers.hostname, placeholder = "sam-bxos", hint = "How this computer shows up on the network", onChange = function(v)
					answers.hostname = v or ""
					touched.hostname = true
					changed()
					render()
				end }),
			}),
		}),
	}
end

local function extrasView()
	local x = answers.extras
	local fp = hw ~= nil and type(hw.fingerprint_reader) == "table" and hw.fingerprint_reader.present == true and hw.fingerprint_reader.supported == true
	local ir = hw ~= nil and type(hw.ir_camera) == "table" and hw.ir_camera.present == true
	local kids = {
		toggleLine({ key = "x-fp", glyph = "fingerprint", title = "Sign in with your fingerprint", sub = fp and "A fingerprint reader was found. You add your finger after the first sign-in." or "No fingerprint reader BxOS supports was found on this computer.", checked = x.fingerprint, enabled = fp, meta = fp and "Reader found" or "Not available", metaTone = fp and "primary" or nil, onChange = function(v)
			x.fingerprint = v
			changed()
			render()
		end }),
		toggleLine({ key = "x-face", glyph = "face-id", title = "Sign in with your face", sub = ir and "An infrared camera was found. You set up your face after the first sign-in." or "No infrared camera found", checked = x.face, enabled = ir, meta = ir and "Camera found" or "Not available", metaTone = ir and "primary" or nil, onChange = function(v)
			x.face = v
			changed()
			render()
		end }),
		toggleLine({ key = "x-ai", glyph = "sparkles", title = "Run Boxy on this computer", sub = "Downloads a local AI model after the install, so Boxy works offline and nothing leaves the computer.", checked = x.local_ai ~= nil, meta = answers.offline and "Needs the internet later" or "", onChange = function(v)
			x.local_ai = v and LOCAL_AI_MODEL or nil
			changed()
			render()
		end }),
		toggleLine({ key = "x-work", glyph = "building", title = "This is a work computer", sub = "Apply your company's security policy from a file.", checked = x.policy_file ~= nil, meta = "bxos security team", onChange = function(v)
			x.policy_file = v and "/run/bxos-installer/auto-policy.json" or nil
			if not v then
				policyPath = ""
			end
			changed()
			render()
		end }),
	}
	if x.policy_file ~= nil then
		table.insert(kids, field({ key = "x-policy", label = "Policy file", value = policyPath, placeholder = "/run/media/live/USB/policy.json", hint = (policyPath ~= "" and not noctalia.fileExists(policyPath)) and "No file there yet" or "A JSON file from your company, on a USB stick or in your home folder", hintTone = (policyPath ~= "" and not noctalia.fileExists(policyPath)) and "error" or nil, onChange = function(v)
			policyPath = v or ""
			render()
		end }))
	end
	local profile = x.security_profile
	table.insert(kids, toggleLine({ key = "x-prof", glyph = "shield", title = "Security profile", sub = profile ~= nil and (PROFILE_HINTS[profile] .. " Change it any time.") or "Pick how strict the firewall and app guard are. Change it any time.", checked = profile ~= nil, meta = profile ~= nil and (profile:sub(1, 1):upper() .. profile:sub(2)) or "", onChange = function(v)
		x.security_profile = v and "home" or nil
		changed()
		render()
	end }))
	if profile ~= nil then
		local buttons = {}
		for _, p in ipairs(PROFILES) do
			table.insert(buttons, ui.button({ key = "prof-" .. p[1], text = p[2], variant = profile == p[1] and "primary" or "ghost", controlSize = "sm", onClick = function()
				x.security_profile = p[1]
				changed()
				render()
			end }))
		end
		table.insert(kids, ui.row({ gap = 6, paddingH = 12 }, buttons))
	end
	table.insert(kids, muted("All optional. Each one can be turned on later in Setup or Control Center.", 11))
	return { ui.scroll({ key = "extras", flexGrow = 1, gap = 8 }, kids) }
end

local function languageName(id)
	for _, x in ipairs(locales ~= nil and locales.languages or {}) do
		if x.id == id then
			return str(x.name)
		end
	end
	return str(id)
end

local function keyboardName(id)
	for _, k in ipairs(locales ~= nil and locales.keyboards or {}) do
		if k.id == id then
			return str(k.name)
		end
	end
	return str(id)
end

-- The summary lines, each with the page Change goes to.
local function summaryItems()
	local d = currentDisk()
	local diskText
	if answers.disk.mode == "erase" then
		diskText = "Erases " .. (d ~= nil and (str(d.model) .. ", " .. gb(d.size_bytes)) or str(answers.disk.device)) .. ". BxOS gets the whole disk."
	elseif answers.disk.mode == "alongside" then
		local p = d ~= nil and type(answers.disk.shrink) == "table" and partitionOf(d, answers.disk.shrink.device) or nil
		local keep = type(answers.disk.shrink) == "table" and tonumber(answers.disk.shrink.to_bytes) or 0
		diskText = p ~= nil and (osName(p) .. " shrinks to " .. gb(keep) .. ". BxOS gets " .. gb((tonumber(p.size_bytes) or 0) - keep) .. " and its own boot partition.") or "Alongside the other system."
	else
		diskText = "Your own partitions: " .. tostring(#(answers.disk.partitions or {})) .. " changes on " .. str(answers.disk.device) .. "."
	end
	local e = answers.encryption
	local encText = e.enabled and ("On. Unlocks with " .. (contains(e.unlock, "tpm2") and "the TPM, or your passphrase" or "your passphrase") .. ". A recovery key is made.") or "Off. Anyone with the disk can read your files."
	local netText = answers.offline and "No internet: BxOS copies the live system and finishes when you are online." or ((netStatus ~= nil and str(netStatus.ssid) ~= "" and str(netStatus.ssid) or "Wired") .. ". Packages download during the install.")
	return {
		{ "database", "Disk", diskText, "disk" },
		{ "lock", "Encryption", encText, "encryption" },
		{ "user", "Account", str(answers.account.name) .. " (" .. str(answers.account.user) .. ") on " .. str(answers.hostname), "account" },
		{ "world", "Language", languageName(answers.locale.language) .. ", " .. keyboardName(answers.locale.keyboard) .. " keyboard, " .. str(answers.locale.timezone), "language" },
		{ "wifi", "Network", netText, "network" },
	}
end

local function summaryRows(compact)
	local rows = {}
	for i, it in ipairs(summaryItems()) do
		if not compact or i <= 3 then
			table.insert(rows, ui.row({ key = "sum-" .. it[2], gap = 12, align = "center", paddingV = 8 }, {
				ui.glyph({ name = it[1], size = 18, color = "secondary" }),
				ui.label({ text = it[2], fontSize = 13, fontWeight = "bold", width = 110 }),
				ui.label({ text = it[3], fontSize = 12, flexGrow = 1, wrap = true }),
				(not compact) and ui.button({ key = "chg-" .. it[2], text = "Change", variant = "ghost", controlSize = "sm", onClick = function()
					go(it[4])
				end }) or ui.spacer({}),
			}))
		end
	end
	return rows
end

local function summaryView()
	local kids = { card(summaryRows(false), { gap = 0 }) }
	local warn = answers.disk.mode == "erase" and "This erases the disk you picked." or "This changes the disk. Back up anything important first."
	table.insert(kids, ui.row({ gap = 10, align = "center" }, { ui.glyph({ name = "alert-triangle", size = 18, color = "warning" }), muted(warn .. " Installing takes about 15 to 30 minutes.", 12) }))
	if plan ~= nil then
		for _, w in ipairs(plan.warnings or {}) do
			table.insert(kids, muted("• " .. str(w)))
		end
	elseif planError ~= nil then
		table.insert(kids, ui.label({ text = "The plan was refused: " .. planError, fontSize = 12, color = "error", wrap = true }))
	else
		table.insert(kids, muted("Checking the plan…", 11))
	end
	local all = {}
	for _, e in ipairs(errors) do
		table.insert(all, str(e.message))
	end
	for _, id in ipairs({ "encryption", "account" }) do
		for _, p in ipairs(localProblems(id)) do
			table.insert(all, p)
		end
	end
	for _, m in ipairs(all) do
		table.insert(kids, ui.label({ text = "• " .. m, fontSize = 12, color = "error", wrap = true }))
	end
	return kids
end

local function batteryView()
	local pct = hw ~= nil and type(hw.battery) == "table" and tonumber(hw.battery.percent) or 0
	return {
		ui.row({ gap = 18, align = "center", padding = 18, radius = 16, fill = "warning/0.10" }, {
			ui.column({ gap = 4, align = "center", width = 110 }, { plate("battery-2", "warning", 56), ui.label({ text = tostring(pct) .. "%", fontSize = 22, fontWeight = "bold", color = "warning" }) }),
			ui.column({ gap = 6, flexGrow = 1 }, {
				ui.label({ text = "Plug in your computer first", fontSize = 16, fontWeight = "bold" }),
				muted("Installing takes 15 to 30 minutes. If the battery runs out halfway, the disk can be left in a state where neither system starts.", 13),
				ui.row({ gap = 6, align = "center" }, { ui.glyph({ name = "plug", size = 14, color = "on_surface_variant" }), muted("Waiting for power…", 12) }),
			}),
		}),
		card(summaryRows(true), { gap = 0 }),
	}
end

local function stepGlyph(state)
	if state == "done" then
		return "circle-check", "primary"
	elseif state == "running" then
		return "loader-2", "secondary"
	elseif state == "failed" then
		return "circle-x", "error"
	end
	return "clock", "on_surface_variant"
end

local function stepList(showNotStarted)
	local rows = {}
	for _, id in ipairs(install ~= nil and install.order or {}) do
		local s = install.byId ~= nil and install.byId[id] or nil
		local state = s ~= nil and s.state or "pending"
		local glyph, tone = stepGlyph(state)
		local sub = nil
		if state == "failed" then
			sub = str(s.message)
		elseif state == "pending" and showNotStarted then
			sub = "Not started"
		end
		local mid = { ui.label({ text = STEP_TITLES[id] or id, fontSize = 13, fontWeight = state == "running" and "bold" or "normal", color = state == "pending" and "on_surface_variant" or "on_surface" }) }
		if sub ~= nil and sub ~= "" then
			table.insert(mid, ui.label({ text = sub, fontSize = 11, color = state == "failed" and "error" or "on_surface_variant", wrap = true }))
		end
		table.insert(rows, ui.row({ key = "st-" .. id, gap = 10, align = "center", paddingV = 4 }, { ui.glyph({ name = glyph, size = 18, color = tone }), ui.column({ gap = 1, flexGrow = 1 }, mid) }))
	end
	if #rows == 0 then
		table.insert(rows, muted("Starting the install…"))
	end
	return rows
end

local function overallProgress()
	if install == nil or #install.order == 0 then
		return 0, nil
	end
	local done = 0
	local running = nil
	for _, id in ipairs(install.order) do
		local s = install.byId[id]
		if s ~= nil and s.state == "done" then
			done = done + 1
		elseif s ~= nil and s.state == "running" then
			running = id
			done = done + (tonumber(s.progress) or 0)
		end
	end
	return done / #install.order, running
end

local function installingView()
	local p, running = overallProgress()
	local pct = math.floor(p * 100 + 0.5)
	local kids = {
		card({
			ui.row({ gap = 10, align = "center" }, { ui.label({ text = running ~= nil and (STEP_TITLES[running] or running) or "Installing BxOS", fontSize = 15, fontWeight = "bold", flexGrow = 1 }), ui.label({ text = tostring(pct) .. "%", fontSize = 15, fontWeight = "bold", color = "primary" }) }),
			ui.progress({ progress = p, height = 8, radius = 4, fill = "primary", track = "on_surface/0.12" }),
			ui.column({ gap = 2 }, stepList(false)),
		}),
	}
	table.insert(kids, ui.row({ gap = 8, align = "center" }, {
		ui.button({ key = "details", text = (install ~= nil and install.details) and "Hide details" or "Show details", glyph = "terminal-2", variant = "ghost", controlSize = "sm", onClick = function()
			if install ~= nil then
				install.details = not install.details
				render()
			end
		end }),
	}))
	if install ~= nil and install.details and str(install.last) ~= "" then
		table.insert(kids, ui.label({ text = str(install.last), fontSize = 11, color = "on_surface_variant", wrap = true }))
	end
	-- the tour opens beside the installer; this page keeps going
	table.insert(kids, action({ key = "i-tour", glyph = "help-circle", tone = "secondary", title = "While you wait: take the tour", sub = "Seven short pages about the desktop, the launcher, Boxy and more.", onClick = function()
		if not demo then
			bxos.run({ "tour", "open" })
		end
	end }))
	return { ui.scroll({ key = "inst", flexGrow = 1, gap = 10 }, kids) }
end

local function doneView()
	local e = answers.encryption
	local checks = {}
	local function add(on, title, sub)
		table.insert(checks, ui.row({ key = "sec-" .. title, gap = 10, align = "center", paddingV = 4 }, {
			ui.glyph({ name = on and "circle-check" or "circle-minus", size = 18, color = on and "primary" or "on_surface_variant" }),
			ui.column({ gap = 1, flexGrow = 1 }, { ui.label({ text = title, fontSize = 13, fontWeight = "bold" }), muted(sub, 11) }),
		}))
	end
	add(e.enabled, "Disk encryption", e.enabled and "Your files are unreadable without the passphrase." or "Off. Turn it on later in the Security center.")
	if e.enabled then
		add(contains(e.unlock, "tpm2"), "Unlocks with the TPM", contains(e.unlock, "tpm2") and "The passphrase is asked only if the computer changes." or "You type the passphrase at every start.")
		add(true, "Recovery key", "Made for you, on the right. Keep it somewhere safe.")
	end
	local prof = answers.extras.security_profile
	add(prof ~= nil, "Security profile", prof ~= nil and (PROFILE_HINTS[prof] or prof) or "None yet. Pick one in the Security center.")
	add(true, "Snapshots", "The boot menu can start an earlier snapshot if an update goes wrong.")
	local right
	if not e.enabled then
		right = card({ h3("No recovery key"), muted("The disk is not encrypted, so there is no key to keep.") }, { flexGrow = 1 })
	elseif recovery == nil or recovery.busy then
		right = card({ h3("Your recovery key"), muted("Reading the key…") }, { flexGrow = 1 })
	else
		local kk = { h3("Your recovery key") }
		if str(recovery.qr) ~= "" then
			table.insert(kk, ui.row({ justify = "center" }, { ui.image({ key = "rk-qr", path = recovery.qr, fit = "contain", width = 170, height = 170, radius = 8 }) }))
		end
		table.insert(kk, ui.label({ text = str(recovery.key) ~= "" and recovery.key or "The key was not found (the computer restarted?)", fontSize = 12, fontWeight = "bold", wrap = true }))
		table.insert(kk, muted("Scan it with your phone, or write it down. It opens the disk if you forget the passphrase.", 11))
		right = card(kk, { flexGrow = 1 })
	end
	return {
		ui.row({ gap = 16, align = "start", flexGrow = 1 }, { card({ h3("Secure from the first boot"), ui.column({ gap = 2 }, checks) }, { flexGrow = 3 }), ui.column({ flexGrow = 2 }, { right }) }),
		muted("Restart, then take the USB stick out when the screen goes dark. Setup opens when you first sign in.", 12),
	}
end

local function failedView()
	local kids = {
		-- the steps scroll inside the card, so a long error cannot push them over the footer
		card({ h3("Where it stopped", "list"), ui.column({ height = 300 }, { ui.scroll({ flexGrow = 1 }, { ui.column({ gap = 2 }, stepList(true)) }) }) }, { flexGrow = 1, width = 360 }),
	}
	local right
	if qrShown ~= nil then
		right = {
			card({
				h3(qrShown.title),
				qrShown.path ~= nil and ui.row({ justify = "center" }, { ui.image({ key = "link-qr", path = qrShown.path, fit = "contain", width = 180, height = 180, radius = 8 }) }) or muted("Making the code…"),
				ui.label({ text = qrShown.url, fontSize = 12, fontWeight = "bold", wrap = true }),
				muted("Scan it with your phone: this live system has no web browser.", 11),
				ui.button({ key = "qr-back", text = "Back", glyph = "arrow-left", variant = "ghost", controlSize = "sm", onClick = function()
					qrShown = nil
					render()
				end }),
			}),
		}
	else
		local needSecrets = secret.password == "" or (answers.encryption.enabled and secret.passphrase == "")
		right = {
			action({ key = "f-retry", glyph = "refresh", tone = "primary", title = "Try again", sub = needSecrets and "Type the password and passphrase again first (they are not kept after a reload)" or "Starts over with the same choices", onClick = function()
				startInstall()
			end }),
			action({ key = "f-log", glyph = "device-floppy", title = "Save the log", sub = logNote ~= "" and logNote or "Copies the install logs to the live home folder", onClick = function()
				if demo then
					logNote = "Saved to /home/live/bxos-installer-log-20261229-101500"
					render()
					return
				end
				logNote = "Saving…"
				render()
				rootJson({ "installer", "log", "--save=/home/live" }, function(d, err)
					logNote = err ~= nil and ("Could not save it: " .. err) or ("Saved to " .. str(d.saved_to))
					render()
				end, 60000)
			end }),
			action({ key = "f-report", glyph = "bug", title = "Report the problem", sub = "A code for your phone opens a new GitHub issue. Attach the saved log.", onClick = function()
				showQr("Report the problem", REPORT_URL)
			end }),
			action({ key = "f-help", glyph = "help-circle", title = "Get help", sub = "Docs, community and professional support", onClick = function()
				showQr("Get help", HELP_URL)
			end }),
		}
	end
	table.insert(kids, ui.column({ gap = 10, flexGrow = 1 }, right))
	local foot = "Your choices are kept, so you don't have to answer the pages again."
	if answers.disk.mode == "alongside" and install ~= nil and install.byId ~= nil and install.byId.shrink ~= nil and install.byId.shrink.state == "done" then
		local p = partitionOf(currentDisk(), type(answers.disk.shrink) == "table" and answers.disk.shrink.device or "")
		foot = foot .. " " .. osName(p) .. " was resized before the error and still starts."
	end
	return { ui.row({ gap = 16, align = "start", flexGrow = 1 }, kids), muted(foot, 12) }
end

-- ---- the frame ----
local function stepIndex(id)
	for i, s in ipairs(STEPS) do
		if s.pages[id] then
			return i
		end
	end
	return nil
end

local function sidebar()
	local at = stepIndex(page) or 0
	local rows = {
		ui.row({ gap = 0, align = "center", paddingH = 12, paddingV = 10 }, {
			ui.label({ text = "Install Bx", fontSize = 16, fontWeight = "bold" }),
			ui.label({ text = "OS", fontSize = 16, fontWeight = "bold", color = "primary" }),
		}),
	}
	for i, s in ipairs(STEPS) do
		local on = i == at
		local done = i < at
		table.insert(rows, ui.row({ key = "sb-" .. s.title, gap = 10, align = "center", paddingH = 12, paddingV = 8, radius = 12, fill = on and "primary/0.16" or nil }, {
			ui.glyph({ name = done and "circle-check" or s.glyph, size = 17, color = (on or done) and "primary" or "on_surface_variant" }),
			ui.label({ text = s.title, fontSize = 13, fontWeight = on and "bold" or "normal", color = on and "primary" or "on_surface" }),
		}))
	end
	table.insert(rows, ui.spacer({ flexGrow = 1 }))
	if demo then
		table.insert(rows, ui.row({ paddingH = 12, paddingV = 6 }, { kit.badge("Demo: nothing is installed", "warning", "eye") }))
	end
	return ui.column({ width = 200, gap = 2, paddingV = 8, paddingH = 6, fill = "on_surface/0.04", radius = 18 }, rows)
end

local TITLES = {
	language = { "Language and keyboard", "This is the language BxOS uses, and the keyboard you type with." },
	network = { "Connect to the internet", "Pick a network. BxOS installs online." },
	offline = { "No internet connection", "BxOS downloads its newest packages while it installs. Connect to continue." },
	disk = { "Where should BxOS go?", "Nothing is changed until you press Install on the Summary page." },
	encryption = { "Keep your files safe", "Encryption is on by default." },
	account = { "Who will use this computer?", "This is your account. You can add more people later." },
	extras = { "Make it yours", "A few things only BxOS does. Pick what you want now." },
	summary = { "Ready to install", "Check your choices. Nothing has changed yet." },
	installing = { "Installing BxOS", "You can keep using the live desktop meanwhile." },
	done = { "BxOS is installed", "Welcome aboard." },
	failed = { "The install stopped", "Nothing is lost: you can try again or save the log for help." },
}
TITLES["disk-alongside"] = TITLES.disk
TITLES["disk-manual"] = TITLES.disk
TITLES.battery = TITLES.summary

local function footerButton(opts)
	return ui.button({ key = opts.key, text = opts.text, glyph = opts.glyph, variant = opts.variant or "ghost", controlSize = "md", enabled = opts.enabled ~= false, onClick = opts.onClick })
end

-- The buttons at the bottom of each page.
local function footer()
	local left, right = {}, {}
	if page == "hardware" then
		local fails, warns = 0, 0
		for _, c in ipairs(hw ~= nil and hw.checks or {}) do
			if c.state == "fail" then
				fails = fails + 1
			elseif c.state == "warn" then
				warns = warns + 1
			end
		end
		table.insert(left, footerButton({ key = "keep-live", text = "Keep trying BxOS live", onClick = function()
			panel.close()
		end }))
		if hw ~= nil and fails == 0 then
			table.insert(right, footerButton({ key = "hw-go", text = warns > 0 and "Install anyway" or "Continue", glyph = "arrow-right", variant = "primary", onClick = function()
				go("language")
			end }))
		elseif hw == nil and hwError ~= nil then
			table.insert(right, footerButton({ key = "hw-retry", text = "Try again", glyph = "refresh", variant = "primary", onClick = function()
				loadHardware()
			end }))
		end
		return ui.row({ gap = 8, align = "center" }, { ui.row({ gap = 8 }, left), ui.spacer({ flexGrow = 1 }), ui.row({ gap = 8 }, right) })
	end
	if page == "accessibility" then
		table.insert(right, footerButton({ key = "acc-done", text = "Done", glyph = "check", variant = "primary", onClick = function()
			go(fromPage or "language")
		end }))
		return ui.row({ gap = 8, align = "center" }, { ui.spacer({ flexGrow = 1 }), ui.row({ gap = 8 }, right) })
	end
	if BACK[page] ~= nil then
		table.insert(left, footerButton({ key = "back", text = "Back", glyph = "arrow-left", onClick = function()
			go(BACK[page])
		end }))
	end
	if NEXT[page] ~= nil then
		local blocked = page == "offline"
		table.insert(right, footerButton({ key = "next", text = "Continue", glyph = "arrow-right", variant = "primary", enabled = not blocked, onClick = function()
			nextPage()
		end }))
	elseif page == "summary" then
		local ready = demo or (plan ~= nil and #errors == 0 and #localProblems("encryption") == 0 and #localProblems("account") == 0)
		table.insert(right, footerButton({ key = "install", text = "Install BxOS", glyph = "download", variant = "primary", enabled = ready, onClick = function()
			if onBattery() and not batteryAnyway then
				go("battery")
				return
			end
			startInstall()
		end }))
	elseif page == "battery" then
		table.insert(left, footerButton({ key = "bat-anyway", text = "Install on battery anyway", onClick = function()
			batteryAnyway = true
			startInstall()
		end }))
		table.insert(right, footerButton({ key = "install", text = "Install BxOS", glyph = "download", variant = "primary", enabled = not onBattery(), onClick = function()
			startInstall()
		end }))
	elseif page == "installing" then
		table.insert(left, footerButton({ key = "hide", text = "Hide", glyph = "minus", onClick = function()
			panel.close()
		end }))
	elseif page == "done" then
		table.insert(left, footerButton({ key = "explore", text = "Keep exploring", onClick = function()
			panel.close()
		end }))
		table.insert(right, footerButton({ key = "restart", text = "Restart now", glyph = "power", variant = "primary", onClick = function()
			if not demo then
				noctalia.runAsync({ "systemctl", "reboot" })
			end
		end }))
	elseif page == "failed" then
		table.insert(left, footerButton({ key = "to-live", text = "Back to the live desktop", onClick = function()
			panel.close()
		end }))
		table.insert(right, footerButton({ key = "retry", text = "Try again", glyph = "refresh", variant = "primary", onClick = function()
			startInstall()
		end }))
	end
	return ui.row({ gap = 8, align = "center" }, { ui.row({ gap = 8 }, left), ui.spacer({ flexGrow = 1 }), ui.row({ gap = 8 }, right) })
end

local VIEWS = {
	hardware = hardwareView, language = languageView, accessibility = accessibilityView, network = networkView, offline = offlineView,
	disk = diskView, ["disk-alongside"] = diskView, ["disk-manual"] = diskView, encryption = encryptionView, account = accountView,
	extras = extrasView, summary = summaryView, battery = batteryView, installing = installingView, done = doneView, failed = failedView,
}

render = function()
	local body = (VIEWS[page] or hardwareView)()
	local problems = {}
	if page ~= "summary" and page ~= "hardware" and page ~= "installing" and page ~= "done" and page ~= "failed" then
		problems = pageErrors(page)
	end
	local content = {}
	local t = TITLES[page]
	if t ~= nil then
		local warnTone = (page == "offline" or page == "battery") and "warning" or (page == "failed" and "error" or nil)
		local head = {}
		if warnTone ~= nil then
			table.insert(head, plate(page == "failed" and "alert-circle" or (page == "battery" and "battery-2" or "wifi-off"), warnTone, 44))
		end
		local lead = t[2]
		if page == "done" and str(answers.account.name) ~= "" then
			lead = "Welcome aboard, " .. (str(answers.account.name):match("^(%S+)") or "") .. "."
		elseif page == "failed" and install ~= nil and str(install.message) ~= "" then
			lead = str(install.message)
		end
		table.insert(head, ui.column({ gap = 4, flexGrow = 1 }, { ui.label({ text = t[1], fontSize = 24, fontWeight = "bold" }), ui.label({ text = lead, fontSize = 13, color = "on_surface_variant", wrap = true, maxLines = 3 }) }))
		table.insert(head, ui.button({ key = "open-access", glyph = "accessible", variant = "ghost", controlSize = "sm", tooltip = "Accessibility", onClick = function()
			go("accessibility")
		end }))
		table.insert(content, ui.row({ gap = 12, align = "center" }, head))
	end
	table.insert(content, ui.column({ gap = 12, flexGrow = 1 }, body))
	for _, m in ipairs(problems) do
		table.insert(content, ui.label({ text = m, fontSize = 12, color = "error", wrap = true }))
	end
	if note ~= "" then
		table.insert(content, ui.label({ text = note, fontSize = 12, color = "error", wrap = true }))
	end
	table.insert(content, footer())
	-- an explicit width: the panel row sizes to its content otherwise, which left a third of the card empty
	local withSidebar = stepIndex(page) ~= nil
	local main = ui.column({ gap = 16, flexGrow = 1, width = withSidebar and MAIN_WIDTH or MAIN_WIDTH + 200, paddingH = 24, paddingV = 22 }, content)
	if withSidebar then
		panel.render(ui.row({ gap = 0, flexGrow = 1, padding = 10, fill = "surface", radius = 22 }, { sidebar(), main }))
	else
		panel.render(ui.row({ gap = 0, flexGrow = 1, padding = 10, fill = "surface", radius = 22 }, { main }))
	end
end

-- ---- opening ----
-- Opens at the page the request names; a demo fills everything with made-up data first.
local function applyRequest(req)
	local want = str(req.page)
	if req.demo == true then
		if not demo then
			demo = true
			demoAnswers()
			hw = DEMO.hardware
			disks = DEMO.disks
			locales = DEMO.locales
			netStatus = DEMO.network
			nets = DEMO.nets
			plan = DEMO.plan
		end
		batteryAnyway = want ~= "battery"
		if want == "disk" then
			answers.disk.mode = "erase"
		elseif want == "disk-alongside" then
			answers.disk.mode = "alongside"
		elseif want == "disk-manual" then
			answers.disk.mode = "manual"
			manual = { ["/dev/nvme0n1p1"] = { action = "keep", esp = true }, ["/dev/nvme0n1p3"] = { action = "shrink", to_bytes = 400 * GIB } }
			manualCreate = { esp = false, root = true }
			manualAnswers(currentDisk())
		end
		if want == "installing" then
			demoInstall(false)
		elseif want == "failed" then
			demoInstall(true)
		elseif want == "done" then
			install = nil
			loadRecovery()
		end
		qrShown = nil
		page = want ~= "" and want or "hardware"
		render()
		return
	end
	if want ~= "" then
		go(want)
	end
end

-- Rebuilds the manual editor (per-partition choices and the two create switches) from answers.disk.partitions, after a reload.
restoreManual = function()
	manual = {}
	manualCreate = { esp = false, root = false }
	if answers.disk.mode ~= "manual" then
		manualCreate = { esp = true, root = true }
		return
	end
	for _, e in ipairs(answers.disk.partitions or {}) do
		if e.action == "create" then
			manualCreate[str(e.role)] = true
		elseif str(e.device) ~= "" then
			manual[e.device] = { action = str(e.action), to_bytes = e.to_bytes, esp = e.action == "keep" and e.role == "esp" }
		end
	end
end

local function readRequest()
	if rt == nil then
		return nil
	end
	local req = noctalia.json.decode(noctalia.readFile(rt .. "/bxos/installer-open.json") or "")
	return type(req) == "table" and req or nil
end

local function start()
	local req = readRequest()
	if req ~= nil then
		requestAt = req.at
		if req.demo == true then
			applyRequest(req)
			return
		end
	end
	-- saved answers first, so a reload keeps every choice (Try again and Done use them too)
	local saved = noctalia.json.decode(noctalia.readFile(file("answers.json")) or "")
	if type(saved) == "table" and saved.version == 2 and not restored then
		restored = true
		answers = saved
		restoreManual()
		touched.keyboard = str(answers.locale.keyboard) ~= ""
		touched.timezone = str(answers.locale.timezone) ~= ""
	end
	-- a reload during the install: back to Installing
	local prog = readProgress()
	if prog ~= nil and prog.phase == "installing" then
		install = { order = prog.order or {}, byId = {}, done = false }
		answers.encryption.enabled = prog.encrypted ~= false
		page = "installing"
		readInstall()
		render()
		return
	end
	if install ~= nil and (page == "installing" or page == "done" or page == "failed") then
		render()
		return
	end
	if locales == nil then
		loadLocales(str(answers.locale.language) ~= "" and touched.keyboard and answers.locale.language or nil)
	end
	-- what was set on the Welcome card (text size, contrast, pointer, ...) carries into the install
	loadAccess()
	if hw == nil then
		page = "hardware"
		render()
		loadHardware(function()
			-- nothing to say: straight to Language
			local clean = hw ~= nil
			for _, c in ipairs(hw ~= nil and hw.checks or {}) do
				if c.state ~= "ok" then
					clean = false
				end
			end
			if clean and page == "hardware" then
				go("language")
			end
		end)
		loadDisks()
	else
		render()
	end
	if req ~= nil and str(req.page) ~= "" then
		applyRequest(req)
	end
end

function onOpen(_context)
	panel.setWantsSecondTicks(true)
	if rt ~= nil then
		start()
		return
	end
	render()
	noctalia.runAsync({ "sh", "-c", 'printf %s "$XDG_RUNTIME_DIR"' }, function(res)
		local v = noctalia.string.trim(res.stdout or "")
		rt = v ~= "" and v or "/tmp"
		start()
	end, 5000)
end

-- Once a second: check changed answers, follow a demo's request, read the install's lines, refresh the network and the battery.
function update()
	tick = tick + 1
	if demo then
		local req = readRequest()
		if req ~= nil and req.at ~= requestAt then
			requestAt = req.at
			applyRequest(req)
		end
		return
	end
	if dirty then
		check()
	end
	if page == "installing" then
		readInstall()
		render()
	elseif (page == "network" or page == "offline") and tick % 5 == 0 then
		loadNetwork()
	elseif page == "battery" and tick % 10 == 0 then
		loadHardware()
	end
end

function onKey(chord, pressed)
	if not pressed then
		return
	end
	if chord == "Escape" then
		if openKey ~= nil then
			openKey = nil
			render()
		elseif page == "accessibility" then
			go(fromPage or "language")
		elseif qrShown ~= nil then
			qrShown = nil
			render()
		else
			panel.close()
		end
	end
end

function onClose()
	panel.setWantsSecondTicks(false)
	join = nil
	if page ~= "installing" and page ~= "failed" then
		-- the passwords leave memory when the panel closes, except while they may be needed for Try again
		secret = { password = "", password2 = "", passphrase = "", passphrase2 = "" }
	end
end
