--!nonstrict
-- Security center pages for access: Sign-in, Secrets, Privacy and Vulnerabilities.
--   Sign-in   `security status`: the fingerprint reader (moved here from the System panel: Enroll a finger, Delete a finger, a switch for each
--             place a finger works: sudo, graphical password prompts and the lock screen; never login), the security key for sudo (pam-u2f:
--             register, on, off), the SSH server and passwordless sudo. Every switch shows its plan first.
--             Face, from its own `security face status` (never asks for a password): one muted row without an infrared camera;
--             with one: Set up (enroll), each enrolled face with Test (verify, in a terminal: sudo asks there) and Remove, and a switch
--             for the login screen (`security face on|off login`; on installs bxos-face when missing).
--   Secrets   `security secrets`: names only, never values. The Vault keys, the SSH keys and whether they have a passphrase, commit signing,
--             .env files with key-like names and shell history lines that look like tokens (file and line numbers).
--   Privacy   `security privacy`: DNS (the same data as the Network panel; Change DNS opens its DNS part), the Wi-Fi MAC default (`privacy mac random|stable|off`),
--             AI and agents (the same data as the AI panel's Privacy view: `bxos privacy`, opened in full with `bxos tui privacy`), and the apps
--             using the camera, microphone or screen right now.
--   Vulnerabilities `security vulns`: installed packages with known issues (arch-audit) and Update now (`bxos update all` in a terminal).

local kit = require("./kit.luau")
local S = require("./sec.luau")

local M = {}
local str = S.str

local function reload(...)
	local keys = { ... }
	return function()
		for _, k in ipairs(keys) do
			S.stale(k)
		end
		S.stale("overview")
		S.go(S.page)
	end
end

local function switchRow(key, glyph, title, sub, on, planTitle, args)
	return S.row(key, glyph, title, sub, {
		kit.toggle({ key = key .. "-t", checked = on, enabled = S.busy == nil and S.plan == nil, onChange = function(v)
			local want = S.truthy(v)
			local full = {}
			for _, a in ipairs(args) do
				table.insert(full, a)
			end
			table.insert(full, want and "on" or "off")
			S.ask(planTitle .. (want and " on" or " off"), full, reload("signin"))
		end }),
	}, on and "primary" or nil)
end

-- ---- Sign-in ----

local FP_PLACES = { { id = "sudo", name = "sudo", sub = "terminal password prompts" }, { id = "polkit", name = "Graphical password prompts", sub = "app installs, mounting disks" }, { id = "lock", name = "Lock screen", sub = "" } }

local function fingerprintBlock(out, fp)
	local rd = type(fp.reader) == "table" and fp.reader or {}
	if rd.present ~= true then
		table.insert(out, S.row("fp-none", "fingerprint", "No fingerprint reader found", fp.installed == true and "fprintd is installed" or "fprintd is not installed", {}))
		return
	end
	table.insert(out, S.row("fp-reader", "fingerprint", str(rd.name) ~= "" and str(rd.name) or "Fingerprint reader", str(rd.type) ~= "" and ("scan type: " .. str(rd.type)) or "", {
		S.button("fp-enroll", "Enroll a finger", "fingerprint", function()
			S.ask("Enroll a finger: press and lift the same finger each time the sensor lights up", { "security", "fingerprint", "enroll" }, reload("signin"))
		end, "primary"),
	}, "primary"))
	local fingers = S.list(fp.fingers)
	if #fingers == 0 then
		table.insert(out, ui.label({ text = "No finger is enrolled yet.", fontSize = 11, color = "on_surface_variant" }))
	end
	for _, f in ipairs(fingers) do
		local name = string.gsub(str(f), "%-", " ")
		table.insert(out, S.row("fp-f-" .. str(f), "fingerprint", name, nil, {
			S.button("fp-del-" .. str(f), nil, "trash", function()
				S.ask("Delete the finger " .. name, { "security", "fingerprint", "delete", "--finger=" .. str(f) }, reload("signin"))
			end, "ghost"),
		}))
	end
	local places = type(fp.places) == "table" and fp.places or {}
	for _, pl in ipairs(FP_PLACES) do
		local st = places[pl.id] or {}
		local by = str(st.by)
		local system = string.sub(by, 1, 6) == "system"
		local sub = pl.sub
		if system then
			sub = "set by " .. string.sub(by, 9) .. "; BxOS leaves it alone"
		elseif pl.id == "lock" and by == "default" then
			sub = "on by default"
		end
		table.insert(out, S.row("fp-p-" .. pl.id, "point", "Finger for " .. pl.name, sub, {
			kit.toggle({ key = "fp-t-" .. pl.id, checked = st.on == true, enabled = not system and S.plan == nil, onChange = function(v)
				local want = S.truthy(v)
				S.ask((want and "Use a finger for " or "Stop using a finger for ") .. pl.name, { "security", "fingerprint", want and "on" or "off", pl.id }, reload("signin"))
			end }),
		}))
	end
end

-- Face sign-in (`security face status`, its own key: it never asks for a password). Only with an infrared camera: one muted row without one.
local function faceBlock(out)
	local wait = S.waiting("face", "face sign-in")
	if wait then
		table.insert(out, wait)
		return
	end
	local fc = S.get("face") or {}
	local cam = type(fc.camera) == "table" and fc.camera or {}
	if cam.present ~= true or cam.ir ~= true then
		table.insert(out, S.row("face-none", "face-id", "No infrared camera found", "Face sign-in needs an infrared camera; a plain webcam can't be used", {}))
		return
	end
	local installed = fc.installed == true
	local me = str(fc.user)
	local users = S.list(fc.users)
	local mine = false
	for _, u in ipairs(users) do
		if type(u) == "table" and str(u.user) == me then
			mine = true
		end
	end
	local trailing = {}
	if not mine then
		table.insert(trailing, S.button("face-enroll", "Set up", "face-id", function()
			S.ask("Set up face sign-in: look at the camera and follow the steps", { "security", "face", "enroll" }, reload("face"))
		end, "primary", installed))
	end
	table.insert(out, S.row("face-cam", "face-id", str(cam.name) ~= "" and str(cam.name) or "Infrared camera", installed and "Infrared camera" or "bxos-face is not installed yet; turning it on below installs it", trailing, "primary"))
	if installed and fc.read ~= true then
		table.insert(out, ui.label({ text = "Your enrolled faces need your password to read, so they are not listed here.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
	end
	for _, u in ipairs(users) do
		local who = type(u) == "table" and str(u.user) or ""
		if who ~= "" then
			table.insert(out, S.row("face-u-" .. who, "user", "Face of " .. who, tostring(S.num(u.poses)) .. " poses", {
				S.button("face-test-" .. who, "Test", "player-play", function()
					-- verify runs at once and asks for the password through sudo, so it runs in a terminal
					S.terminal({ "security", "face", "verify", "--user=" .. who })
				end),
				S.button("face-del-" .. who, "Remove", "trash", function()
					S.ask("Remove the face of " .. who, { "security", "face", "delete", "--user=" .. who }, reload("face"))
				end, "ghost"),
			}))
		end
	end
	local places = type(fc.places) == "table" and fc.places or {}
	table.insert(out, S.row("face-login", "point", "Use your face at the login screen", "Your password always works too.", {
		kit.toggle({ key = "face-t-login", checked = places.login == true, enabled = S.busy == nil and S.plan == nil, onChange = function(v)
			local want = S.truthy(v)
			S.ask((want and "Use your face" or "Stop using your face") .. " at the login screen", { "security", "face", want and "on" or "off", "login" }, reload("face"))
		end }),
	}, places.login == true and "primary" or nil))
end

M.signin = {
	load = function(force)
		S.load("signin", { "security", "status" }, force and 0 or 20000)
		S.load("face", { "security", "face", "status" }, force and 0 or 20000)
	end,
	view = function()
		local out = { S.title("Sign-in", "How you prove it is you: fingerprint, face, a security key, SSH and sudo.") }
		local wait = S.waiting("signin", "sign-in")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("signin")
		table.insert(out, S.section("Fingerprint"))
		fingerprintBlock(out, type(d.fingerprint) == "table" and d.fingerprint or {})
		table.insert(out, S.section("Face"))
		faceBlock(out)
		table.insert(out, S.section("Security key"))
		local f2 = type(d.fido2) == "table" and d.fido2 or {}
		if f2.key_registered ~= true then
			table.insert(out, S.row("f2-reg", "key", "No security key registered", "Plug in your key, then Register and touch it when it blinks.", {
				S.button("f2-register", "Register", "plus", function()
					S.ask("Register your security key", { "security", "fido2", "register" }, reload("signin"))
				end),
			}))
		else
			table.insert(out, switchRow("f2", "key", "Security key for sudo", "Your password still works when the key is not plugged in.", f2.sudo == true, "Turn the security key for sudo", { "security", "fido2" }))
		end
		table.insert(out, S.section("Remote and admin"))
		table.insert(out, switchRow("ssh", "terminal-2", "SSH server", "Lets others log in to this computer on port 22.", d.ssh_server == true, "Turn the SSH server", { "security", "ssh-server" }))
		table.insert(out, switchRow("pwsudo", "lock-open", "Passwordless sudo", "Anything that runs as you gets root without a password.", d.passwordless_sudo == true, "Turn passwordless sudo", { "security", "passwordless-sudo" }))
		table.insert(out, ui.label({ text = "Your password always works too. Your keyring unlocks only when you sign in with your password.", fontSize = 10, color = "on_surface_variant", maxLines = 2 }))
		return out
	end,
}

-- ---- Secrets ----

M.secrets = {
	load = function(force)
		S.load("secrets", { "security", "secrets" }, force and 0 or 60000)
	end,
	view = function()
		local out = { S.title("Secrets", "Where your keys and tokens are. Names only: values are never read or shown here.") }
		local wait = S.waiting("secrets", "your secrets")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("secrets")
		local vault = type(d.vault) == "table" and d.vault or {}
		local keys = S.list(vault.keys)
		table.insert(out, S.section("Vault", S.badge(str(vault.backend))))
		if #keys == 0 then
			table.insert(out, ui.label({ text = "No keys in the Vault. Add one with: bxos secrets set NAME", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, k in ipairs(keys) do
			if i > 40 then
				break
			end
			table.insert(out, S.row("vk-" .. i, "key", str(k.name), str(k.type), {}))
		end
		table.insert(out, S.section("SSH keys"))
		local ssh = S.list(d.ssh_keys)
		if #ssh == 0 then
			table.insert(out, ui.label({ text = "No SSH key in ~/.ssh.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, k in ipairs(ssh) do
			local pp = k.has_passphrase
			table.insert(out, S.row("ssh-" .. i, "key", str(k.name) ~= "" and str(k.name) or str(k.file), str(k.type), {
				S.badge(pp == true and "Passphrase" or (pp == false and "No passphrase" or "Unknown"), pp == true and "primary" or (pp == false and "error" or nil)),
			}, pp == false and "error" or "primary"))
		end
		local sg = type(d.signing) == "table" and d.signing or {}
		table.insert(out, S.section("Commit signing"))
		table.insert(out, S.row("sign", "signature", sg.enabled == true and "Your commits are signed" or "Commits are not signed", str(sg.format) ~= "" and ("format " .. str(sg.format)) or "", { S.state(sg.enabled == true and sg.key_set == true, "On", "Off") }))
		local envs = S.list(d.env_files)
		local hist = S.list(d.history)
		table.insert(out, S.section("Found in files", S.badge(tostring(#envs + #hist), (#envs + #hist) > 0 and "error" or "primary")))
		if #envs + #hist == 0 then
			table.insert(out, ui.label({ text = "No .env file with keys in ~/Projects and no token in your shell history.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, e in ipairs(envs) do
			table.insert(out, S.row("env-" .. i, "file-alert", str(e.file), "sets " .. table.concat(S.list(e.names), ", "), {}, "tertiary"))
		end
		for i, h in ipairs(hist) do
			local nums = {}
			for _, n in ipairs(S.list(h.lines)) do
				table.insert(nums, tostring(n))
			end
			table.insert(out, S.row("hist-" .. i, "history", str(h.file), "lines " .. table.concat(nums, ", ") .. " look like " .. table.concat(S.list(h.rules), ", "), {}, "error"))
		end
		table.insert(out, ui.row({}, { S.button("sec-scan", "Scan projects for leaks", "bug", function()
			S.go("malware")
		end) }))
		return out
	end,
}

-- ---- Privacy ----

local KIND_GLYPH = { camera = "camera", microphone = "microphone", screen = "screen-share" }

M.privacy = {
	load = function(force)
		S.load("privacy", { "security", "privacy" }, force and 0 or 15000)
	end,
	view = function()
		local out = { S.title("Privacy", "What others can learn from your network and what leaves this machine.") }
		local wait = S.waiting("privacy", "privacy")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("privacy")
		local dns = type(d.dns) == "table" and d.dns or {}
		table.insert(out, S.section("DNS"))
		table.insert(out, S.row("dns", "world-www", str(dns.provider) ~= "" and str(dns.provider) or "The network's own DNS", dns.available == true and "Pick and test DNS in the Network panel." or "NetworkManager is not available.", {
			S.button("dns-open", "Change DNS", "server", function()
				panel.close()
				noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/connect:network", "dns" })
			end, "ghost"),
		}))
		table.insert(out, S.section("Wi-Fi MAC address"))
		table.insert(out, ui.label({ text = "Random: networks cannot follow you from place to place. Stable: the same address per network.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
		table.insert(out, S.chips("mac", { { "random", "Random" }, { "stable", "Stable" }, { "default", "Default" } }, str(d.mac), function(id)
			local word = id == "default" and "off" or id
			S.ask("Set the Wi-Fi MAC address to " .. id, { "security", "privacy", "mac", word }, reload("privacy"))
		end))
		local ai = type(d.ai) == "table" and d.ai or {}
		table.insert(out, S.section("AI and agents"))
		if ai.available ~= true then
			table.insert(out, ui.label({ text = "No AI agent found.", fontSize = 11, color = "on_surface_variant" }))
		else
			table.insert(out, S.kv("Agents that use the cloud", tostring(S.num(ai.cloud_agents)), S.num(ai.cloud_agents) > 0 and "tertiary" or "primary"))
			table.insert(out, S.kv("Agents that run here", tostring(S.num(ai.local_agents))))
			for i, a in ipairs(S.list(ai.agents)) do
				if i > 12 then
					break
				end
				local here = str(a["local"]) == "yes"
				table.insert(out, S.row("ai-" .. i, "robot", str(a.name), here and "runs on this machine" or ("talks to " .. str(a.runs)), { S.badge(here and "Local" or "Cloud", here and "primary" or "tertiary") }))
			end
			for i, t in ipairs(S.list(ai.telemetry)) do
				if str(t.state) == "on" then
					table.insert(out, S.row("tel-" .. i, "chart-dots", str(t.name) .. " sends usage data", t.can == true and "It can be turned off in the AI privacy view." or "", { S.badge("Telemetry on", "tertiary") }, "tertiary"))
				end
			end
		end
		table.insert(out, ui.row({}, { S.button("ai-privacy", "Open AI privacy", "shield-check", function()
			S.terminal({ "tui", "privacy" })
		end) }))
		table.insert(out, S.section("Camera, microphone and screen"))
		if d.devices_available ~= true then
			table.insert(out, ui.label({ text = "PipeWire is not available, so BxOS cannot tell.", fontSize = 11, color = "on_surface_variant" }))
		else
			local devs = S.list(d.devices)
			if #devs == 0 then
				table.insert(out, ui.label({ text = "No app uses the camera, microphone or screen right now.", fontSize = 11, color = "on_surface_variant" }))
			end
			for i, dv in ipairs(devs) do
				table.insert(out, S.row("dev-" .. i, KIND_GLYPH[str(dv.kind)] or "device-desktop", str(dv.app), str(dv.kind) .. " · " .. str(dv.state), {}, "tertiary"))
			end
		end
		return out
	end,
}

-- ---- Vulnerabilities ----

M.vulns = {
	load = function(force)
		S.load("vulns", { "security", "vulns" }, force and 0 or 300000, 120000)
	end,
	view = function()
		local out = { S.title("Vulnerabilities", "Installed packages with known security issues (arch-audit). Most are fixed by updating.") }
		if S.get("vulns") == nil and S.errOf("vulns") ~= nil then
			table.insert(out, S.message("alert-triangle", "tertiary", S.errOf("vulns"), "Install arch-audit to check packages."))
			return out
		end
		local wait = S.waiting("vulns", "the packages")
		if wait then
			table.insert(out, wait)
			return out
		end
		local rows = S.list(S.get("vulns").rows)
		local fixable = 0
		for _, r in ipairs(rows) do
			if r.fixed ~= false and str(r.fixed) ~= "" then
				fixable += 1
			end
		end
		table.insert(out, S.row("vu-sum", rows[1] and "alert-triangle" or "circle-check", #rows == 0 and "No known issues" or (tostring(#rows) .. " packages have known issues"), fixable > 0 and (tostring(fixable) .. " are fixed by updating.") or "", {
			S.button("vu-update", "Update now", "refresh", function()
				S.terminal({ "update", "all", "--yes" })
			end, fixable > 0 and "primary" or "outline"),
		}, #rows == 0 and "primary" or "error"))
		for i, r in ipairs(rows) do
			if i > 60 then
				break
			end
			local issues = S.list(r.issues)
			local sub = table.concat(issues, ", ")
			if #sub > 90 then
				sub = string.sub(sub, 1, 90) .. "..."
			end
			local fixed = r.fixed ~= false and str(r.fixed) ~= ""
			table.insert(out, S.row("vu-" .. i, "package", str(r.package), sub, { S.badge(str(r.severity)), S.badge(fixed and ("Fixed in " .. str(r.fixed)) or "No fix yet", fixed and "primary" or nil) }, fixed and "tertiary" or "error"))
		end
		return out
	end,
}

return M
