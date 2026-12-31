--!nonstrict
-- The Volume panel: Output, Input, Apps, Equalizer and Advanced tabs. Reads `bxos audio devices|eq|advanced`; changes go through
-- `bxos audio ...` commands (store.act, or store.setVolume for sliders). The sound server is the single source of truth.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")
local bxos = require("./bxos.luau")

local lastRev = nil
local local_ = {}

local function rerender() render() end

local function refreshAll()
	store.refreshAudio()
	store.refreshEq()
	store.refreshAdv()
end

-- A small round mute button: the speaker glyph, filled when muted.
local function muteBtn(key, muted, glyphOn, glyphOff, onClick)
	return ui.row({ key = key, width = 38, height = 38, radius = 19, align = "center", justify = "center", fill = muted and "error/0.2" or "on_surface/0.10", onClick = onClick }, {
		ui.glyph({ name = muted and glyphOff or glyphOn, size = 18, color = muted and "error" or "on_surface" }),
	})
end

local function kindGlyph(d, input)
	local k = d.kind or ""
	local map = { headphones = "headphones", speaker = "speakerphone", speakers = "speakerphone", analog = "speakerphone", hdmi = "device-tv", usb = "usb", bluetooth = "headphones", microphone = "microphone" }
	return map[k] or (input and "microphone" or "volume")
end

local function deviceList(prefix, devs, kind, label)
	local rows = {}
	for _, d in ipairs(devs) do
		local title = d.description ~= nil and d.description ~= "" and d.description or d.name
		table.insert(rows, kit.listRow({ key = prefix .. d.name, glyph = kindGlyph(d, kind == "source"), title = title, sub = d.bus ~= nil and d.bus ~= "" and d.bus or nil, active = d.default == true, trailing = d.default and kit.badge("Default", "primary") or nil, onClick = function()
			store.act({ "audio", "default", kind, d.name }, { ok = label .. "  " .. title, glyph = kindGlyph(d, kind == "source"), refresh = store.refreshAudio })
		end }))
	end
	if #rows == 0 then
		table.insert(rows, ui.label({ text = store.error("d_audio") ~= "" and store.error("d_audio") or "No devices found.", fontSize = 12, color = "on_surface_variant" }))
	end
	return ui.column({ gap = 6 }, rows)
end

local function levelRow(kind, dev, glyphOn, glyphOff, boost)
	local vol = tonumber(local_[kind]) or tonumber(dev and dev.volume) or 0
	local muted = dev ~= nil and dev.muted == true
	return ui.row({ gap = 10, align = "center" }, {
		muteBtn("mute-" .. kind, muted, glyphOn, glyphOff, function()
			store.act({ "audio", "mute", kind, "toggle" }, { refresh = store.refreshAudio })
		end),
		ui.column({ flexGrow = 1 }, { ui.slider({ key = "lv-" .. kind, min = 0, max = boost and 150 or 100, step = 1, value = vol, onChange = function(v)
			local n = math.floor(v + 0.5)
			local_[kind] = n
			store.setVolume(kind, n)
		end }) }),
	})
end

local function outputTab()
	local a = store.audio()
	local d = store.defaultOf(a.sinks)
	local vol = d and tonumber(d.volume) or 0
	local muted = d ~= nil and d.muted == true
	local name = d and (d.description ~= "" and d.description or d.name) or "No output"
	return {
		kit.header({ glyph = (muted or vol == 0) and "volume-off" or "volume", title = muted and "Muted" or "Output", caption = name, stat = muted and "off" or vol, statLabel = muted and "muted" or "percent", tone = muted and "muted" or "primary" }),
		levelRow("sink", d, "volume", "volume-off", store.adv().boost == true),
		kit.section("Play sound through"),
		deviceList("o-", a.sinks, "sink", "Output"),
	}
end

local function inputTab()
	local a = store.audio()
	local d = store.defaultOf(a.sources)
	local vol = d and tonumber(d.volume) or 0
	local muted = d ~= nil and d.muted == true
	local name = d and (d.description ~= "" and d.description or d.name) or "No microphone"
	return {
		kit.header({ glyph = muted and "microphone-off" or "microphone", title = muted and "Mic muted" or "Input", caption = name, stat = muted and "off" or vol, statLabel = muted and "muted" or "percent", tone = muted and "muted" or "primary" }),
		levelRow("source", d, "microphone", "microphone-off", false),
		kit.section("Record from"),
		deviceList("i-", a.sources, "source", "Input"),
	}
end

