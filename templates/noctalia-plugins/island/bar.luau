--!nonstrict
-- BxRig Island bar widget: one pill in the middle of the bar for things that come and go, empty (not on the bar) when nothing is going on.
--
-- Sources are the entries of the `sources` table, most important first. A source says when it is active, what the pill looks like for it and
-- what a click does; to add one, add an entry (and, if it needs data, a poll function that sets a field of `state`).
--   recording  a red timer ("● 00:42"); a click stops and saves the recording.
--   media      a note and the title of what plays; a click opens the mini player, scrolling changes the volume.
-- With more than one active source the pill shows the first and a "1/2" count; a right click moves to the next one.
--
-- Cost: one 1 s tick. Idle it does a process lookup and one `bxrig media status` every 3 s; during a recording it counts seconds itself and
-- asks `bxrig record status` every 5 s. Colors are palette roles only, so the pill follows the theme.

local bxrig = require("./bxrig.luau")

local TICK_MS = 1000
local SLOW_EVERY = 3 -- ticks between the idle checks
local RECHECK_EVERY = 5 -- ticks between `record status` calls while recording
local MAX_CHARS = 28

local state = {
	recording = false,
	baseSeconds = 0, -- seconds the recording had run when the CLI last told us
	baseMs = 0, -- noctalia.nowMs() at that moment
	media = { state = "none", title = "", artist = "", volume = 0, muted = false },
}
local ticks = 0
local shown = 1 -- index into the active sources the user moved to
local busy = { record = false, media = false }

local function clock(total)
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

local function elapsed()
	return state.baseSeconds + math.floor((noctalia.nowMs() - state.baseMs) / 1000)
end

local function mediaLabel()
	local label = state.media.title
	if state.media.artist ~= "" then
		label = label .. " - " .. state.media.artist
	end
	return label
end

-- The sources, most important first.
local sources = {
	{
		id = "recording",
		active = function()
			return state.recording
		end,
		view = function()
			return { glyph = "player-record", text = clock(elapsed()), fill = "error", color = "on_error" }
		end,
		tip = function()
			return "Recording " .. clock(elapsed()) .. ". Click to stop and save."
		end,
		click = function()
			noctalia.runAsync({ bxrig.command(), "record", "stop" })
			state.recording = false
		end,
	},
	{
		id = "media",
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
		click = function()
			local size = noctalia.state.get("media.size") == "big" and "panel" or "mini"
			noctalia.togglePanel("bxrig/media:" .. size)
		end,
		scroll = function(direction)
			noctalia.runAsync({ bxrig.command(), "media", "volume", direction < 0 and "up" or "down", "5" })
		end,
	},
}

local function activeList()
	local out = {}
	for _, s in ipairs(sources) do
		if s.active() then
			table.insert(out, s)
		end
	end
	return out
end

local function draw()
	local list = activeList()
	if #list == 0 then
		barWidget.setVisible(false)
		return
	end
	if shown > #list then
		shown = 1
	end
	local source = list[shown]
	local v = source.view()
	local kids = { ui.glyph({ name = v.glyph, size = 14, color = v.color }) }
	if not barWidget.isVertical() then
		table.insert(kids, ui.label({ text = v.text, fontSize = 12, fontWeight = "bold", color = v.color, maxLines = 1 }))
		if #list > 1 then
			table.insert(kids, ui.label({ text = tostring(shown) .. "/" .. tostring(#list), fontSize = 10, color = v.color }))
		end
	end
	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.setVisible(true)
	barWidget.render(container({ gap = 6, align = "center", paddingH = 12, paddingV = 3, radius = 14, fill = v.fill }, kids))
	barWidget.setTooltip(source.tip())
end

-- ---- reading ----

-- Asks the CLI how long the recording has run and lines the local clock up with the answer.
local function syncRecording()
	if busy.record then
		return
	end
	busy.record = true
	bxrig.json({ "record", "status", "--json" }, function(data)
		busy.record = false
		if data ~= nil and data.recording == true then
			state.recording = true
			state.baseSeconds = tonumber(data.seconds) or elapsed()
			state.baseMs = noctalia.nowMs()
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
	bxrig.json({ "media", "status", "--json" }, function(d)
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

function update()
	ticks = ticks + 1
	if state.recording then
		if ticks % RECHECK_EVERY == 0 then
			syncRecording()
		end
	elseif ticks % SLOW_EVERY == 0 then
		lookRecording()
	end
	if ticks % SLOW_EVERY == 0 then
		pollMedia()
	end
	draw()
end

function onClick()
	local source = activeList()[shown]
	if source ~= nil then
		source.click()
		draw()
	end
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
	if source ~= nil and source.scroll ~= nil then
		source.scroll(step)
	else
		shown = shown + 1
		draw()
	end
end

noctalia.setUpdateInterval(TICK_MS)
barWidget.setVisible(false)
