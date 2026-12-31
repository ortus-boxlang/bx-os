--!nonstrict
-- BxOS Island card: the expanded pill. A row of tabs on top, one tab below, a power footer under every tab.
-- bar.luau opens it on a page kept in the plugin state ("page"); the old page ids are mapped to the tabs (TAB_OF).
--
-- Tabs:
--   Home       now playing with the visualizer, volume and brightness, the timer with Boxy, the weather, the next event with Join,
--              the running AI agents, the next reminder, and files that download or drives to eject
--   Weather    the weather of your place (animated scene), its details, the location picker and the units
--   Agenda     what is next (bxos calendar agenda --days=2)
--   Reminders  bxos remind list | add | done | remove
--   Record     voice memos (audio, or audio and video) and screen recording (bxos record)
--   Agents     only the running AI sessions and a button to the AI Center
--   Settings   which sources the pill shows and their order (priority), the news, what a click does (bxos appearance island)
-- The footer shows the battery (bxos power status) and a button that opens the Power panel of the connect plugin.
--
-- The card talks to BxOS only through its CLI (`bxos ... --json`), so every control here also works from a terminal. Each answer is kept
-- in S and bumps the state "rev"; update() redraws when it changes.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local anim = require("./anim.luau")

local TABS = {
	{ "home", "Home", "home" },
	{ "weather", "Weather", "cloud" },
	{ "agenda", "Agenda", "calendar" },
	{ "reminders", "Reminders", "bell" },
	{ "record", "Record", "microphone" },
	{ "agents", "Agents", "robot" },
	{ "settings", "Settings", "settings" },
}

-- The page ids bar.luau and announce use (and the older card used) and the tab each one opens.
local TAB_OF = {
	home = "home", controls = "home", music = "home", timer = "home", files = "home",
	weather = "weather", agenda = "agenda", calendar = "agenda", reminders = "reminders",
	record = "record", capture = "record", memos = "record", agents = "agents", ai = "agents", settings = "settings",
}

local S = {
	tab = "home",
	seen = -1, -- the "rev" the last render was built from
	openedAt = 0,
	media = { state = "none", title = "", artist = "", position = 0, length = 0 },
	timer = { active = false, ms = 0 },
	vol = nil, -- { percent, muted } of the default output
	mons = {}, -- { name, percent, internal }
	wx = nil, -- { place, weather, stale } of `weather --json`, nil without a place
	wxErr = "",
	wxUnits = nil,
	wxPlaces = { place = {}, saved = {} },
	wxLoc = false, -- the Weather tab shows the location picker
	wxQuery = "",
	wxFound = {},
	events = {},
	today = "",
	rem = {},
	remText = "",
	remWhen = "30m",
	remKey = 0, -- a new key empties the input after an add
	ai = { agents = {}, total = 0 },
	sessions = {},
	downloads = { active = {} },
	drives = {},
	power = nil,
	rec = { recording = false },
	recs = {},
	recMode = "audio", -- audio | screen | camera
	recArea = false,
	recSound = "none", -- none | desktop | mic, for a screen recording
	recOpen = "",
	cfg = nil, -- the rows of `appearance island`
	armed = "", -- a trash button that asked once more
	sent = {},
	pend = {},
	acc = 0,
	slow = 0,
	fetched = {},
}

local function str(v)
	return v == nil and "" or tostring(v)
end

local function pct(v)
	return math.floor((tonumber(v) or 0) + 0.5)
end

local function clock(total)
	total = math.max(0, math.floor(tonumber(total) or 0))
	local h = math.floor(total / 3600)
	local m = math.floor((total % 3600) / 60)
	local s = total % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

-- Redraws every open view: the state "rev" moves and update() renders.
local function touch()
	noctalia.state.set("rev", (tonumber(noctalia.state.get("rev")) or 0) + 1)
	render()
end

-- Reads queue up: the host runs only a few commands at once, and Home asks for about ten answers when it opens.
local queue = {}
local inFlight = 0
local MAX_FLIGHT = 3

local function pump()
	while inFlight < MAX_FLIGHT and #queue > 0 do
		local job = table.remove(queue, 1)
		inFlight += 1
		bxos.json(job.args, function(d, err)
			inFlight -= 1
			job.done(d, err)
			pump()
		end, job.timeout)
	end
end

-- bxos.json, one of at most three at a time: done(data, err) as there.
local function ask(args, done, timeout)
	table.insert(queue, { args = args, done = done, timeout = timeout })
	pump()
end

-- A message for people when a command did not work.
local function failed(text)
	noctalia.runAsync({ bxos.command(), "announce", "send", str(text), "--glyph=alert-triangle", "--seconds=5" }, function() end)
end

-- Runs a bxos command; after() runs when it worked, a failure is announced.
local function act(args, after)
	bxos.run(args, function(ok, msg)
		if not ok then
			failed(msg ~= "" and msg or "That did not work")
		end
		if after ~= nil then
			after(ok)
		end
	end, 30000)
end

-- A slider fires on every pixel of a drag: run fn at once when the last run for this key is older than 200 ms, else keep the newest fn
-- and let flush() run it.
local function send(key, fn)
	local now = noctalia.nowMs()
	if now - (S.sent[key] or 0) >= 200 then
		S.sent[key] = now
		S.pend[key] = nil
		fn()
	else
		S.pend[key] = fn
	end
end

local function flush()
	local now = noctalia.nowMs()
	for key, fn in pairs(S.pend) do
		if now - (S.sent[key] or 0) >= 200 then
			S.sent[key] = now
			S.pend[key] = nil
			fn()
		end
	end
end

local function nowStamp()
	return os.date("%Y-%m-%dT%H:%M")
end

-- Seconds since the epoch of a "YYYY-MM-DDTHH:MM" text (local time), nil when it is not one.
local function epochOf(text)
	local y, mo, d, h, mi = string.match(str(text), "^(%d+)-(%d+)-(%d+)T(%d+):(%d+)")
	if y == nil then
		return nil
	end
	return os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi) })
end

-- "today 17:00", "tomorrow 09:00" or "2026-12-09 09:00" from a stamp.
local function whenText(at)
	local day = string.sub(str(at), 1, 10)
	local time = string.sub(str(at), 12, 16)
	if day == os.date("%Y-%m-%d") then
		return "today " .. time
	elseif day == os.date("%Y-%m-%d", os.time() + 86400) then
		return "tomorrow " .. time
	end
	return day .. " " .. time
end

-- ---- data ----

local function fetchMedia()
	ask({ "media", "status", "--json" }, function(d)
		if d ~= nil then
			S.media = { state = str(d.state), title = str(d.title), artist = str(d.artist), position = tonumber(d.position) or 0, length = tonumber(d.length) or 0 }
		else
			S.media = { state = "none", title = "", artist = "", position = 0, length = 0 }
		end
		touch()
	end)
end

local function fetchTimer()
	ask({ "timer", "status", "--json" }, function(d)
		S.timer = d ~= nil and d or { active = false }
		S.timer.ms = noctalia.nowMs()
		touch()
	end)
end

