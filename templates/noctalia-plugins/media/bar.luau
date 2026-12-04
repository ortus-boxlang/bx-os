--!nonstrict
-- BxRig Media bar widget: a note and the title of what plays ("♪ Lofi Beats - Chillhop"), a dim note when nothing does.
-- Click opens the mini player, scrolling changes the volume by 5. It asks `bxrig media status --json` every 3 s.
-- Colors are palette roles only, so the widget follows the theme.

local bxrig = require("./bxrig.luau")

local POLL_MS = 3000
local MAX_CHARS = 28

local data = { state = "none", title = "", artist = "", volume = 0, muted = false }
local busy = false

local function short(text)
	if #text <= MAX_CHARS then
		return text
	end
	return string.sub(text, 1, MAX_CHARS - 1) .. "…"
end

local function draw()
	local container = barWidget.isVertical() and ui.column or ui.row
	if data.state == "none" then
		-- nothing plays: the widget is not on the bar at all (the middle of the bar is for things that come and go)
		barWidget.setVisible(false)
		return
	end
	local label = data.title
	if data.artist ~= "" then
		label = label .. " - " .. data.artist
	end
	local kids = { ui.glyph({ name = data.state == "playing" and "music" or "player-pause", size = 16, color = data.state == "playing" and not data.muted and "primary" or nil }) }
	if not barWidget.isVertical() then
		table.insert(kids, ui.label({ text = short(label), fontSize = 12, maxLines = 1 }))
	end
	barWidget.render(container({ gap = 6, align = "center", paddingH = 8 }, kids))
	barWidget.setTooltip(label .. (data.muted and " (muted)" or "  " .. tostring(data.volume) .. "%") .. "\nClick: player  Scroll: volume")
end

local function poll()
	if busy then
		return
	end
	busy = true
	bxrig.json({ "media", "status", "--json" }, function(d)
		busy = false
		if d ~= nil then
			data = {
				state = tostring(d.state or "none"),
				title = tostring(d.title or ""),
				artist = tostring(d.artist or ""),
				volume = tonumber(d.volume) or 0,
				muted = d.muted == true,
			}
		else
			data = { state = "none", title = "", artist = "", volume = 0, muted = false }
		end
		draw()
	end, 8000)
end

function update()
	poll()
end

function onClick()
	local size = noctalia.state.get("media.size") == "big" and "panel" or "mini"
	noctalia.togglePanel("bxrig/media:" .. size)
end

-- The host passes the axis ("vertical") and the direction: 1 for a wheel step down, -1 for up. Up raises the volume by 5.
function onScroll(axis, direction)
	local step = tonumber(direction) or 0
	if axis ~= "vertical" or step == 0 then
		return
	end
	noctalia.runAsync({ bxrig.command(), "media", "volume", step < 0 and "up" or "down", "5" }, function()
		poll()
	end)
end

noctalia.setUpdateInterval(POLL_MS)
draw()
poll()
