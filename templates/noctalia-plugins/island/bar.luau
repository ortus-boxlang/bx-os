--!nonstrict
-- BxOS Island bar widget: the dynamic pill in the middle of the bar. A click opens the card (card.luau) on the page of what the pill shows.
--
-- A SOURCE is one entry of the `sources` table, most important first. Its shape:
--   id        short name, also the key of the pill's last-shown memory
--   page      the card page a click opens (see PAGES in card.luau)
--   active()  true while the source has something to show
--   view()    the compact look: { glyph, text, fill, color } (palette roles only, so the pill follows the theme)
--   tip()     the tooltip
--   scroll(direction)  optional: what the wheel does while this source is shown (1 down, -1 up); without it the wheel moves to the next source
-- Short-lived news (a drive plugged in, a download finished, a timer that ended) is a PEEK: peek(...) puts an entry in `peeks` that the "peek"
-- source shows for `peekSeconds` and then drops, with the pill falling back to the next source.
--   recording  a red timer; timer  the countdown, Pomodoro turn or stopwatch; downloads  files being fetched; media  what plays.
-- With more than one active source the pill shows the first and a "1/2" count; a right click moves to the next one.
-- At rest (nothing active) the pill stays and shows what you had last, so it is always one click from the card.
--
-- Cost: one 1 s tick. Each CLI is asked every 3 s while idle (media, timer, downloads, drives, a process lookup for recording); a running timer or
-- recording is counted locally and re-synced every 5 s.

local bxos = require("./bxos.luau")

local TICK_MS = 1000
local SLOW_EVERY = 3 -- ticks between the idle checks
local RECHECK_EVERY = 5 -- ticks between status calls while something runs
local MAX_CHARS = 28

local state = {
	recording = false,
	recBase = 0, -- seconds the recording had run when the CLI last told us
	recMs = 0, -- noctalia.nowMs() at that moment
	media = { state = "none", title = "", artist = "", volume = 0, muted = false },
	timer = { active = false, mode = "", label = "", phase = "", paused = false, finished = false, remaining = 0, elapsed = 0, ms = 0 },
	downloads = { active = {}, recent = {} },
	drives = nil, -- drive paths seen at the last look; nil until the first one (so a drive that is already in is not news)
	seenDone = nil, -- names of the finished downloads seen so far
	ai = nil, -- running AI sessions per agent at the last look; an agent is nil until its first count
}
local peeks = {}
local ticks = 0
local shown = 1 -- index into the active sources the user moved to
-- The settings (`bxos appearance island`), read again every 30 s; these are the defaults until the first answer.
local cfg = { at_rest = "weather", rest_weather = "full", sources = { "recording", "timer", "downloads", "media" }, peeks = { "usb", "downloads", "timer", "ai", "screenshot", "recording", "color", "ocr", "qr", "custom" }, peek_seconds = 5, click = "card", scroll = "auto", ai_agents = {}, news_click = "open", busy = false }
local busy = { weather = false, ai = false, announce = false, record = false, media = false, timer = false, downloads = false, drives = false }

local function clock(total)
	total = math.max(0, math.floor(total))
	local h = math.floor(total / 3600)
	local m = math.floor((total % 3600) / 60)
	local s = total % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

local function short(text)
	if #text <= MAX_CHARS then
		return text
	end
	return string.sub(text, 1, MAX_CHARS - 1) .. "…"
end

local function listHas(list, item)
	for _, v in ipairs(list) do
		if v == item then
			return true
		end
	end
	return false
end

-- Adds a short-lived entry to the pill; the newest shows first. kind is one of the settings' `peeks` (usb, downloads, timer, ai, screenshot,
-- recording, color, ocr, qr, custom). extra may hold what a click does: open (a file or folder), run (a shell command), panel (a panel id);
-- extra.seconds overrides the display time (0 = until clicked).
local function peek(kind, glyph, text, page, extra)
	if not listHas(cfg.peeks, kind) then
		return
	end
	extra = extra or {}
	-- 0 seconds: the news stays until it is clicked
	local seconds = tonumber(extra.seconds)
	if seconds == nil then
		seconds = tonumber(cfg.peek_seconds) or 5
	end
	local ms = seconds <= 0 and 86400000 or seconds * 1000
	table.insert(peeks, 1, { glyph = glyph, text = text, page = page, open = extra.open, run = extra.run, panel = extra.panel, untilMs = noctalia.nowMs() + ms })