local function fetchSound()
	ask({ "audio", "status", "--json" }, function(d)
		S.vol = nil
		if d ~= nil then
			for _, o in ipairs(d.outputs or {}) do
				if o.default then
					S.vol = { percent = pct(o.volume), muted = o.muted == true }
				end
			end
		end
		touch()
	end)
	local list = {}
	ask({ "display", "brightness", "--json" }, function(d)
		if d ~= nil and d.percent ~= nil then
			table.insert(list, { name = "Built-in display", percent = pct(d.percent), internal = true })
		end
		ask({ "display", "brightness", "status", "--json" }, function(e)
			for _, m in ipairs(e ~= nil and e.monitors or {}) do
				if m.percent ~= nil then
					table.insert(list, { name = str(m.name), percent = pct(m.percent), internal = false })
				end
			end
			S.mons = list
			touch()
		end)
	end)
end

local function fetchWeather()
	ask({ "weather", "--json" }, function(d, err)
		S.wx = d
		S.wxErr = d == nil and str(err) or ""
		touch()
	end, 30000)
end

local function fetchWeatherSettings()
	ask({ "weather", "place", "list", "--json" }, function(d)
		S.wxPlaces = d ~= nil and { place = d.place or {}, saved = d.saved or {} } or { place = {}, saved = {} }
		touch()
	end)
	ask({ "weather", "units", "--json" }, function(d)
		S.wxUnits = d
		touch()
	end)
end

local function fetchAgenda()
	ask({ "calendar", "agenda", "--days=2", "--json" }, function(d)
		S.events = d ~= nil and d.events or {}
		S.today = d ~= nil and str(d.today) or ""
		touch()
	end, 30000)
end

local function fetchReminders()
	ask({ "remind", "list", "--json" }, function(d)
		S.rem = d ~= nil and d.reminders or {}
		touch()
	end)
end

local function fetchAgents()
	ask({ "ai", "running", "--json" }, function(d)
		S.ai = d ~= nil and { agents = d.agents or {}, total = tonumber(d.total) or 0 } or { agents = {}, total = 0 }
		touch()
	end)
	ask({ "ai", "session", "list", "--json" }, function(d)
		S.sessions = d ~= nil and d.sessions or {}
		touch()
	end)
end

local function fetchFiles()
	ask({ "downloads", "status", "--json" }, function(d)
		S.downloads = d ~= nil and { active = d.active or {} } or { active = {} }
		touch()
	end)
	ask({ "usb", "status", "--json" }, function(d)
		S.drives = d ~= nil and d.drives or {}
		touch()
	end)
end

local function fetchPower()
	ask({ "power", "status", "--json" }, function(d)
		S.power = d
		touch()
	end)
end

local function fetchRecordStatus()
	ask({ "record", "status", "--json" }, function(d)
		S.rec = d ~= nil and d or { recording = false }
		S.rec.ms = noctalia.nowMs()
		touch()
	end)
end

local function fetchRecords()
	fetchRecordStatus()
	ask({ "record", "list", "--json" }, function(d)
		S.recs = d ~= nil and d.items or {}
		touch()
	end)
end

local function fetchSettings()
	ask({ "appearance", "island", "--json" }, function(d)
		S.cfg = d ~= nil and d.settings or nil
		touch()
	end)
	fetchWeatherSettings()
end

-- What each tab asks the CLI for when it opens.
local LOAD = {
	home = function()
		fetchMedia()
		fetchTimer()
		fetchSound()
		fetchWeather()
		fetchAgenda()
		fetchReminders()
		fetchAgents()
		fetchFiles()
	end,
	weather = function()
		fetchWeather()
		fetchWeatherSettings()
	end,
	agenda = fetchAgenda,
	reminders = fetchReminders,
	record = fetchRecords,
	agents = fetchAgents,
	settings = fetchSettings,
}

local function loadTab()
	if LOAD[S.tab] ~= nil then
		LOAD[S.tab]()
	end
end

local function setTab(id)
	S.tab = id
	S.armed = ""
	S.openedAt = noctalia.nowMs()
	noctalia.state.set("page", id)
	noctalia.state.set("isl_tab", id)
	loadTab()
	touch()
end

-- ---- small pieces ----

local function caps(text)
	return string.upper(str(text))
end

local function smallCaps(text, color)
	return ui.label({ text = caps(text), fontSize = 9, fontWeight = "bold", color = color or "on_surface_variant", maxLines = 1 })
end

-- A round icon button. A glyph on its own takes no click, so the click sits on the box around it. onClick nil draws it dimmed.
local function iconBtn(key, glyph, onClick, size, color)
	return ui.row({ key = key, width = 30, height = 30, radius = 15, align = "center", justify = "center", onClick = onClick }, {
		ui.glyph({ name = glyph, size = size or 18, color = onClick ~= nil and (color or "on_surface") or "on_surface/0.25" }),
	})
end

local function line(glyph, title, sub, trailing, onClick, key)
	local kids = {
		ui.glyph({ name = glyph, size = 18, color = "primary" }),
		ui.column({ gap = 0, flexGrow = 1 }, {
			ui.label({ text = title, fontSize = 13, fontWeight = "bold", maxLines = 1 }),
			smallCaps(sub),
		}),
	}
	if trailing ~= nil then
		table.insert(kids, trailing)
	end
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 14, paddingV = 10, radius = 16, fill = "on_surface/0.06", onClick = onClick }, kids)
end

local function empty(text)
	return ui.label({ text = text, fontSize = 12, color = "on_surface_variant" })
end

-- The capital of a word: "mph" stays, "weather" becomes "Weather".
local function cap(text)
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- A segmented choice (a capsule of tabs): options = { { id, label } }.
local function segment(prefix, options, current, onSelect)
	return kit.tabRow({ tabs = options, current = current, onSelect = onSelect, keyPrefix = prefix, paddingH = 0, paddingV = 0 })
end

-- ---- Home ----

-- Bars that move with the clock while music plays (the CLI has no audio levels; this is decoration, not a meter).
local function visualizer(playing)
	local bars = {}
	local t = noctalia.nowMs() / 260
	for i = 1, 24 do
		local v = playing and (0.25 + 0.75 * math.abs(math.sin(t + i * 0.7) * math.cos(t * 0.6 + i * 0.35))) or 0.12
		table.insert(bars, ui.column({ flexGrow = 1, height = 34, justify = "end" }, {
			ui.box({ height = math.max(3, math.floor(34 * v)), radius = 2, fill = "primary/" .. string.format("%.2f", 0.35 + 0.65 * v) }),
		}))
	end
	return ui.row({ gap = 3, height = 34, align = "end" }, bars)
end

