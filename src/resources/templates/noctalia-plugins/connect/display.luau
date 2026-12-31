--!nonstrict
-- The Display panel, four tabs: Screens (pick a screen, then brightness, resolution, scale, rotation, refresh rate; the rare settings sit under a collapsed More), Arrangement (drag the screens to place them), Night light (schedule and warmth) and Cast (TVs, Present, AirPlay receive).
-- Open it on a tab: `noctalia msg panel-open bxos/connect:display screens|arrange|night|cast`. Its window twin is `display-window`.
-- A change to resolution, scale or rotation starts "Keep these settings?" with a 15 second countdown: Keep ends it, Revert, no answer or closing the panel runs `display revert`.
-- Data: `bxos display status --json` (screens with modes, scale, rotation, VRR, HDR), `display brightness [status] --json`, `nightshift status --json`, `display identify`.
-- Changes: `display scale|mode|rotate|vrr|hdr NAME ...`, `display brightness [NAME] set N`, `display layout extend|mirror`, `nightshift on|off|schedule|temp`, `display identify`.
-- Cast: `cast list --json` (TVs found, the tools, AirPlay receive), `cast present`, `cast play --to=NAME` (the file chooser first), `cast stop --to=NAME`,
-- `cast receive on|off`. A missing tool shows how to install it.
-- Each change applies at once; Hyprland keeps the result (`display revert` goes back).
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")
local bxos = require("./bxos.luau")

local lastRev = nil

local function status() return store.data("d_disp", { monitors = {} }) end
local function brightness() return store.data("d_bri", {}) end
local function extBrightness() return store.data("d_ebri", { monitors = {} }) end
local function night() return store.data("d_night", { active = false }) end

local function refreshAll(done)
	store.fetch("d_disp", { "display", "status", "--json" }, done)
	store.fetch("d_bri", { "display", "brightness", "--json" })
	store.fetch("d_ebri", { "display", "brightness", "status", "--json" })
	store.fetch("d_night", { "nightshift", "status", "--json" })
end

local function after() return function(done) refreshAll(done) end end

-- ---- "Keep these settings?" ----
local KEEP_MS = 15000
local keepDeadline = nil
local lastKeepSec = nil

-- Ends the countdown; revert = true goes back to the settings before the last change.
local function endKeep(revert)
	keepDeadline = nil
	lastKeepSec = nil
	if revert then store.apply("disp.revert", { "display", "revert" }, after()) end
	render()
end

-- Like set, for a change that can leave a screen unreadable: starts the countdown once it worked.
local function setKeep(key, args)
	store.apply("disp." .. key, args, function(done)
		keepDeadline = noctalia.nowMs() + KEEP_MS
		refreshAll(done)
	end)
end

