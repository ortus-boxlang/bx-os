--!nonstrict
-- The Date and time panel (the bar clock opens it). Three tabs, all on live data:
--   Overview  the time, up to 5 world clocks in one row, then the month (left) and today's agenda (right). With no agenda the month takes the row.
--   Time zones  a dot map with the night side shaded, a card per zone (Remove), add a city, and this computer's automatic zone and network time
--               (both need admin: they go through the shared admin prompt).
--   Format    the bar clock text (hours, seconds, date style), temperature units and language.
-- Data: `bxrig time world --json`, `calendar agenda --days=31 --json`, `time status --json`, `time format status --json`, `weather world --json` (for the
-- map coordinates). Changes: `time world add|remove NAME --yes`, `time zone ZONE --yes`, `time auto|ntp on|off --yes`, `time format F --yes`, `weather units`.
local kit = require("./kit.luau")
local store = require("./store.luau")

local lastRev = nil
local lastMinute = ""
local REFRESH_MS = 30000
local MAX_ROW = 5

local TABS = { { "overview", "Overview", "clock" }, { "zones", "Time zones", "world" }, { "format", "Format", "adjustments" } }

local DATE_STYLES = { { "mdy", "Dec 5", "%b %-d" }, { "dmy", "5 Dec", "%-d %b" }, { "day", "Sat 5 Dec", "%a %-d %b" }, { "off", "None", "" } }

-- ---- data ----

local function world() return store.data("d_tworld", { zones = {}, here = {} }) end
local function agendaData() return store.data("d_tagenda", { events = {}, today = "" }) end
local function machine() return store.data("d_tstat", {}) end
local function fmtData() return store.data("d_tfmt", { format = "" }) end
local function wxData() return store.data("d_twx", { zones = {} }) end

-- Reads everything the panel shows; each answer re-renders through the store revision.
local function refreshAll()
	store.fetch("d_tworld", { "time", "world", "--json" })
	store.fetch("d_tagenda", { "calendar", "agenda", "--days=31", "--json" })
	store.fetch("d_tstat", { "time", "status", "--json" })
	store.fetch("d_tfmt", { "time", "format", "status", "--json" })
	store.fetch("d_twx", { "weather", "world", "--json" })
	store.fetch("d_tunits", { "weather", "units", "--json" })
	store.quiet("t_at", noctalia.nowMs())
end

-- The refresh step after a change: re-reads everything, then lets the store coalescer go on.
local function after() return function(done) refreshAll() if done then done() end end end

-- The zones in the world row: this computer first, then the followed places, at most MAX_ROW.
local function rowZones()
	local w = world()
	local out = {}
	if type(w.here) == "table" and w.here.tz then
		table.insert(out, { label = w.here.city or w.here.tz, tz = w.here.tz, time = w.here.time, abbrev = w.here.abbrev, date = w.here.date, offset = "Here", here = true })
	end
	for _, z in ipairs(w.zones or {}) do
		if #out < MAX_ROW then table.insert(out, z) end
	end
	return out
end

-- ---- Overview ----

local function worldRow()
	local cards = {}
	for i, z in ipairs(rowZones()) do
		local sub = z.here and "Home" or tostring(z.offset or "")
		table.insert(cards, ui.column({ key = "wz" .. i, flexGrow = 1, gap = 1, align = "center", paddingV = 10, radius = 14, fill = z.here and "primary/0.18" or "on_surface/0.06" }, {
			ui.label({ text = tostring(z.time or ""), fontSize = 16, fontWeight = "bold" }),
			ui.label({ text = string.upper(tostring(z.label or z.tz)), fontSize = 9, fontWeight = "bold", color = "on_surface_variant", maxLines = 1 }),
			ui.label({ text = sub, fontSize = 9, color = "on_surface_variant" }),
		}))
	end
	if #cards == 0 then
		return ui.label({ text = "No world clocks yet. Add a city under Time zones.", fontSize = 11, color = "on_surface_variant" })
	end
	return ui.row({ gap = 8 }, cards)
end

-- Today's date parts and the shown month (offset months from now).
local function monthInfo(offset)
	local t = os.date("*t", math.floor(noctalia.nowMs() / 1000))
	local first = os.time({ year = t.year, month = t.month + offset, day = 1, hour = 12 })
	local f = os.date("*t", first)
	local days = os.date("*t", os.time({ year = f.year, month = f.month + 1, day = 0, hour = 12 })).day
	-- Monday first: wday 1 is Sunday
	local lead = (f.wday + 5) % 7
	return { year = f.year, month = f.month, days = days, lead = lead, today = (offset == 0) and t.day or -1, name = os.date("%B %Y", first) }
