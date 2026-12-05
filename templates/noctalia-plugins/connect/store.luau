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

-- The last `bxrig audio advanced` data: { boost, balance, rate, latency, echo }.
function M.adv()
	return M.data("d_adv", { boost = false, balance = 0, rate = 48000, latency = "balanced", echo = false })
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
end

return M
