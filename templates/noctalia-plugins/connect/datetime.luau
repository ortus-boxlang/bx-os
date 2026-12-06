--!nonstrict
-- BxRig Date and time panel (the Clock panel inside the connect plugin; zone changes use the admin prompt), two pages behind two tabs (each with an icon):
--   Clocks     "It's HH:MM here in <city>", one card per zone (date, big time, abbreviation and offset, a day bar with a sun or moon), the
--              agenda of today and tomorrow, and the next reminders with "+ New" and "All".
--   Reminders  a text input and a time (in 10 min, in 1 h, tonight 20:00, tomorrow 09:00, or at HH:MM), the reminders still to come with Done
--              and Remove, and Clear all (asks twice). Add: `bxrig remind TEXT --in=1h|--at=20:00|--at="tomorrow 09:00"`.
--
-- The Clocks page ends (above the Calendar button) with the bar clock format (`time format status|FORMAT`, moved here from Quick settings).
-- Data: `bxrig time world --json` every 30 s while open; `calendar agenda --days=2 --json`; `remind list --json`. Done, Remove and Clear all run
-- `remind done|remove ID` and `remind clear --yes`. The Calendar button opens the Noctalia calendar (`noctalia msg panel-toggle control-center calendar`).
-- Opened from the bar it is the attached popup (panel), or its window twin (panel-window). `noctalia msg panel-open bxrig/clock:panel reminders`
-- (the key Super+Ctrl+R) starts on the Reminders page. Built on framework.luau and kit.luau.
-- Colors are palette roles only, so the panel follows the active theme.

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")
local store = require("./store.luau")
local framework = require("./framework.luau")

local REFRESH_MS = 30000

-- ---- weather, format, this computer, map (the pages added to the Clocks and Reminders ones) ----

-- One shell word, single quoted, and the shell text that runs `bxrig <args>` (a change of the machine time zone needs sudo, so it runs in a terminal).
local function shq(t)
	return "'" .. (string.gsub(t, "'", "'\\''")) .. "'"
end

local function bxLine(args)
	local words = { shq(bxrig.command()) }
	for _, a in ipairs(args) do
		table.insert(words, shq(a))
	end
	return table.concat(words, " ")
end

-- Runs a time command that needs administrator rights through the shared prompt (bxrig/connect:admin).
local function inTerminal(args)
	local what = args[2] == "auto" and "Change automatic time zone" or "Change the time zone"
	store.admin(args, { label = what, ok = "Time settings updated", glyph = "clock" })
end

-- the bar clock text is built from three choices: hours, seconds and the date style
local DATE_STYLES = {
	{ id = "mdy", label = "Nov 30", tok = "%b %-d" },
	{ id = "dmy", label = "30 Nov", tok = "%-d %b" },
	{ id = "day", label = "With day", tok = "%a %-d %b" },
	{ id = "off", label = "None", tok = "" },
}

local function parseFormat(f)
	f = f or ""
	local hours = f:find("%%[Il]") ~= nil and 12 or 24
	local seconds = f:find("%%S") ~= nil
	local date = "off"
	if f:find("%%a") then
		date = "day"
	elseif f:find("%%%-d %%b") then
		date = "dmy"
	elseif f:find("%%b %%%-d") then
		date = "mdy"
	end
	return hours, seconds, date
end

local function composeFormat(hours, seconds, date)
	local t = hours == 12 and "%-I:%M" or "%H:%M"
	if seconds then
		t = t .. ":%S"
	end
	if hours == 12 then
		t = t .. " %p"
	end
	for _, d in ipairs(DATE_STYLES) do
		if d.id == date and d.tok ~= "" then
			return d.tok .. " - " .. t
		end
	end
	return t
end