end

-- The days of a month that have events: the agenda holds "YYYY-MM-DD" per event.
local function eventDays(info)
	local on = {}
	local prefix = string.format("%04d-%02d-", info.year, info.month)
	for _, e in ipairs(agendaData().events or {}) do
		local d = tostring(e.day or "")
		if string.sub(d, 1, 8) == prefix then on[tonumber(string.sub(d, 9, 10))] = true end
	end
	return on
end

local function monthGrid(wide)
	local offset = tonumber(store.get("dt_month")) or 0
	local info = monthInfo(offset)
	local has = eventDays(info)
	local h = wide and 30 or 26
	local head = {}
	for i, d in ipairs({ "M", "T", "W", "T", "F", "S", "S" }) do
		table.insert(head, ui.column({ key = "dh" .. i, flexGrow = 1, align = "center" }, { ui.label({ text = d, fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }) }))
	end
	local rows = { ui.row({ gap = 2 }, head) }
	local n = 0
	local weeks = math.ceil((info.lead + info.days) / 7)
	for w = 1, weeks do
		local cells = {}
		for c = 1, 7 do
			n = n + 1
			local day = n - info.lead
			if day < 1 or day > info.days then
				table.insert(cells, ui.box({ key = "e" .. n, flexGrow = 1, height = h }))
			else
				local today = day == info.today
				local kids = { ui.label({ text = tostring(day), fontSize = 11, fontWeight = today and "bold" or "normal", color = today and "on_primary" or "on_surface" }) }
				if has[day] and not today then table.insert(kids, ui.box({ width = 4, height = 4, radius = 2, fill = "primary" })) end
				table.insert(cells, ui.column({ key = "d" .. n, flexGrow = 1, height = h, radius = 13, align = "center", justify = "center", gap = 0, fill = today and "primary" or nil }, kids))
			end
		end
		table.insert(rows, ui.row({ gap = 2 }, cells))
	end
	return ui.column({ gap = 4, flexGrow = 1 }, {
		ui.row({ align = "center" }, {
			ui.row({ key = "mprev", paddingH = 6, onClick = function() store.set("dt_month", tostring(offset - 1)) end }, { ui.glyph({ name = "chevron-left", size = 16, color = "on_surface_variant" }) }),
			ui.label({ text = info.name, fontSize = 13, fontWeight = "bold", flexGrow = 1, align = "center", onClick = function() store.set("dt_month", "0") end }),
			ui.row({ key = "mnext", paddingH = 6, onClick = function() store.set("dt_month", tostring(offset + 1)) end }, { ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }) }),
		}),
		ui.column({ gap = 2 }, rows),
	})
end

local function hm(iso) return string.sub(tostring(iso or ""), 12, 16) end

-- Today's events from the agenda, with the one under way marked.
local function todayEvents()
	local a = agendaData()
	local out = {}
	local now = noctalia.formatTime("%H:%M")
	for _, e in ipairs(a.events or {}) do
		if tostring(e.day or "") == tostring(a.today or "") then
			local s, f = hm(e.start), hm(e["end"])
			table.insert(out, { time = e.all_day == true and "all day" or s, title = tostring(e.summary or ""), now = e.all_day ~= true and s <= now and now < f })
		end
	end
	return out
end

local function agenda(events)
	local rows = { ui.label({ text = "TODAY", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }) }
	for i, e in ipairs(events) do
		table.insert(rows, ui.row({ key = "ev" .. i, gap = 8, align = "center", paddingH = 10, paddingV = 7, radius = 12, fill = e.now and "primary/0.16" or "on_surface/0.05" }, {
			ui.label({ text = e.time, fontSize = 11, fontWeight = "bold", color = e.now and "primary" or "on_surface_variant" }),
			ui.label({ text = e.title, fontSize = 12, flexGrow = 1, maxLines = 1 }),
		}))
	end
	return ui.column({ gap = 6, flexGrow = 1 }, rows)
end

local function openCalendar() noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "calendar" }) end

local function overview()
	local events = todayEvents()
	local hide = store.get("dt_noagenda") == "1"
	local mid
	if #events == 0 or hide then
		mid = monthGrid(true)
	else
		mid = ui.row({ gap = 16 }, { monthGrid(false), agenda(events) })
	end
	local pills = { kit.pill("cal", "calendar", "Open calendar", openCalendar) }
	if #events > 0 then
		table.insert(pills, 1, kit.pill("na", "calendar-off", hide and "Show agenda" or "Hide agenda", function() store.set("dt_noagenda", hide and "0" or "1") end))
	end
	return {
		ui.column({ gap = 0, align = "center" }, {
			ui.label({ text = noctalia.formatTime("%H:%M"), fontSize = 46, fontWeight = "bold" }),
			ui.label({ text = string.upper(noctalia.formatTime("%A, %B %-d")), fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }),
		}),
		worldRow(),
		mid,
		ui.row({ gap = 8, justify = "center" }, pills),
	}