local function mediaCard()
	local m = S.media
	if m.state == "none" then
		return kit.card({
			ui.row({ gap = 12, align = "center" }, {
				ui.column({ width = 44, height = 44, radius = 12, fill = "on_surface/0.08", align = "center", justify = "center" }, { ui.glyph({ name = "music", size = 22, color = "on_surface_variant" }) }),
				ui.column({ gap = 1, flexGrow = 1 }, {
					ui.label({ text = "Nothing is playing", fontSize = 14, fontWeight = "bold" }),
					ui.label({ text = "Start a song in any player", fontSize = 11, color = "on_surface_variant" }),
				}),
			}),
		})
	end
	local playing = m.state == "playing"
	local progress = m.length > 0 and math.min(1, m.position / m.length) or 0
	return kit.card({
		ui.row({ gap = 12, align = "center" }, {
			ui.column({ width = 56, height = 56, radius = 14, fill = "tertiary/0.5", align = "center", justify = "center" }, { ui.glyph({ name = "music", size = 26 }) }),
			ui.column({ gap = 1, flexGrow = 1 }, {
				ui.label({ text = m.title, fontSize = 15, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = m.artist, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
			}),
			ui.row({ gap = 6, align = "center" }, {
				iconBtn("m-prev", "player-skip-back", function() act({ "media", "previous" }, fetchMedia) end),
				ui.column({ width = 38, height = 38, radius = 19, fill = "primary", align = "center", justify = "center", onClick = function() act({ "media", "play-pause" }, fetchMedia) end }, {
					ui.glyph({ name = playing and "player-pause" or "player-play", size = 18, color = "on_primary" }),
				}),
				iconBtn("m-next", "player-skip-forward", function() act({ "media", "next" }, fetchMedia) end),
			}),
		}),
		visualizer(playing),
		ui.progress({ progress = progress, fill = "primary", track = "on_surface/0.12", height = 4, radius = 2 }),
	}, { gap = 10 })
end

-- One slider line: a glyph, the slider and its value (compact, so Home stays short).
local function slim(key, glyph, tip, value, onChange)
	return ui.row({ gap = 10, align = "center" }, {
		ui.glyph({ name = glyph, size = 17, color = "on_surface_variant", tooltip = tip }),
		ui.slider({ key = key, flexGrow = 1, min = 0, max = 100, step = 1, value = value, onChange = onChange }),
		ui.label({ text = tostring(value) .. "%", fontSize = 12, fontWeight = "bold", width = 38, align = "end" }),
	})
end

local function soundCard()
	local rows = {}
	if S.vol ~= nil then
		table.insert(rows, slim("vol", S.vol.muted and "volume-off" or "volume", "Volume", S.vol.percent, function(v)
			S.vol.percent = pct(v)
			send("vol", function()
				bxos.run({ "audio", "volume", "sink", tostring(S.vol.percent), "--yes" })
			end)
			render()
		end))
	end
	local m = S.mons[1]
	if m ~= nil then
		table.insert(rows, slim("br", m.internal and "sun" or "device-desktop", m.internal and "Brightness" or ("Brightness of " .. m.name), m.percent, function(v)
			m.percent = pct(v)
			send("br", function()
				if m.internal then
					bxos.run({ "display", "brightness", "set", tostring(math.max(1, pct(v))) })
				else
					bxos.run({ "display", "brightness", m.name, "set", tostring(pct(v)) })
				end
			end)
			render()
		end))
	end
	if #rows == 0 then
		return nil
	end
	return kit.card(rows, { gap = 6 })
end

local function timerSeconds()
	local t = S.timer
	local ran = t.paused and 0 or math.floor((noctalia.nowMs() - (t.ms or noctalia.nowMs())) / 1000)
	if t.mode == "stopwatch" then
		return (t.elapsed or 0) + ran
	end
	return math.max(0, (t.remaining or 0) - ran)
end

local function timerCard()
	local t = S.timer
	local running = t.active and t.running ~= false and not t.finished and not t.paused
	local mood = t.finished and "alarm" or (running and "idle" or "happy")
	local clockText = "Ready"
	local sub = "Boxy is waiting"
	if t.active then
		clockText = t.finished and "00:00" or clock(timerSeconds())
		if t.finished then
			sub = "Time is up"
		elseif t.mode == "pomodoro" then
			sub = "Pomodoro " .. str(t.cycle) .. " " .. str(t.phase)
		elseif t.mode == "stopwatch" then
			sub = "Stopwatch"
		else
			sub = str(t.label) ~= "" and str(t.label) or "Timer"
		end
		if t.paused then
			sub = "Paused"
		end
	end
	local pills = {}
	if t.active then
		if not t.finished then
			table.insert(pills, kit.pill("t-hold", t.paused and "player-play" or "player-pause", "", function() act({ "timer", t.paused and "resume" or "pause" }, fetchTimer) end))
		end
		table.insert(pills, kit.pill("t-stop", "player-stop", "Stop", function() act({ "timer", "stop" }, fetchTimer) end, "primary"))
	else
		table.insert(pills, kit.pill("t5", nil, "5m", function() act({ "timer", "start", "5m" }, fetchTimer) end))
		table.insert(pills, kit.pill("t25", nil, "25m", function() act({ "timer", "start", "25m" }, fetchTimer) end))
		table.insert(pills, kit.pill("tpomo", "flame", "", function() act({ "timer", "pomodoro" }, fetchTimer) end, "primary"))
	end
	return kit.card({
		ui.row({ gap = 10, align = "center" }, {
			anim.boxy(44, mood),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = clockText, fontSize = 22, fontWeight = "bold", maxLines = 1 }),
				smallCaps(sub),
			}),
		}),
		ui.row({ gap = 6 }, pills),
	}, { flexGrow = 1 })
end

-- The scene for a weather reading: sun, night, partly, cloud, rain, storm or snow (from the WMO code the CLI reports).
local function condOf(w)
	local code = tonumber(w.code) or 3
	local day = w.is_day ~= false
	if code == 0 or code == 1 then
		return day and "sun" or "night"
	elseif code == 2 then
		return day and "partly" or "cloud"
	elseif code >= 95 then
		return "storm"
	elseif (code >= 71 and code <= 77) or code == 85 or code == 86 then
		return "snow"
	elseif (code >= 51 and code <= 67) or (code >= 80 and code <= 82) then
		return "rain"
	end
	return "cloud"
end

local function placeName()
	local p = S.wx ~= nil and S.wx.place or nil
	return p ~= nil and str(p.name) or ""
end

