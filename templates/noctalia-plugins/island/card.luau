--!nonstrict
-- BxRig Island card: the expanded pill. A row of page chips on top and one page below it. bar.luau opens it with the page in the plugin state.
--
-- A PAGE is one entry of PAGES (id, title, glyph, builder, fetch). `builder()` returns the page's ui; `fetch()` (optional) asks the CLI for the data
-- when the page opens or the user refreshes. Pages talk to BxRig only through its CLI, so every control here also works from a terminal:
--   controls  volume, a brightness slider per monitor, airplane mode, caffeine, dictation, Do Not Disturb
--   music     what plays, previous / play / next, its volume
--   timer     timer, Pomodoro, stopwatch (bxrig timer)
--   capture   screen recording and screenshots
--   files     downloads in progress and drives that can be ejected
--   agents    only the running AI sessions and a button to the AI Center (usage and details live there, not here)
--   calendar  what is next (bxrig calendar agenda)

local bxrig = require("./bxrig.luau")

local PAGES = {
	{ id = "controls", title = "Controls", glyph = "adjustments-horizontal" },
	{ id = "music", title = "Now Playing", glyph = "music" },
	{ id = "timer", title = "Timer", glyph = "hourglass" },
	{ id = "capture", title = "Capture", glyph = "player-record" },
	{ id = "files", title = "Files", glyph = "download" },
	{ id = "agents", title = "AI", glyph = "brain" },
	{ id = "calendar", title = "Calendar", glyph = "calendar" },
}

local S = {
	page = "controls",
	vol = nil, -- { percent, muted } of the default output
	monitors = {}, -- { name, percent, internal }
	airplane = "off",
	media = { state = "none", title = "", artist = "", volume = 0 },
	timer = { active = false },
	tab = "timer", -- the mode a new timer starts in
	minutes = 25,
	rest = 5,
	recording = false,
	downloads = { active = {}, recent = {} },
	drives = {},
	sessions = {},
	events = {},
	lastSet = 0,
	pages = PAGES, -- the pages the island settings turn on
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

-- A slider fires on every pixel of a drag; send the value to the system at most every 120 ms.
local function throttled()
	local now = noctalia.nowMs()
	if now - S.lastSet < 120 then
		return false
	end
	S.lastSet = now
	return true
end

local function run(args, then_)
	bxrig.run(args, function()
		if then_ ~= nil then
			then_()
		end
	end, 30000)
end

-- ---- data ----

local function fetchControls()
	bxrig.json({ "audio", "status", "--json" }, function(d)
		S.vol = nil
		if d ~= nil then
			for _, o in ipairs(d.outputs or {}) do
				if o.default then
					S.vol = { percent = pct(o.volume), muted = o.muted == true }
				end
			end
		end
		render()
	end)
	local list = {}
	bxrig.json({ "display", "brightness", "--json" }, function(d)
		if d ~= nil and d.percent ~= nil then
			table.insert(list, { name = "Built-in display", percent = pct(d.percent), internal = true })
		end
		bxrig.json({ "display", "brightness", "status", "--json" }, function(e)
			for _, m in ipairs(e ~= nil and e.monitors or {}) do
				if m.percent ~= nil then
					table.insert(list, { name = str(m.name), percent = pct(m.percent), internal = false })
				end
			end
			S.monitors = list
			render()
		end)
	end)
	bxrig.json({ "airplane", "status", "--json" }, function(d)
		S.airplane = d ~= nil and str(d.state) or "off"
		render()
	end)
end

local function fetchMusic()
	bxrig.json({ "media", "status", "--json" }, function(d)
		if d ~= nil then
			S.media = { state = str(d.state), title = str(d.title), artist = str(d.artist), volume = pct(d.volume) }
		else
			S.media = { state = "none", title = "", artist = "", volume = 0 }
		end
		render()
	end)
end

local function fetchTimer()
	bxrig.json({ "timer", "status", "--json" }, function(d)
		S.timer = d ~= nil and d or { active = false }
		S.timer.ms = noctalia.nowMs()
		render()
	end)
end

local function fetchCapture()
	bxrig.json({ "record", "status", "--json" }, function(d)
		S.recording = d ~= nil and d.recording == true
		render()
	end)
end

local function fetchFiles()
	bxrig.json({ "downloads", "status", "--json" }, function(d)
		S.downloads = d ~= nil and { active = d.active or {}, recent = d.recent or {} } or { active = {}, recent = {} }
		render()
	end)
	bxrig.json({ "usb", "status", "--json" }, function(d)
		S.drives = d ~= nil and d.drives or {}
		render()
	end)
end

local function fetchAgents()
	bxrig.json({ "ai", "session", "list", "--json" }, function(d)
		S.sessions = d ~= nil and d.sessions or {}
		render()
	end)
end

local function fetchCalendar()
	bxrig.json({ "calendar", "agenda", "--json" }, function(d)
		S.events = d ~= nil and d.events or {}
		render()
	end)
end

local FETCH = { controls = fetchControls, music = fetchMusic, timer = fetchTimer, capture = fetchCapture, files = fetchFiles, agents = fetchAgents, calendar = fetchCalendar }

-- The pages the settings turn on, in their order.
local function enabledPages(order)
	local out = {}
	for _, id in ipairs(order) do
		for _, p in ipairs(PAGES) do
			if p.id == id then
				table.insert(out, p)
			end
		end
	end
	if #out == 0 then
		return PAGES
	end
	return out
end

local function load()
	if FETCH[S.page] ~= nil then
		FETCH[S.page]()
	end
end

-- ---- pieces ----

local function tile(children, extra)
	local o = { gap = 10, paddingH = 16, paddingV = 14, radius = 28, fill = "surface_variant" }
	if extra then
		for k, v in pairs(extra) do
			o[k] = v
		end
	end
	return ui.column(o, children)
end

local function sliderRow(glyph, label, value, onChange)
	return ui.row({ gap = 12, align = "center" }, {
		ui.glyph({ name = glyph, size = 18 }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = label, fontSize = 11, color = "on_surface_variant" }),
			ui.slider({ min = 0, max = 100, step = 1, value = value, onChange = onChange }),
		}),
		ui.label({ text = tostring(value) .. "%", fontSize = 12 }),
	})