local function keepBar()
	if keepDeadline == nil then return nil end
	local left = math.max(0, math.ceil((keepDeadline - noctalia.nowMs()) / 1000))
	return ui.row({ gap = 10, align = "center", paddingH = 14, paddingV = 10, radius = 14, fill = "primary/0.16" }, {
		ui.glyph({ name = "clock", size = 18, color = "primary" }),
		ui.column({ gap = 1, flexGrow = 1 }, {
			ui.label({ text = "Keep these settings?", fontSize = 13, fontWeight = "bold", maxLines = 1 }),
			ui.label({ text = "Going back in " .. tostring(left) .. " s", fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}),
		kit.pill("dkeep", "check", "Keep", function() endKeep(false) end, "primary"),
		kit.pill("dkrev", "arrow-back-up", "Revert", function() endKeep(true) end),
	})
end

-- The screen shown: the one picked, else the focused one, else the first.
local function selected()
	local ms = status().monitors or {}
	local want = store.get("dp_mon")
	local pick = nil
	for _, m in ipairs(ms) do
		if m.name == want then pick = m end
		if pick == nil and m.focused == true and want == nil then pick = m end
	end
	return pick or ms[1], ms
end

local function glyphFor(m) return m.internal == true and "device-laptop" or "device-desktop" end

local function arrangement(sel, ms)
	local boxes = {}
	for i, m in ipairs(ms) do
		local on = sel ~= nil and sel.name == m.name
		local w = (m.logical and m.logical.width) or m.width or 1920
		table.insert(boxes, ui.column({ key = "mon-" .. m.name, flexGrow = math.max(1, math.floor(w / 1280)), height = 46, radius = 8, align = "center", justify = "center", gap = 2,
			fill = on and "primary" or "on_surface/0.12", onClick = function() store.set("dp_mon", m.name) end }, {
			ui.glyph({ name = glyphFor(m), size = 16, color = on and "on_primary" or "on_surface" }),
			ui.label({ text = tostring(i), fontSize = 10, fontWeight = "bold", color = on and "on_primary" or "on_surface" }),
		}))
	end
	return ui.row({ gap = 6, align = "end", paddingV = 8, paddingH = 10, radius = 16, fill = "on_surface/0.05" }, boxes)
end

-- ---- the Arrangement tab: screens as boxes to drag onto strips beside, above or below another one (`display arrange NAME right-of|left-of|above|below OTHER`) ----

local function act(key, args) store.apply("disp." .. key, args, after()) end
local function nm(m) return m.internal == true and "Laptop" or tostring(m.name) end
local function lw(m) return (m.logical and m.logical.width) or m.width or 1920 end
local function lh(m) return (m.logical and m.logical.height) or m.height or 1080 end

-- Screens sorted left to right, grouped in columns (screens stacked above each other share a column).
local function columns(ms)
	local list = {}
	for _, m in ipairs(ms) do table.insert(list, m) end
	table.sort(list, function(a, b)
		if (a.x or 0) == (b.x or 0) then return (a.y or 0) < (b.y or 0) end
		return (a.x or 0) < (b.x or 0)
	end)
	local out = {}
	for _, m in ipairs(list) do
		local g = out[#out]
		if g ~= nil and math.abs(g.x - (m.x or 0)) < lw(m) * 0.25 then
			table.insert(g.items, m)
		else
			table.insert(out, { x = m.x or 0, items = { m } })
		end
	end
	return out
end

local function move(name, value)
	local side, ref = tostring(value):match("^([%a-]+)|(.+)$")
	if side == nil or ref == nil or tostring(name) == ref then return end
	store.quiet("dp_mon", tostring(name))
	act("arr" .. tostring(name), { "display", "arrange", tostring(name), side, ref })
end

local function strip(key, value, horizontal, size)
	return ui.dropZone({ key = key, value = value, accepts = { "mon" }, onDrop = function(payload, v) move(payload, v) end }, {
		ui.column({ width = horizontal and size or 14, height = horizontal and 14 or size, radius = 6, fill = "primary/0.14" }, {}),
	})
end

local function monCard(m, sel, k)
	local on = sel ~= nil and sel.name == m.name
	local off = m.disabled == true
	return ui.dragSource({ key = "drag-" .. m.name, payload = tostring(m.name), dragType = "mon", onClick = function() store.set("dp_mon", m.name) end }, {
		ui.column({ key = "mon-" .. m.name, width = math.max(80, math.floor(lw(m) * k)), height = math.max(52, math.floor(lh(m) * k)), radius = 8, align = "center", justify = "center", gap = 2,
			fill = on and "primary" or "on_surface/0.14", opacity = off and 0.45 or 1 }, {
			ui.glyph({ name = glyphFor(m), size = 16, color = on and "on_primary" or "on_surface" }),
			ui.label({ text = nm(m), fontSize = 11, fontWeight = "semibold", color = on and "on_primary" or "on_surface", maxLines = 1 }),
			ui.label({ text = off and "off" or (m.width .. "x" .. m.height), fontSize = 9, color = on and "on_primary" or "on_surface_variant", maxLines = 1 }),
		}),
	})
end

local function arrangeTab(sel, ms)
	local widest = 1
	for _, m in ipairs(ms) do widest = math.max(widest, lw(m)) end
	local k = 150 / widest
	local cols = columns(ms)
	local row = {}
	local many = #ms > 1
	if many then table.insert(row, strip("s-left", "left-of|" .. tostring(cols[1].items[1].name), false, 70)) end
	for gi, g in ipairs(cols) do
		local col = {}
		for mi, m in ipairs(g.items) do
			-- one strip between two stacked screens is enough: it is the first one's "below"
			if many and mi == 1 then table.insert(col, strip("s-above-" .. m.name, "above|" .. tostring(m.name), true, 80)) end
			table.insert(col, monCard(m, sel, k))
			if many then table.insert(col, strip("s-below-" .. m.name, "below|" .. tostring(m.name), true, 80)) end
		end
		table.insert(row, ui.column({ gap = 3, align = "center", justify = "center" }, col))
		if many then table.insert(row, strip("s-right-" .. gi, "right-of|" .. tostring(g.items[#g.items].name), false, 70)) end
	end
	local body = {
		ui.column({ gap = 8, paddingV = 14, paddingH = 8, align = "center", fill = "on_surface/0.05", radius = 16 }, {
			ui.row({ gap = 4, align = "center", justify = "center" }, row),
			ui.label({ text = many and "Drag a screen onto a highlighted strip to place it there." or "Only one screen is connected.", fontSize = 10, color = "on_surface_variant" }),
		}),
	}
	if many and sel ~= nil then
		-- the same move by clicks, for a screen that is picked: left of, right of, above or below the next one
		local refName = store.get("dp_ref")
		local target = nil
		for _, m in ipairs(ms) do
			if m.name ~= sel.name and (target == nil or m.name == refName) then target = m end
		end
		table.insert(body, kit.section("Place " .. nm(sel)))
		if #ms > 2 then
			local refs = {}
			for _, m in ipairs(ms) do
				if m.name ~= sel.name then
					table.insert(refs, kit.pill("ref-" .. m.name, glyphFor(m), nm(m), function() store.set("dp_ref", m.name) end, m.name == target.name and "primary" or nil))
				end
			end
			table.insert(body, ui.row({ gap = 6 }, refs))
		end
		local function side(id, text, glyph, v) return kit.pill(id, glyph, text, function() move(sel.name, v .. "|" .. target.name) end) end
		table.insert(body, ui.row({ gap = 6 }, {
			side("mv-left", "Left", "arrow-left", "left-of"), side("mv-right", "Right", "arrow-right", "right-of"),
			side("mv-above", "Above", "arrow-up", "above"), side("mv-below", "Below", "arrow-down", "below"),
		}))
	end
	return body
end

local function pickRow(label, prefix, options, current, onPick)
	local pills = {}
	for _, o in ipairs(options) do
		table.insert(pills, kit.pill(prefix .. o[1], nil, o[2], function() onPick(o[1]) end, tostring(current) == tostring(o[1]) and "primary" or nil))
	end
	return ui.column({ gap = 6 }, { ui.label({ text = string.upper(label), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }), ui.row({ gap = 6 }, pills) })
end

local function fmt(n)
	local v = math.floor((tonumber(n) or 0) * 100 + 0.5) / 100
	return (v == math.floor(v)) and tostring(math.floor(v)) or tostring(v)
end

-- The refresh rates the screen offers at its current resolution (at most 4, highest last).
local function refreshOptions(m)
	local seen, out = {}, {}
	for _, md in ipairs(m.modes or {}) do
		if md.width == m.width and md.height == m.height and not seen[md.refresh] then
			seen[md.refresh] = true
			table.insert(out, md)
		end
	end
	table.sort(out, function(a, b) return a.refresh < b.refresh end)
	while #out > 4 do table.remove(out, 1) end
	return out
end

local function resolutionOptions(m)
	local seen, out = {}, {}
	for _, md in ipairs(m.modes or {}) do
		local key = md.width .. "x" .. md.height
		if not seen[key] then
			seen[key] = md
			table.insert(out, md)
		end
	end
	table.sort(out, function(a, b) return a.width * a.height > b.width * b.height end)
	while #out > 4 do table.remove(out) end
	return out
end

local function set(key, args) store.apply("disp." .. key, args, after()) end

-- The brightness of a screen in percent: the laptop panel's, or the external screen's DDC value; nil when it has none.
local function currentBrightness(m)
	if m.internal == true then return tonumber(brightness().percent) end
	for _, e in ipairs(extBrightness().monitors or {}) do
		if e.name == m.name then return tonumber(e.percent) end
	end
	return nil
end

local function brightnessRow(m)
	local value, args = nil, nil
	if m.internal == true then
		value = tonumber(brightness().percent)
		args = function(v) return { "display", "brightness", "set", tostring(v) } end
	else
		for _, e in ipairs(extBrightness().monitors or {}) do
			if e.name == m.name then value = tonumber(e.percent) end
		end
		args = function(v) return { "display", "brightness", m.name, "set", tostring(v) } end
	end
	if value == nil then
		return ui.label({ text = "This screen has no brightness control here. Use its own buttons.", fontSize = 11, color = "on_surface_variant" })
	end
	return kit.sliderRow({ key = "bri-" .. m.name, glyph = "sun", label = "Brightness", value = value, min = 0, max = 100, step = 1, suffix = "%", onChange = function(v) set("bri" .. m.name, args(math.floor(v + 0.5))) end })
end

-- Scale: a stepper, 25 percent a step (50 to 300).
local function scaleSet(m, pct)
	pct = math.max(50, math.min(300, pct))
	setKeep("scale" .. m.name, { "display", "scale", m.name, fmt(pct / 100) })
end

local function scaleRow(m)
	local pct = math.floor((tonumber(m.scale) or 1) * 100 + 0.5)
	return ui.column({ gap = 6 }, {
		ui.label({ text = string.upper("Scale"), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		ui.row({ gap = 10, align = "center", justify = "center", paddingV = 6, radius = 14, fill = "on_surface/0.05" }, {
			kit.pill("dscm", "minus", "", function() scaleSet(m, pct - 25) end),
			ui.label({ text = tostring(pct) .. "%", fontSize = 20, fontWeight = "bold" }),
			kit.pill("dscp", "plus", "", function() scaleSet(m, pct + 25) end),
		}),
	})
end

-- Every resolution the screen offers (one row per size, biggest first).
local function resolutionRow(m)
	local seen, opts = {}, {}
	local list = {}
	for _, md in ipairs(m.modes or {}) do table.insert(list, md) end
	table.sort(list, function(a, b) return a.width * a.height > b.width * b.height end)
	for _, md in ipairs(list) do
		local key = md.width .. "x" .. md.height
		if not seen[key] then
			seen[key] = true
			table.insert(opts, { key, md.width .. " x " .. md.height })
		end
	end
	return kit.dropdown({ key = "dres", label = "RESOLUTION", value = m.width .. "x" .. m.height, options = opts, open = store.get("dp_res") == "1",
		onToggle = function(o) store.set("dp_res", o and "1" or "0") end,
		onSelect = function(id) setKeep("mode" .. m.name, { "display", "mode", m.name, tostring(id) }) end })
end

local function moreSection(m)
	local open = store.get("dp_more") == "1"
	local head = kit.section("More", kit.pill("dpmore", open and "chevron-up" or "chevron-down", open and "Hide" or "Show", function() store.set("dp_more", open and "0" or "1") end))
	if not open then return { head } end
	local out = { head }
	table.insert(out, kit.toggleRow({ label = "Variable refresh rate", checked = m.vrr == true, onChange = function(v) set("vrr" .. m.name, { "display", "vrr", m.name, v and "on" or "off" }) end }))
	if m.supports_hdr == true then
		table.insert(out, kit.toggleRow({ label = "HDR", hint = "Automatic follows the content", checked = m.hdr == true, onChange = function(v) set("hdr" .. m.name, { "display", "hdr", m.name, v and "on" or "off" }) end }))
	end
	-- the laptop panel can be turned off while another screen is on (`display laptop on|off`); it starts the keep countdown
	local n = store.str(m.name, "")
	if (m.internal == true or string.sub(n, 1, 3) == "eDP" or string.sub(n, 1, 4) == "LVDS") and #(status().monitors or {}) > 1 then
		table.insert(out, kit.toggleRow({ label = "Laptop screen", hint = "Turn it off to use only the other screens", checked = m.disabled ~= true, onChange = function(v) setKeep("laptop", { "display", "laptop", v and "on" or "off" }) end }))
	end
	return out
end

-- The Night light tab: on or off, when it runs and how warm.
local function nightTab()
	local n = night()
	local on = n.active == true
	local sched = store.str(n.schedule, "sun")
	local out = {
		kit.toggleRow({ label = "Night light", hint = on and "Warm colors are on" or "Off", checked = on, onChange = function(v) store.apply("disp.night", { "nightshift", v and "on" or "off" }, after()) end }),
		pickRow("Schedule", "dns", { { "sun", "Sunset to sunrise" }, { "custom", "Custom hours" }, { "always", "Always on" } }, sched, function(v)
			if v == "custom" then store.set("dp_hours", "1") else store.set("dp_hours", "0") end
			if v ~= "custom" then store.apply("disp.nsch", { "nightshift", "schedule", v }, after()) end
		end),
	}
	if sched == "custom" or store.get("dp_hours") == "1" then
		local from, to = store.str(n.from, "20:00"), store.str(n.to, "07:00")
		local function apply() store.apply("disp.nsch", { "nightshift", "schedule", store.str(store.get("dp_from"), from) .. "-" .. store.str(store.get("dp_to"), to) }, after()) end
		table.insert(out, ui.row({ gap = 8, align = "center" }, {
			ui.label({ text = "From", fontSize = 12 }),
			ui.input({ key = "dnfrom", value = store.str(store.get("dp_from"), from), placeholder = "20:00", controlSize = "sm", flexGrow = 1, onChange = function(v) store.quiet("dp_from", tostring(v)) end, onSubmit = apply }),
			ui.label({ text = "to", fontSize = 12 }),
			ui.input({ key = "dnto", value = store.str(store.get("dp_to"), to), placeholder = "07:00", controlSize = "sm", flexGrow = 1, onChange = function(v) store.quiet("dp_to", tostring(v)) end, onSubmit = apply }),
			kit.pill("dnset", "check", "Set", apply, "primary"),
		}))
	end
	local kelvin = tonumber(n.temperature) or 3500
	table.insert(out, kit.sliderRow({ key = "dntemp", glyph = "temperature", label = "Warmth (lower is warmer)", value = kelvin, min = 2500, max = 5500, step = 100, suffix = " K", onChange = function(v) store.apply("disp.ntemp", { "nightshift", "temp", tostring(math.floor(v + 0.5)) }, after()) end }))
	return out
end

local function footer(ms)
	local foot = {}
	if #ms > 1 then
		-- the one click layouts: Laptop only and External only show when one of the screens is a laptop panel (eDP or LVDS)
		local laptop = false
		for _, m in ipairs(ms) do
			local n = store.str(m.name, "")
			if m.internal == true or string.sub(n, 1, 3) == "eDP" or string.sub(n, 1, 4) == "LVDS" then laptop = true end
		end
		if laptop then table.insert(foot, kit.pill("dlap", "device-laptop", "Laptop only", function() setKeep("layout", { "display", "layout", "laptop" }) end)) end
		table.insert(foot, kit.pill("dmir", "copy", "Mirror", function() set("layout", { "display", "layout", "mirror" }) end))
		table.insert(foot, kit.pill("dext", "arrows-maximize", "Extend", function() set("layout", { "display", "layout", "extend" }) end, "primary"))
		if laptop then table.insert(foot, kit.pill("dexto", "device-desktop", "External only", function() setKeep("layout", { "display", "layout", "external" }) end)) end
	end
	table.insert(foot, kit.pill("drev", "arrow-back-up", "Revert", function() set("revert", { "display", "revert" }) end))
	return { ui.separator({}), ui.row({ gap = 8, justify = "center" }, foot) }
end

-- ---- Cast ----
local castBusy = nil -- what is running, nil when nothing

local function castData() return store.data("d_cast", nil) end
local function refreshCast() store.fetch("d_cast", { "cast", "list", "--json" }, nil, 60000) end

-- Runs `bxos cast ARGS` (Play a file waits for the file chooser, so the timeout is long) and toasts a failure.
local function castRun(label, args, after)
	if castBusy ~= nil then return end
	castBusy = label
	render()
	local argv = { "cast" }
	for _, a in ipairs(args) do table.insert(argv, a) end
	bxos.run(argv, function(ok, msg)
		castBusy = nil
		if not ok then store.toast(label .. ": " .. (msg ~= "" and msg or "did not work"), "alert-circle", 8) end
		if after ~= nil then after() end
		render()
	end, 600000)
end

local function installNote(row)
	if row == nil or row.installed == true then return nil end
	return ui.label({ text = store.str(row.tool) .. " is not installed. Install " .. store.str(row.install), fontSize = 10, color = "on_surface_variant", maxLines = 3 })
end

local function deviceRow(cast, d)
	local isCast = store.str(d.kind) == "chromecast"
	local tool = cast.tools ~= nil and (isCast and cast.tools.chromecast or cast.tools.airplay) or nil
	local usable = castBusy == nil and (tool == nil or tool.installed == true)
	local name = store.str(d.name)
	local sub = store.str(d.label) .. (store.str(d.model) ~= "" and ("  ·  " .. store.str(d.model)) or "") .. "  ·  " .. store.str(d.address)
	if not isCast then sub = sub .. "  ·  plays files, cannot mirror the screen" end
	return kit.listRow({ key = "cdev-" .. name, glyph = isCast and "cast" or "brand-apple", title = name, sub = sub, trailing = ui.row({ gap = 4, align = "center" }, {
		kit.pill("cplay-" .. name, "player-play", "Play a file", function() if usable then castRun("Play on " .. name, { "play", "--to=" .. name }) end end),
		kit.pill("cstop-" .. name, "player-stop", "Stop", function() if usable then castRun("Stop on " .. name, { "stop", "--to=" .. name }) end end),
	}) })
end

local function castTab()
	local cast = castData()
	if cast == nil then
		local err = store.error("d_cast")
		return { ui.label({ text = err ~= "" and err or "Looking for TVs…", fontSize = 12, color = err ~= "" and "error" or "on_surface_variant", maxLines = 3 }) }
	end
	local kids = {}
	local present = cast.tools ~= nil and cast.tools.present or nil
	table.insert(kids, kit.section("Show this screen on a TV"))
	table.insert(kids, kit.listRow({ key = "cpresent", glyph = "screen-share", title = "Present", sub = "Opens GNOME Network Displays: pick your Chromecast or Miracast TV there", trailing = kit.pill("cpres", "screen-share", "Present", function()
		if castBusy == nil and (present == nil or present.installed == true) then castRun("Present", { "present" }) end
	end, "primary") }))
	local note = installNote(present)
	if note ~= nil then table.insert(kids, note) end
	table.insert(kids, kit.section("TVs and Apple TVs on this network", kit.pill("cscan", "refresh", "Look again", refreshCast)))
	local devs = cast.devices or {}
	if #devs == 0 then
		local dis = cast.tools ~= nil and cast.tools.discover or nil
		table.insert(kids, ui.label({ text = (dis ~= nil and dis.installed ~= true) and "avahi-browse is not installed, so TVs cannot be found (install avahi and start avahi-daemon)." or "No TV or Apple TV was found on this network.", fontSize = 12, color = "on_surface_variant", maxLines = 3 }))
	end
	local anyCast, anyAir = false, false
	for _, d in ipairs(devs) do
		table.insert(kids, deviceRow(cast, d))
		if store.str(d.kind) == "chromecast" then anyCast = true else anyAir = true end
	end
	for _, n in ipairs({ anyCast and installNote(cast.tools ~= nil and cast.tools.chromecast or nil) or nil, anyAir and installNote(cast.tools ~= nil and cast.tools.airplay or nil) or nil }) do
		if n ~= nil then table.insert(kids, n) end
	end
	table.insert(kids, kit.section("Show your iPhone, iPad or Mac on this computer"))
	local rec = cast.receive ~= nil and store.str(cast.receive.airplay) or "unknown"
	table.insert(kids, kit.toggleRow({ label = "AirPlay receiver", hint = "This computer shows as BxOS in Screen Mirroring on your Apple devices", checked = rec == "on", onChange = function(v)
		castRun("AirPlay receiver", { "receive", v and "on" or "off" }, refreshCast)
	end }))
	table.insert(kids, ui.label({ text = "Google Cast from a phone or tablet to this computer is not possible yet: no Linux program receives it.", fontSize = 10, color = "on_surface_variant", maxLines = 3 }))
	if castBusy ~= nil then table.insert(kids, ui.label({ text = castBusy .. "…", fontSize = 11, color = "primary", maxLines = 1 })) end
	return kids
end

local TABS = { { "screens", "Screens", "device-desktop" }, { "arrange", "Arrangement", "layout-grid" }, { "night", "Night light", "moon" }, { "cast", "Cast", "cast" } }

local function selectTab(id)
	if id == "cast" and castData() == nil then refreshCast() end
	store.set("dp_tab", id)
end

function render()
	local m, ms = selected()
	local tab = store.str(store.get("dp_tab"), "screens")
	local tabs = top.row("display", kit.tabRow({ tabs = TABS, current = tab, onSelect = selectTab }))
	if tab == "cast" then
		panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { tabs, ui.scroll({ flexGrow = 1, gap = 12 }, castTab()) }))
		return
	end
	if m == nil then
		panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, {
			tabs,
			ui.label({ text = "No screens found. Display settings need Hyprland.", fontSize = 13, color = "on_surface_variant", maxLines = 3 }),
		}))
		return
	end
	local frame = { tabs }
	local kb = keepBar()
	if kb ~= nil then table.insert(frame, kb) end
	local body
	if tab == "arrange" then
		body = arrangeTab(m, ms)
	elseif tab == "night" then
		body = nightTab()
	else
		body = {
			kit.header({ glyph = glyphFor(m), title = m.description ~= "" and m.description or m.name, caption = m.name .. "  " .. m.width .. "x" .. m.height .. " at " .. fmt(m.refresh) .. " Hz", stat = currentBrightness(m) or "", statLabel = currentBrightness(m) and "brightness" or "" }),
		}
		if #ms > 1 then table.insert(body, arrangement(m, ms)) end
		table.insert(body, kit.section("Screen", kit.pill("dident", "eye", "Identify", function() store.apply("disp.ident", { "display", "identify" }, nil) end)))
		table.insert(body, brightnessRow(m))
		table.insert(body, resolutionRow(m))
		table.insert(body, pickRow("Rotation", "drot", { { 0, "Normal" }, { 90, "90" }, { 180, "180" }, { 270, "270" } }, m.rotation or 0, function(v) setKeep("rot" .. m.name, { "display", "rotate", m.name, tostring(v) }) end))
		table.insert(body, scaleRow(m))
		local hz = {}
		for _, md in ipairs(refreshOptions(m)) do table.insert(hz, { md.value, fmt(md.refresh) .. " Hz" }) end
		if #hz > 1 then
			table.insert(body, pickRow("Refresh", "dhz", hz, m.current, function(v) setKeep("hz" .. m.name, { "display", "mode", m.name, tostring(v) }) end))
		end
		for _, n in ipairs(moreSection(m)) do table.insert(body, n) end
	end
	table.insert(frame, ui.scroll({ flexGrow = 1, gap = 16 }, body))
	for _, f in ipairs(footer(ms)) do table.insert(frame, f) end
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, frame))
end

function update()
	if keepDeadline ~= nil then
		-- the countdown: redraw each second, and go back when it runs out
		if noctalia.nowMs() >= keepDeadline then
			endKeep(true)
			return
		end
		local sec = math.ceil((keepDeadline - noctalia.nowMs()) / 1000)
		if sec ~= lastKeepSec then
			lastKeepSec = sec
			render()
		end
	end
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(context)
	kit.frostOn("connect:display")
	panel.setWantsSecondTicks(true)
	-- a context opens a tab: screens, arrange, night or cast
	local want = type(context) == "string" and noctalia.string.trim(context) or ""
	for _, t in ipairs(TABS) do
		if t[1] == want then store.quiet("dp_tab", want) end
	end
	render()
	refreshAll()
	if store.str(store.get("dp_tab"), "screens") == "cast" then refreshCast() end
end

function onClose()
	kit.frostOff("connect:display")
	-- closing the panel without an answer counts as Revert
	if keepDeadline ~= nil then endKeep(true) end
	panel.setWantsSecondTicks(false)
end