end

-- ---- Time zones ----

-- LAND: coarse rows of column ranges (6 degrees a cell), north to south.
local LAND = {
	{ { 9, 15 }, { 18, 26 }, { 37, 58 } }, { { 4, 8 }, { 10, 24 }, { 25, 27 }, { 30, 32 }, { 35, 59 } }, { { 4, 24 }, { 26, 27 }, { 29, 33 }, { 34, 59 } },
	{ { 5, 23 }, { 29, 32 }, { 33, 58 } }, { { 6, 23 }, { 28, 32 }, { 33, 58 } }, { { 7, 22 }, { 28, 31 }, { 32, 43 }, { 45, 56 } },
	{ { 8, 21 }, { 28, 29 }, { 30, 43 }, { 44, 56 } }, { { 9, 20 }, { 28, 44 }, { 47, 54 } }, { { 10, 19 }, { 28, 44 }, { 46, 53 } },
	{ { 11, 17 }, { 28, 46 }, { 48, 52 } }, { { 14, 20 }, { 28, 44 }, { 49, 52 } }, { { 17, 25 }, { 31, 43 }, { 50, 56 } },
	{ { 18, 26 }, { 32, 43 }, { 51, 58 } }, { { 18, 26 }, { 33, 42 }, { 53, 58 } }, { { 19, 25 }, { 34, 42 }, { 52, 59 } },
	{ { 19, 24 }, { 35, 41 }, { 52, 58 } }, { { 20, 24 }, { 36, 41 }, { 52, 58 } }, { { 20, 23 }, { 54, 57 } }, { { 20, 22 }, { 55, 57 } }, { { 20, 22 } },
}

-- The cell (col, row) of a place from its coordinates.
local function cell(lat, lon)
	local c = math.floor((lon + 180) / 6)
	local r = math.floor((80 - lat) / 9)
	return math.max(0, math.min(59, c)), math.max(0, math.min(19, r))
end

-- Coordinates by time zone from `weather world` (the followed places and this computer).
local function coords()
	local out = {}
	local w = wxData()
	for _, z in ipairs(w.zones or {}) do
		if type(z) == "table" and z.latitude ~= nil then out[tostring(z.tz)] = { z.latitude, z.longitude } end
	end
	if type(w.here) == "table" and type(w.here.place) == "table" and w.here.place.latitude ~= nil then
		out[tostring(w.here.place.timezone)] = { w.here.place.latitude, w.here.place.longitude }
	end
	return out
end

