--!nonstrict
-- BxOS Clock bar widget: the time as text ("Nov 5 - 04:00"). Click opens the panel; right click opens the Noctalia calendar (plugin.toml).
--
-- The text is drawn with barWidget.render (a ui tree), so the widget shows no glyph. The format is the plugin setting `format`
-- (Noctalia date format tokens, `bxos time format` writes it). update() runs on the minute boundary, or every second when the format shows seconds.
-- Weather is not drawn here: it stays in the Clock panel's cities and, in the Dense layout, in Noctalia's own weather widget.

local FALLBACK = "%b %-d - %H:%M"

local lastText = nil

local function pattern()
	local f = noctalia.getConfig("format")
	if type(f) ~= "string" or noctalia.string.trim(f) == "" then
		return FALLBACK
	end
	return f
end

local function titleCaseMonth(text, p)
	local token = p:find("%%B") ~= nil and "%B" or (p:find("%%b") ~= nil and "%b" or nil)
	if token == nil then
		return text
	end
	local month = noctalia.formatTime(token)
	if month == nil or month == "" then
		return text
	end
	local title = month:sub(1, 1):upper() .. month:sub(2)
	return text:gsub(month, title, 1)
end

-- seconds are on screen when the pattern has one of the second-resolution tokens
local function showsSeconds(p)
	return p:find("%%[STsrcX]") ~= nil
end

local function schedule(p)
	if showsSeconds(p) then
		noctalia.setUpdateInterval(1000)
	else
		-- the next whole minute, so the text changes when the minute does
		local ms = 60000 - (noctalia.nowMs() % 60000) + 40
		noctalia.setUpdateInterval(ms)
	end
end

function draw()
	local p = pattern()
	local text = titleCaseMonth(noctalia.formatTime(p), p)
	if text ~= lastText then
		lastText = text
		-- a thin vertical divider on the left: the clock is the last item at the right edge of the bar
		barWidget.render(ui.row({ align = "center", gap = 10 }, {
			ui.box({ width = 1, height = 18, radius = 1, fill = "on_surface/0.35" }),
			ui.label({ text = text }),
		}))
		barWidget.setTooltip(noctalia.formatTime("%A, %B %-d, %Y"))
	end
	schedule(p)
end

function update()
	draw()
end

function onClick()
	noctalia.togglePanel("bxos/connect:datetime")
end

draw()
