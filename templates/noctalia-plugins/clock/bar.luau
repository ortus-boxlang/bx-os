--!nonstrict
-- BxRig Clock bar widget: the time as text ("Nov 5 - 04:00"). Click opens the panel; right click opens the Noctalia calendar (plugin.toml).
--
-- The text is drawn with barWidget.render (a ui tree), so the widget shows no glyph. The format is the plugin setting `format`
-- (Noctalia date format tokens, `bxrig time format` writes it). update() runs on the minute boundary, or every second when the format shows seconds.

local bxrig = require("./bxrig.luau")

local FALLBACK = "%b %-d - %H:%M"
local WEATHER_MS = 900000

local lastText = nil
local weather = nil -- { glyph, temp, unit, text, ... } of your place (`bxrig weather --json`), nil until read or when there is none
local weatherPlace = nil
local weatherAt = 0
local weatherLoading = false

-- the plugin setting `weather` (`bxrig time bar weather off|icon|temp|both`): off, icon, temp or both
local function weatherMode()
	local m = noctalia.getConfig("weather")
	if m == "icon" or m == "temp" or m == "both" then
		return m
	end
	return "off"
end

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

local draw

-- reads the weather of your place at most every 15 minutes, in the background
local function loadWeather()
	if weatherMode() == "off" or weatherLoading then
		return
	end
	if weather ~= nil and noctalia.nowMs() - weatherAt < WEATHER_MS then
		return
	end
	weatherLoading = true
	bxrig.json({ "weather", "--json" }, function(answer, err)
		weatherLoading = false
		weatherAt = noctalia.nowMs()
		if err == nil and type(answer) == "table" and type(answer.weather) == "table" then
			weather = answer.weather
			weatherPlace = answer.place
		else
			weather = nil
		end
		lastText = nil
		draw()
	end, 30000)
end

function draw()
	local p = pattern()
	local mode = weatherMode()
	local text = titleCaseMonth(noctalia.formatTime(p), p)
	local key = text .. "|" .. mode .. "|" .. (weather ~= nil and (tostring(weather.glyph) .. tostring(weather.temp)) or "")
	if key ~= lastText then
		lastText = key
		local tip = noctalia.formatTime("%A, %B %-d, %Y")
		if mode ~= "off" and weather ~= nil then
			local kids = {}
			if mode == "icon" or mode == "both" then
				table.insert(kids, ui.glyph({ name = tostring(weather.glyph), size = 15 }))
			end
			if mode == "temp" or mode == "both" then
				table.insert(kids, ui.label({ text = tostring(weather.temp) .. "°" }))
			end
			table.insert(kids, ui.label({ text = text }))
			barWidget.render(ui.row({ gap = 6, align = "center" }, kids))
			local place = type(weatherPlace) == "table" and tostring(weatherPlace.name) or ""
			tip = tip .. "\n" .. place .. ": " .. tostring(weather.text) .. ", " .. tostring(weather.temp) .. "°" .. tostring(weather.unit) .. " (feels " .. tostring(weather.feels) .. "°)"
		else
			barWidget.render(ui.label({ text = text }))
		end
		barWidget.setTooltip(tip)
	end
	schedule(p)
	loadWeather()
end

function update()
	draw()
end

function onClick()
	noctalia.togglePanel("bxrig/clock:panel")
end

draw()
