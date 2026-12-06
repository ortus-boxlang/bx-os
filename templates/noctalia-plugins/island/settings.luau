--!nonstrict
-- BxRig Island settings: the panel for `bxrig appearance island`, in four tabs like the island itself is built.
--   Layout    what the pill shows when nothing is going on
--   Content   which sources the pill shows and which pages the card has, each in the order you set
--   Activity  which short news the pill announces and for how many seconds
--   Behavior  what a click opens and what the mouse wheel does
-- It reads `appearance island --json` and writes one setting at a time with `appearance island set KEY VALUE`; the pill and the card pick the change
-- up within 30 seconds (the pill) or when they next open (the card).

local bxrig = require("./bxrig.luau")

local TABS = { { "layout", "Layout" }, { "content", "Content" }, { "activity", "Activity" }, { "behavior", "Behavior" } }
local TITLES = {
	recording = "Recording timer", timer = "Timer", downloads = "Downloads", media = "Now playing",
	controls = "Controls", music = "Now Playing", capture = "Capture", files = "Files", agents = "AI", calendar = "Calendar",
	usb = "A drive is plugged in", ai = "An AI session finished", bxrig = "BxRig AI sessions",
	screenshot = "A screenshot is saved", recording = "A recording is saved", color = "A colour is copied", ocr = "Text is copied (OCR)", qr = "A QR code is copied", custom = "Other announcements",
}
local ALL = {
	sources = { "recording", "timer", "downloads", "media" },
	pages = { "controls", "music", "timer", "capture", "files", "agents", "calendar" },
	peeks = { "usb", "downloads", "timer", "ai", "screenshot", "recording", "color", "ocr", "qr", "custom" },
	ai_agents = {}, -- filled from the AI catalog in the answer of `appearance island --json`
}

local D = nil -- the answer of `appearance island --json`
local tab = "layout"
local errorText = nil

local function title(id)
	return TITLES[id] or id
end

local function has(list, id)
	for _, v in ipairs(list or {}) do
		if v == id then
			return true
		end
	end
	return false
end

local function fetch()
	bxrig.json({ "appearance", "island", "--json" }, function(d, err)
		D = d
		errorText = err
		for _, row in ipairs(d and d.settings or {}) do
			if row.key == "ai-agents" then
				ALL.ai_agents = row.choices or {}
			end
		end
		render()
	end)
end

-- Writes one setting, then reads everything again.
local function save(key, value)
	bxrig.run({ "appearance", "island", "set", key, value }, function(ok, msg)
		errorText = ok and nil or msg
		fetch()
	end)
end

local function joined(list)
	return table.concat(list, ",")
end

local function segmented(key, field, options)
	local kids = {}
	for _, o in ipairs(options) do
		table.insert(kids, ui.button({ key = key .. "-" .. o[1], text = o[2], variant = D[field] == o[1] and "primary" or "secondary", controlSize = "sm", onClick = function()
			save(key, o[1])
		end }))
	end
	return ui.row({ gap = 6 }, kids)
end