-- The dot map: land dots, the night side shaded from the sun's longitude, and the zones in the row as filled dots (this computer in primary).
local function mapView()
	local at = {}
	local co = coords()
	for i, z in ipairs(rowZones()) do
		local p = co[tostring(z.tz)]
		if p then
			local c, r = cell(p[1], p[2])
			at[r * 100 + c] = z.here and "c1" or "c2"
		end
	end
	local t = os.date("!*t", math.floor(noctalia.nowMs() / 1000))
	local sunLon = (12 - (t.hour + t.min / 60)) * 15
	local rows = {}
	for r = 0, 19 do
		local land = {}
		for _, rg in ipairs(LAND[r + 1]) do
			for c = rg[1], rg[2] do land[c] = true end
		end
		local segs, runKind, runLen = {}, nil, 0
		local function flush()
			if runLen == 0 then return end
			if string.sub(runKind, 1, 1) == "c" then
				table.insert(segs, ui.column({ width = 6, height = 6, align = "center", justify = "center" }, { ui.box({ key = "ct" .. r .. #segs, width = 6, height = 6, radius = 3, fill = runKind == "c1" and "primary" or "tertiary" }) }))
			else
				local fill = runKind == "Ld" and "on_surface/0.40" or (runKind == "Ln" and "on_surface/0.14" or (runKind == "Od" and "on_surface/0.05" or "on_surface/0.0"))
				table.insert(segs, ui.box({ key = "r" .. r .. #segs, width = runLen * 6, height = 6, fill = fill }))
			end
			runLen = 0
		end
		for c = 0, 59 do
			local lon = -180 + 6 * c + 3
			local d = ((lon - sunLon + 540) % 360) - 180
			local k = at[r * 100 + c] or ((land[c] and "L" or "O") .. (math.abs(d) > 90 and "n" or "d"))
			if k ~= runKind then flush() runKind = k end
			runLen = runLen + 1
			if string.sub(k, 1, 1) == "c" then flush() runKind = nil end
		end
		flush()
		table.insert(rows, ui.row({ key = "mr" .. r, gap = 0, height = 6 }, segs))
	end
	return ui.column({ gap = 0, radius = 14, fill = "on_surface/0.04", paddingV = 12, paddingH = 14, align = "center" }, rows)
end

local function legendDot(fill, text, radius)
	return ui.row({ gap = 5, align = "center" }, { ui.box({ width = 8, height = 8, radius = radius, fill = fill }), ui.label({ text = text, fontSize = 10, color = "on_surface_variant" }) })
end

local function zoneCard(z, i)
	return ui.column({ key = "zc" .. i, gap = 8, paddingH = 14, paddingV = 12, radius = 16, fill = z.here and "primary/0.14" or "on_surface/0.06" }, {
		ui.row({ gap = 10, align = "center" }, {
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = tostring(z.label or z.tz), fontSize = 14, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = string.upper(tostring(z.date or "") .. "  " .. tostring(z.abbrev or "") .. "  " .. (z.here and "" or tostring(z.offset or ""))), fontSize = 9, fontWeight = "bold", color = "on_surface_variant", maxLines = 1 }),
			}),
			ui.label({ text = tostring(z.time or ""), fontSize = 24, fontWeight = "bold" }),
		}),
		ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "moon", size = 12, color = "on_surface_variant" }),
			ui.progress({ progress = tonumber(z.day_fraction) or 0.5, fill = z.is_day and "primary" or "tertiary", track = "on_surface/0.12", height = 5, radius = 3, flexGrow = 1 }),
			ui.glyph({ name = "sun", size = 12, color = "on_surface_variant" }),
		}),
		ui.row({ gap = 8, align = "center" }, {
			ui.label({ text = z.here and "This computer" or "Followed", fontSize = 10, color = "on_surface_variant", flexGrow = 1 }),
			z.here and ui.box({ width = 0, height = 0 }) or kit.pill("zrm" .. i, "x", "Remove", function() store.apply("time.rm", { "time", "world", "remove", tostring(z.label or z.tz), "--yes" }, after()) end),
		}),
	})
end

local function addCity()
	local text = store.str(store.get("dt_city"), "")
	if text == "" then return end
	store.set("dt_city", "")
	store.apply("time.add", { "time", "world", "add", text, "--yes" }, after())
end

local function zonesTab()
	local m = machine()
	local cards = {}
	for i, z in ipairs(rowZones()) do table.insert(cards, zoneCard(z, i)) end
	local auto = m.automatic_zone == true
	local ntp = m.ntp == true
	local tz = tostring(m.timezone or "")
	local body = {
		mapView(),
		ui.row({ gap = 14, justify = "center" }, { legendDot("primary", "This computer", 4), legendDot("tertiary", "In the row", 4), legendDot("on_surface/0.14", "Night", 2) }),
		kit.section("Time zones", ui.label({ text = "Up to " .. MAX_ROW .. " show in the row", fontSize = 10, color = "on_surface_variant" })),
		ui.column({ gap = 8 }, cards),
		kit.section("Add a city"),
		ui.row({ gap = 8, align = "center" }, {
			ui.input({ key = "zadd", value = store.str(store.get("dt_city"), ""), placeholder = "Search a city or zone", controlSize = "sm", flexGrow = 1, onChange = function(v) store.quiet("dt_city", tostring(v)) end, onSubmit = function() addCity() end }),
			kit.pill("zaddb", "plus", "Add", addCity, "primary"),
		}),
		kit.section("This computer", kit.badge("Needs admin", "warning", "lock")),
		kit.toggleRow({ label = "Set the time zone automatically", hint = auto and "Follows your location" or "Manual: " .. (tz ~= "" and tz or "not set"), checked = auto,
			onChange = function(v) store.admin({ "time", "auto", v and "on" or "off", "--yes" }, { label = "Change the automatic time zone", ok = "Time settings updated", glyph = "clock", refresh = refreshAll }) end }),
		kit.toggleRow({ label = "Set the time automatically", hint = m.synchronized == true and "Network time (NTP), in sync" or "Network time (NTP)", checked = ntp,
			onChange = function(v) store.admin({ "time", "ntp", v and "on" or "off", "--yes" }, { label = "Change automatic time", ok = "Time settings updated", glyph = "clock", refresh = refreshAll }) end }),
	}
	if not auto then
		table.insert(body, ui.row({ gap = 10, align = "center", paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.05" }, {
			ui.glyph({ name = "world", size = 17, color = "on_surface_variant" }),
			ui.column({ gap = 0, flexGrow = 1 }, { ui.label({ text = tz ~= "" and tz or "Not set", fontSize = 13 }), ui.label({ text = "Manual time zone. Type a place above, then Use it here.", fontSize = 10, color = "on_surface_variant" }) }),
			kit.pill("tzc", "pencil", "Use it here", function()
				local t = store.str(store.get("dt_city"), "")
				if t ~= "" then store.admin({ "time", "zone", t, "--yes" }, { label = "Change the time zone", ok = "Time zone changed", glyph = "clock", refresh = refreshAll }) end
			end),
		}))
	end
	return body