end

-- A round toggle with a caption, the shape of the Control Center buttons.
local function round(key, glyph, label, on, onClick)
	return ui.column({ gap = 6, align = "center", flexGrow = 1 }, {
		ui.button({ key = key, glyph = glyph, variant = on and "primary" or "ghost", onClick = onClick, tooltip = label }),
		ui.label({ text = label, fontSize = 11 }),
	})
end

local function empty(text)
	return ui.label({ text = text, fontSize = 12, color = "on_surface_variant" })
end

local function header(text)
	return ui.label({ text = text, fontSize = 10, fontWeight = "bold", color = "on_surface_variant" })
end

-- ---- pages ----

local function controls()
	local rows = {}
	if S.vol ~= nil then
		table.insert(rows, sliderRow(S.vol.muted and "volume-off" or "volume", "Volume", S.vol.percent, function(v)
			S.vol.percent = pct(v)
			if throttled() then
				noctalia.runAsync({ "pactl", "set-sink-volume", "@DEFAULT_SINK@", tostring(S.vol.percent) .. "%" })
			end
			render()
		end))
	end
	for i, m in ipairs(S.monitors) do
		table.insert(rows, sliderRow(m.internal and "device-laptop" or "device-desktop", m.name, m.percent, function(v)
			S.monitors[i].percent = pct(v)
			if throttled() then
				local args = m.internal and { "display", "brightness", "set", tostring(math.max(1, pct(v))) } or { "display", "brightness", m.name, "set", tostring(pct(v)) }
				bxrig.run(args)
			end
			render()
		end))
	end
	if #rows == 0 then
		table.insert(rows, empty("No volume or brightness control was found."))
	end
	local toggles = ui.row({ gap = 6, paddingV = 4 }, {
		round("t-air", "plane", "Airplane", S.airplane == "on", function()
			run({ "airplane", "toggle", "--yes" }, fetchControls)
		end),
		round("t-caf", "coffee", "Keep awake", false, function()
			run({ "quick", "toggle", "caffeine" })
		end),
		round("t-dict", "microphone", "Dictation", false, function()
			run({ "dictation", "toggle" })
		end),
		round("t-dnd", "bell-off", "Do not disturb", false, function()
			run({ "notify", "dnd", "toggle" })
		end),
	})
	return ui.column({ gap = 12 }, { tile(rows), toggles })
