--!nonstrict
-- The Power panel (the battery on the bar and Super+Ctrl+P open it; its window twin is `power-window`): Overview, Charging, History,
-- Automation, Details. Overview also has Suspend, Lock and the "Show battery percentage" switch (`appearance battery-percent on|off`).
-- Reads `bxos power status|history|automation`; changes go through `bxos power ...` (store.act), and the ones that write system files
-- (lid action, charge limit and start, charge once) go through the administrator prompt (store.admin).
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")

local lastRev = nil

local function rerender() render() end

local function afterChange()
	store.refreshPower()
	store.refreshPowerExtras()
end

local function pick(label, options, current, onPick)
	local pills = {}
	for _, o in ipairs(options) do
		table.insert(pills, kit.pill(label .. o[1], nil, o[2], function() onPick(o[1]) end, current == o[1] and "primary" or nil))
	end
	return ui.row({ gap = 6 }, pills)
end

-- Animated battery: ten cells, the cells under the level are filled, and while charging the frontier cell pulses.
local function batteryView(pct, charging)
	local t = noctalia.nowMs() / 400
	local cells = {}
	for i = 1, 10 do
		local full = pct >= i * 10
		local front = charging and (not full) and pct >= (i - 1) * 10
		local fill = full and "primary" or "on_surface/0.10"
		if front then
			local k = (math.sin(t * 2) + 1) / 2
			fill = "primary/" .. string.format("%.2f", 0.25 + 0.6 * k)
		elseif charging and full then
			local k = (math.sin(t * 2 - i * 0.5) + 1) / 2
			fill = "primary/" .. string.format("%.2f", 0.7 + 0.3 * k)
		end
		cells[#cells + 1] = ui.box({ key = "c" .. i, flexGrow = 1, height = 34, radius = 5, fill = fill })
	end
	local shell = ui.row({ gap = 4, padding = 5, radius = 12, flexGrow = 1, fill = "on_surface/0.06" }, cells)
	local nub = ui.box({ width = 5, height = 16, radius = 3, fill = "on_surface/0.25" })
	return ui.row({ gap = 3, align = "center" }, { shell, nub })
end

local function minutes(m)
	if m == nil or m < 0 then return "" end
	if m >= 60 then return string.format("%d h %02d", math.floor(m / 60), m % 60) end
	return tostring(m) .. " min"
end

local function statCard(label, value, hint, tone)
	return kit.card({ ui.label({ text = label, fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }), ui.label({ text = value, fontSize = 18, fontWeight = "bold", color = tone }), ui.label({ text = hint or "", fontSize = 10, color = "on_surface_variant", maxLines = 2 }) }, { flexGrow = 1, gap = 2 })
end

local function num(v, suffix)
	if v == nil or tonumber(v) == nil or tonumber(v) < 0 then return "-" end
	return tostring(v) .. (suffix or "")
end

local function noBattery()
	return { kit.header({ glyph = "plug", title = "No battery", caption = "This is a desktop or the battery is not reported", tone = "muted" }) }
end

local PROFILES = { { "saver", "leaf", "Saver", "longer battery" }, { "balanced", "scale", "Balanced", "default" }, { "performance", "bolt", "Performance", "fans up" } }

local function profileKey(p)
	if p == "power-saver" or p == "saver" then return "saver" end
	if p == "performance" then return "performance" end
	return "balanced"
end

local function overview()
	local pw = store.power()
	local b = store.battery()
	if b == nil then return noBattery() end
	local charging = b.state == "charging"
	local plugged = pw.on_ac == true
	local pct = tonumber(b.percent) or 0
	local limit = tonumber(b.charge_limit) or -1
	local holdTxt = plugged and not charging and limit > 0 and pct >= limit - 1
	local caption = charging and ("Full in " .. minutes(b.time_remaining_minutes)) or (plugged and (holdTxt and ("Holding at " .. pct .. "%") or "Plugged in") or (minutes(b.time_remaining_minutes) ~= "" and (minutes(b.time_remaining_minutes) .. " left") or "On battery"))
	local prof = profileKey(pw.profile)
	local kids = {
		kit.header({ glyph = charging and "battery-charging" or "battery-3", title = charging and "Charging" or (plugged and "Plugged in" or "On battery"), caption = caption, stat = tostring(pct) .. "%", statLabel = "charge" }),
		batteryView(pct, charging),
	}
	local ac = pw.ac and pw.ac[1] or nil
	if plugged and ac ~= nil then
		table.insert(kids, ui.row({ gap = 8 }, {
			statCard("INPUT", num(ac.volts, " V"), ac.type or ""),
			statCard("POWER", num(ac.watts, " W"), tonumber(ac.amps) and tonumber(ac.amps) >= 0 and (tostring(ac.amps) .. " A in") or "", "primary"),
			statCard(charging and "FULL IN" or "LEVEL", charging and minutes(b.time_remaining_minutes) or (tostring(pct) .. "%"), limit > 0 and ("limit " .. limit .. "%") or ""),
		}))
	else
		table.insert(kids, ui.row({ gap = 8 }, {
			statCard("DRAW", num(b.watts, " W"), num(b.voltage_v, " V")),
			statCard("LEFT", minutes(b.time_remaining_minutes) ~= "" and minutes(b.time_remaining_minutes) or "-", "at this draw"),
		}))
	end
	table.insert(kids, kit.section("Power profile"))
	local profiles = {}
	for _, p in ipairs(PROFILES) do
		table.insert(profiles, ui.column({ key = "pf" .. p[1], flexGrow = 1, gap = 2, align = "center", paddingV = 10, radius = 14, fill = prof == p[1] and "primary" or "on_surface/0.08", onClick = function()
			store.act({ "power", "profile", p[1] }, { ok = "Power profile  " .. p[3], glyph = p[2], refresh = store.refreshPower })
		end }, {
			ui.glyph({ name = p[2], size = 17, color = prof == p[1] and "on_primary" or "on_surface" }),
			ui.label({ text = p[3], fontSize = 12, fontWeight = "bold", color = prof == p[1] and "on_primary" or "on_surface" }),
			ui.label({ text = p[4], fontSize = 9, color = prof == p[1] and "on_primary" or "on_surface_variant" }),
		}))
	end
	table.insert(kids, ui.row({ gap = 8 }, profiles))
	table.insert(kids, kit.section("Session"))
	table.insert(kids, ui.row({ gap = 8, justify = "center" }, {
		kit.pill("sus", "moon", "Suspend", function() noctalia.runAsync({ store.cmd(), "system", "suspend" }) end),
		kit.pill("lck", "lock", "Lock", function() noctalia.runAsync({ store.cmd(), "system", "lock" }) end),
	}))
	local bp = store.data("d_bpct", nil)
	table.insert(kids, kit.toggleRow({ label = "Show battery percentage", hint = "The percentage next to the battery icon on the bar", checked = bp ~= nil and store.str(bp.battery_percent) == "on", onChange = function(v)
		store.act({ "appearance", "battery-percent", v and "on" or "off" }, { refresh = function() store.fetch("d_bpct", { "appearance", "battery-percent", "status", "--json" }) end })
	end }))
	local adv = store.get("pw_adv") == true
	table.insert(kids, kit.section("Advanced", kit.toggle({ checked = adv, onChange = function(v) store.set("pw_adv", v) end })))
	if adv then
		local actions = { { "suspend", "Suspend" }, { "hibernate", "Hibernate" }, { "lock", "Lock" }, { "ignore", "Nothing" } }
		local function lid(scope, value)
			store.admin({ "power", "lid", scope, value, "--yes" }, { label = "Closing the lid " .. (scope == "ac" and "on AC power" or "on battery") .. " will " .. value, ok = "Lid action saved", glyph = "device-laptop", refresh = afterChange })
		end
		table.insert(kids, ui.label({ text = "WHEN THE LID CLOSES", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
		table.insert(kids, ui.row({ align = "center", gap = 8 }, { ui.label({ text = "On battery", fontSize = 12, color = "on_surface_variant", width = 80 }), pick("lb", actions, pw.lid_battery, function(v) lid("battery", v) end) }))
		table.insert(kids, ui.row({ align = "center", gap = 8 }, { ui.label({ text = "On AC", fontSize = 12, color = "on_surface_variant", width = 80 }), pick("la", actions, pw.lid_ac, function(v) lid("ac", v) end) }))
		table.insert(kids, ui.label({ text = "HIBERNATE", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
		table.insert(kids, ui.row({ gap = 8, align = "center" }, { kit.pill("hib", "snowflake", "Hibernate now", function()
			store.act({ "power", "hibernate" }, { ok = "Hibernating", glyph = "snowflake", fail = "Hibernate is not ready" })
		end), ui.label({ text = "Needs swap on disk and resume= set.", fontSize = 10, color = "on_surface_variant" }) }))
	end
	return kids
end

local function charging()
	local pw = store.power()
	local b = store.battery()
	if b == nil then return noBattery() end
	if pw.charge_limit_supported ~= true then
		return { kit.header({ glyph = "battery-off", title = "No charge limit", caption = "This battery does not let the system stop charging early", tone = "muted" }) }
	end
	local limit = tonumber(b.charge_limit) or 100
	local start = tonumber(b.charge_start) or -1
	local mode = limit >= 100 and "full" or "limit"
	local function setLimit(v)
		store.admin({ "power", "charge-limit", tostring(v), "--yes" }, { label = v >= 100 and "Charge to Full again" or ("Stop charging at " .. v .. "%"), ok = v >= 100 and "Charging to Full" or ("Stopping at " .. v .. "%"), glyph = "battery-4", refresh = afterChange })
	end
	local kids = {
		kit.section("Charge up to"),
		ui.row({ gap = 8, justify = "center" }, {
			kit.pill("m80", nil, "80%", function() setLimit(80) end, limit == 80 and "primary" or nil),
			kit.pill("m90", nil, "90%", function() setLimit(90) end, limit == 90 and "primary" or nil),
			kit.pill("mfull", "battery-4", "Full", function() setLimit(100) end, mode == "full" and "primary" or nil),
			kit.pill("mcust", "adjustments", "Custom", function() store.set("pw_custom", store.get("pw_custom") ~= true) end, (mode == "limit" and limit ~= 80 and limit ~= 90) and "primary" or nil),
		}),
		ui.label({ text = mode == "full" and "Charges to 100%. Best for a trip, a bit harder on the battery over years." or ("Stops at " .. limit .. "%. Best for a laptop that lives on the desk."), fontSize = 11, color = "on_surface_variant" }),
	}
	if store.get("pw_custom") == true or (mode == "limit" and limit ~= 80 and limit ~= 90) then
		table.insert(kids, kit.sliderRow({ key = "limit-s", glyph = "battery-4", label = "Stop charging at", value = math.min(limit, 100), min = 50, max = 100, suffix = "%", step = 5, onChange = function(v) store.set("pw_limit_pick", math.floor(v + 0.5)) end }))
		table.insert(kids, ui.row({ justify = "center" }, { kit.pill("lapply", "check", "Apply " .. tostring(tonumber(store.get("pw_limit_pick")) or limit) .. "%", function() setLimit(tonumber(store.get("pw_limit_pick")) or limit) end, "primary") }))
	end
	if start >= 0 then
		table.insert(kids, kit.sliderRow({ key = "start-s", glyph = "battery-2", label = "Start charging at", value = start, min = 40, max = 95, suffix = "%", step = 5, onChange = function(v) store.set("pw_start_pick", math.floor(v + 0.5)) end }))
		table.insert(kids, ui.row({ justify = "center" }, { kit.pill("sapply", "check", "Apply " .. tostring(tonumber(store.get("pw_start_pick")) or start) .. "%", function()
			local v = tonumber(store.get("pw_start_pick")) or start
			store.admin({ "power", "charge-start", tostring(v), "--yes" }, { label = "Start charging at " .. v .. "%", ok = "Charging starts at " .. v .. "%", glyph = "battery-2", refresh = afterChange })
		end) }))
	end
	table.insert(kids, kit.section("One time"))
	table.insert(kids, kit.toggleRow({ label = "Charge to Full once", hint = "Until you unplug, then back to " .. (limit < 100 and limit or 80) .. "%", checked = pw.charge_once == true, onChange = function(v)
		store.admin({ "power", "charge-once", v and "on" or "off", "--yes" }, { label = v and "Charge to Full once" or "Go back to the charge limit", ok = v and "Charging to Full once" or "Back to the limit", glyph = "battery-4", refresh = afterChange })
	end }))
	local ac = pw.ac and pw.ac[1] or nil
	if ac ~= nil then
		table.insert(kids, kit.section("Plug and AC"))
		table.insert(kids, ui.column({ gap = 8 }, { kit.kv("Adapter", tostring(ac.type or "")), kit.kv("Input", num(ac.volts, " V") .. "  " .. num(ac.amps, " A")), kit.kv("Power in", num(ac.watts, " W")), kit.kv("Battery draw", num(b.watts, " W")) }))
	end
	return kids
end

local function details()
	local b = store.battery()
	if b == nil then return noBattery() end
	local health = tonumber(b.health_percent) or -1
	local kids = {}
	if health >= 0 then
		table.insert(kids, kit.header({ glyph = "heart-rate-monitor", title = "Battery health", caption = (tonumber(b.cycles) and b.cycles >= 0) and (tostring(b.cycles) .. " charge cycles  " .. store.str(b.technology)) or store.str(b.technology), stat = tostring(health) .. "%", statLabel = "of new" }))
		table.insert(kids, ui.progress({ progress = health / 100, fill = "tertiary", track = "on_surface/0.12", height = 10, radius = 5 }))
		table.insert(kids, ui.row({ gap = 8 }, {
			statCard("DESIGN", num(b.design_wh, " Wh")),
			statCard("FULL NOW", num(b.full_wh, " Wh")),
			statCard("WORN", tostring(100 - health) .. "%", nil, "tertiary"),
		}))
	else
		table.insert(kids, kit.header({ glyph = "heart-rate-monitor", title = "Battery", caption = "Health is not reported", tone = "muted" }))
	end
	table.insert(kids, kit.section("Now"))
	table.insert(kids, ui.column({ gap = 8 }, { kit.kv("Uptime", store.str((store.power().uptime or {}).text, "-")), kit.kv("Energy", num(b.energy_wh, " Wh")), kit.kv("Voltage", num(b.voltage_v, " V")), kit.kv("Draw", num(b.watts, " W")), kit.kv("Temperature", num(b.temp_c, " C")) }))
	table.insert(kids, kit.section("Hardware"))
	table.insert(kids, ui.column({ gap = 8 }, { kit.kv("Technology", store.str(b.technology, "-")), kit.kv("Vendor", store.str(b.manufacturer, "-")), kit.kv("Model", store.str(b.model, "-")), kit.kv("Charge limit", (tonumber(b.charge_limit) or -1) > 0 and (b.charge_limit .. "%") or "-"), kit.kv("Start threshold", (tonumber(b.charge_start) or -1) > 0 and (b.charge_start .. "%") or "-") }))
	return kids
end

local function series(key, count)
	local out = {}
	local s = store.powerHistory()
	local from = math.max(1, #s - count + 1)
	for i = from, #s do
		local v = tonumber(s[i][key])
		out[#out + 1] = (v ~= nil and v >= 0) and v or 0
	end
	return out
end

local function history()
	local s = store.powerHistory()
	if #s < 2 then
		return { kit.section("Power use"), ui.label({ text = "Not enough samples yet. History fills in while the battery automation runs.", fontSize = 12, color = "on_surface_variant" }) }
	end
	local last = s[#s]
	return {
		kit.section("Power use", ui.label({ text = #s .. " samples", fontSize = 10, color = "on_surface_variant" })),
		kit.chart(series("watts", 48), { height = 70, tone = "primary" }),
		ui.row({}, { ui.label({ text = "earlier", fontSize = 10, color = "on_surface_variant", flexGrow = 1 }), ui.label({ text = "now  " .. num(last.watts, " W"), fontSize = 10, color = "on_surface_variant" }) }),
		kit.section("Charge level"),
		kit.chart(series("percent", 48), { height = 56, max = 100, tone = "tertiary" }),
		kit.section("Data"),
		ui.row({ gap = 8, justify = "center" }, {
			kit.pill("csv", "file-type-csv", "Export CSV", function() store.act({ "power", "history", "export", "csv" }, { ok = "Saved to Downloads", glyph = "file-type-csv" }) end),
			kit.pill("json", "file-code", "Export JSON", function() store.act({ "power", "history", "export", "json" }, { ok = "Saved to Downloads", glyph = "file-code" }) end),
			kit.pill("clr", "trash", "Clear", function() store.act({ "power", "history", "clear" }, { ok = "History cleared", glyph = "trash", refresh = afterChange }) end, "danger"),
		}),
	}
end

local function automation()
	local a = store.powerAuto()
	return {
		kit.toggleRow({ label = "Automatic battery protection", hint = "Apply a profile and a critical action while on battery", checked = a.enabled == true, onChange = function(v)
			store.act({ "power", "automation", v and "on" or "off" }, { refresh = afterChange })
		end }),
		kit.sliderRow({ key = "low-s", glyph = "battery-2", label = "Saver below", value = tonumber(store.get("pw_low")) or a.low_percent, min = 5, max = 80, step = 5, suffix = "%", onChange = function(v)
			local n = math.floor(v + 0.5)
			store.quiet("pw_low", n)
			store.coalesce("pw_low", function(done) store.act({ "power", "automation", "set", "low_percent", tostring(n) }, { refresh = store.refreshPowerExtras, after = done }) end)
		end }),
		kit.sliderRow({ key = "crit-s", glyph = "battery-1", label = "Critical action below", value = tonumber(store.get("pw_crit")) or a.critical_percent, min = 5, max = 40, step = 5, suffix = "%", onChange = function(v)
			local n = math.floor(v + 0.5)
			store.quiet("pw_crit", n)
			store.coalesce("pw_crit", function(done) store.act({ "power", "automation", "set", "critical_percent", tostring(n) }, { refresh = store.refreshPowerExtras, after = done }) end)
		end }),
		kit.section("Profile at low battery"),
		pick("ap", { { "saver", "Saver" }, { "balanced", "Balanced" }, { "performance", "Performance" } }, a.profile, function(v) store.act({ "power", "automation", "set", "profile", v }, { refresh = store.refreshPowerExtras }) end),
		kit.section("Critical action"),
		pick("aa", { { "notify", "Notify" }, { "suspend", "Suspend" }, { "hibernate", "Hibernate" } }, a.critical_action, function(v) store.act({ "power", "automation", "set", "critical_action", v }, { refresh = store.refreshPowerExtras }) end),
	}
end

function render()
	local tab = store.str(store.get("pw_tab"), "overview")
	local body = tab == "details" and details() or (tab == "history" and history() or (tab == "automation" and automation() or (tab == "charging" and charging() or overview())))
	local bar = kit.tabRow({ tabs = { { "overview", "Overview", "battery-3" }, { "charging", "Charging", "plug" }, { "history", "History", "chart-bar" }, { "automation", "Automation", "robot" }, { "details", "Details", "heart-rate-monitor" } }, current = tab, onSelect = function(id) store.set("pw_tab", id) end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { top.row("power", bar), ui.scroll({ flexGrow = 1, gap = 16 }, body) }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onFrameTick(_dt)
	local b = store.battery()
	if b ~= nil and b.state == "charging" and store.str(store.get("pw_tab"), "overview") == "overview" then
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:power")
	panel.setNeedsFrameTick(true)
	panel.setWantsSecondTicks(true)
	render()
	store.refreshPower()
	store.refreshPowerExtras()
	store.fetch("d_bpct", { "appearance", "battery-percent", "status", "--json" })
end

function onClose()
	kit.frostOff("connect:power")
	panel.setNeedsFrameTick(false)
	panel.setWantsSecondTicks(false)
end