end

-- ---- Format ----

local function parseFormat(f)
	f = f or ""
	local hours = f:find("%%[Il]") ~= nil and "12" or "24"
	local seconds = f:find("%%S") ~= nil
	local date = "off"
	if f:find("%%a") then date = "day" elseif f:find("%%%-d %%b") then date = "dmy" elseif f:find("%%b %%%-d") then date = "mdy" end
	return hours, seconds, date
end

local function composeFormat(hours, seconds, date)
	local t = hours == "12" and "%-I:%M" or "%H:%M"
	if seconds then t = t .. ":%S" end
	if hours == "12" then t = t .. " %p" end
	for _, d in ipairs(DATE_STYLES) do
		if d[1] == date and d[3] ~= "" then return d[3] .. " - " .. t end
	end
	return t
end

local function setFormat(hours, seconds, date)
	store.apply("time.format", { "time", "format", composeFormat(hours, seconds, date), "--yes" }, after())
end

local function choices(prefix, opts, current, onPick)
	local pills = {}
	for _, o in ipairs(opts) do
		table.insert(pills, kit.pill(prefix .. o[1], nil, o[2], function() onPick(o[1]) end, current == o[1] and "primary" or nil))
	end
	return ui.row({ gap = 6, justify = "center" }, pills)
end

local function formatTab()
	local hours, seconds, date = parseFormat(fmtData().format)
	local units = store.str(store.data("d_tunits", {}).units, "auto")
	local lang = noctalia.getConfig("shell.lang")
	lang = (type(lang) == "string" and lang ~= "") and lang or "auto"
	return {
		ui.column({ align = "center", gap = 2, paddingV = 10, radius = 14, fill = "on_surface/0.06" }, {
			ui.label({ text = tostring(fmtData().sample or ""), fontSize = 20, fontWeight = "bold" }),
			ui.label({ text = "How the bar clock reads now", fontSize = 10, color = "on_surface_variant" }),
		}),
		kit.section("Bar clock"),
		kit.toggleRow({ label = "Show seconds", checked = seconds, onChange = function(v) setFormat(hours, v, date) end }),
		choices("fh", { { "24", "24 hour" }, { "12", "12 hour" } }, hours, function(id) setFormat(id, seconds, date) end),
		kit.section("Date style"),
		choices("fd", DATE_STYLES, date, function(id) setFormat(hours, seconds, id) end),
		kit.section("Temperature"),
		choices("fu", { { "auto", "Auto" }, { "c", "\194\176C" }, { "f", "\194\176F" } }, units, function(id)
			store.apply("weather.units", { "weather", "units", id, "--yes" }, after())
		end),
		kit.section("Language"),
		choices("fl", { { "auto", "System" }, { "en_US.UTF-8", "English" }, { "es_ES.UTF-8", "Espa\195\177ol" } }, lang, function(id)
			noctalia.runAsync({ "noctalia", "msg", "config-set", "shell.lang", id == "auto" and "''" or ("'" .. id .. "'") })
			store.set("dt_lang", id)
		end),
	}
end

-- ---- panel ----

function render()
	local tab = store.str(store.get("dt_tab"), "overview")
	local body = tab == "zones" and zonesTab() or (tab == "format" and formatTab() or overview())
	local bar = kit.tabRow({ tabs = TABS, current = tab, onSelect = function(id) store.set("dt_tab", id) end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { bar, ui.scroll({ flexGrow = 1, gap = 16 }, body) }))
end

function update()
	local r = store.get("rev")
	local minute = noctalia.formatTime("%H:%M")
	if r ~= lastRev or minute ~= lastMinute then
		lastRev = r
		lastMinute = minute
		render()
	end
	if noctalia.nowMs() - (tonumber(store.get("t_at")) or 0) > REFRESH_MS then
		refreshAll()
	end
end

function onOpen(_context)
	panel.setWantsSecondTicks(true)
	render()
	refreshAll()
end

function onClose()
	panel.setWantsSecondTicks(false)
end