local function weatherCard()
	local body
	if S.wx == nil or type(S.wx.weather) ~= "table" then
		body = kit.card({
			ui.row({ gap = 10, align = "center" }, {
				ui.glyph({ name = "map-pin", size = 26, color = "primary" }),
				ui.column({ gap = 0, flexGrow = 1 }, { ui.label({ text = "No weather", fontSize = 15, fontWeight = "bold" }), smallCaps("Choose a place") }),
			}),
			ui.label({ text = "Pick your place on the Weather tab", fontSize = 11, color = "on_surface_variant" }),
		}, { flexGrow = 1 })
	else
		local w = S.wx.weather
		body = kit.card({
			ui.row({ gap = 10, align = "center" }, {
				anim.scene(condOf(w), 64, 50, 1),
				ui.column({ gap = 0, flexGrow = 1 }, {
					ui.label({ text = str(w.temp) .. "°" .. str(w.unit), fontSize = 22, fontWeight = "bold", maxLines = 1 }),
					smallCaps(w.text),
				}),
			}),
			ui.label({ text = placeName() .. "  H " .. str(w.high) .. "  L " .. str(w.low), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}, { flexGrow = 1 })
	end
	return ui.column({ flexGrow = 1, onClick = function() setTab("weather") end }, { body })
end

-- The first event that has not ended yet (timed events before all day ones).
local function nextEvent()
	local now = nowStamp()
	local first = nil
	for _, e in ipairs(S.events) do
		if e.all_day ~= true and str(e["end"]) >= now then
			return e
		elseif e.all_day == true and first == nil and str(e.day) >= string.sub(now, 1, 10) then
			first = e
		end
	end
	return first
end

-- The link of a meeting in the event's place text, nil when there is none.
local function joinLink(e)
	return string.match(str(e.location), "https?://[^%s,]+")
end

local function untilText(e)
	if e.all_day == true then
		return "all day"
	end
	local at = epochOf(e.start)
	if at == nil then
		return ""
	end
	local mins = math.floor((at - os.time()) / 60)
	if mins <= 0 then
		return "now"
	elseif mins < 60 then
		return "in " .. mins .. " min"
	end
	return whenText(e.start)
end

local function nextRow()
	local e = nextEvent()
	if e == nil then
		return line("calendar", "Nothing next", "No event in the next 2 days", nil, function() setTab("agenda") end, "nx-none")
	end
	local join = joinLink(e)
	local trailing = nil
	if join ~= nil then
		trailing = kit.pill("join", "video", "Join", function() noctalia.runAsync({ "xdg-open", join }, function() end) end, "primary")
	end
	return line("calendar", str(e.summary), untilText(e), trailing, function() setTab("agenda") end, "nx")
end

local function agentsLine()
	local names = {}
	for _, a in ipairs(S.ai.agents) do
		if (tonumber(a.running) or 0) > 0 then
			table.insert(names, str(a.name))
		end
	end
	if S.ai.total <= 0 then
		return nil
	end
	local title = S.ai.total == 1 and "1 agent running" or (S.ai.total .. " agents running")
	return line("robot", title, table.concat(names, "  "), ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }), function() setTab("agents") end, "ag-line")
end

local function sortedReminders()
	local list = {}
	for _, r in ipairs(S.rem) do
		table.insert(list, r)
	end
	table.sort(list, function(a, b)
		return str(a.at) < str(b.at)
	end)
	return list
end

local function remindRow()
	local first = sortedReminders()[1]
	if first == nil then
		return line("bell", "No reminders", "Add one on the Reminders tab", ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }), function() setTab("reminders") end, "rm-none")
	end
	return line("bell", str(first.text), "Reminder  " .. whenText(first.at), ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }), function() setTab("reminders") end, "rm-line")
end

-- Downloads in progress and drives that can be ejected (shown only when there is something).
local function filesRows()
	local rows = {}
	local n = #S.downloads.active
	if n > 0 then
		local first = S.downloads.active[1]
		table.insert(rows, line("download", n == 1 and str(first.name) or (n .. " downloads"), "Downloading", nil, nil, "dl-line"))
	end
	for _, d in ipairs(S.drives) do
		local name = str(d.model) ~= "" and str(d.model) or str(d.path)
		table.insert(rows, line("usb", name, str(d.size), kit.pill("eject-" .. str(d.name), "eject", "Eject", function() act({ "usb", "eject", str(d.name), "--yes" }, fetchFiles) end), nil, "usb-" .. str(d.name)))
	end
	return rows
end

local function homeTab()
	local kids = { mediaCard() }
	local sound = soundCard()
	if sound ~= nil then
		table.insert(kids, sound)
	end
	table.insert(kids, ui.row({ gap = 12 }, { timerCard(), weatherCard() }))
	table.insert(kids, nextRow())
	local ag = agentsLine()
	if ag ~= nil then
		table.insert(kids, ag)
	end
	table.insert(kids, remindRow())
	for _, r in ipairs(filesRows()) do
		table.insert(kids, r)
	end
	return kids
end

-- ---- Weather ----

local function unitSegments(prefix, options, current, args)
	return segment(prefix, options, current, function(id)
		act(args(id), fetchWeatherSettings)
		-- the numbers on the card follow the new unit once the CLI answers again
		act({ "weather", "--json" }, fetchWeather)
	end)
end

local function unitsBlock()
	local u = S.wxUnits
	if u == nil then
		return {}
	end
	return {
		smallCaps("Temperature"),
		unitSegments("wt-", { { "auto", "Auto" }, { "f", "°F" }, { "c", "°C" } }, str(u.units), function(id)
			return { "weather", "units", id, "--yes" }
		end),
		smallCaps("Wind"),
		unitSegments("ww-", { { "auto", "Auto" }, { "mph", "mph" }, { "kmh", "km/h" }, { "ms", "m/s" }, { "kn", "kn" } }, str(u.wind), function(id)
			return { "weather", "units", "wind", id, "--yes" }
		end),
		smallCaps("Pressure"),
		unitSegments("wp-", { { "hpa", "hPa" }, { "inhg", "inHg" }, { "mmhg", "mmHg" } }, str(u.pressure), function(id)
			return { "weather", "units", "pressure", id, "--yes" }
		end),
	}
end

local function placeLabel(p)
	return str(p.name) .. (str(p.country) ~= "" and (", " .. str(p.country)) or "")
end

local function sameCoords(a, b)
	return a ~= nil and b ~= nil and a.latitude ~= nil and a.latitude == b.latitude and a.longitude == b.longitude
end

local function locationView(withBack)
	local rows = {}
	for i, p in ipairs(S.wxPlaces.saved) do
		local current = sameCoords(p, S.wxPlaces.place)
		table.insert(rows, kit.listRow({
			key = "pl" .. i,
			glyph = current and "map-pin-filled" or "map-pin",
			title = placeLabel(p),
			sub = str(p.timezone),
			active = current,
			trailing = current and kit.badge("Showing", "primary") or iconBtn("pl-rm" .. i, "trash", function()
				act({ "weather", "place", "remove", str(p.name), "--yes" }, fetchWeatherSettings)
			end, 16, "on_surface_variant"),
			onClick = function()
				act({ "weather", "place", "use", str(p.name), "--yes" }, function()
					fetchWeatherSettings()
					fetchWeather()
				end)
			end,
		}))
	end
	if #rows == 0 then
		table.insert(rows, empty("No saved place yet. Search a city above."))
	end
	local found = {}
	for i, p in ipairs(S.wxFound) do
		if i > 5 then
			break
		end
		table.insert(found, kit.listRow({
			key = "fd" .. i,
			glyph = "search",
			title = placeLabel(p),
			sub = str(p.admin1),
			trailing = kit.badge("Add", "primary", "plus"),
			onClick = function()
				act({ "weather", "place", "add", str(p.name), "--yes" }, function(ok)
					if ok then
						act({ "weather", "place", "use", str(p.name), "--yes" }, function()
							S.wxFound = {}
							S.wxQuery = ""
							fetchWeatherSettings()
							fetchWeather()
						end)
					end
				end)
			end,
		}))
	end
	local kids = {}
	if withBack then
		table.insert(kids, ui.row({ align = "center" }, { kit.pill("wxback", "arrow-left", "Weather", function() S.wxLoc = false S.openedAt = noctalia.nowMs() touch() end) }))
	end
	table.insert(kids, kit.searchRow({ key = "wxsearch", glyph = "search", placeholder = "Search a city", value = S.wxQuery, fontSize = 13, focus = false, paddingH = 12, paddingV = 4, radius = 14, fill = "on_surface/0.06",
			onChange = function(t)
				S.wxQuery = t or ""
			end,
			onSubmit = function(t)
				S.wxQuery = t or S.wxQuery
				if S.wxQuery == "" then
					return
				end
				ask({ "weather", "search", S.wxQuery, "--json" }, function(d)
					S.wxFound = d ~= nil and d.places or {}
					touch()
				end)
			end,
		}))
	for _, f in ipairs(found) do
		table.insert(kids, f)
	end
	table.insert(kids, kit.toggleRow({ label = "Use my location", hint = "Follow this computer when you travel", checked = false, onChange = function(v)
		if v then
			act({ "weather", "place", "auto", "--yes" }, function()
				fetchWeatherSettings()
				fetchWeather()
			end)
		end
	end }))
	table.insert(kids, kit.section("Saved places"))
	table.insert(kids, ui.column({ gap = 6 }, rows))
	for _, k in ipairs(unitsBlock()) do
		table.insert(kids, k)
	end
	return kids