-- the land of the world on a 6 degree grid (# land, . sea), from 78 N down to 54 S, west to east from 177 W
local MASK = {
	"...................#######..................................",
	"....................######..............###############.....",
	"..###############...####.........###.#####################..",
	"..##################............#########################...",
	"........############...........########################.....",
	".........###########..........#######################.......",
	".........##########.........##.#####################........",
	"..........########............##...################.........",
	"...........######...........#######.##############..........",
	"............#..............############.#########...........",
	".............#.............###########....######............",
	"...............#...........##########......#####............",
	".................####.......##########......................",
	".................#####..........######......................",
	".................#######........#####.......................",
	".................#######........#####...............##......",
	".................#######........####..............#####.....",
	"..................#####..........###.............######.....",
	"..................####...........##..............######.....",
	"..................###................................##.....",
	"..................##........................................",
	"..................##........................................",
	"............................................................",
}

local MAP_COLS = 60
local MAP_CELL = 4
local MAP_PITCH = 6

-- The sun's place now: the longitude under it and its declination (degrees), from the UTC time.
local function sunNow()
	local sec = noctalia.nowMs() / 1000
	local ok, t = pcall(os.date, "!*t", math.floor(sec))
	if not ok or type(t) ~= "table" then
		return 0, 0
	end
	local hours = t.hour + t.min / 60
	local decl = -23.44 * math.cos(math.rad(360 / 365 * (t.yday + 10)))
	return (12 - hours) * 15, decl
end

local function isDay(lat, lon, sunLon, decl)
	local la, lo, d = math.rad(lat), math.rad(lon - sunLon), math.rad(decl)
	return math.sin(la) * math.sin(d) + math.cos(la) * math.cos(d) * math.cos(lo) > 0
end

-- The times a reminder can be set for. `at`/`delay` are what `bxrig remind` takes; `say` is what the confirmation shows.
local CHOICES = {
	{ id = "10m", label = "10 min", delay = "10m", say = "in 10 minutes" },
	{ id = "1h", label = "1 hour", delay = "1h", say = "in 1 hour" },
	{ id = "tonight", label = "Tonight", at = "20:00", say = "tonight at 20:00" },
	{ id = "tomorrow", label = "Tomorrow", at = "tomorrow 09:00", say = "tomorrow at 09:00" },
	{ id = "custom", label = "At…", custom = true },
}

local str = kit.str
local P
local loadAll

local function clamp01(x)
	x = tonumber(x) or 0
	if x < 0 then
		return 0
	elseif x > 1 then
		return 1
	end
	return x
end

local function dateLine(zone)
	local text = str(zone.date)
	local rel = str(zone.relative_day)
	local suffix = nil
	if rel == "tomorrow" then
		suffix = "Tomorrow"
	elseif rel == "yesterday" then
		suffix = "Yesterday"
	end
	if suffix ~= nil then
		if text == "" then
			return suffix
		end
		return `{text} · {suffix}`
	end
	return text
end

-- Thin track with a sun/moon marker at day_fraction (0 = local midnight).
local function dayBar(zone, key)
	local f = clamp01(zone.day_fraction)
	local isDay = zone.is_day == true
	return ui.row({ key = key, align = "center", gap = 0, height = 14 }, {
		ui.box({ flexGrow = f, height = 2, radius = 1, fill = "on_surface_variant/0.35" }),
		ui.glyph({
			name = isDay and "sun" or "moon",
			size = 14,
			color = isDay and "tertiary" or "secondary",
		}),
		ui.box({ flexGrow = 1 - f, height = 2, radius = 1, fill = "on_surface_variant/0.35" }),
	})
end

-- "☀ 11° Clear" under the date of a zone, when its weather is known
local function weatherLine(zone)
	local w = P ~= nil and P.state.wxByTz[str(zone.tz)] or nil
	if type(w) ~= "table" then
		return ui.spacer({ height = 0 })
	end
	return ui.row({ gap = 5, align = "center" }, {
		ui.glyph({ name = str(w.glyph), size = 13, color = w.is_day and "primary" or "on_surface_variant" }),
		ui.label({ text = `{w.temp}°{w.unit}  {w.text}  ·  {w.low}° / {w.high}°`, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
	})
end

local function zoneCard(zone, index)
	local sub = str(zone.abbrev)
	local offset = str(zone.offset)
	if offset ~= "" and offset ~= "+0h" and offset ~= "0h" then
		sub = sub == "" and offset or `{sub} {offset}`
	end
	local key = "zone-" .. index .. "-" .. str(zone.tz)
	return ui.column({
		key = key,
		gap = 6,
		paddingH = 14,
		paddingV = 12,
		radius = 12,
		fill = "surface_container",
	}, {
		ui.row({ align = "center", gap = 8 }, {
			ui.column({ flexGrow = 1, gap = 3 }, {
				ui.label({ text = str(zone.label ~= nil and zone.label or zone.tz), fontSize = 15, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = dateLine(zone), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
				weatherLine(zone),
			}),
			ui.column({ align = "end", gap = 2 }, {
				ui.label({ text = str(zone.time), fontSize = 22, fontWeight = "bold", color = "on_surface" }),
				ui.label({ text = sub, fontSize = 11, color = "on_surface_variant" }),
			}),
		}),
		dayBar(zone, key .. "-bar"),
	})
end

-- A section title, with optional buttons on the right.
local function sectionTitle(text, glyph, key, buttons)
	local children = {
		ui.glyph({ name = glyph, size = 14, color = "primary" }),
		ui.label({ text = text, fontSize = 12, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 }),
	}
	for _, b in ipairs(buttons or {}) do
		table.insert(children, b)
	end
	return ui.row({ key = key, align = "center", gap = 6, paddingH = 4 }, children)
end

-- "2026-11-23T09:30" -> "09:30"
local function hm(iso)
	return string.sub(str(iso), 12, 16)
end

local function eventRow(e, i)
	local when = e.all_day == true and "all day" or `{hm(e.start)}-{hm(e["end"])}`
	local lines = {
		ui.label({ text = str(e.summary), fontSize = 13, maxLines = 1 }),
	}
	if str(e.location) ~= "" then
		table.insert(lines, ui.label({ text = str(e.location), fontSize = 10, color = "on_surface_variant", maxLines = 1 }))
	end
	return ui.row({ key = "event-" .. i, align = "center", gap = 10, paddingH = 12, paddingV = 8, radius = 10, fill = "surface_container" }, {
		ui.box({ width = 3, height = 28, radius = 2, fill = e.all_day == true and "tertiary" or "primary" }),
		ui.label({ text = when, fontSize = 12, fontWeight = "bold", color = "on_surface", width = 82 }),
		ui.column({ flexGrow = 1, gap = 1 }, lines),
	})
end

local function agendaCards(s)
	local out = {}
	local events = s.agenda and s.agenda.events or nil
	if type(events) ~= "table" or #events == 0 then
		return out
	end
	local shown = ""
	for i, e in ipairs(events) do
		if type(e) == "table" then
			if str(e.day) ~= shown then
				shown = str(e.day)
				table.insert(out, sectionTitle(shown == str(s.agenda.today) and "Today" or "Tomorrow", "calendar", "day-" .. shown))
			end
			table.insert(out, eventRow(e, i))
		end
	end
	return out
end

local function reminderList(s)
	local list = s.reminders and s.reminders.reminders or nil
	if type(list) ~= "table" then
		return {}
	end
	return list
end

local function loadReminders()
	P:fetch({ "remind", "list" }, function(data)
		P.state.reminders = data
	end, { channel = "reminders" })
end

-- One reminder row. `full` adds Remove next to Done (the Reminders page); the Clocks page keeps just Done.
local function reminderRow(s, r, full)
	local id = str(r.id)
	local today = s.agenda ~= nil and string.sub(str(r.at), 1, 10) == str(s.agenda.today)
	local when = today and hm(r.at) or `{string.sub(str(r.at), 6, 10)} {hm(r.at)}`
	local due = r.due == true
	local buttons = {
		ui.button({
			glyph = "check",
			variant = "ghost",
			controlSize = "sm",
			tooltip = "Done",
			onClick = function()
				P:run({ "remind", "done", id }, function()
					loadReminders()
				end)
			end,
		}),
	}
	if full then
		table.insert(buttons, ui.button({
			glyph = "x",
			variant = "ghost",
			controlSize = "sm",
			tooltip = "Remove",
			onClick = function()
				P:run({ "remind", "remove", id }, function()
					loadReminders()
				end)
			end,
		}))
	end
	local children = {
		ui.glyph({ name = due and "bell-ringing" or "bell", size = 16, color = due and "error" or "secondary" }),
		ui.label({ text = when, fontSize = 12, fontWeight = "bold", width = 82 }),
		ui.label({ text = str(r.text), fontSize = 13, flexGrow = 1, maxLines = 1 }),
	}
	for _, b in ipairs(buttons) do
		table.insert(children, b)
	end
	return ui.row({ key = "reminder-" .. id, align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 12, fill = due and "error_container" or "surface_container" }, children)
end

local function gotoPage(page)
	P:set({ page = page })
end

-- The reminders section of the Clocks page: the next three, "+ New" and "All".
local function reminderSummary(s)
	local list = reminderList(s)
	local out = {}
	if #list == 0 then
		return out
	end
	table.insert(out, sectionTitle("Reminders", "bell", "reminders-title", {
		ui.button({
			text = "New",
			glyph = "plus",
			variant = "ghost",
			controlSize = "sm",
			onClick = function()
				gotoPage("reminders")
			end,
		}),
		ui.button({
			text = "All",
			variant = "ghost",
			controlSize = "sm",
			onClick = function()
				gotoPage("reminders")
			end,
		}),
	}))
	for i, r in ipairs(list) do
		if i > 3 then
			break
		end
		if type(r) == "table" then
			table.insert(out, reminderRow(s, r, false))
		end
	end
	return out
end

-- The current local hour from "It's HH:MM here", to hide "tonight" once 20:00 has passed (nil when unknown).
local function localHour(s)
	local t = s.data and s.data.here and s.data.here.time or nil
	if t == nil then
		return nil
	end
	return tonumber(string.match(str(t), "^(%d+):"))
end

local function choiceById(id)
	for _, c in ipairs(CHOICES) do
		if c.id == id then
			return c
		end
	end
	return CHOICES[2]
end

local function validTime(text)
	local h, m = string.match(noctalia.string.trim(text), "^(%d%d?):(%d%d)$")
	if h == nil then
		return nil
	end
	if tonumber(h) > 23 or tonumber(m) > 59 then
		return nil
	end
	return noctalia.string.trim(text)
end

-- What the confirmation line says for the chosen time, or nil when the custom time is not valid yet.
local function sayWhen(s)
	local c = choiceById(s.choice)
	if c.custom then
		local t = validTime(s.customTime)
		return t ~= nil and ("at " .. t) or nil
	end
	return c.say
end

local function remindArgs(s, text)
	local c = choiceById(s.choice)
	if c.custom then
		return { "remind", text, "--at=" .. (validTime(s.customTime) or "") }
	elseif c.delay ~= nil then
		return { "remind", text, "--in=" .. c.delay }
	end
	return { "remind", text, "--at=" .. c.at }
end

-- Adds the reminder from the draft and the chosen time (Enter, or the Add button).
local function addReminder(self)
	local s = self.state
	local text = noctalia.string.trim(s.draft)
	if text == "" then
		self:set({ addErr = "Type what to be reminded about", addMsg = nil })
		return
	end
	local when = sayWhen(s)
	if when == nil then
		self:set({ addErr = "Type a time as HH:MM, for example 14:30", addMsg = nil })
		return
	end
	self:run(remindArgs(s, text), function(ok, message)
		if ok then
			P:set({ draft = "", inputKey = P.state.inputKey + 1, addMsg = "Added: " .. text .. " · " .. when, addErr = nil })
			loadReminders()
		else
			P:set({ addErr = message ~= "" and message or "Could not add the reminder", addMsg = nil })
		end
	end)
end

local function remindersPage(s)
	local rows = {}
	local list = reminderList(s)

	-- The input and the time chips.
	local chips = {}
	local hour = localHour(s)
	for _, c in ipairs(CHOICES) do
		if not (c.id == "tonight" and hour ~= nil and hour >= 20) then
			table.insert(chips, ui.button({
				key = "when-" .. c.id,
				text = c.label,
				variant = c.id == s.choice and "primary" or "ghost",
				controlSize = "sm",
				onClick = function()
					P:set({ choice = c.id, addErr = nil })
				end,
			}))
		end
	end
	-- One rounded field with a small Add button inside it.
	table.insert(rows, ui.row({ align = "center", gap = 8, paddingH = 10, paddingV = 4, radius = 12, fill = "surface_container" }, {
		ui.input({
			key = "draft-" .. s.inputKey,
			value = s.draft,
			placeholder = "Remind me to…",
			fontSize = 15,
			frameVisible = false,
			focus = true,
			flexGrow = 1,
			onChange = "onDraftChanged",
			onSubmit = "onSubmit",
		}),
		ui.button({ glyph = "plus", variant = "primary", controlSize = "sm", tooltip = "Add reminder (Enter)", onClick = "onSubmit" }),
	}))
	-- The chips share one row at their natural width.
	table.insert(rows, ui.row({ gap = 6, paddingV = 4 }, chips))
	if choiceById(s.choice).custom then
		table.insert(rows, ui.row({ align = "center", gap = 8, paddingH = 14, paddingV = 4, radius = 12, fill = "surface_container" }, {
			ui.glyph({ name = "clock", size = 16, color = "on_surface_variant" }),
			ui.input({
				key = "time-" .. s.inputKey,
				value = s.customTime,
				placeholder = "Time, for example 14:30",
				fontSize = 14,
				frameVisible = false,
				flexGrow = 1,
				onChange = "onTimeChanged",
				onSubmit = "onSubmit",
			}),
		}))
	end
	local say = sayWhen(s)
	table.insert(rows, ui.label({ text = say ~= nil and ("Will pop up " .. say) or "Pick a time", fontSize = 11, color = "on_surface_variant", paddingH = 4 }))
	if s.addMsg ~= nil then
		table.insert(rows, ui.label({ text = s.addMsg, fontSize = 12, color = "primary", maxLines = 2 }))
	end
	if s.addErr ~= nil then
		table.insert(rows, ui.label({ text = s.addErr, fontSize = 12, color = "error", maxLines = 3 }))
	end

	-- The list.
	table.insert(rows, sectionTitle("Coming up", "bell", "coming-title"))
	if #list == 0 then
		table.insert(rows, ui.label({ text = "No reminders yet", fontSize = 12, color = "on_surface_variant" }))
	end
	for _, r in ipairs(list) do
		if type(r) == "table" then
			table.insert(rows, reminderRow(s, r, true))
		end
	end
	return rows
end

-- A row of choices, the current one filled.
local function choiceRow(prefix, options, current, onPick, busy)
	local row = {}
	for _, o in ipairs(options) do
		local on = o.id == current
		table.insert(row, ui.button({
			key = prefix .. "-" .. o.id,
			text = o.label,
			variant = on and "primary" or "outline",
			selected = on,
			controlSize = "sm",
			flexGrow = 1,
			enabled = busy ~= true,
			onClick = function()
				if not on then
					onPick(o.id)
				end
			end,
		}))
	end
	return ui.row({ gap = 4 }, row)
end

local function labeled(text, glyph, child)
	return ui.column({ gap = 4 }, {
		ui.row({ gap = 5, align = "center" }, {
			ui.glyph({ name = glyph, size = 13, color = "on_surface_variant" }),
			ui.label({ text = string.upper(text), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		}),
		child,
	})
end

-- Runs one setting command, then shows the result.
local function change(args, apply)
	P.state.formatBusy = true
	bxrig.run(args, function(ok, msg)
		P.state.formatBusy = false
		if ok then
			apply()
		else
			P.state.error = msg ~= "" and msg or "Could not change that"
		end
		P:render()
	end, 30000)
	P:render()
end

local function setClock(hours, seconds, date)
	local f = composeFormat(hours, seconds, date)
	change({ "time", "format", f, "--yes" }, function()
		P.state.format = f
	end)
end

local LOCALES = {
	{ id = "auto", label = "System" },
	{ id = "en_US.UTF-8", label = "English" },
	{ id = "es_ES.UTF-8", label = "Español" },
}

local function shellLocale()
	local value = noctalia.getConfig("shell.lang")
	return type(value) == "string" and value ~= "" and value or "auto"
end

local function setLocale(id)
	local value = id == "auto" and "''" or ("'" .. id .. "'")
	noctalia.runAsync({ "noctalia", "msg", "config-set", "shell.lang", value })
	P.state.locale = id
	P:render()
end

-- Format: the bar clock text (hours, date, seconds), the locale and temperature units for the cities below.
local function formatPage(s)
	local hours, seconds, date = parseFormat(s.format)
	local busy = s.formatBusy
	local preview = noctalia.formatTime(s.format ~= nil and s.format ~= "" and s.format or "%b %-d - %H:%M")
	local kids = {
		ui.column({ align = "center", gap = 2, paddingV = 10, radius = 12, fill = "surface_container" }, {
			ui.label({ text = preview, fontSize = 20, fontWeight = "bold" }),
			ui.label({ text = "How the bar clock reads now", fontSize = 10, color = "on_surface_variant" }),
		}),
		labeled("Hours", "clock", choiceRow("hours", { { id = "24", label = "24 hour" }, { id = "12", label = "12 hour" } }, tostring(hours), function(id)
			setClock(tonumber(id), seconds, date)
		end, busy)),
		labeled("Date", "calendar", choiceRow("date", DATE_STYLES, date, function(id)
			setClock(hours, seconds, id)
		end, busy)),
		labeled("Seconds", "hourglass", choiceRow("secs", { { id = "off", label = "Hide" }, { id = "on", label = "Show" } }, seconds and "on" or "off", function(id)
			setClock(hours, id == "on", date)
		end, busy)),
		labeled("Locale", "language", choiceRow("locale", LOCALES, s.locale or shellLocale(), function(id)
			setLocale(id)
		end, busy)),
		labeled("Temperature", "temperature", choiceRow("units", { { id = "auto", label = "Auto" }, { id = "c", label = "°C" }, { id = "f", label = "°F" } }, s.units, function(id)
			change({ "weather", "units", id, "--yes" }, function()
				P.state.units = id
				loadAll()
			end)
		end, busy)),
	}
	if s.hereWx == nil then
		table.insert(kids, ui.label({ text = "No place set yet, so no weather. On the This computer page, search your city and choose Weather here.", fontSize = 11, color = "on_surface_variant", maxLines = 3 }))
	end
	return kids
end

local function searchPlace(text)
	if str(text) == "" then
		return
	end
	P.state.placeBusy = true
	P.state.placeErr = nil
	P.state.places = nil
	P:fetch({ "weather", "search", text }, function(data)
		P.state.placeBusy = false
		P.state.places = data.places or {}
	end, { channel = "search", onError = function(err)
		P.state.placeBusy = false
		P.state.placeErr = err
	end })
	P:render()
end

local function placeResult(pl)
	local name = str(pl.name)
	local where = str(pl.country)
	if str(pl.admin1) ~= "" and str(pl.admin1) ~= name then
		where = str(pl.admin1) .. ", " .. where
	end
	return ui.column({ gap = 6, paddingH = 12, paddingV = 10, radius = 12, fill = "surface_container" }, {
		ui.label({ text = name, fontSize = 14, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = where .. "  ·  " .. str(pl.timezone), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		ui.row({ gap = 6 }, {
			ui.button({ key = "follow", text = "Follow", glyph = "plus", variant = "outline", controlSize = "sm", flexGrow = 1, onClick = function()
				change({ "time", "world", "add", name, "--yes" }, function()
					P.state.note = name .. " is on your world clock"
					loadAll()
				end)
			end }),
			ui.button({ key = "weather-here", text = "My place", glyph = "map-pin", variant = "outline", controlSize = "sm", flexGrow = 1, onClick = function()
				change({ "weather", "place", name, "--yes" }, function()
					P.state.note = "Your place is " .. name
					loadAll()
				end)
			end }),
			ui.button({ key = "zone-here", text = "Set zone", glyph = "device-laptop", variant = "outline", controlSize = "sm", flexGrow = 1, onClick = function()
				inTerminal({ "time", "zone", str(pl.timezone), "--yes" })
			end }),
		}),
	})
end

-- This computer: the machine's zone, the automatic zone, and a place search that follows a place, sets your weather place or the zone.
local function computerPage(s)
	local m = s.machine
	local tz = type(m) == "table" and str(m.timezone) or ""
	if tz == "" and s.data ~= nil and type(s.data.here) == "table" then
		tz = str(s.data.here.tz)
	end
	local auto = type(m) == "table" and m.automatic_zone == true
	local kids = {
		ui.row({ align = "center", gap = 10, paddingH = 14, paddingV = 12, radius = 12, fill = "surface_container" }, {
			ui.glyph({ name = "device-laptop", size = 22, color = "primary" }),
			ui.column({ flexGrow = 1, gap = 2 }, {
				ui.label({ text = tz ~= "" and tz or "Reading…", fontSize = 16, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = auto and "Set automatically from your location" or "Set by hand", fontSize = 11, color = "on_surface_variant" }),
			}),
		}),
		ui.row({ align = "center", gap = 10, paddingH = 12, paddingV = 8, radius = 12, fill = "surface_container" }, {
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.row({ gap = 6, align = "center" }, { ui.label({ text = "Set the zone automatically", fontSize = 12, fontWeight = "semibold" }), ui.glyph({ name = "lock", size = 12, color = "on_surface_variant" }), ui.label({ text = "Needs admin", fontSize = 10, color = "on_surface_variant" }) }),
				ui.label({ text = "Follows you when you travel. A location service sees your Wi-Fi networks or IP address.", fontSize = 10, color = "on_surface_variant", maxLines = 3 }),
			}),
			ui.toggle({ key = "auto-zone", checked = auto, onChange = function(value)
				inTerminal({ "time", "auto", value == "true" and "on" or "off", "--yes" })
			end }),
		}),
		ui.row({ align = "center", gap = 10, paddingH = 12, paddingV = 8, radius = 12, fill = "surface_container" }, {
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.row({ gap = 6, align = "center" }, { ui.label({ text = "Set the time from the network", fontSize = 12, fontWeight = "semibold" }), ui.glyph({ name = "lock", size = 12, color = "on_surface_variant" }), ui.label({ text = "Needs admin", fontSize = 10, color = "on_surface_variant" }) }),
				ui.label({ text = type(m) == "table" and m.synchronized == true and "Clock is in sync." or "Keeps the clock right with internet time servers.", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
			}),
			ui.toggle({ key = "ntp", checked = type(m) == "table" and m.ntp == true, onChange = function(value)
				store.admin({ "time", "ntp", value == "true" and "on" or "off", "--yes" }, { label = "Change network time", ok = "Time settings updated", glyph = "clock" })
			end }),
		}),
		labeled("Find a place", "search", ui.input({
			key = "place-" .. s.placeKey,
			value = s.placeText,
			placeholder = "A city in your language: Tokio, Ciudad de México…",
			onChange = function(text)
				P.state.placeText = str(text)
			end,
			onSubmit = function(text)
				searchPlace(str(text))
			end,
		})),
		ui.button({ text = s.placeBusy and "Searching…" or "Search", glyph = "search", variant = "secondary", controlSize = "sm", contentAlign = "center", enabled = not s.placeBusy, onClick = function()
			searchPlace(P.state.placeText)
		end }),
	}
	if s.placeErr ~= nil then
		table.insert(kids, ui.label({ text = s.placeErr, fontSize = 11, color = "error", maxLines = 3 }))
	end
	if type(s.places) == "table" and #s.places > 0 then
		table.insert(kids, placeResult(s.places[1]))
		if #s.places > 1 then
			local names = {}
			for i = 2, math.min(#s.places, 5) do
				table.insert(names, str(s.places[i].name) .. " (" .. str(s.places[i].country) .. ")")
			end
			table.insert(kids, ui.label({ text = "Also found: " .. table.concat(names, "; "), fontSize = 10, color = "on_surface_variant", maxLines = 3 }))
		end
	end
	if s.note ~= nil then
		table.insert(kids, ui.label({ text = s.note, fontSize = 11, color = "primary", maxLines = 2 }))
	end
	return kids
end

-- Map: the land as dots (a stylized picture), bright where it is day now, with the cities you follow marked.
-- A click on a dot of the map: the zone nearest to that point (`time near LAT LON`).
local function pickMap(lat, lon, row, col)
	P.state.mapCell = row * 100 + col
	P:fetch({ "time", "near", "@" .. tostring(lat) .. "," .. tostring(lon) }, function(data)
		P.state.mapPick = data
	end, { channel = "near", onError = function(err)
		P.state.mapPick = nil
		P.state.error = err
	end })
	P:render()
end

local function mapPage(s)
	local sunLon, decl = sunNow()
	local marks = {}
	local function mark(lat, lon, role)
		local row = math.floor((78 - lat) / 6 + 0.5) + 1
		local col = math.floor((lon + 177) / 6 + 0.5) + 1
		if row >= 1 and row <= #MASK and col >= 1 and col <= MAP_COLS then
			marks[row * 100 + col] = role
		end
	end
	local zones = s.data and s.data.zones or {}
	for _, z in ipairs(zones) do
		local p = type(z) == "table" and s.coords[str(z.tz)] or nil
		if p ~= nil then
			mark(p[1], p[2], "primary")
		end
	end
	local here = s.data and s.data.here or nil
	if type(here) == "table" and s.coords[str(here.tz)] ~= nil then
		mark(s.coords[str(here.tz)][1], s.coords[str(here.tz)][2], "tertiary")
	end
	local rows = {}
	for r, line in ipairs(MASK) do
		local lat = 78 - (r - 1) * 6
		local cells = {}
		local sea = 0
		for c = 1, MAP_COLS do
			local lon = -177 + (c - 1) * 6
			local fill = nil
			local m = marks[r * 100 + c]
			if s.mapCell == r * 100 + c then
				m = "error"
			end
			if m ~= nil then
				fill = m
			elseif line:sub(c, c) == "#" then
				fill = isDay(lat, lon, sunLon, decl) and "on_surface_variant" or "on_surface_variant/0.3"
			end
			if fill == nil then
				sea = sea + 1
			else
				if sea > 0 then
					table.insert(cells, ui.box({ width = sea * MAP_PITCH, height = MAP_CELL }))
					sea = 0
				end
				local dotLat, dotLon, dotRow, dotCol = lat, lon, r, c
				table.insert(cells, ui.box({ key = "dot-" .. r .. "-" .. c, width = MAP_CELL, height = MAP_CELL, radius = 2, fill = fill, onClick = function()
					pickMap(dotLat, dotLon, dotRow, dotCol)
				end }))
				table.insert(cells, ui.box({ width = MAP_PITCH - MAP_CELL, height = MAP_CELL }))
			end
		end
		if sea > 0 then
			table.insert(cells, ui.box({ width = sea * MAP_PITCH, height = MAP_CELL }))
		end
		table.insert(rows, ui.row({ gap = 0 }, cells))
	end
	local kids = {
		ui.column({ gap = MAP_PITCH - MAP_CELL, align = "center", paddingV = 10, radius = 12, fill = "surface_container" }, rows),
		ui.row({ gap = 12, align = "center", justify = "center" }, {
			ui.label({ text = "● you", fontSize = 10, color = "tertiary" }),
			ui.label({ text = "● your zones", fontSize = 10, color = "primary" }),
			ui.label({ text = "bright: day now · dim: night", fontSize = 10, color = "on_surface_variant" }),
		}),
	}
	local pick = s.mapPick
	if type(pick) == "table" and str(pick.zone) ~= "" then
		table.insert(kids, ui.column({ gap = 6, paddingH = 12, paddingV = 10, radius = 12, fill = "surface_container" }, {
			ui.label({ text = str(pick.city), fontSize = 14, fontWeight = "bold", maxLines = 1 }),
			ui.label({ text = str(pick.zone) .. "  ·  " .. str(pick.time) .. "  ·  " .. str(pick.note), fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
			ui.row({ gap = 6 }, {
				ui.button({ key = "map-follow", text = "Follow", glyph = "plus", variant = "outline", controlSize = "sm", flexGrow = 1, onClick = function()
					change({ "time", "world", "add", str(pick.zone), "--yes" }, function()
						P.state.note = str(pick.city) .. " is on your world clock"
						loadAll()
					end)
				end }),
				ui.button({ key = "map-zone", text = "Set zone", glyph = "device-laptop", variant = "outline", controlSize = "sm", flexGrow = 1, onClick = function()
					inTerminal({ "time", "zone", str(pick.zone), "--yes" })
				end }),
			}),
		}))
	else
		table.insert(kids, ui.label({ text = "Click a dot to see the time zone there.", fontSize = 10, color = "on_surface_variant", textAlign = "center" }))
	end
	if s.note ~= nil then
		table.insert(kids, ui.label({ text = s.note, fontSize = 11, color = "primary", maxLines = 2 }))
	end
	for _, z in ipairs(zones) do
		if type(z) == "table" then
			table.insert(kids, ui.row({ gap = 8, align = "center", paddingH = 10, paddingV = 4, radius = 10, fill = "surface_container" }, {
				ui.glyph({ name = z.is_day and "sun" or "moon", size = 14, color = z.is_day and "primary" or "on_surface_variant" }),
				ui.label({ text = str(z.label), fontSize = 12, flexGrow = 1, maxLines = 1 }),
				ui.label({ text = str(z.time), fontSize = 12, fontWeight = "bold" }),
			}))
		end
	end
	return kids
end

local function clocksPage(s)
	local zones = s.data and s.data.zones or nil
	local cards = {}
	if s.data == nil then
		local text = s.error ~= nil and s.error or "Loading…"
		return {
			ui.column({ paddingV = 16, align = "center", gap = 6 }, {
				ui.glyph({ name = s.error ~= nil and "alert-triangle" or "loader", size = 20, color = s.error ~= nil and "error" or "on_surface_variant" }),
				ui.label({ text = text, fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 4 }),
			}),
		}
	end
	if type(zones) ~= "table" or #zones == 0 then
		table.insert(cards, ui.label({ text = "No world clocks configured. Add some with bxrig.", fontSize = 12, color = "on_surface_variant", textAlign = "center" }))
	else
		for i, zone in ipairs(zones) do
			if type(zone) == "table" then
				table.insert(cards, zoneCard(zone, i))
			end
		end
	end
	for _, c in ipairs(agendaCards(s)) do
		table.insert(cards, c)
	end
	for _, c in ipairs(reminderSummary(s)) do
		table.insert(cards, c)
	end
	return cards
end

local function view(self)
	local s = self.state
	local sections = {}

	-- Header: "It's 15:48 here in Fort Lauderdale", then the title with a clock icon and the buttons.
	local here = s.data and s.data.here or nil
	local hereText = ""
	if type(here) == "table" and str(here.time) ~= "" then
		hereText = str(here.city) ~= "" and `It's {here.time} here in {here.city}` or `It's {here.time} here`
		if type(s.hereWx) == "table" then
			hereText = hereText .. `  ·  {s.hereWx.temp}°{s.hereWx.unit} {s.hereWx.text}`
		end
	end
	local buttons = {
		ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Refresh", onClick = "onRefresh" }),
	}
	if s.closeButton then
		for _, b in ipairs(bxrig.windowButtons({ plugin = "bxrig/clock", panel = "panel", tui = nil })) do
			table.insert(buttons, b)
		end
		table.insert(buttons, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	end
	-- The buttons sit right of the title; an equal-width spacer on the left keeps the title centered.
	local buttonsWidth = #buttons * 36
	table.insert(sections, ui.column({ align = "stretch", gap = 2, paddingV = 2 }, {
		ui.label({ text = hereText, fontSize = 12, color = "on_surface_variant", maxLines = 1, textAlign = "center" }),
		ui.row({ align = "center", gap = 8 }, {
			ui.spacer({ width = buttonsWidth }),
			ui.spacer({ flexGrow = 1 }),
			ui.glyph({ name = "clock", size = 22, color = "primary" }),
			ui.label({ text = "Date and time", fontSize = 18, fontWeight = "bold" }),
			ui.spacer({ flexGrow = 1 }),
			ui.row({ width = buttonsWidth, gap = 4, justify = "end", align = "center" }, buttons),
		}),
	}))

	-- The two tabs, each with its icon; the Reminders tab shows how many are waiting.
	local count = #reminderList(s)
	table.insert(sections, kit.tabRow({
		tabs = {
			{ "clocks", "Clocks", "clock" },
			{ "format", "Format", "adjustments-horizontal" },
			{ "computer", "Zone", "device-laptop" },
			{ "map", "Map", "world" },
			{ "reminders", count > 0 and (count .. "") or "", "bell" },
		},
		current = s.page,
		onSelect = gotoPage,
		gap = 6,
		paddingH = 4,
	}))

	if s.page == "reminders" then
		table.insert(sections, ui.scroll({ flexGrow = 1, gap = 10 }, remindersPage(s)))
		local armed = s.armedClear
		table.insert(sections, kit.footer({
			hint = count == 0 and "Nothing to clear" or (count .. (count == 1 and " reminder" or " reminders")),
			buttons = {
				ui.button({
					text = armed and "Click again to clear all" or "Clear all",
					glyph = "trash",
					variant = "ghost",
					controlSize = "sm",
					enabled = count > 0,
					onClick = "onClearAll",
				}),
			},
		}))
	elseif s.page == "format" then
		table.insert(sections, ui.scroll({ flexGrow = 1, gap = 12 }, formatPage(s)))
		if s.error ~= nil then
			table.insert(sections, ui.label({ text = s.error, fontSize = 10, color = "error", maxLines = 2 }))
		end
	elseif s.page == "computer" then
		table.insert(sections, ui.scroll({ flexGrow = 1, gap = 10 }, computerPage(s)))
	elseif s.page == "map" then
		table.insert(sections, ui.scroll({ flexGrow = 1, gap = 8 }, mapPage(s)))
	else
		table.insert(sections, ui.scroll({ flexGrow = 1, gap = 8 }, clocksPage(s)))
		if s.error ~= nil and s.data ~= nil then
			table.insert(sections, ui.label({ text = s.error, fontSize = 10, color = "error", maxLines = 2 }))
		end
		table.insert(sections, ui.button({ text = "Open calendar", glyph = "calendar", variant = "secondary", contentAlign = "center", onClick = "onCalendar" }))
	end

	return ui.column({ flexGrow = 1, gap = 14, padding = 14 }, sections)
end

-- Everything the panel shows: the zones (main channel, drives loading and error), the agenda and the reminders (a failure leaves the section out).
function loadAll()
	P.state.lastFetchMs = noctalia.nowMs()
	P:fetch({ "calendar", "agenda", "--days=2" }, function(data)
		P.state.agenda = data
	end, { channel = "agenda", onError = function() P.state.agenda = nil end })
	loadReminders()
	P:fetch({ "time", "format", "status" }, function(data)
		P.state.format = data.format
	end, { channel = "format", onError = function() end })
	P:fetch({ "weather", "world" }, function(data)
		local by = {}
		local coords = {}
		for _, z in ipairs(data.zones or {}) do
			if type(z) == "table" and type(z.weather) == "table" and z.weather.temp ~= nil then
				by[str(z.tz)] = z.weather
			end
			if type(z) == "table" and z.latitude ~= nil then
				coords[str(z.tz)] = { z.latitude, z.longitude }
			end
		end
		if type(data.here) == "table" and type(data.here.place) == "table" and data.here.place.latitude ~= nil then
			coords[str(data.here.place.timezone)] = { data.here.place.latitude, data.here.place.longitude }
		end
		P.state.coords = coords
		P.state.wxByTz = by
		P.state.hereWx = type(data.here) == "table" and type(data.here.weather) == "table" and data.here.weather.temp ~= nil and data.here.weather or nil
	end, { channel = "weather", onError = function() end })
	P:fetch({ "weather", "units" }, function(data)
		P.state.units = str(data.units) ~= "" and str(data.units) or "auto"
	end, { channel = "units", onError = function() end })
	P:fetch({ "time", "status" }, function(data)
		P.state.machine = data
	end, { channel = "machine", onError = function() end })
	P:fetch({ "time", "world" }, function(data)
		P.state.data = data
	end)
end

P = framework.panel({
	plugin = "bxrig/clock",
	id = "panel",
	state = function()
		return {
			page = "clocks",
			data = nil,
			agenda = nil,
			reminders = nil,
			closeButton = true,
			draft = "",
			customTime = "",
			choice = "1h",
			inputKey = 1,
			addMsg = nil,
			addErr = nil,
			armedClear = false,
			format = nil,
			locale = "auto",
			formatBusy = false,
			wxByTz = {},
			coords = {},
			hereWx = nil,
			units = "auto",
			machine = nil,
			places = nil,
			placeErr = nil,
			placeBusy = false,
			placeText = "",
			placeKey = 1,
			note = nil,
			mapPick = nil,
			mapCell = 0,
			lastFetchMs = 0,
		}
	end,
	open = function(self, context)
		self.state.closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
		if context == "reminders" then
			self.state.page = "reminders"
		end
		panel.setWantsSecondTicks(true)
		loadAll()
	end,
	view = view,
	submit = addReminder,
})

-- The host calls these globals by name.
function onOpen(context)
	P:open(context)
end

function onClose()
	panel.setWantsSecondTicks(false)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end

function update()
	if P.state.lastFetchMs ~= nil and noctalia.nowMs() - P.state.lastFetchMs >= REFRESH_MS then
		loadAll()
	end
end

function onRefresh()
	loadAll()
end

function onDraftChanged(value)
	P.state.draft = value or ""
	P.state.addMsg = nil
	P.state.addErr = nil
end

function onTimeChanged(value)
	P.state.customTime = value or ""
	P.state.addErr = nil
end

function onSubmit()
	P:submit()
end

function onClearAll()
	if not P.state.armedClear then
		P:set({ armedClear = true })
		return
	end
	P.state.armedClear = false
	P:run({ "remind", "clear", "--yes" }, function()
		loadReminders()
	end)
	P:render()
end

function onCalendar()
	panel.close()
	noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "calendar" })
end

function onCloseClicked()
	panel.close()
end