end

local function music()
	local m = S.media
	if m.state == "none" then
		return tile({ empty("Nothing is playing. Start a song in any player.") })
	end
	local playing = m.state == "playing"
	return tile({
		ui.row({ gap = 14, align = "center" }, {
			ui.row({ width = 72, height = 72, radius = 18, fill = "primary", align = "center", justify = "center" }, { ui.glyph({ name = "music", size = 30, color = "on_primary" }) }),
			ui.column({ flexGrow = 1, gap = 2 }, {
				ui.label({ text = m.title, fontSize = 15, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = m.artist, fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
			}),
		}),
		ui.row({ gap = 18, align = "center", justify = "center" }, {
			ui.button({ key = "prev", glyph = "player-skip-back", variant = "ghost", onClick = function() run({ "media", "previous" }, fetchMusic) end }),
			ui.button({ key = "play", glyph = playing and "player-pause" or "player-play", variant = "primary", onClick = function() run({ "media", "play-pause" }, fetchMusic) end }),
			ui.button({ key = "next", glyph = "player-skip-forward", variant = "ghost", onClick = function() run({ "media", "next" }, fetchMusic) end }),
		}),
		sliderRow("volume", "Volume", m.volume, function(v)
			S.media.volume = pct(v)
			if throttled() then
				bxrig.run({ "media", "volume", tostring(pct(v)) })
			end
			render()
		end),
	})
end

local function timerSeconds()
	local t = S.timer
	local run_ = t.paused and 0 or math.floor((noctalia.nowMs() - (t.ms or noctalia.nowMs())) / 1000)
	if t.mode == "stopwatch" then
		return (t.elapsed or 0) + run_
	end
	return math.max(0, (t.remaining or 0) - run_)
end

local function timer()
	local t = S.timer
	local tabs = {}
	for _, mode in ipairs({ "timer", "pomodoro", "stopwatch" }) do
		local active = (t.active and t.mode or S.tab) == mode
		table.insert(tabs, ui.button({ key = "tab-" .. mode, text = mode:sub(1, 1):upper() .. mode:sub(2), variant = active and "secondary" or "ghost", controlSize = "sm", onClick = function()
			S.tab = mode
			render()
		end }))
	end
	local body = {}
	if t.active then
		local label = clock(timerSeconds())
		local sub = t.mode == "pomodoro" and ("Pomodoro " .. str(t.cycle) .. ", " .. str(t.phase)) or (t.mode == "stopwatch" and "Stopwatch" or "Timer")
		if t.finished then
			label = "00:00"
			sub = "Time is up"
		end
		table.insert(body, ui.column({ align = "center", gap = 2, paddingV = 6 }, {
			ui.label({ text = label, fontSize = 40, color = "warning" }),
			ui.label({ text = sub .. (str(t.label) ~= "" and (" (" .. str(t.label) .. ")") or ""), fontSize = 12, color = "on_surface_variant" }),
		}))
		local buttons = {}
		if t.mode == "stopwatch" then
			table.insert(buttons, ui.button({ key = "lap", text = "Lap", variant = "ghost", onClick = function() run({ "timer", "lap" }, fetchTimer) end }))
		end
		if not t.finished then
			table.insert(buttons, ui.button({ key = "hold", text = t.paused and "Resume" or "Pause", variant = "secondary", onClick = function() run({ "timer", t.paused and "resume" or "pause" }, fetchTimer) end }))
		end
		table.insert(buttons, ui.button({ key = "stop", text = "Stop", variant = "primary", onClick = function() run({ "timer", "stop" }, fetchTimer) end }))
		table.insert(body, ui.row({ gap = 8, justify = "center" }, buttons))
		if t.mode == "stopwatch" and type(t.laps) == "table" and #t.laps > 0 then
			local last = t.laps[#t.laps]
			table.insert(body, empty("Lap " .. #t.laps .. ": " .. clock(last)))
		end
	else
		if S.tab ~= "stopwatch" then
			table.insert(body, ui.row({ gap = 12, align = "center" }, {
				ui.slider({ flexGrow = 1, min = 1, max = 90, step = 1, value = S.minutes, onChange = function(v)
					S.minutes = math.max(1, pct(v))
					render()
				end }),
				ui.label({ text = string.format("%02d:00", S.minutes), fontSize = 34, color = "warning" }),
			}))
		else
			table.insert(body, empty("Counts up from zero. Lap remembers a split."))
		end
		table.insert(body, ui.row({ gap = 8, justify = "end" }, {
			ui.button({ key = "start", text = "Start", variant = "primary", onClick = function()
				if S.tab == "stopwatch" then
					run({ "timer", "stopwatch" }, fetchTimer)
				elseif S.tab == "pomodoro" then
					run({ "timer", "pomodoro", "--work=" .. S.minutes .. "m", "--rest=" .. S.rest .. "m" }, fetchTimer)
				else
					run({ "timer", "start", tostring(S.minutes) .. "m" }, fetchTimer)
				end
			end }),
		}))
	end
	return tile({ ui.row({ gap = 4 }, tabs), ui.column({ gap = 10 }, body) })
end

local function capture()
	local rec = {}
	if S.recording then
		table.insert(rec, ui.button({ key = "rec-stop", glyph = "player-stop", text = "Stop recording", variant = "primary", onClick = function() run({ "record", "stop" }, fetchCapture) end }))
	else
		table.insert(rec, ui.button({ key = "rec-screen", glyph = "device-desktop", text = "Record screen", variant = "ghost", onClick = function() run({ "record", "start" }, fetchCapture) end }))
		table.insert(rec, ui.button({ key = "rec-region", glyph = "crop", text = "Record area", variant = "ghost", onClick = function() run({ "record", "start", "--region" }, fetchCapture) end }))
	end
	return ui.column({ gap = 12 }, {
		tile({ header("RECORDING"), ui.row({ gap = 8 }, rec) }),
		tile({ header("SCREENSHOT"), ui.row({ gap = 8 }, {
			ui.button({ key = "shot-screen", glyph = "device-desktop", text = "Screen", variant = "ghost", onClick = function() panel.close(); run({ "screenshot", "screen" }) end }),
			ui.button({ key = "shot-region", glyph = "crop", text = "Area", variant = "ghost", onClick = function() panel.close(); run({ "screenshot", "region" }) end }),
			ui.button({ key = "shot-window", glyph = "app-window", text = "Window", variant = "ghost", onClick = function() panel.close(); run({ "screenshot", "window" }) end }),
		}) }),
	})
end

local function files()
	local rows = { header("DOWNLOADS") }
	for _, a in ipairs(S.downloads.active) do
		table.insert(rows, ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "download", size = 16, color = "primary" }),
			ui.label({ text = str(a.name), fontSize = 12, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = string.format("%.1f MB", (tonumber(a.bytes) or 0) / 1048576), fontSize = 11, color = "on_surface_variant" }),
		}))
	end
	for _, r in ipairs(S.downloads.recent) do
		table.insert(rows, ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "circle-check", size = 16, color = "tertiary" }),
			ui.label({ text = str(r.name), fontSize = 12, flexGrow = 1, maxLines = 1 }),
		}))
	end
	if #S.downloads.active == 0 and #S.downloads.recent == 0 then
		table.insert(rows, empty("Nothing is downloading."))
	end
	local drives = { header("DRIVES") }
	for _, d in ipairs(S.drives) do
		table.insert(drives, ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "usb", size = 16 }),
			ui.label({ text = (str(d.model) ~= "" and str(d.model) or str(d.path)) .. "  " .. str(d.size), fontSize = 12, flexGrow = 1, maxLines = 1 }),
			ui.button({ key = "eject-" .. str(d.name), glyph = "eject", text = "Eject", variant = "ghost", controlSize = "sm", onClick = function() run({ "usb", "eject", str(d.name), "--yes" }, fetchFiles) end }),
		}))
	end
	if #S.drives == 0 then
		table.insert(drives, empty("No removable drive is plugged in."))
	end
	return ui.column({ gap = 12 }, { tile(rows), tile(drives) })
