--!nonstrict
-- BxRig Capture bar widget: a red timer pill ("● 00:42") while a screen recording runs, hidden the rest of the time. Click stops and saves it.
--
-- Idle it asks `pgrep -x wf-recorder` every 3 s (cheap). Once a recording runs it reads `bxrig record status --json` for how long it has
-- run, then counts the seconds itself every second and checks again every 5 s, so a stop from the panel or a key hides the pill within
-- seconds. Colors are palette roles only, so the pill follows the theme.

local bxrig = require("./bxrig.luau")

local IDLE_MS = 3000
local RECORDING_MS = 1000
local RECHECK_EVERY = 5

local recording = false
local baseSeconds = 0 -- seconds the recording had run when the CLI last told us
local baseMs = 0 -- noctalia.nowMs() at that moment
local ticks = 0
local busy = false

local function clock(total)
	local h = math.floor(total / 3600)
	local m = math.floor((total % 3600) / 60)
	local s = total % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

local function elapsed()
	return baseSeconds + math.floor((noctalia.nowMs() - baseMs) / 1000)
end

local function draw()
	if not recording then
		barWidget.setVisible(false)
		return
	end
	barWidget.setVisible(true)
	local text = clock(elapsed())
	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.render(container({ gap = 5, align = "center", paddingH = 8, paddingV = 2, radius = 10, fill = "error" }, {
		ui.glyph({ name = "player-record", size = 14, color = "on_error" }),
		ui.label({ text = text, fontSize = 12, fontWeight = "bold", color = "on_error" }),
	}))
	barWidget.setTooltip("Recording " .. text .. ". Click to stop and save.")
end

local function setRecording(on)
	if on == recording then
		return
	end
	recording = on
	ticks = 0
	noctalia.setUpdateInterval(on and RECORDING_MS or IDLE_MS)
end

-- Asks the CLI how long it has run and lines the local clock up with the answer.
local function sync()
	if busy then
		return
	end
	busy = true
	bxrig.json({ "record", "status", "--json" }, function(data)
		busy = false
		if data ~= nil and data.recording == true then
			setRecording(true)
			baseSeconds = tonumber(data.seconds) or elapsed()
			baseMs = noctalia.nowMs()
		else
			setRecording(false)
		end
		draw()
	end, 10000)
end

-- Idle check: a plain process lookup, so waiting costs nothing.
local function look()
	noctalia.runAsync({ "pgrep", "-x", "wf-recorder" }, function(res)
		if res.exitCode == 0 then
			sync()
		end
	end)
end

function update()
	if not recording then
		look()
		return
	end
	ticks = ticks + 1
	if ticks % RECHECK_EVERY == 0 then
		sync()
	end
	draw()
end

function onClick()
	noctalia.runAsync({ bxrig.command(), "record", "stop" })
	setRecording(false)
	draw()
end

noctalia.setUpdateInterval(IDLE_MS)
barWidget.setVisible(false)
look()