end

local function detailTile(glyph, label, value)
	return ui.column({ flexGrow = 1, gap = 2, paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.06" }, {
		ui.row({ gap = 6, align = "center" }, { ui.glyph({ name = glyph, size = 13, color = "on_surface_variant" }), smallCaps(label) }),
		ui.label({ text = value, fontSize = 15, fontWeight = "bold", maxLines = 1 }),
	})
end

-- The forecast rows, when the CLI sends a `forecast` list ({ day, glyph, low, high, rain }); today's range otherwise.
local function forecastRows(w)
	local list = S.wx ~= nil and S.wx.forecast or nil
	local rows = {}
	if type(list) ~= "table" or #list == 0 then
		list = { { day = "Today", glyph = w.glyph, low = w.low, high = w.high } }
	end
	local lo, hi = 1000, -1000
	for _, d in ipairs(list) do
		lo = math.min(lo, tonumber(d.low) or lo)
		hi = math.max(hi, tonumber(d.high) or hi)
	end
	local span = math.max(1, hi - lo)
	for i, d in ipairs(list) do
		local from = ((tonumber(d.low) or lo) - lo) / span
		local width = math.max(0.08, ((tonumber(d.high) or hi) - (tonumber(d.low) or lo)) / span)
		table.insert(rows, ui.row({ key = "fc" .. i, gap = 10, align = "center", paddingH = 12, paddingV = 6, radius = 12, fill = "on_surface/0.04" }, {
			ui.label({ text = str(d.day), fontSize = 12, width = 44, maxLines = 1 }),
			ui.glyph({ name = str(d.glyph) ~= "" and str(d.glyph) or "cloud", size = 17, color = "primary" }),
			ui.row({ width = 30 }, { ui.label({ text = (tonumber(d.rain) or 0) > 0 and (str(d.rain) .. "%") or "", fontSize = 10, color = "on_surface_variant" }) }),
			ui.label({ text = str(d.low) .. "°", fontSize = 12, color = "on_surface_variant", width = 30, align = "end" }),
			ui.row({ flexGrow = 1, height = 6, radius = 3, fill = "on_surface/0.10", gap = 0 }, { ui.box({ width = math.floor(from * 150), height = 6 }), ui.box({ width = math.max(8, math.floor(width * 150)), height = 6, radius = 3, fill = "primary" }) }),
			ui.label({ text = str(d.high) .. "°", fontSize = 12, fontWeight = "bold", width = 30 }),
		}))
	end
	return rows
end