end

local function livePeek()
	local now = noctalia.nowMs()
	local keep = {}
	for _, p in ipairs(peeks) do
		if p.untilMs > now then
			table.insert(keep, p)
		end
	end
	peeks = keep
	return peeks[1]
end

local function recElapsed()
	return state.recBase + math.floor((noctalia.nowMs() - state.recMs) / 1000)
end

-- What the countdown or stopwatch shows now: the CLI's number, moved on by the local clock while it runs.
local function timerSeconds()
	local t = state.timer
	local run = t.paused and 0 or math.floor((noctalia.nowMs() - t.ms) / 1000)
	if t.mode == "stopwatch" then
		return t.elapsed + run
	end
	return math.max(0, t.remaining - run)
end

local function mediaLabel()
	local label = state.media.title
	if state.media.artist ~= "" then
		label = label .. " - " .. state.media.artist
	end
	return label
end

-- Opens the card on a page; the card reads the page from the plugin state when it opens.
local function openCard(page)
	noctalia.state.set("page", page)
	noctalia.togglePanel("bxos/island:card")
end

-- The sources, most important first.
local sources = {
	{
		id = "peek",
		page = "controls",
		active = function()
			return livePeek() ~= nil
		end,
		view = function()
			local p = livePeek()
			return { glyph = p.glyph, text = short(p.text), fill = "primary", color = "on_primary" }
		end,
		tip = function()
			local p = livePeek()
			return p.text
		end,
		open = function()
			local p = livePeek()
			return p and p.page or "controls"
		end,
	},
	{
		id = "recording",
		page = "capture",
		active = function()
			return state.recording
		end,
		view = function()
			return { glyph = "player-record", text = clock(recElapsed()), fill = "error", color = "on_error" }
		end,
		tip = function()
			return "Recording " .. clock(recElapsed()) .. ". Click for the capture controls."
		end,
	},
	{
		id = "timer",
		page = "timer",
		active = function()
			return state.timer.active
		end,
		view = function()
			local t = state.timer
			local glyph = t.mode == "stopwatch" and "stopwatch" or (t.mode == "pomodoro" and "flame" or "hourglass")
			if t.finished then
				return { glyph = "bell-ringing", text = "Time is up", fill = "warning", color = "on_warning" }
			end
			local text = clock(timerSeconds())
			if t.paused then
				text = text .. " ⏸"
			end
			local fill = (t.mode == "pomodoro" and t.phase == "rest") and "tertiary" or "surface_variant"
			return { glyph = glyph, text = text, fill = fill, color = fill == "tertiary" and "on_tertiary" or "warning" }
		end,
		tip = function()
			local t = state.timer
			local name = t.mode == "pomodoro" and ("Pomodoro, " .. t.phase) or (t.mode == "stopwatch" and "Stopwatch" or "Timer")
			return name .. (t.label ~= "" and (" (" .. t.label .. ")") or "") .. "\nClick for the timer."
		end,
	},
	{
		id = "downloads",
		page = "files",
		active = function()
			return #state.downloads.active > 0
		end,
		view = function()
			local n = #state.downloads.active
			local first = state.downloads.active[1]
			local text = n == 1 and short((first.name:gsub("%.[%w]+$", ""))) or (tostring(n) .. " downloads")
			return { glyph = "download", text = text, fill = "surface_variant", color = "primary" }
		end,
		tip = function()
			return tostring(#state.downloads.active) .. " download(s) in progress\nClick for the list."
		end,
	},
	{
		id = "media",
		page = "music",
		active = function()
			return state.media.state ~= "none"
		end,
		view = function()
			local playing = state.media.state == "playing"
			return {
				glyph = playing and "music" or "player-pause",
				text = short(mediaLabel()),
				fill = "surface_variant",
				color = playing and not state.media.muted and "primary" or "on_surface",
			}
		end,
		tip = function()
			return mediaLabel() .. (state.media.muted and " (muted)" or "  " .. tostring(state.media.volume) .. "%") .. "\nClick: player  Scroll: volume"
		end,
		scroll = function(direction)
			noctalia.runAsync({ bxos.command(), "media", "volume", direction < 0 and "up" or "down", "5" })
		end,
	},
}

-- The active sources in the order the settings give; the peek source is always first and is gated by `peeks`.
local function activeList()
	local out = {}
	for _, s in ipairs(sources) do
		if s.id == "peek" and s.active() then
			table.insert(out, s)
		end
	end
	for _, id in ipairs(cfg.sources) do
		for _, s in ipairs(sources) do
			if s.id == id and s.active() then
				table.insert(out, s)
			end
		end
	end
	return out
end

local function remember(source)
	if source.id ~= "peek" and noctalia.state.get("last") ~= source.page then
		noctalia.state.set("last", source.page)
	end
end

local PAGE_GLYPH = { controls = "adjustments-horizontal", music = "music", timer = "hourglass", capture = "player-record", files = "download", agents = "brain" }

local WEATHER_MS = 15 * 60 * 1000

-- What the pill rests on: weather and clock follow the setting, the others show the page you had last. No place set (no weather) falls back to last.
local function restMode()
	-- no weather yet (no place set, no network, the first read is pending): the pill rests on the page you used last, so it is always there
	if cfg.at_rest == "weather" and state.weather == nil then
		return "last"
	end
	return cfg.at_rest
end

local function weatherLook()
	local w = state.weather
	local temp = tostring(w.temp) .. "\194\176" .. tostring(w.unit)
	local mode = cfg.rest_weather
	if mode == "icon" then
		return { glyph = tostring(w.glyph), text = "" }
	elseif mode == "temp" then
		return { glyph = "", text = temp }
	elseif mode == "icon-temp" then
		return { glyph = tostring(w.glyph), text = temp }
	end
	return { glyph = tostring(w.glyph), text = temp .. " " .. tostring(w.text) }
end

-- The pill at rest: the weather, the clock, or the glyph of the page you had last, quiet.
local function restView()
	local mode = restMode()
	if mode == "weather" then
		local look = weatherLook()
		look.fill, look.color = "surface_variant", "on_surface_variant"
		return look
	elseif mode == "clock" then
		return { glyph = "", text = noctalia.formatTime("%H:%M"), fill = "surface_variant", color = "on_surface_variant" }
	end
	local last = mode == "glyph" and "controls" or noctalia.state.get("last")
	return { glyph = PAGE_GLYPH[last] or "adjustments-horizontal", text = "", fill = "surface_variant", color = "on_surface_variant" }
end

local function restTip()
	if restMode() == "weather" then
		local w = state.weather
		local where = (state.weatherPlace or "") ~= "" and (state.weatherPlace .. ": ") or ""
		return where .. tostring(w.temp) .. "\194\176" .. tostring(w.unit) .. ", " .. tostring(w.text) .. " (click for the forecast)"
	elseif restMode() == "clock" then
		return noctalia.formatTime("%A, %B %-d, %Y")
	end
	return "Island: click for the controls"
end

local function draw()
	local list = activeList()
	local v
	local source = nil
	if #list == 0 and restMode() == "hidden" then
		barWidget.setVisible(false)
		return
	end
	if #list == 0 then
		v = restView()
	else
		if shown > #list then
			shown = 1
		end
		source = list[shown]
		v = source.view()
		remember(source)
	end
	-- a look with no glyph (the temperature or the time alone) still shows one in a vertical bar, which has no room for text
	local kids = {}
	if v.glyph ~= "" or barWidget.isVertical() then
		table.insert(kids, ui.glyph({ name = v.glyph ~= "" and v.glyph or "clock", size = 14, color = v.color }))
	end
	if not barWidget.isVertical() and v.text ~= "" then
		table.insert(kids, ui.label({ text = v.text, fontSize = 12, fontWeight = "bold", color = v.color, maxLines = 1 }))
		if #list > 1 then
			table.insert(kids, ui.label({ text = tostring(shown) .. "/" .. tostring(#list), fontSize = 10, color = v.color }))
		end
	end
	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.setVisible(true)
	local pill = container({ gap = 6, align = "center", paddingH = v.text == "" and 10 or 12, paddingV = 3, radius = 14, fill = v.fill }, kids)
	if barWidget.isVertical() then
		barWidget.render(pill)
	else
		-- the grab bar under the pill says the card comes down from here; a click on either opens it
		barWidget.render(ui.column({ gap = 2, align = "center" }, { pill, ui.box({ width = 34, height = 3, radius = 2, fill = "on_surface/0.8" }) }))
	end
	barWidget.setTooltip(source and source.tip() or restTip())
end

-- ---- reading ----

-- Asks the CLI how long the recording has run and lines the local clock up with the answer.
local function syncRecording()
	if busy.record then
		return
	end
	busy.record = true
	bxos.json({ "record", "status", "--json" }, function(data)
		busy.record = false
		if data ~= nil and data.recording == true then
			state.recording = true
			state.recBase = tonumber(data.seconds) or recElapsed()
			state.recMs = noctalia.nowMs()
		else
			state.recording = false
		end
		draw()
	end, 10000)
end

-- The idle check: a plain process lookup, so waiting costs nothing.
local function lookRecording()
	noctalia.runAsync({ "pgrep", "-x", "wf-recorder" }, function(res)
		if res.exitCode == 0 then
			syncRecording()
		end
	end)
end

local function pollMedia()
	if busy.media then
		return
	end
	busy.media = true
	bxos.json({ "media", "status", "--json" }, function(d)
		busy.media = false
		if d ~= nil then
			state.media = {
				state = tostring(d.state or "none"),
				title = tostring(d.title or ""),
				artist = tostring(d.artist or ""),
				volume = tonumber(d.volume) or 0,
				muted = d.muted == true,
			}
		else
			state.media = { state = "none", title = "", artist = "", volume = 0, muted = false }
		end
		draw()
	end, 8000)
end

local function pollTimer()
	if busy.timer then
		return
	end
	busy.timer = true
	bxos.json({ "timer", "status", "--json" }, function(d)
		busy.timer = false
		local was = state.timer
		if d ~= nil and d.active == true then
			state.timer = {
				active = true,
				mode = tostring(d.mode or ""),
				label = tostring(d.label or ""),
				phase = tostring(d.phase or ""),
				paused = d.paused == true,
				finished = d.finished == true,
				remaining = tonumber(d.remaining) or 0,
				elapsed = tonumber(d.elapsed) or 0,
				ms = noctalia.nowMs(),
			}
			if state.timer.finished and not was.finished then
				peek("timer", "bell-ringing", "Timer done" .. (state.timer.label ~= "" and (": " .. state.timer.label) or ""), "timer")
			elseif was.active and was.mode == "pomodoro" and was.phase ~= state.timer.phase then
				peek("timer", "flame", state.timer.phase == "rest" and "Time to rest" or "Back to work", "timer")
			end
		else
			state.timer = { active = false, mode = "", label = "", phase = "", paused = false, finished = false, remaining = 0, elapsed = 0, ms = 0 }
		end
		draw()
	end, 8000)
end

local function pollDownloads()
	if busy.downloads then
		return
	end
	busy.downloads = true
	bxos.json({ "downloads", "status", "--json" }, function(d)
		busy.downloads = false
		if d ~= nil then
			state.downloads = { active = d.active or {}, recent = d.recent or {} }
			local names = {}
			for _, r in ipairs(state.downloads.recent) do
				names[r.name] = true
				if state.seenDone ~= nil and not state.seenDone[r.name] then
					peek("downloads", "circle-check", short(r.name) .. " is done", "files")
				end
			end
			state.seenDone = names
		end
		draw()
	end, 8000)
end

-- The weather of your place (`bxos weather --json`), read at most every 15 minutes while the pill rests on it; nil until read or when no place is set.
local function pollWeather()
	if cfg.at_rest ~= "weather" or busy.weather then
		return
	end
	if state.weather ~= nil and noctalia.nowMs() - (state.weatherAt or 0) < WEATHER_MS then
		return
	end
	busy.weather = true
	bxos.json({ "weather", "--json" }, function(d)
		busy.weather = false
		state.weatherAt = noctalia.nowMs()
		if type(d) == "table" and type(d.weather) == "table" then
			state.weather = d.weather
			state.weatherPlace = type(d.place) == "table" and tostring(d.place.name or "") or ""
		else
			state.weather = nil
		end
		draw()
	end, 30000)
end

-- A finished AI session is news; the details stay in the AI Center. `bxos ai running --json` (the AI layer, same catalog as the AI Center)
-- says how many sessions each agent has; a count that drops for an agent the settings watch (empty = all of them) is a finished session.
local function pollAi()
	if busy.ai then
		return
	end
	busy.ai = true
	bxos.json({ "ai", "running", "--json" }, function(d)
		busy.ai = false
		if d == nil then
			return
		end
		state.ai = state.ai or {}
		for _, row in ipairs(d.agents or {}) do
			local n = tonumber(row.running) or 0
			local before = state.ai[row.id]
			state.ai[row.id] = n
			local watched = #cfg.ai_agents == 0 or listHas(cfg.ai_agents, row.id)
			if watched and before ~= nil and n < before then
				peek("ai", "sparkles", tostring(row.name) .. " finished", "agents", { panel = "bxos/agents:panel" })
			end
		end
	end, 8000)
end

-- One look at the event bus (`bxos events pull`, the listener in the scheduler service): announcements from any BxOS command (a screenshot
-- saved, a recording saved, a colour copied...) and what the OS reports (a disk plugged in). The first look only remembers the newest id, so old
-- events do not show again when the bar starts. When the bus is not running (exit 4) the island falls back to the announce queue and the drive look.
local function peekBusEvent(e)
	local data = type(e.data) == "table" and e.data or {}
	if e.source == "announce" then
		peek(tostring(e.kind or "custom"), tostring(data.glyph or "bell"), tostring(e.text or ""), tostring(data.page or "capture"), { open = data.open, run = data.run, seconds = data.seconds })
	elseif e.kind == "disk.added" then
		peek("usb", "usb", (tostring(e.text or "") ~= "" and tostring(e.text) or "Drive") .. " connected", "files")
	end
end

local function pollBus()
	if busy.announce then
		return
	end
	busy.announce = true
	local args = { "events", "pull", "--json" }
	if state.bus ~= nil then
		args = { "events", "pull", "--since=" .. tostring(state.bus), "--json" }
	end
	bxos.json(args, function(d)
		if type(d) ~= "table" or d.last == nil then
			-- no bus: the announce queue keeps working the old way
			state.busUp = false
			bxos.json(state.announce ~= nil and { "announce", "pull", "--since=" .. tostring(state.announce), "--json" } or { "announce", "pull", "--json" }, function(a)
				busy.announce = false
				if a == nil then
					return
				end
				local first = state.announce == nil
				state.announce = tonumber(a.last) or state.announce or 0
				if first then
					return
				end
				for _, e in ipairs(a.events or {}) do
					peek(tostring(e.kind or "custom"), tostring(e.glyph or "bell"), tostring(e.text or ""), tostring(e.page or "capture"), { open = e.open, run = e.run, seconds = e.seconds })
				end
			end, 8000)
			return
		end
		busy.announce = false
		state.busUp = true
		local first = state.bus == nil
		state.bus = tonumber(d.last) or state.bus or 0
		if first then
			return
		end
		for _, e in ipairs(d.events or {}) do
			peekBusEvent(e)
		end
	end, 8000)
end

local function pollDrives()
	if busy.drives or state.busUp then
		return
	end
	busy.drives = true
	bxos.json({ "usb", "status", "--json" }, function(d)
		busy.drives = false
		if d ~= nil then
			local now = {}
			for _, drive in ipairs(d.drives or {}) do
				now[drive.path] = true
				if state.drives ~= nil and not state.drives[drive.path] then
					peek("usb", "usb", (drive.model ~= "" and drive.model or "Drive") .. " connected", "files")
				end
			end
			state.drives = now
		end
		draw()
	end, 8000)
end

-- Reads the island settings; a failed read keeps the last good ones.
local function loadConfig()
	if cfg.busy then
		return
	end
	cfg.busy = true
	bxos.json({ "appearance", "island", "--json" }, function(d)
		cfg.busy = false
		if d ~= nil then
			cfg.at_rest = tostring(d.at_rest or "weather")
			cfg.rest_weather = tostring(d.rest_weather or "full")
			cfg.sources = type(d.sources) == "table" and d.sources or cfg.sources
			cfg.peeks = type(d.peeks) == "table" and d.peeks or cfg.peeks
			cfg.peek_seconds = tonumber(d.peek_seconds) or 5
			cfg.click = tostring(d.click or "card")
			cfg.scroll = tostring(d.scroll or "auto")
			cfg.ai_agents = type(d.ai_agents) == "table" and d.ai_agents or cfg.ai_agents
			cfg.news_click = tostring(d.news_click or "open")
		end
		draw()
	end, 8000)
end

function update()
	ticks = ticks + 1
	if ticks == 1 or ticks % 30 == 0 then
		loadConfig()
	end
	if state.recording then
		if ticks % RECHECK_EVERY == 0 then
			syncRecording()
		end
	elseif ticks % SLOW_EVERY == 0 then
		lookRecording()
	end
	if ticks % SLOW_EVERY == 0 then
		pollMedia()
		pollDownloads()
		pollDrives()
		pollAi()
		pollBus()
		pollWeather()
	end
	if ticks % (state.timer.active and RECHECK_EVERY or SLOW_EVERY) == 0 then
		pollTimer()
	end
	draw()
end

function onClick()
	local list = activeList()
	local source = list[shown]
	-- News is read by clicking it: it goes away, and (news-click "open") the card opens on its page
	if source ~= nil and source.id == "peek" then
		local page = source.open()
		local news = peeks[1]
		table.remove(peeks, 1)
		draw()
		if cfg.news_click == "dismiss" then
			return
		end
		-- The news does its own thing first: open the file or folder, run its command, or open its panel; otherwise the card opens on its page
		if news ~= nil and news.open ~= nil then
			noctalia.runAsync({ "xdg-open", news.open }, function() end)
		elseif news ~= nil and news.run ~= nil then
			noctalia.runAsync({ "sh", "-c", news.run }, function() end)
		elseif news ~= nil and news.panel ~= nil then
			noctalia.togglePanel(news.panel)
		else
			openCard(page)
		end
		return
	end
	-- At rest on the weather a click opens the island card on its Weather tab; on the clock it opens the Date and time panel
	if source == nil and restMode() == "weather" then
		openCard("weather")
		return
	elseif source == nil and restMode() == "clock" then
		noctalia.togglePanel("bxos/connect:datetime")
		return
	end
	local page = "controls"
	if cfg.click == "last" and noctalia.state.get("page") ~= nil then
		page = noctalia.state.get("page")
	elseif source ~= nil then
		page = source.open and source.open() or source.page
	else
		page = noctalia.state.get("last") or "controls"
	end
	openCard(page)
end

function onRightClick()
	shown = shown + 1
	draw()
end

-- The host passes the axis ("vertical") and the direction: 1 for a wheel step down, -1 for up. A source with its own scroll gets it
-- (media: volume); the others move to the next source.
function onScroll(axis, direction)
	local step = tonumber(direction) or 0
	if axis ~= "vertical" or step == 0 then
		return
	end
	local source = activeList()[shown]
	if cfg.scroll == "none" then
		return
	end
	if cfg.scroll == "volume" then
		noctalia.runAsync({ "pactl", "set-sink-volume", "@DEFAULT_SINK@", step < 0 and "+5%" or "-5%" })
	elseif cfg.scroll == "auto" and source ~= nil and source.scroll ~= nil then
		source.scroll(step)
	else
		shown = shown + 1
		draw()
	end
end

noctalia.setUpdateInterval(TICK_MS)
draw()
