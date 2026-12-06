--!nonstrict
-- The connect plugin's data layer. Every panel, menu and bar widget reads the same cached copy of what the bxrig CLI reports
-- (`network status|list`, `bluetooth list`, `audio devices`), kept in plugin state as JSON text, and changes things only by running
-- the CLI with --yes. No logic about networks lives in Luau: this file fetches, caches and announces.
-- Screen state (which tab is open, which row is expanded) lives here too, under plain keys, so a menu can open a panel on a tab.
local bxrig = require("./bxrig.luau")

local M = {}

local cache = {}

-- A cached value from plugin state, or nil.
function M.get(k)
	return noctalia.state.get(k)
end

-- Sets a value and bumps "rev" so every bar widget and open panel redraws.
function M.set(k, v)
	noctalia.state.set(k, v)
	noctalia.state.set("rev", (tonumber(noctalia.state.get("rev")) or 0) + 1)
end

-- Same as set but without the redraw, for values nothing else shows.
function M.quiet(k, v)
	noctalia.state.set(k, v)
end

-- The bxrig command this plugin runs (the "command" setting).
function M.cmd()
	return bxrig.command()
end

function M.str(v, fallback)
	if v == nil or v == "" then
		return fallback or ""
	end
	return tostring(v)
end

-- A decoded table kept in state under `key` (stored as JSON text), or `fallback`.
function M.data(key, fallback)
	local raw = noctalia.state.get(key)
	if type(raw) ~= "string" or raw == "" then
		return fallback
	end
	local hit = cache[key]
	if hit ~= nil and hit.raw == raw then
		return hit.value
	end
	local value = noctalia.json.decode(raw)
	if type(value) ~= "table" then
		return fallback
	end
	cache[key] = { raw = raw, value = value }
	return value
end

local EMPTY_NET = { radio = "", ssid = "", signal = 0, band = "", security = "", ip = "", gateway = "", dns = {}, vpn = "", captive = false, metered = false, ethernet = { plugged = false, speed = "", device = "" }, hotspot = { on = false, ssid = "" } }

-- The last `bxrig network status` data (an empty shape before the first answer).
function M.net()
	return M.data("d_net", EMPTY_NET)
end

-- The last `bxrig network list` networks.
function M.nets()
	local d = M.data("d_nets", { networks = {} })
	return d.networks or {}
end

-- The last `bxrig bluetooth list` data.
function M.bt()
	return M.data("d_bt", { powered = false, scanning = false, devices = {} })
end

-- The last `bxrig network speed` data.
function M.speed()
	return M.data("d_speed", { down = "", up = "", ping = "", at = "" })
end

-- Fetches `args` and stores the data under `key` when it changed. done() is optional.
function M.fetch(key, args, done, timeoutMs)
	bxrig.json(args, function(data, err)
		if data ~= nil then
			local raw = noctalia.json.encode(data)
			if raw ~= noctalia.state.get(key) then
				M.set(key, raw)
			end
			M.quiet("err_" .. key, "")
		else
			M.quiet("err_" .. key, err or "failed")
		end
		if done then
			done(data, err)
		end
	end, timeoutMs)
end

-- The reason the last fetch of `key` failed, or "" when it worked.
function M.error(key)
	return M.str(noctalia.state.get("err_" .. key), "")
end

function M.refreshNet(done)
	M.fetch("d_net", { "network", "status", "--json" }, done)
end

-- The devices connected to the hotspot (`network hotspot clients`) and the QR code that joins it (`network hotspot qr`).
function M.hotspotExtras()
	return M.data("d_hs_clients", { clients = {} }), M.data("d_hs_qr", { text = "", payload = "" })
end

function M.refreshHotspot(done)
	M.fetch("d_hs_clients", { "network", "hotspot", "clients", "--json" }, function()
		M.fetch("d_hs_qr", { "network", "hotspot", "qr", "--json" }, done)
	end)
end

function M.refreshNets(rescan, done)
	local args = { "network", "list", "--json" }
	if rescan then
		table.insert(args, "--rescan")
	end
	M.fetch("d_nets", args, done, rescan and 30000 or 15000)
end

function M.refreshBt(done)
	M.fetch("d_bt", { "bluetooth", "list", "--json" }, done)
end

function M.refreshSpeed(done)
	M.fetch("d_speed", { "network", "speed", "--json" }, done)
end

-- The last `bxrig audio devices` data: { sinks, sources, apps }.
function M.audio()
	return M.data("d_audio", { sinks = {}, sources = {}, apps = {} })
end

-- The last `bxrig audio eq` data: { on, preset, bands, preamp, freqs, presets }.
function M.eq()
	return M.data("d_eq", { on = false, preset = "flat", bands = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, preamp = 0, freqs = { 31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000 }, presets = { "flat" } })
end