local function weatherTab()
	if S.wx == nil or type(S.wx.weather) ~= "table" then
		local kids = {}
		if not S.wxLoc then
			table.insert(kids, ui.row({ gap = 10, align = "center", paddingH = 14, paddingV = 12, radius = 16, fill = "on_surface/0.06" }, {
				ui.glyph({ name = "map-pin", size = 22, color = "primary" }),
				ui.column({ gap = 1, flexGrow = 1 }, {
					ui.label({ text = "No place is set", fontSize = 14, fontWeight = "bold" }),
					ui.label({ text = S.wxErr ~= "" and S.wxErr or "Choose where you are", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
				}),
			}))
		end
		for _, k in ipairs(locationView(S.wxLoc)) do
			table.insert(kids, k)
		end
		return kids
	end
	if S.wxLoc then
		return locationView(true)
	end
	local w = S.wx.weather
	local others = S.wx.stale == true and "  last known reading" or ""
	return {
		ui.row({ gap = 14, align = "center", paddingH = 14, paddingV = 10, radius = 18, fill = "on_surface/0.06" }, {
			anim.scene(condOf(w), 150, 110, (noctalia.nowMs() - S.openedAt) / 700),
			ui.column({ gap = 2, flexGrow = 1 }, {
				ui.label({ text = str(w.temp) .. "°", fontSize = 44, fontWeight = "bold" }),
				smallCaps(w.text),
				ui.row({ key = "wxloc", gap = 4, align = "center", onClick = function() S.wxLoc = true touch() end }, {
					ui.glyph({ name = "map-pin", size = 12, color = "primary" }),
					ui.label({ text = placeName() .. "  feels like " .. str(w.feels) .. "°  change" .. others, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
				}),
			}),
		}),
		ui.row({ gap = 8 }, { detailTile("droplet", "Humidity", str(w.humidity) .. "%"), detailTile("wind", "Wind", str(w.wind) .. " " .. str(w.wind_unit)), detailTile("gauge", "Pressure", str(w.pressure) .. " " .. str(w.pressure_unit)) }),
		kit.section(type(S.wx.forecast) == "table" and "Forecast" or "Today"),
		ui.column({ gap = 4 }, forecastRows(w)),
		kit.section("Units"),
		ui.column({ gap = 8 }, unitsBlock()),
	}
end

-- ---- Agenda ----

local function agendaView()
	local kids = { kit.section("Calendar", kit.pill("sync", "refresh", "Sync", function()
		act({ "calendar", "sync" }, fetchAgenda)
	end)) }
	local now = nowStamp()
	local tomorrow = os.date("%Y-%m-%d", os.time() + 86400)
	local day = ""
	local group = nil
	for i, e in ipairs(S.events) do
		if str(e.day) ~= day then
			day = str(e.day)
			table.insert(kids, smallCaps(day == S.today and "Today" or (day == tomorrow and "Tomorrow" or day), "primary"))
			group = {}
			table.insert(kids, ui.column({ gap = 6 }, group))
		end
		local when = e.all_day == true and "all day" or (string.sub(str(e.start), 12, 16) .. " to " .. string.sub(str(e["end"]), 12, 16))
		local live = e.all_day ~= true and str(e.start) <= now and str(e["end"]) >= now
		local join = joinLink(e)
		local sub = when .. ((str(e.location) ~= "" and not join) and ("  " .. str(e.location)) or "")
		table.insert(group, kit.listRow({
			key = "ev" .. i,
			glyph = live and "player-play" or "clock",
			title = str(e.summary),
			sub = sub,
			active = live,
			trailing = join and kit.pill("ej" .. i, "video", "Join", function() noctalia.runAsync({ "xdg-open", join }, function() end) end, "primary") or nil,
		}))
	end
	if #S.events == 0 then
		table.insert(kids, empty("Nothing in the next 2 days."))
	end
	return kids
end

-- ---- Reminders ----

local WHEN = { { "30m", "In 30 min" }, { "2h", "In 2 hours" }, { "tomorrow 09:00", "Tomorrow" } }

local function addReminder()
	local text = S.remText
	if text == "" then
		return
	end
	local args = { "remind", text }
	if string.sub(S.remWhen, -1) == "m" or string.sub(S.remWhen, -1) == "h" then
		table.insert(args, "--in=" .. S.remWhen)
	else
		table.insert(args, "--at=" .. S.remWhen)
	end
	S.remText = ""
	S.remKey = S.remKey + 1
	act(args, fetchReminders)
end

local function reminderItem(r)
	local overdue = r.due == true
	return ui.row({ key = "rem" .. str(r.id), gap = 10, align = "center", paddingH = 12, paddingV = 10, radius = 14, fill = overdue and "error/0.12" or "on_surface/0.05" }, {
		ui.column({ width = 22, height = 22, radius = 11, align = "center", justify = "center", fill = "on_surface/0.12", onClick = function() act({ "remind", "done", str(r.id) }, fetchReminders) end }, { ui.spacer({}) }),
		ui.column({ gap = 0, flexGrow = 1 }, {
			ui.label({ text = str(r.text), fontSize = 13, maxLines = 1 }),
			ui.label({ text = whenText(r.at), fontSize = 10, color = overdue and "error" or "on_surface_variant" }),
		}),
		iconBtn("rem-rm" .. str(r.id), "trash", function() act({ "remind", "remove", str(r.id) }, fetchReminders) end, 15, "on_surface_variant"),
	})
end

local function remindersTab()
	local kids = {
		ui.row({ gap = 8, align = "center" }, {
			ui.input({ key = "newrem" .. S.remKey, placeholder = "Remind me to...", controlSize = "sm", flexGrow = 1, value = S.remText, onChange = function(t) S.remText = t or "" end, onSubmit = function(t)
				S.remText = t or S.remText
				addReminder()
			end }),
			kit.pill("remadd", "plus", "Add", addReminder, "primary"),
		}),
		segment("rw-", WHEN, S.remWhen, function(id)
			S.remWhen = id
			touch()
		end),
	}
	local today = os.date("%Y-%m-%d")
	local groups = { { "Overdue", {} }, { "Today", {} }, { "Later", {} } }
	for _, r in ipairs(sortedReminders()) do
		local g = r.due == true and 1 or (string.sub(str(r.at), 1, 10) <= today and 2 or 3)
		table.insert(groups[g][2], reminderItem(r))
	end
	local any = false
	for _, g in ipairs(groups) do
		if #g[2] > 0 then
			any = true
			table.insert(kids, kit.section(g[1]))
			table.insert(kids, ui.column({ gap = 6 }, g[2]))
		end
	end
	if not any then
		table.insert(kids, empty("No reminders. Type one above and press Add."))
	end
	return kids
end

-- ---- Record ----

local function recSeconds()
	local r = S.rec
	if r.recording ~= true then
		return 0
	end
	local base = tonumber(r.seconds) or 0
	return base + math.floor((noctalia.nowMs() - (r.ms or noctalia.nowMs())) / 1000)
end

local function startRecording()
	local args = { "record", "start", S.recMode }
	if S.recMode == "audio" then
		-- a voice memo always records the microphone
	elseif S.recMode == "camera" then
		table.insert(args, "--audio=mic")
	else
		if S.recArea then
			table.insert(args, "--region")
		end
		if S.recSound ~= "none" then
			table.insert(args, "--audio=" .. S.recSound)
		end
	end
	act(args, fetchRecords)
end

local function recordCard()
	local rec = S.rec.recording == true
	local video = S.recMode ~= "audio"
	local t = noctalia.nowMs() / 140
	local bars = {}
	for i = 1, 36 do
		local h = rec and (6 + math.floor(26 * math.abs(math.sin(t + i * 0.7) * math.cos(t * 0.6 + i * 0.31)))) or 4
		table.insert(bars, ui.box({ key = "w" .. i, flexGrow = 1, height = h, radius = 2, fill = rec and "error" or "on_surface/0.18" }))
	end
	local title = rec and "Recording" or (S.recMode == "screen" and "Screen recording" or (S.recMode == "camera" and "Video memo" or "Voice memo"))
	local hint = rec and "The pill shows a red dot while you record" or "Tap to start. The pill shows it while it runs."
	return kit.card({
		ui.row({ align = "center", gap = 12 }, {
			ui.row({ key = "recbtn", width = 52, height = 52, radius = 26, align = "center", justify = "center", fill = rec and "error" or "primary", onClick = function()
				if rec then
					act({ "record", "stop" }, fetchRecords)
				else
					startRecording()
				end
			end }, { ui.glyph({ name = rec and "player-stop" or (video and "video" or "microphone"), size = 22, color = rec and "on_error" or "on_primary" }) }),
			ui.column({ gap = 2, flexGrow = 1 }, {
				ui.label({ text = title, fontSize = 15, fontWeight = "bold" }),
				ui.label({ text = hint, fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
			}),
			ui.label({ text = clock(recSeconds()), fontSize = 20, fontWeight = "bold", color = rec and "error" or "on_surface_variant" }),
		}),
		ui.row({ gap = 2, align = "center", height = 36 }, bars),
	}, { gap = 12 })
end

local function recordingRows()
	local rows = {}
	for i, m in ipairs(S.recs) do
		if i > 8 then
			break
		end
		local open = S.recOpen == str(m.id)
		local isVideo = str(m.kind) ~= "audio"
		local sub = whenText(m.at)
		table.insert(rows, kit.listRow({
			key = "memo" .. i,
			glyph = isVideo and "video" or "microphone",
			title = str(m.name),
			sub = sub,
			badges = { kit.badge(isVideo and (str(m.kind) == "screen" and "Screen" or "Video") or "Audio", isVideo and "primary" or nil) },
			trailing = (tonumber(m.seconds) or 0) > 0 and ui.label({ text = clock(m.seconds), fontSize = 11, color = "on_surface_variant" }) or nil,
			active = open,
			onClick = function()
				S.recOpen = open and "" or str(m.id)
				touch()
			end,
		}))
		if open then
			table.insert(rows, ui.row({ gap = 8, justify = "center", paddingV = 4 }, {
				kit.pill("mpl" .. i, "player-play", "Play", function() act({ "record", "play", str(m.id) }) end),
				kit.pill("mdl" .. i, "trash", S.armed == str(m.id) and "Sure?" or "Delete", function()
					if S.armed ~= str(m.id) then
						S.armed = str(m.id)
						touch()
						return
					end
					S.armed = ""
					S.recOpen = ""
					act({ "record", "delete", str(m.id), "--yes" }, fetchRecords)
				end, "danger"),
			}))
		end
	end
	if #rows == 0 then
		table.insert(rows, empty("No recordings yet."))
	end
	return rows
end

local function recordTab()
	local kids = {
		recordCard(),
		segment("rm-", { { "audio", "Audio only" }, { "screen", "Screen" }, { "camera", "Camera" } }, S.recMode, function(id)
			S.recMode = id
			touch()
		end),
	}
	if S.recMode == "screen" then
		table.insert(kids, segment("ra-", { { "full", "Whole screen" }, { "area", "Pick an area" } }, S.recArea and "area" or "full", function(id)
			S.recArea = id == "area"
			touch()
		end))
		table.insert(kids, segment("rs-", { { "none", "No sound" }, { "desktop", "Desktop" }, { "mic", "Mic" } }, S.recSound, function(id)
			S.recSound = id
			touch()
		end))
	elseif S.recMode == "camera" then
		table.insert(kids, ui.row({ justify = "center" }, { ui.label({ text = "Records the webcam with the microphone", fontSize = 11, color = "on_surface_variant" }) }))
	end
	table.insert(kids, kit.section("Recordings", ui.label({ text = #S.recs .. " saved", fontSize = 10, color = "on_surface_variant" })))
	table.insert(kids, ui.column({ gap = 6 }, recordingRows()))
	return kids
end

-- ---- Agents ----

local function agentsTab()
	local rows = {}
	for _, a in ipairs(S.ai.agents) do
		if (tonumber(a.running) or 0) > 0 then
			table.insert(rows, kit.listRow({ key = "ag-" .. str(a.id), glyph = "robot", title = str(a.name), sub = a.running == 1 and "1 session" or (str(a.running) .. " sessions"), trailing = kit.badge("running", "primary") }))
		end
	end
	local tmux = {}
	for _, name in ipairs(S.sessions) do
		table.insert(tmux, kit.listRow({
			key = "ss-" .. str(name),
			glyph = "terminal-2",
			title = str(name),
			sub = "Session that keeps running",
			trailing = ui.row({ gap = 6 }, {
				kit.pill("sa-" .. str(name), "player-play", "Attach", function()
					panel.close()
					noctalia.runInTerminal(bxos.command() .. " ai session attach " .. str(name))
				end),
				kit.pill("sx-" .. str(name), "x", S.armed == str(name) and "Stop?" or "", function()
					if S.armed ~= str(name) then
						S.armed = str(name)
						touch()
						return
					end
					S.armed = ""
					act({ "ai", "session", "stop", str(name), "--yes" }, fetchAgents)
				end, "danger"),
			}),
		}))
	end
	local kids = { kit.section("Running now") }
	if #rows == 0 and #tmux == 0 then
		table.insert(kids, empty("No AI session is running."))
	else
		table.insert(kids, ui.column({ gap = 6 }, rows))
		if #tmux > 0 then
			table.insert(kids, kit.section("Sessions"))
			table.insert(kids, ui.column({ gap = 6 }, tmux))
		end
	end
	table.insert(kids, ui.row({ gap = 8, justify = "center" }, {
		kit.pill("ai-open", "brain", "AI Center", function()
			panel.close()
			noctalia.togglePanel("bxos/agents:panel")
		end, "primary"),
	}))
	return kids
end

-- ---- Settings ----

local function cfgRow(key)
	for _, r in ipairs(S.cfg or {}) do
		if r.key == key then
			return r
		end
	end
	return nil
end

local function listHas(list, item)
	for _, v in ipairs(list or {}) do
		if v == item then
			return true
		end
	end
	return false
end

-- Writes one island setting; the card reads the settings again when the CLI answers.
local function setCfg(key, value)
	act({ "appearance", "island", "set", key, value }, fetchSettings)
end

local MODULE_NAMES = {
	recording = { "Recording", "player-record" },
	timer = { "Timer with Boxy", "hourglass" },
	downloads = { "Downloads", "download" },
	media = { "Now playing", "music" },
	-- the news kinds
	usb = { "Drives", "usb" },
	ai = { "AI agents", "robot" },
	screenshot = { "Screenshots", "camera" },
	color = { "Color picker", "color-picker" },
	ocr = { "Text from the screen", "text-scan-2" },
	qr = { "QR codes", "qrcode" },
	custom = { "Your own news", "bell" },
}

local function moveSource(list, i, delta)
	local out = {}
	for _, v in ipairs(list) do
		table.insert(out, v)
	end
	out[i], out[i + delta] = out[i + delta], out[i]
	setCfg("sources", table.concat(out, ","))
end

local function sourcesBlock()
	local row = cfgRow("sources")
	if row == nil then
		return {}
	end
	local on = row.value or {}
	local order = {}
	for _, v in ipairs(on) do
		table.insert(order, v)
	end
	for _, v in ipairs(row.choices or {}) do
		if not listHas(on, v) then
			table.insert(order, v)
		end
	end
	local rows = {}
	for i, id in ipairs(order) do
		local enabled = listHas(on, id)
		local meta = MODULE_NAMES[id] or { id, "player-record" }
		local kids = {
			ui.glyph({ name = meta[2], size = 17, color = "on_surface_variant" }),
			ui.label({ text = meta[1], fontSize = 13, flexGrow = 1 }),
		}
		if enabled then
			table.insert(kids, ui.label({ text = tostring(i), fontSize = 11, color = "on_surface_variant" }))
			table.insert(kids, iconBtn("up-" .. id, "chevron-up", i > 1 and function() moveSource(on, i, -1) end or nil, 16))
			table.insert(kids, iconBtn("dn-" .. id, "chevron-down", i < #on and function() moveSource(on, i, 1) end or nil, 16))
		end
		table.insert(kids, kit.toggle({ checked = enabled, onChange = function(v)
			local next = {}
			for _, x in ipairs(on) do
				if x ~= id then
					table.insert(next, x)
				end
			end
			if v then
				table.insert(next, id)
			end
			setCfg("sources", table.concat(next, ","))
		end }))
		table.insert(rows, ui.row({ key = "src-" .. id, gap = 10, align = "center", paddingH = 12, paddingV = 8, radius = 14, fill = "on_surface/0.05" }, kids))
	end
	return { kit.section("Sources on the pill", ui.label({ text = "Order = priority", fontSize = 10, color = "on_surface_variant" })), ui.column({ gap = 6 }, rows) }
end

local function peeksBlock()
	local row = cfgRow("peeks")
	if row == nil then
		return {}
	end
	local rows = {}
	for _, id in ipairs(row.choices or {}) do
		local meta = MODULE_NAMES[id] or { cap(id), "circle" }
		table.insert(rows, ui.row({ key = "pk-" .. id, gap = 10, align = "center", paddingH = 12, paddingV = 6, radius = 14, fill = "on_surface/0.05" }, {
			ui.glyph({ name = meta[2], size = 17, color = "on_surface_variant" }),
			ui.label({ text = id == "downloads" and "Downloads" or (id == "timer" and "Timer" or (id == "recording" and "Recording" or meta[1])), fontSize = 13, flexGrow = 1 }),
			kit.toggle({ checked = listHas(row.value, id), onChange = function(v)
				local next = {}
				for _, x in ipairs(row.value or {}) do
					if x ~= id then
						table.insert(next, x)
					end
				end
				if v then
					table.insert(next, id)
				end
				setCfg("peeks", table.concat(next, ","))
			end }),
		}))
	end
	local kids = { kit.section("News on the pill"), ui.column({ gap = 4 }, rows) }
	local secs = cfgRow("peek-seconds")
	if secs ~= nil then
		table.insert(kids, kit.sliderRow({ key = "peeksecs", glyph = "clock", label = "How long news stays", value = tonumber(secs.value) or 5, min = 0, max = 30, suffix = " s", onChange = function(v)
			secs.value = pct(v)
			send("peeksecs", function() bxos.run({ "appearance", "island", "set", "peek-seconds", tostring(pct(v)) }) end)
			render()
		end }))
		table.insert(kids, ui.label({ text = "0 keeps the news until you click it", fontSize = 10, color = "on_surface_variant" }))
	end
	return kids
end

local LABELS = { icon = "Icon", temp = "Temp", ["icon-temp"] = "Both", full = "Full", glyph = "Icon", last = "Last page", card = "Card", open = "Open", dismiss = "Dismiss" }

local function choiceBlock(key, title)
	local row = cfgRow(key)
	if row == nil then
		return {}
	end
	local opts = {}
	for _, c in ipairs(row.choices or {}) do
		table.insert(opts, { c, LABELS[c] or cap(c) })
	end
	return { smallCaps(title), segment("cf-" .. key .. "-", opts, str(row.value), function(id) setCfg(key, id) end) }
end

local function settingsTab()
	local kids = {}
	for _, k in ipairs(sourcesBlock()) do
		table.insert(kids, k)
	end
	table.insert(kids, kit.section("When nothing is going on"))
	for _, k in ipairs(choiceBlock("at-rest", "The pill shows")) do
		table.insert(kids, k)
	end
	for _, k in ipairs(choiceBlock("rest-weather", "How much weather")) do
		table.insert(kids, k)
	end
	for _, k in ipairs(peeksBlock()) do
		table.insert(kids, k)
	end
	table.insert(kids, kit.section("Behavior"))
	for _, k in ipairs(choiceBlock("click", "A click opens")) do
		table.insert(kids, k)
	end
	for _, k in ipairs(choiceBlock("scroll", "The wheel does")) do
		table.insert(kids, k)
	end
	for _, k in ipairs(choiceBlock("news-click", "A click on news")) do
		table.insert(kids, k)
	end
	table.insert(kids, kit.section("Weather", kit.pill("locgo", "map-pin", placeName() ~= "" and placeName() or "Place", function()
		S.wxLoc = true
		setTab("weather")
	end)))
	for _, k in ipairs(unitsBlock()) do
		table.insert(kids, k)
	end
	table.insert(kids, ui.row({ gap = 8, justify = "center", paddingV = 4 }, {
		kit.pill("barlook", "layout-board", "Bar look and feel", function()
			panel.close()
			noctalia.togglePanel("bxos/connect:appearance")
		end),
	}))
	if S.cfg == nil then
		table.insert(kids, 1, empty("Reading the island settings..."))
	end
	return kids
end

-- ---- footer and frame ----

local function batteryGlyph(b)
	if b.state == "charging" then
		return "battery-charging"
	end
	local p = tonumber(b.percent) or 0
	if p >= 80 then
		return "battery-4"
	elseif p >= 55 then
		return "battery-3"
	elseif p >= 30 then
		return "battery-2"
	elseif p >= 10 then
		return "battery-1"
	end
	return "battery"
end

local function minutesText(m)
	m = tonumber(m) or -1
	if m < 0 then
		return ""
	end
	if m >= 60 then
		return math.floor(m / 60) .. " h " .. (m % 60) .. " min"
	end
	return m .. " min"
end

-- The row under every tab: the battery and a button to the Power panel.
local function powerFooter()
	local b = S.power ~= nil and S.power.battery ~= nil and S.power.battery[1] or nil
	local left
	if b ~= nil then
		local detail = str(b.state) == "charging" and "charging" or (S.power.on_ac and "on AC" or "on battery")
		local rest = minutesText(b.time_remaining_minutes)
		if rest ~= "" then
			detail = detail .. "  " .. rest .. (str(b.state) == "charging" and " to full" or " left")
		end
		local up = str(S.power.uptime ~= nil and S.power.uptime.text or "")
		if up ~= "" then
			detail = detail .. "  up " .. up
		end
		left = ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
			ui.glyph({ name = batteryGlyph(b), size = 20, color = (tonumber(b.percent) or 100) < 15 and str(b.state) ~= "charging" and "error" or "primary" }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = str(pct(b.percent)) .. "%", fontSize = 14, fontWeight = "bold" }),
				ui.label({ text = detail, fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
			}),
		})
	else
		left = ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
			ui.glyph({ name = "plug", size = 20, color = "primary" }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = S.power ~= nil and "Plugged in" or "Power", fontSize = 13, fontWeight = "bold" }),
				ui.label({ text = S.power ~= nil and S.power.uptime ~= nil and S.power.uptime.text ~= "" and ("up " .. S.power.uptime.text) or "", fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
			}),
		})
	end
	return ui.row({ gap = 10, align = "center" }, {
		left,
		kit.pill("pw", "bolt", "Power", function()
			panel.close()
			noctalia.togglePanel("bxos/connect:power")
		end),
	})
end

local BUILD = { home = homeTab, weather = weatherTab, agenda = agendaView, reminders = remindersTab, record = recordTab, agents = agentsTab, settings = settingsTab }

function render()
	local build = BUILD[S.tab] or homeTab
	local tabs = kit.tabRow({ tabs = TABS, current = S.tab, onSelect = setTab })
	S.seen = tonumber(noctalia.state.get("rev")) or 0
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, {
		tabs,
		ui.scroll({ flexGrow = 1, gap = 14 }, build()),
		ui.separator({}),
		powerFooter(),
	}))
end

-- Is something on this tab moving with the clock (Boxy, the bars, the scene, the recording)?
local function animated()
	if S.tab == "home" then
		return true
	elseif S.tab == "weather" then
		return not S.wxLoc and S.wx ~= nil and (noctalia.nowMs() - S.openedAt) < 4000
	end
	return S.tab == "record" and S.rec.recording == true
end

function onFrameTick(dt)
	flush()
	S.acc = S.acc + (tonumber(dt) or 0.016)
	if S.acc < 0.066 then
		return
	end
	S.acc = 0
	if animated() then
		render()
	end
end

-- Every second: redraw when the state moved, keep what changes on its own fresh, send what a slider left behind.
function update()
	flush()
	S.slow = S.slow + 1
	local t = S.timer
	if t.active and not t.paused and not t.finished and S.tab == "home" and timerSeconds() <= 0 and S.slow % 3 == 0 then
		fetchTimer()
	end
	if S.slow % 5 == 0 then
		if S.tab == "home" then
			fetchMedia()
			fetchTimer()
		elseif S.tab == "record" then
			fetchRecordStatus()
		end
	end
	if S.slow % 30 == 0 then
		fetchPower()
		if S.tab == "home" then
			fetchAgenda()
			fetchAgents()
		end
	end
	if (tonumber(noctalia.state.get("rev")) or 0) ~= S.seen then
		render()
	end
end

function onOpen()
	kit.frostOn("island:card")
	local want = noctalia.state.get("page") or noctalia.state.get("isl_tab") or "home"
	S.tab = TAB_OF[tostring(want)] or "home"
	S.openedAt = noctalia.nowMs()
	S.slow = 0
	S.armed = ""
	panel.setWantsSecondTicks(true)
	panel.setNeedsFrameTick(true)
	loadTab()
	fetchPower()
	render()
end

function onClose()
	kit.frostOff("island:card")
	panel.setWantsSecondTicks(false)
	panel.setNeedsFrameTick(false)
end