local function section(text, hint, body)
	local kids = { ui.label({ text = text, fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }) }
	if hint ~= nil then
		table.insert(kids, ui.label({ text = hint, fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
	end
	for _, b in ipairs(body) do
		table.insert(kids, b)
	end
	return ui.column({ gap = 8, paddingH = 14, paddingV = 12, radius = 22, fill = "surface_container" }, kids)
end

-- A list you can switch on and off and put in order: the enabled entries first (with up and down), then the ones that are off.
local function listEditor(key, field)
	local on = D[field] or {}
	local rows = {}
	local function row(id, enabled, i)
		local kids = {
			ui.toggle({ key = key .. "-on-" .. id, checked = enabled, onChange = function(v)
				local out = {}
				for _, x in ipairs(on) do
					if x ~= id then
						table.insert(out, x)
					end
				end
				if v == true or v == "true" then
					table.insert(out, id)
				end
				save(key, joined(out))
			end }),
			ui.label({ text = title(id), fontSize = 13, flexGrow = 1, color = enabled and nil or "on_surface_variant" }),
		}
		if enabled then
			table.insert(kids, ui.button({ key = key .. "-up-" .. id, glyph = "chevron-up", variant = "ghost", controlSize = "sm", enabled = i > 1, onClick = function()
				local out = { table.unpack(on) }
				out[i], out[i - 1] = out[i - 1], out[i]
				save(key, joined(out))
			end }))
			table.insert(kids, ui.button({ key = key .. "-down-" .. id, glyph = "chevron-down", variant = "ghost", controlSize = "sm", enabled = i < #on, onClick = function()
				local out = { table.unpack(on) }
				out[i], out[i + 1] = out[i + 1], out[i]
				save(key, joined(out))
			end }))
		end
		table.insert(rows, ui.row({ gap = 8, align = "center" }, kids))
	end
	for i, id in ipairs(on) do
		row(id, true, i)
	end
	for _, id in ipairs(ALL[field]) do
		if not has(on, id) then
			row(id, false, 0)
		end
	end
	return rows
end

local function layoutTab()
	return {
		section("AT REST", "What the pill shows while nothing is going on.", {
			segmented("at-rest", "at_rest", { { "weather", "Weather" }, { "clock", "Clock" }, { "last", "Last page" }, { "glyph", "Fixed icon" }, { "hidden", "Hidden" } }),
		}),
		section("WEATHER", "How much of the weather of your place the pill shows (set the place with bxrig weather place).", {
			segmented("rest-weather", "rest_weather", { { "icon", "Icon" }, { "temp", "Temperature" }, { "icon-temp", "Icon and temperature" }, { "full", "Full" } }),
		}),
	}
end

local function contentTab()
	return {
		section("PILL SOURCES", "What the pill can show, most important first.", listEditor("sources", "sources")),
		section("CARD PAGES", "The pages of the expanded card.", listEditor("pages", "pages")),
	}
end

local function activityTab()
	local seconds = tonumber(D.peek_seconds) or 5
	return {
		section("NEWS", "Short notices the pill announces for a few seconds.", listEditor("peeks", "peeks")),
		section("AI AGENTS", "Which agents announce a finished session.", listEditor("ai-agents", "ai_agents")),
		section("NEWS STAYS", "0 keeps news on the pill until you click it.", {
			ui.row({ gap = 10, align = "center" }, {
				ui.button({ key = "sec-less", glyph = "minus", variant = "secondary", controlSize = "sm", enabled = seconds > 0, onClick = function() save("peek-seconds", tostring(seconds - 1)) end }),
				ui.label({ text = seconds == 0 and "until clicked" or (tostring(seconds) .. " seconds"), fontSize = 14, flexGrow = 1 }),
				ui.button({ key = "sec-more", glyph = "plus", variant = "secondary", controlSize = "sm", enabled = seconds < 30, onClick = function() save("peek-seconds", tostring(seconds + 1)) end }),
			}),
		}),
	}
end

local function behaviorTab()
	return {
		section("CLICK", "A click opens the card.", {
			segmented("click", "click", { { "card", "Page of what shows" }, { "last", "Page you left" } }),
		}),
		section("NEWS", "A click on a piece of news on the pill.", {
			segmented("news-click", "news_click", { { "open", "Open its page" }, { "dismiss", "Only dismiss" } }),
		}),
		section("MOUSE WHEEL", "What scrolling on the pill does.", {
			segmented("scroll", "scroll", { { "auto", "Automatic" }, { "volume", "Volume" }, { "cycle", "Next source" }, { "none", "Nothing" } }),
		}),
	}
end

function render()
	local tabs = {}
	for _, t in ipairs(TABS) do
		table.insert(tabs, ui.button({ key = "tab-" .. t[1], text = t[2], variant = tab == t[1] and "secondary" or "ghost", controlSize = "sm", onClick = function()
			tab = t[1]
			render()
		end }))
	end
	local body = {}
	if D == nil then
		table.insert(body, ui.label({ text = errorText or "Loading the island settings...", fontSize = 12, color = "on_surface_variant" }))
	else
		local builder = tab == "content" and contentTab or (tab == "activity" and activityTab or (tab == "behavior" and behaviorTab or layoutTab))
		for _, b in ipairs(builder()) do
			table.insert(body, b)
		end
		if errorText ~= nil then
			table.insert(body, ui.label({ text = errorText, fontSize = 11, color = "error", maxLines = 3 }))
		end
		table.insert(body, ui.row({ gap = 8, justify = "end" }, {
			ui.button({ key = "reset", text = "Reset to defaults", variant = "ghost", controlSize = "sm", onClick = function()
				bxrig.run({ "appearance", "island", "reset" }, function() fetch() end)
			end }),
		}))
	end
	local head = ui.row({ gap = 10, align = "center" }, {
		ui.glyph({ name = "adjustments-horizontal", size = 20, color = "primary" }),
		ui.label({ text = "Island", fontSize = 17, fontWeight = "bold", flexGrow = 1 }),
		ui.button({ key = "close", glyph = "close", variant = "ghost", controlSize = "sm", onClick = function() panel.close() end }),
	})
	panel.render(ui.column({ fill = "surface", gap = 12, padding = 16 }, { head, ui.row({ gap = 4 }, tabs), ui.column({ gap = 10 }, body) }))
end

function onOpen()
	render()
	fetch()
end