-- The last `bxrig audio advanced` data: { boost, balance, rate, latency, echo, mono, noise, normalize }.
function M.adv()
	return M.data("d_adv", { boost = false, balance = 0, rate = 48000, latency = "balanced", echo = false, mono = false, noise = false, normalize = false })
end

function M.refreshAudio(done)
	M.fetch("d_audio", { "audio", "devices", "--json" }, done)
end

function M.refreshEq(done)
	M.fetch("d_eq", { "audio", "eq", "status", "--json" }, done)
end

function M.refreshAdv(done)
	M.fetch("d_adv", { "audio", "advanced", "get", "--json" }, done)
end

-- The default device of a list (sinks or sources), or nil.
function M.defaultOf(list)
	for _, d in ipairs(list or {}) do
		if d.default == true then
			return d
		end
	end
	return list and list[1] or nil
end

local running = {}
local queued = {}

-- Runs start(done) now, or after the one in flight for `key` finishes; only the newest waiting call is kept (a dragged slider sends one
-- command at a time and always ends on the last value).
function M.coalesce(key, start)
	if running[key] then
		queued[key] = start
		return
	end
	running[key] = true
	start(function()
		running[key] = nil
		local nxt = queued[key]
		queued[key] = nil
		if nxt then
			M.coalesce(key, nxt)
		end
	end)
end

-- Sets a volume without a toast: `audio volume sink|source PERCENT --yes`, coalesced, then refreshes the audio data.
function M.setVolume(target, percent)
	M.coalesce("vol-" .. target, function(done)
		bxrig.run({ "audio", "volume", target, tostring(percent), "--yes" }, function(_, _)
			M.refreshAudio(done)
		end, 15000)
	end)
end

-- Runs a bxrig command that needs administrator rights. args: the words after bxrig, for example { "power", "charge-limit", "80", "--yes" }.
-- opts: { label = "what is being changed" (shown in the prompt), ok = "toast text", glyph, refresh = function }.
-- When sudo needs no password the command runs now. Otherwise the admin prompt opens (panel bxrig/connect:admin), which collects the password and runs
-- `bxrig admin run`. The prompt and this function share the request through plugin state; nothing secret is kept there.
function M.admin(args, opts)
	opts = opts or {}
	bxrig.json({ "admin", "status", "--json" }, function(info, err)
		if info == nil then
			M.toast("Could not check administrator access: " .. M.str(err, "failed"), "alert-circle", 8)
			return
		end
		local line = table.concat(args, " ")
		if info.needed ~= true then
			bxrig.json({ "admin", "run", "--do=" .. line, "--json" }, function(_, why)
				if why ~= nil then
					M.toast((opts.fail or "That did not work") .. ": " .. why, "alert-circle", 8)
				elseif opts.ok then
					M.toast(opts.ok, opts.glyph or "lock-open")
				end
				M.set("admin_done", noctalia.nowMs())
				if opts.refresh then opts.refresh() end
			end, 120000)
			return
		end
		M.quiet("admin_pending", noctalia.json.encode({ cmd = line, label = opts.label or "BxRig needs permission", ok = opts.ok or "", glyph = opts.glyph or "lock-open", user = info.user or "", dir = info.dir or "" }))
		M.quiet("admin_err", "")
		noctalia.togglePanel("bxrig/connect:admin")
	end)
end

-- The last `bxrig power status` data (an empty shape before the first answer).
function M.power()
	return M.data("d_power", { battery = {}, ac = {}, on_ac = false, profile = "", lid_battery = "", lid_ac = "", charge_limit_supported = false, charge_once = false })
end

-- The first battery of the last power status, or nil on a desktop.
function M.battery()
	local p = M.power()
	return p.battery and p.battery[1] or nil
end

function M.powerHistory()
	local d = M.data("d_phist", { samples = {} })
	return d.samples or {}
end

function M.powerAuto()
	return M.data("d_pauto", { enabled = false, low_percent = 30, critical_percent = 10, profile = "saver", critical_action = "notify" })
end

function M.refreshPower(done)
	M.fetch("d_power", { "power", "status", "--json" }, done)
end

function M.refreshPowerExtras()
	M.fetch("d_phist", { "power", "history", "status", "--json" })
	M.fetch("d_pauto", { "power", "automation", "status", "--json" })
end

-- The last `bxrig appearance bar|dock get` or island status data for `group` ("bar", "dock", "island"), or an empty list.
function M.appearance(group)
	return M.data("d_ap_" .. group, { keys = {}, settings = {} })
end

function M.refreshAppearance(group, done)
	if group == "island" then
		M.fetch("d_ap_island", { "appearance", "island", "status", "--json" }, done)
	else
		M.fetch("d_ap_" .. group, { "appearance", group, "get", "--json" }, done)
	end
end

-- The bundled and installed themes, and the one in use.
function M.themes()
	return M.data("d_themes", { themes = {}, current = "" }), M.data("d_theme", { name = "", mode = "theme" })