end

local function agents()
	local rows = { header("RUNNING SESSIONS") }
	for _, s in ipairs(S.sessions) do
		table.insert(rows, ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "terminal-2", size = 16, color = "primary" }),
			ui.label({ text = str(s.name or s.id), fontSize = 12, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = str(s.agent or ""), fontSize = 11, color = "on_surface_variant" }),
		}))
	end
	if #S.sessions == 0 then
		table.insert(rows, empty("No AI session is running."))
	end
	return ui.column({ gap = 12 }, {
		tile(rows),
		ui.row({ gap = 8 }, {
			ui.button({ key = "ai-open", glyph = "brain", text = "AI Center", variant = "ghost", onClick = function() panel.close(); noctalia.togglePanel("bxrig/agents:panel") end }),
		}),
	})
end

local function calendar()
	local rows = {}
	local day = ""
	for i, e in ipairs(S.events) do
		if i > 8 then
			break
		end
		if str(e.day) ~= day then
			day = str(e.day)
			table.insert(rows, header(string.upper(day)))
		end
		local when = e.all_day and "all day" or string.sub(str(e.start), 12, 16)
		table.insert(rows, ui.row({ gap = 10, align = "center" }, {
			ui.label({ text = when, fontSize = 12, color = "primary", width = 60 }),
			ui.label({ text = str(e.summary), fontSize = 13, flexGrow = 1, maxLines = 1 }),
		}))
	end
	if #rows == 0 then
		table.insert(rows, empty("Nothing in the next days."))
	end
	return tile(rows)