local function appsTab()
	local a = store.audio()
	local apps = {}
	for _, app in ipairs(a.apps) do
		local open = store.get("vol_route") == tostring(app.id)
		local v = tonumber(local_["app" .. app.id]) or tonumber(app.volume) or 0
		local sinkName = app.sink or ""
		for _, s in ipairs(a.sinks) do
			if s.name == app.sink then sinkName = s.description ~= "" and s.description or s.name end
		end
		local kids = {
			ui.row({ align = "center", gap = 10 }, {
				ui.glyph({ name = "music", size = 18, color = "on_surface_variant" }),
				ui.column({ flexGrow = 1, gap = 0, onClick = function() store.set("vol_route", open and "" or tostring(app.id)) end }, { ui.label({ text = app.name, fontSize = 13 }), ui.label({ text = sinkName, fontSize = 10, color = "on_surface_variant" }) }),
				ui.label({ text = app.muted and "muted" or (tostring(v) .. "%"), fontSize = 12, fontWeight = "bold" }),
				muteBtn("am-" .. app.id, app.muted == true, "volume", "volume-off", function()
					store.act({ "audio", "app", tostring(app.id), "mute", "toggle" }, { refresh = store.refreshAudio })
				end),
			}),
			ui.slider({ key = "app-" .. app.id, min = 0, max = 100, step = 1, value = v, onChange = function(x)
				local n = math.floor(x + 0.5)
				local_["app" .. app.id] = n
				store.coalesce("app-" .. app.id, function(done)
					bxos.run({ "audio", "app", tostring(app.id), "volume", tostring(n), "--yes" }, function(_, _) store.refreshAudio(done) end, 15000)
				end)
			end }),
		}
		if open then
			local pills = {}
			for _, s in ipairs(a.sinks) do
				table.insert(pills, kit.pill("rt-" .. app.id .. s.name, nil, s.description ~= "" and s.description or s.name, function()
					store.set("vol_route", "")
					store.act({ "audio", "app", tostring(app.id), "route", s.name }, { ok = app.name .. " now plays on " .. (s.description ~= "" and s.description or s.name), glyph = "volume", refresh = store.refreshAudio })
				end, s.name == app.sink and "primary" or nil))
			end
			table.insert(kids, ui.row({ gap = 6 }, pills))
		end
		table.insert(apps, ui.column({ gap = 4 }, kids))
	end
	if #apps == 0 then
		table.insert(apps, ui.label({ text = "Nothing is playing sound right now.", fontSize = 12, color = "on_surface_variant" }))
	end
	return {
		kit.section("Playing now", ui.label({ text = #a.apps .. (#a.apps == 1 and " app" or " apps"), fontSize = 10, color = "on_surface_variant" })),
		ui.column({ gap = 14 }, apps),
		ui.label({ text = "Tap an app's output name to send it to another output.", fontSize = 10, color = "on_surface_variant" }),
	}
end

local function freqLabel(hz)
	if hz >= 1000 then
		return tostring(math.floor(hz / 1000)) .. "k"
	end
	return tostring(hz)
end

local function eqView(e)
	local cols = {}
	for i, db in ipairs(e.bands) do
		local h = 20 + (db + 12) * 3
		table.insert(cols, ui.column({ key = "band" .. i, flexGrow = 1, gap = 4, align = "center", onClick = function()
			local nxt = db >= 12 and -12 or db + 2
			store.act({ "audio", "eq", "band", tostring(i), "--value=" .. tostring(nxt) }, { refresh = store.refreshEq })
		end }, {
			ui.label({ text = (db > 0 and "+" or "") .. tostring(db), fontSize = 9, color = "on_surface_variant" }),
			ui.column({ height = 90, justify = "end", width = 18 }, { ui.box({ height = h, radius = 5, fill = db == 0 and "on_surface/0.25" or "primary", width = 18 }) }),
			ui.label({ text = freqLabel(e.freqs[i] or 0), fontSize = 9, color = "on_surface_variant" }),
		}))
	end
	return ui.row({ gap = 4, paddingV = 6 }, cols)
end

local function eqTab()
	local e = store.eq()
	local pills = {}
	for _, name in ipairs(e.presets) do
		table.insert(pills, kit.pill("pr" .. name, nil, string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2), function()
			store.act({ "audio", "eq", "preset", name }, { ok = "Equalizer: " .. name, glyph = "chart-bar", refresh = store.refreshEq })
		end, e.on and e.preset == name and "primary" or nil))
	end
	return {
		kit.section("Equalizer", kit.toggle({ checked = e.on == true, onChange = function(v)
			store.act({ "audio", "eq", v and "on" or "off" }, { ok = v and "Equalizer on" or "Equalizer off", glyph = "chart-bar", refresh = store.refreshEq })
		end })),
		ui.row({ gap = 6, justify = "center" }, pills),
		e.on and eqView(e) or ui.label({ text = "Equalizer is off", fontSize = 11, color = "on_surface_variant" }),
		kit.sliderRow({ key = "pre-s", glyph = "adjustments", label = "Preamp", value = tonumber(local_.pre) or e.preamp, min = -12, max = 12, suffix = " dB", onChange = function(v)
			local n = math.floor(v + 0.5)
			local_.pre = n
			store.coalesce("pre", function(done)
				bxos.run({ "audio", "eq", "preamp", "--value=" .. tostring(n), "--yes" }, function(_, _) store.refreshEq(done) end, 30000)
			end)
		end }),
		ui.row({ gap = 8, justify = "center" }, { kit.pill("eqr", "restore", "Reset", function()
			local_.pre = nil
			store.act({ "audio", "eq", "preset", "flat" }, { ok = "Equalizer reset", glyph = "restore", refresh = store.refreshEq })
		end) }),
		ui.label({ text = "Applies to every output. Tap a band to nudge it 2 dB.", fontSize = 10, color = "on_surface_variant" }),
	}
end

local function choice(label, opts, current, key)
	local pills = {}
	for _, o in ipairs(opts) do
		table.insert(pills, kit.pill(key .. tostring(o[1]), nil, o[2], function()
			store.act({ "audio", "advanced", "set", key, tostring(o[1]) }, { refresh = store.refreshAdv })
		end, current == o[1] and "primary" or nil))
	end
	return ui.column({ gap = 6 }, { ui.label({ text = label, fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }), ui.row({ gap = 6 }, pills) })
end

local function advancedTab()
	local a = store.adv()
	return {
		kit.section("Levels"),
		kit.toggleRow({ label = "Allow over 100%", hint = "Boost up to 150%. Can distort.", checked = a.boost == true, onChange = function(v)
			store.act({ "audio", "advanced", "set", "boost", v and "on" or "off" }, { refresh = store.refreshAdv })
		end }),
		kit.sliderRow({ key = "bal-s", glyph = "arrows-left-right", label = "Balance", value = tonumber(local_.bal) or a.balance, min = -50, max = 50, suffix = "", onChange = function(v)
			local n = math.floor(v + 0.5)
			local_.bal = n
			store.coalesce("bal", function(done)
				bxos.run({ "audio", "advanced", "set", "balance", "--value=" .. tostring(n), "--yes" }, function(_, _) store.refreshAdv(done) end, 15000)
			end)
		end }),
		kit.toggleRow({ label = "Mono", hint = "Play the same sound in both ears", checked = a.mono == true, onChange = function(v)
			store.act({ "audio", "advanced", "set", "mono", v and "on" or "off" }, { refresh = store.refreshAdv })
		end }),
		kit.toggleRow({ label = "Even loudness", hint = "Lift quiet sound and stop loud peaks. Needs swh-plugins.", checked = a.normalize == true, onChange = function(v)
			store.act({ "audio", "advanced", "set", "normalize", v and "on" or "off" }, { refresh = store.refreshAdv, fail = "Could not change loudness" })
		end }),
		kit.section("Quality"),
		choice("SAMPLE RATE", { { 44100, "44.1 kHz" }, { 48000, "48 kHz" }, { 96000, "96 kHz" } }, a.rate, "rate"),
		choice("LATENCY", { { "low", "Low" }, { "balanced", "Balanced" }, { "smooth", "Smooth" } }, a.latency, "latency"),
		kit.section("Microphone"),
		kit.toggleRow({ label = "Echo cancellation", checked = a.echo == true, onChange = function(v)
			store.act({ "audio", "advanced", "set", "echo", v and "on" or "off" }, { refresh = store.refreshAdv })
		end }),
		kit.toggleRow({ label = "Noise suppression", hint = "Remove background noise from the microphone. Needs noise-suppression-for-voice.", checked = a.noise == true, onChange = function(v)
			store.act({ "audio", "advanced", "set", "noise", v and "on" or "off" }, { refresh = store.refreshAdv, fail = "Could not change noise suppression" })
		end }),
		kit.section("Tools"),
		ui.row({ gap = 8, justify = "center" }, {
			kit.pill("rst", "refresh", "Restart audio", function()
				store.act({ "system", "restart", "audio" }, { ok = "Audio restarted", glyph = "refresh", refresh = refreshAll })
			end),
			kit.pill("pav", "adjustments-horizontal", "Open mixer", function() noctalia.runAsync({ "pavucontrol" }) end),
		}),
	}
end

function render()
	local tab = store.str(store.get("vol_tab"), "out")
	local body = tab == "eq" and eqTab() or (tab == "adv" and advancedTab() or (tab == "in" and inputTab() or (tab == "apps" and appsTab() or outputTab())))
	local bar = kit.tabRow({ tabs = { { "out", "Output", "volume" }, { "in", "Input", "microphone" }, { "apps", "Apps", "adjustments-horizontal" }, { "eq", "Equalizer", "chart-bar" }, { "adv", "Advanced", "settings" } }, current = tab, onSelect = function(id)
		store.set("vol_tab", id)
	end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { top.row("volume", bar), ui.scroll({ flexGrow = 1, gap = 16 }, body) }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:volume")
	panel.setWantsSecondTicks(true)
	local_ = {}
	render()
	refreshAll()
end

function onClose()
	kit.frostOff("connect:volume")
	panel.setWantsSecondTicks(false)
end