end

function M.refreshThemes(done)
	M.fetch("d_themes", { "cache", "get", "themes", "--json" })
	M.fetch("d_theme", { "theme", "status", "--json" }, done)
end

-- Changes a look setting without a toast: runs `bxrig ARGS...`, coalesced per `key` (a dragged slider ends on its last value), then refreshes.
-- A failure shows a toast with the CLI's reason.
function M.apply(key, args, refresh)
	M.coalesce("ap-" .. key, function(done)
		bxrig.run(args, function(ok, msg)
			if not ok then
				M.toast("That did not work" .. (msg ~= "" and (": " .. msg) or ""), "alert-circle", 8)
			end
			if refresh then
				refresh(done)
			else
				done()
			end
		end, 30000)
	end)
end

-- A toast through the island/announce bridge.
function M.toast(text, glyph, seconds)
	noctalia.runAsync({ bxrig.command(), "announce", "send", text, "--glyph=" .. (glyph or "info-circle"), "--seconds=" .. tostring(seconds or 5) }, function(_) end)
end

-- Runs a changing bxrig command (adds --yes), toasts the outcome and refreshes. opts: { ok = "text", fail = "text", glyph = "", refresh = function }
function M.act(args, opts)
	opts = opts or {}
	local argv = {}
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--yes")
	M.set("busy", table.concat(args, " "))
	bxrig.run(argv, function(ok, msg)
		M.set("busy", "")
		if ok then
			if opts.ok then
				M.toast(opts.ok, opts.glyph)
			end
		else
			M.toast((opts.fail or "That did not work") .. (msg ~= "" and (": " .. msg) or ""), "alert-circle", 8)
		end
		if opts.refresh then
			opts.refresh()
		end
		if opts.after then
			opts.after(ok)
		end
	end, opts.timeoutMs or 60000)
end

-- True while an action is running.
function M.busy()
	return M.str(noctalia.state.get("busy"), "") ~= ""
end

-- The glyph for a Wi-Fi signal percentage (nil = not connected).
function M.wifiGlyph(signal)
	if signal == nil or signal <= 0 then
		return "wifi-off"
	end
	return signal >= 66 and "wifi" or (signal >= 33 and "wifi-2" or "wifi-1")
end

-- A glyph for a Bluetooth device kind from the CLI.
function M.btGlyph(kind)
	local map = { headphones = "headphones", speaker = "speakerphone", mouse = "mouse", keyboard = "keyboard", gamepad = "device-gamepad-2", phone = "device-mobile", computer = "device-laptop", watch = "device-watch" }
	return map[kind] or "bluetooth"
end

function M.btConnected()
	local n = 0
	local b = M.bt()
	if b.powered ~= true then
		return 0
	end
	for _, d in ipairs(b.devices or {}) do
		if d.connected == true then
			n += 1
		end
	end
	return n
end

-- Refreshes everything the bar widgets show, at most every `seconds`. Called from each widget's update().
function M.tick(seconds)
	local now = noctalia.nowMs()
	if now - (tonumber(noctalia.state.get("tick_at")) or 0) < (seconds or 6) * 1000 then
		return
	end
	noctalia.state.set("tick_at", now)
	M.refreshNet()
	M.refreshBt()
	-- the notification watcher keeps the log the Notifications panel lists; starting it again is a no-op while it runs
	if now - (tonumber(noctalia.state.get("nw_at")) or 0) > 60000 then
		noctalia.state.set("nw_at", now)
		bxrig.run({ "notify", "watch", "--start" }, function() end, 30000)
	end
	-- the see-through bar's icon legibility follows the wallpaper and the theme: re-check once a minute (a no-op when nothing changed)
	if now - (tonumber(noctalia.state.get("leg_at")) or 0) > 60000 then
		noctalia.state.set("leg_at", now)
		bxrig.run({ "appearance", "bar", "legibility", "refresh" }, function() end, 30000)
	end
end

-- The recent notifications from `bxrig notify list --json`: { total, groups = { { app, count, items = { { id, summary, body, urgency, time } } } } }.
function M.notifyList()
	return M.data("d_nlist", { total = 0, groups = {}, pinned = {}, muted = {} })
end

-- The last `bxrig notify settings --json` data and the Do Not Disturb state ("on" or "off").
function M.notifications()
	return M.data("d_notify", { settings = {} }), M.str(M.get("notify_dnd"), "off")
end

-- Reads the notification settings and the Do Not Disturb state.
function M.refreshNotifications(done)
	bxrig.json({ "notify", "dnd", "status", "--json" }, function(d)
		if d ~= nil then
			M.quiet("notify_dnd", M.str(d.output, "off"))
		end
		M.fetch("d_nlist", { "notify", "list", "--json" })
		M.fetch("d_notify", { "notify", "settings", "--json" }, done)
	end)
end

return M