end

local BUILD = { controls = controls, music = music, timer = timer, capture = capture, files = files, agents = agents, calendar = calendar }

local function chips()
	local kids = {}
	for _, p in ipairs(S.pages) do
		table.insert(kids, ui.button({ key = "pg-" .. p.id, text = S.page == p.id and p.title or nil, tooltip = p.title, glyph = p.glyph, variant = S.page == p.id and "secondary" or "ghost", controlSize = "sm", onClick = function()
			S.page = p.id
			noctalia.state.set("page", p.id)
			load()
			render()
		end }))
	end
	return ui.scroll({ horizontal = true }, { ui.row({ gap = 4, paddingH = 4 }, kids) })
end

function render()
	local build = BUILD[S.page] or controls
	panel.render(ui.column({ gap = 12, paddingH = 18, paddingV = 18, radius = 36 }, { chips(), build() }))
end

function onOpen()
	S.page = noctalia.state.get("page") or "controls"
	load()
	render()
	bxrig.json({ "appearance", "island", "--json" }, function(d)
		if d ~= nil and type(d.pages) == "table" then
			S.pages = enabledPages(d.pages)
			render()
		end
	end)
end

-- The timer counts on the local clock between CLI answers; a slow tick keeps it moving while the card is open.
noctalia.setUpdateInterval(1000)
function update()
	if S.page == "timer" and S.timer.active and not S.timer.paused then
		render()
	end
end
