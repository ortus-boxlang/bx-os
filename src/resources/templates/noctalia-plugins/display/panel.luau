--!nonstrict
-- BxOS Displays: two tabs in one window.
--
-- Screens: one click layouts (Laptop only, Extend, Mirror, External only: `display layout`), your screens drawn in a row (stacked screens in a column)
-- with thin drop strips between and around them: drag a screen onto a strip to put it there (`display arrange NAME right-of|left-of|above|below
-- OTHER`; Noctalia has drag and drop on strips, not free moving). For the selected screen: Looks like (the scale, `display scale`), resolution and
-- refresh rate (`display mode`, from the modes the screen offers), rotation (`display rotate`), brightness (the laptop panel, `display brightness`)
-- and the laptop panel switch (`display laptop on|off`). A change that can leave a screen unreadable starts "Keep these settings?" with a 15 second
-- countdown; Keep ends it, Revert or no answer runs `display revert`.
--
-- Cast: the TVs found (`cast list`), Present (opens GNOME Network Displays), Play a file (the system file chooser, then `cast play FILE --to=NAME`),
-- Stop, and the AirPlay receive switch (`cast receive on|off`). A missing tool shows how to install it.
-- Colors are palette roles only: green (primary) means selected or on.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local str = kit.str
local KEEP_MS = 15000
local SCALES = { 1, 1.25, 1.5, 1.75, 2, 2.5, 3 }

local page = "screens"
local D = nil -- the answer of `display list`
local loadError = nil
local selected = nil -- the selected screen's name
local arrangeRef = nil -- the screen the buttons place the selected one next to (with more than two screens)
local brightness = nil -- percent of the laptop panel, nil when there is none
local externalBrightness = {} -- DDC brightness by external connector name
local scaleDraft = nil -- the scale while the Looks like slider is being dragged
local nightshift = nil -- true when the global night-light service is active
local cast = nil -- the answer of `cast list`
local castError = nil
local busy = nil -- text of what is running
local errorText = nil
local keepDeadline = nil -- when "Keep these settings?" ends, in ms
local closeButton = true
local brightnessLabel = nil

local render

-- ---- reading ----

local function fetch()
	bxos.json({ "display", "list", "--json" }, function(data, err)
		if err ~= nil then
			loadError = err
		else
			loadError = nil
			D = data
			scaleDraft = nil
			local found = false
			for _, m in ipairs(D.monitors or {}) do
				if str(m.name) == selected then
					found = true
				end
			end
			if not found then
				selected = nil
				for _, m in ipairs(D.monitors or {}) do
					if m.focused == true and selected == nil then
						selected = str(m.name)
					end
				end
				if selected == nil and D.monitors ~= nil and D.monitors[1] ~= nil then
					selected = str(D.monitors[1].name)
				end
			end
		end
		render()
	end, 30000)
	bxos.json({ "display", "brightness", "--json" }, function(data, err)
		brightness = (err == nil and type(data) == "table") and data.percent or nil
		render()
	end)
	bxos.json({ "display", "brightness", "status", "--json" }, function(data, err)
		externalBrightness = {}
		if err == nil and type(data) == "table" and type(data.monitors) == "table" then
			for _, monitor in ipairs(data.monitors) do
				externalBrightness[str(monitor.name)] = tonumber(monitor.percent)
			end
		end
		render()
	end)
	bxos.json({ "nightshift", "status", "--json" }, function(data, err)
		nightshift = err == nil and data.active == true or nil
		render()
	end)
end

local function fetchCast()
	bxos.json({ "cast", "list", "--json" }, function(data, err)
		if err ~= nil then
			castError = err
		else
			castError = nil
			cast = data
		end
		render()
	end, 60000)
end

local function monitors()
	return (D ~= nil and D.monitors) or {}
end

local function selectedMonitor()
	for _, m in ipairs(monitors()) do
		if str(m.name) == selected then
			return m
		end
	end
	return nil
end

local function externalScreenOn()
	for _, screen in ipairs(monitors()) do
		if screen.internal ~= true and screen.disabled ~= true then
			return true
		end
	end
	return false
end

-- the layout the screens are in now: laptop | extend | mirror | external
local function currentLayout()
	local ms = monitors()
	local mirror = D ~= nil and D.saved ~= nil and D.saved.mirror ~= nil and D.saved.mirror.on == true
	if mirror then
		return "mirror"
	end
	local inner, outer, innerOff, outerOff = 0, 0, 0, 0
	for _, m in ipairs(ms) do
		if m.internal == true then
			inner = inner + 1
			if m.disabled == true then
				innerOff = innerOff + 1
			end
		else
			outer = outer + 1
			if m.disabled == true then
				outerOff = outerOff + 1
			end
		end
	end
	if outer > 0 and outerOff == outer then
		return "laptop"
	end
	if inner > 0 and innerOff == inner and outer > 0 then
		return "external"
	end
	return "extend"
end

-- ---- acting ----

local function startKeep()
	keepDeadline = noctalia.nowMs() + KEEP_MS
end

local function revert()
	keepDeadline = nil
	busy = "Going back…"
	render()
	bxos.run({ "display", "revert", "--yes" }, function(ok, msg)
		busy = nil
		if not ok then
			errorText = msg ~= "" and msg or "Could not go back"
		end
		fetch()
	end, 60000)
end

-- Runs `bxos display ARGS`; keep = true starts the "Keep these settings?" countdown when it worked.
local function act(label, args, keep)
	if busy ~= nil then
		return
	end
	busy = label
	errorText = nil
	render()
	local argv = { "display" }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--yes")
	bxos.run(argv, function(ok, msg)
		busy = nil
		if ok then
			if keep then
				startKeep()
			end
		else
			errorText = label .. ": " .. (msg ~= "" and msg or "failed")
		end
		fetch()
	end, 60000)
end

local function nightshiftAct(value)
	if busy ~= nil or nightshift == nil then
		return
	end
	busy = "Night Light"
	render()
	bxos.run({ "nightshift", value and "on" or "off" }, function(ok, msg)
		busy = nil
		if not ok then
			errorText = msg ~= "" and msg or "Night Light failed"
		end
		fetch()
	end, 60000)
end

local function castAct(label, args, after)
	if busy ~= nil then
		return
	end
	busy = label
	errorText = nil
	render()
	local argv = { "cast" }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	bxos.run(argv, function(ok, msg)
		busy = nil
		if not ok then
			errorText = label .. ": " .. (msg ~= "" and msg or "failed")
		end
		if after ~= nil then
			after()
		end
		render()
	end, 600000)
end

-- a screen dropped onto a strip: value is "side|reference screen"
local function dropped(name, value)
	local side, ref = str(value):match("^([%a-]+)|(.+)$")
	if side == nil or ref == nil or str(name) == "" or str(name) == ref then
		return
	end
	selected = str(name)
	act("Moving " .. str(name), { "arrange", str(name), side, ref }, true)
end

-- ---- drawing: small pieces ----

local function label(text, size, color, weight)
	return ui.label({ text = text, fontSize = size or 12, color = color, fontWeight = weight, maxLines = 1 })
end

local function section(title, glyph)
	local text = ui.label({ text = string.upper(title), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" })
	if glyph == nil then
		return text
	end
	return ui.row({ align = "center", gap = 5 }, { ui.glyph({ name = glyph, size = 13, color = "on_surface_variant" }), text })
end

local function chip(key, text, on, enabled, onClick, glyph)
	return ui.button({ key = key, text = text, glyph = glyph, variant = on and "primary" or "outline", selected = on, controlSize = "sm", enabled = enabled, onClick = onClick })
end

local function resText(w, h)
	return tostring(w) .. " × " .. tostring(h)
end

-- thin continuous bar of touching cells; a click on cell i calls onPick(i)
local function cells(prefix, count, filled, onPick, enabled)
	local kids = {}
	for i = 1, count do
		table.insert(kids, ui.column({
			key = prefix .. "-" .. i,
			flexGrow = 1,
			height = 12,
			radius = (i == 1 or i == count) and 5 or 0,
			fill = i <= filled and "primary" or "on_surface/0.12",
			opacity = enabled and 1 or 0.5,
			onClick = function()
				if enabled then
					onPick(i)
				end
			end,
		}, {}))
	end
	return ui.row({ gap = 0 }, kids)
end

-- ---- drawing: the screens ----

local function layoutRow()
	local cur = currentLayout()
	local many = #monitors() > 1
	if not many then
		return nil
	end
	local function mode(id, glyph, text, enabled)
		local on = cur == id
		return ui.column({
			key = "layout-" .. id,
			flexGrow = 1,
			paddingV = 8,
			radius = 14,
			fill = on and "primary/0.18" or "on_surface/0.07",
			align = "center",
			gap = 4,
			opacity = enabled and 1 or 0.45,
			onClick = function()
				if enabled and not on then
					act(text, { "layout", id }, true)
				end
			end,
		}, {
			ui.glyph({ name = glyph, size = 20, color = on and "primary" or "on_surface_variant" }),
			ui.label({ text = text, fontSize = 11, color = on and "on_surface" or "on_surface_variant", maxLines = 1 }),
		})
	end
	return ui.row({ gap = 8 }, {
		mode("laptop", "device-laptop", "Laptop only", many),
		mode("extend", "layout-columns", "Extend", many),
		mode("mirror", "copy", "Mirror", many),
		mode("external", "device-desktop", "External only", many),
	})
end

-- groups the screens into columns: screens at about the same x are stacked
local function groups()
	local list = {}
	for _, m in ipairs(monitors()) do
		table.insert(list, m)
	end
	table.sort(list, function(a, b)
		if a.x == b.x then
			return a.y < b.y
		end
		return a.x < b.x
	end)
	local out = {}
	for _, m in ipairs(list) do
		local g = out[#out]
		local w = (m.logical ~= nil and m.logical.width or m.width) or 1
		if g ~= nil and math.abs(g.x - m.x) < w * 0.25 then
			table.insert(g.items, m)
		else
			table.insert(out, { x = m.x, items = { m } })
		end
	end
	return out
end

local function strip(key, value, horizontal, size)
	return ui.dropZone({ key = key, value = value, accepts = { "mon" }, onDrop = function(payload, v)
		dropped(payload, v)
	end }, {
		ui.column({ width = horizontal and size or 12, height = horizontal and 12 or size, radius = 5, fill = "on_surface/0.07" }, {}),
	})
end

local function card(m, k)
	local lw = (m.logical ~= nil and m.logical.width or m.width) or 1920
	local lh = (m.logical ~= nil and m.logical.height or m.height) or 1080
	local w = math.max(70, math.floor(lw * k))
	local h = math.max(44, math.floor(lh * k))
	local on = str(m.name) == selected
	local off = m.disabled == true
	return ui.dragSource({ key = "drag-" .. str(m.name), payload = str(m.name), dragType = "mon", onClick = function()
		selected = str(m.name)
		render()
	end }, {
		ui.column({
			key = "mon-" .. str(m.name),
			width = w,
			height = h,
			radius = 8,
			fill = on and "primary/0.28" or "on_surface/0.12",
			opacity = off and 0.45 or 1,
			align = "center",
			justify = "center",
			gap = 2,
		}, {
			ui.label({ text = m.internal == true and "Laptop" or str(m.name), fontSize = 11, fontWeight = "semibold", color = on and "on_surface" or "on_surface_variant", maxLines = 1 }),
			ui.label({ text = off and "off" or resText(m.width, m.height), fontSize = 9, color = "on_surface_variant", maxLines = 1 }),
		}),
	})
end

local function canvas()
	local ms = monitors()
	if #ms == 0 then
		return ui.column({ paddingV = 22, align = "center", gap = 6 }, {
			ui.glyph({ name = "device-desktop-off", size = 24, color = "on_surface_variant" }),
			ui.label({ text = loadError ~= nil and loadError or "No screens were read. This works from inside the BxOS shell.", fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 3 }),
		})
	end
	local widest = 1
	for _, m in ipairs(ms) do
		local lw = (m.logical ~= nil and m.logical.width or m.width) or 1
		if lw > widest then
			widest = lw
		end
	end
	local k = 120 / widest
	local g = groups()
	local row = {}
	if #ms > 1 then
		local first = g[1].items[1]
		table.insert(row, strip("s-left", "left-of|" .. str(first.name), false, 64))
	end
	for gi, grp in ipairs(g) do
		local col = {}
		for _, m in ipairs(grp.items) do
			if #ms > 1 then
				table.insert(col, strip("s-above-" .. str(m.name), "above|" .. str(m.name), true, 70))
			end
			table.insert(col, card(m, k))
			if #ms > 1 then
				table.insert(col, strip("s-below-" .. str(m.name), "below|" .. str(m.name), true, 70))
			end
		end
		table.insert(row, ui.column({ gap = 2, align = "center", justify = "center" }, col))
		if #ms > 1 then
			table.insert(row, strip("s-right-" .. gi, "right-of|" .. str(grp.items[#grp.items].name), false, 64))
		end
	end
	-- the same move by clicks, in case dragging does not work: the selected screen goes left of, right of, above or below the next one
	local sides = {}
	if #ms > 1 and selected ~= nil then
		local others = {}
		for _, m in ipairs(ms) do
			if str(m.name) ~= selected then
				table.insert(others, m)
			end
		end
		local target = others[1]
		for _, m in ipairs(others) do
			if str(m.name) == arrangeRef then
				target = m
			end
		end
		if #others > 1 then
			local refs = {}
			for _, m in ipairs(others) do
				table.insert(refs, chip("ref-" .. str(m.name), m.internal == true and "Laptop" or str(m.name), str(m.name) == str(target.name), true, function()
					arrangeRef = str(m.name)
					render()
				end, m.internal == true and "device-laptop" or "device-desktop"))
			end
			table.insert(sides, ui.row({ gap = 6, align = "center", justify = "center" }, { label("Next to", 10, "on_surface_variant"), table.unpack(refs) }))
		end
		local function side(key, text, glyph, value)
			return ui.button({ key = key, text = text, glyph = glyph, variant = "outline", controlSize = "sm", enabled = busy == nil, onClick = function()
				dropped(selected, value .. "|" .. str(target.name))
			end })
		end
		table.insert(sides, ui.row({ gap = 6, align = "center", justify = "center" }, {
			side("mv-left", "Left", "arrow-left", "left-of"),
			side("mv-right", "Right", "arrow-right", "right-of"),
			side("mv-above", "Above", "arrow-up", "above"),
			side("mv-below", "Below", "arrow-down", "below"),
		}))
	end
	return ui.column({ gap = 8, paddingV = 10, paddingH = 6, align = "center", fill = "on_surface/0.04", radius = 14 }, {
		ui.row({ gap = 3, align = "center", justify = "center" }, row),
		ui.column({ gap = 6, align = "center" }, sides),
		ui.label({ text = #ms > 1 and "Click a screen to edit it, or drag it onto a strip to move it." or "Click the screen to edit it.", fontSize = 10, color = "on_surface_variant" }),
	})
end

local function nearestScale(m)
	local best, bestGap = 1, 99
	for i, s in ipairs(SCALES) do
		local gap = math.abs(s - (tonumber(m.scale) or 1))
		if gap < bestGap then
			best, bestGap = i, gap
		end
	end
	return best
end

local function brightnessControl(m, name)
	if m.internal == true and brightness ~= nil then
		return {
			section("Brightness"),
			ui.row({ gap = 10, align = "center", padding = 10, radius = 14, fill = "on_surface/0.07" }, {
				ui.glyph({ name = "sun", size = 16, color = "on_surface_variant" }),
				ui.column({ flexGrow = 1 }, {
					ui.slider({ min = 0, max = 100, step = 1, value = brightness, enabled = busy == nil, onChange = function(value)
						brightness = math.max(0, math.min(100, math.floor((tonumber(value) or brightness) + 0.5)))
						render()
					end, onDragEnd = function()
						act("Brightness", { "brightness", "set", tostring(brightness) }, false)
					end }),
				}),
				ui.label({ text = tostring(brightness) .. "%", fontSize = 11, color = "on_surface_variant" }),
			}),
		}
	end
	if m.internal ~= true and externalBrightness[name] ~= nil then
		local external = externalBrightness[name]
		return {
			section("Brightness", "sun"),
			ui.row({ gap = 10, align = "center", padding = 10, radius = 14, fill = "on_surface/0.07" }, {
				ui.glyph({ name = "sun", size = 16, color = "on_surface_variant" }),
				ui.column({ flexGrow = 1 }, {
					ui.slider({ min = 0, max = 100, step = 1, value = external, enabled = busy == nil, onChange = function(value)
						externalBrightness[name] = math.max(0, math.min(100, math.floor((tonumber(value) or external) + 0.5)))
						render()
					end, onDragEnd = function()
						act("Brightness", { "brightness", name, "set", tostring(externalBrightness[name]) }, false)
					end }),
				}),
				ui.label({ text = tostring(externalBrightness[name]) .. "%", fontSize = 11, color = "on_surface_variant" }),
			}),
		}
	end
	return nil
end

local function detail()
	local m = selectedMonitor()
	if m == nil then
		return ui.label({ text = "Select a screen", fontSize = 12, color = "on_surface_variant" })
	end
	local name = str(m.name)
	local kids = {
		ui.row({ align = "center", gap = 10 }, {
			ui.column({ width = 36, height = 36, radius = 12, fill = "on_surface/0.08", align = "center", justify = "center" }, {
				ui.glyph({ name = m.internal == true and "device-laptop" or "device-desktop", size = 18, color = "on_surface_variant" }),
			}),
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.label({ text = m.internal == true and "Laptop panel" or (str(m.description) ~= "" and str(m.description) or name), fontSize = 15, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = m.disabled == true and "Off" or (str(m.current) ~= "" and str(m.current):gsub("@", " · ") .. " Hz" or ""), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
			}),
		}),
	}
	local brightness = brightnessControl(m, name)
	if brightness ~= nil then
		for _, item in ipairs(brightness) do
			table.insert(kids, item)
		end
	end
	if m.disabled == true then
		table.insert(kids, ui.label({ text = "This screen is turned off.", fontSize = 12, color = "on_surface_variant" }))
	else
		-- Looks like: the scale range leaves room (the screen's logical width stays at least 800).
		local stops = {}
		for _, s in ipairs(SCALES) do
			if m.width / s >= 800 then
				table.insert(stops, s)
			end
		end
		if #stops == 0 then
			stops = { 1 }
		end
		local cur = 1
		for i, s in ipairs(stops) do
			if math.abs(s - (tonumber(m.scale) or 1)) < math.abs(stops[cur] - (tonumber(m.scale) or 1)) then
				cur = i
			end
		end
		local minScale = stops[1]
		local maxScale = stops[#stops]
		local actualScale = scaleDraft or tonumber(m.scale) or stops[cur]
		actualScale = math.max(minScale, math.min(maxScale, actualScale))
		local lw = math.floor(m.width / actualScale + 0.5)
		local lh = math.floor(m.height / actualScale + 0.5)
		table.insert(kids, section("Looks like", "aspect-ratio"))
		table.insert(kids, ui.column({ gap = 6, padding = 12, radius = 16, fill = "on_surface/0.07" }, {
			ui.row({ gap = 8 }, {
				ui.label({ text = "Larger text", fontSize = 10, color = "on_surface_variant", flexGrow = 1 }),
				ui.label({ text = "More space", fontSize = 10, color = "on_surface_variant" }),
			}),
			ui.slider({
				min = minScale,
				max = maxScale,
				step = 0.05,
				value = minScale + maxScale - actualScale,
				enabled = busy == nil,
				onChange = function(value)
					local sliderValue = tonumber(value) or minScale
					scaleDraft = math.floor((minScale + maxScale - sliderValue) * 20 + 0.5) / 20
					render()
				end,
				onDragEnd = function()
					local pick = scaleDraft or actualScale
					act("Scale " .. tostring(pick), { "scale", name, tostring(pick) }, true)
				end,
			}),
			ui.label({ text = resText(lw, lh) .. "  ·  scale " .. tostring(math.floor(actualScale * 100 + 0.5)) .. "%", fontSize = 12, textAlign = "center" }),
		}))
		-- resolution and refresh rate from the modes the screen offers
		local resolutions, rates, seen = {}, {}, {}
		for _, mode in ipairs(m.modes or {}) do
			local key = resText(mode.width, mode.height)
			if not seen[key] then
				seen[key] = true
				table.insert(resolutions, mode)
			end
			if mode.width == m.width and mode.height == m.height then
				table.insert(rates, mode)
			end
		end
		if #resolutions > 1 then
			table.insert(kids, section("Resolution", "device-desktop"))
			local row = {}
			for i, mode in ipairs(resolutions) do
				if i <= 5 then
					table.insert(row, chip("res-" .. i, resText(mode.width, mode.height), mode.width == m.width and mode.height == m.height, busy == nil, function()
						act("Resolution", { "mode", name, str(mode.value) }, true)
					end))
				end
			end
			table.insert(kids, ui.row({ gap = 6 }, row))
		end
		if #rates > 1 then
			table.insert(kids, section("Refresh rate", "clock"))
			local row = {}
			for i, mode in ipairs(rates) do
				if i <= 5 then
					table.insert(row, chip("hz-" .. i, tostring(mode.refresh) .. " Hz", str(mode.value) == str(m.current), busy == nil, function()
						act("Refresh rate", { "mode", name, str(mode.value) }, true)
					end))
				end
			end
			table.insert(kids, ui.row({ gap = 6 }, row))
		end
		table.insert(kids, section("Rotation", "rotate-clockwise"))
		local rot = {}
		for _, deg in ipairs({ 0, 90, 180, 270 }) do
			table.insert(rot, chip("rot-" .. deg, deg == 0 and "Standard" or tostring(deg) .. "°", (tonumber(m.rotation) or 0) == deg, busy == nil, function()
				act("Rotation", { "rotate", name, tostring(deg) }, true)
			end, deg == 0 and "device-desktop" or (deg == 90 and "rotate-clockwise" or (deg == 270 and "rotate" or "rotate-2"))))
		end
		table.insert(kids, ui.row({ gap = 6 }, rot))
		table.insert(kids, section("Adaptive display", "adjustments-horizontal"))
		local vrrCard = ui.row({ flexGrow = 1, align = "center", gap = 8, padding = 10, radius = 12, fill = "on_surface/0.07" }, {
				ui.glyph({ name = "refresh-dot", size = 16, color = "on_surface_variant" }),
				ui.label({ text = "VRR", fontSize = 12, fontWeight = "semibold", flexGrow = 1 }),
				ui.toggle({ checked = tonumber(m.vrr) == 1 or m.vrr == true, enabled = busy == nil, onChange = function(v)
					local value = (v == true or v == "true") and "on" or "off"
					act("VRR", { "vrr", name, value }, true)
				end }),
		})
		local hdrCard = (m.supports_hdr == true) and ui.row({ flexGrow = 1, align = "center", gap = 8, padding = 10, radius = 12, fill = "on_surface/0.07" }, {
				ui.glyph({ name = "brightness-up", size = 16, color = "on_surface_variant" }),
				ui.label({ text = "HDR", fontSize = 12, fontWeight = "semibold", flexGrow = 1 }),
				ui.toggle({ checked = tonumber(m.hdr) == 1, enabled = busy == nil, onChange = function(v)
					local value = (v == true or v == "true") and "on" or "off"
					act("HDR", { "hdr", name, value }, true)
				end }),
		}) or ui.row({ flexGrow = 1, align = "center", justify = "center", padding = 10, radius = 12, fill = "on_surface/0.07" }, {
			ui.label({ text = "HDR not reported", fontSize = 10, color = "on_surface_variant" }),
		})
		table.insert(kids, ui.row({ gap = 8 }, { vrrCard, hdrCard }))
	end
	if m.internal == true then
		table.insert(kids, ui.row({ gap = 10, align = "center", padding = 10, radius = 14, fill = "on_surface/0.07" }, {
			ui.glyph({ name = "device-laptop", size = 16, color = "on_surface_variant" }),
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.label({ text = "Laptop panel", fontSize = 12, fontWeight = "semibold" }),
				ui.label({ text = "Turn the built in screen off (an external screen must stay on)", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
			}),
			ui.toggle({ checked = m.disabled ~= true, enabled = busy == nil and (m.disabled == true or externalScreenOn()), tooltip = m.disabled == true or externalScreenOn() and "Turn off the laptop panel" or "Connect an external display before turning off the laptop panel", onChange = function(v)
				act("Laptop panel", { "laptop", v == "true" and "on" or "off" }, true)
			end }),
		}))
	end
	table.insert(kids, section("Color & comfort", "moon-stars"))
	table.insert(kids, ui.row({ gap = 10, align = "center", padding = 10, radius = 14, fill = "on_surface/0.07" }, {
		ui.glyph({ name = "moon-stars", size = 16, color = "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = "Night Light", fontSize = 12, fontWeight = "semibold" }),
			ui.label({ text = "Warmer colors after sunset", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.toggle({ checked = nightshift == true, enabled = busy == nil and nightshift ~= nil, onChange = function(v)
			nightshiftAct(v == true or v == "true")
		end }),
	}))
	return ui.column({ gap = 8 }, kids)
end

local function keepBar()
	if keepDeadline == nil then
		return nil
	end
	local left = math.max(0, math.ceil((keepDeadline - noctalia.nowMs()) / 1000))
	return ui.row({ key = "keep", align = "center", gap = 12, padding = 12, radius = 16, fill = "tertiary/0.18" }, {
		ui.column({ width = 38, height = 38, radius = 19, fill = "tertiary", align = "center", justify = "center" }, {
			ui.label({ text = tostring(left), fontSize = 14, fontWeight = "bold", color = "on_tertiary" }),
		}),
		ui.label({ text = "Keep these display settings? Going back in " .. tostring(left) .. " s", fontSize = 13, flexGrow = 1, maxLines = 2 }),
		ui.button({ glyph = "arrow-back-up", text = "Revert", variant = "outline", controlSize = "sm", onClick = revert }),
		ui.button({ glyph = "check", text = "Keep", variant = "primary", controlSize = "sm", onClick = function()
			keepDeadline = nil
			render()
		end }),
	})
end

local function screensPage()
	if brightnessLabel == nil then
		brightnessLabel = noctalia.getSetting("widget.brightness.show_label") ~= false
	end
	local right = detail()
	local body = ui.column({ gap = 14 }, {
		canvas(),
		right,
	})
	local kids = {}
	local k = keepBar()
	if k ~= nil then
		table.insert(kids, k)
	end
	local layouts = layoutRow()
	if layouts ~= nil then
		table.insert(kids, layouts)
	end
	table.insert(kids, body)
	table.insert(kids, ui.column({ gap = 8, padding = 12, radius = 12, fill = "surface_container" }, {
		ui.label({ text = "BAR LABELS", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		ui.row({ align = "center", gap = 10 }, {
			ui.glyph({ name = "brightness", size = 18, color = "on_surface_variant" }),
			ui.label({ text = "Brightness percentage", fontSize = 12, flexGrow = 1 }),
			ui.toggle({ checked = brightnessLabel, onChange = function(v)
				brightnessLabel = v == true or v == "true"
				noctalia.runAsync({ "noctalia", "msg", "config-set", "widget.brightness.show_label", brightnessLabel and "true" or "false" })
				render()
			end }),
		}),
	}))
	return kids
end

-- ---- drawing: cast ----

local function installNote(row)
	if row == nil or row.installed == true then
		return nil
	end
	return ui.label({ text = str(row.tool) .. " is not installed. Install " .. str(row.install), fontSize = 10, color = "on_surface_variant", maxLines = 3 })
end

local function deviceRow(d)
	local isCast = str(d.kind) == "chromecast"
	local tool = cast ~= nil and cast.tools ~= nil and (isCast and cast.tools.chromecast or cast.tools.airplay) or nil
	local name = str(d.name)
	local sub = str(d.label) .. (str(d.model) ~= "" and ("  ·  " .. str(d.model)) or "") .. "  ·  " .. str(d.address)
	if not isCast then
		sub = sub .. "  ·  plays files, cannot mirror the screen"
	end
	return ui.row({ key = "dev-" .. name, align = "center", gap = 10, paddingH = 12, paddingV = 8, radius = 14, fill = "on_surface/0.07" }, {
		ui.column({ width = 34, height = 34, radius = 11, fill = "on_surface/0.08", align = "center", justify = "center" }, {
			ui.glyph({ name = isCast and "cast" or "brand-apple", size = 18, color = "on_surface_variant" }),
		}),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = name, fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = sub, fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.button({ key = "play-" .. name, glyph = "player-play", text = "Play a file", variant = "outline", controlSize = "sm", enabled = busy == nil and (tool == nil or tool.installed == true), onClick = function()
			castAct("Play on " .. name, { "play", "--to=" .. name }, nil)
		end }),
		ui.button({ key = "stop-" .. name, glyph = "player-stop", variant = "ghost", controlSize = "sm", tooltip = "Stop", enabled = busy == nil and (tool == nil or tool.installed == true), onClick = function()
			castAct("Stop on " .. name, { "stop", "--to=" .. name }, nil)
		end }),
	})
end

local function castPage()
	if cast == nil then
		return { ui.label({ text = castError ~= nil and castError or "Looking for TVs…", fontSize = 12, color = castError ~= nil and "error" or "on_surface_variant", maxLines = 3 }) }
	end
	local kids = {}
	local present = cast.tools ~= nil and cast.tools.present or nil
	table.insert(kids, section("Show this screen on a TV", "screen-share"))
	table.insert(kids, ui.row({ align = "center", gap = 10, padding = 12, radius = 16, fill = "on_surface/0.07" }, {
		ui.glyph({ name = "cast", size = 22, color = "primary" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = "Present", fontSize = 13, fontWeight = "semibold" }),
			ui.label({ text = "Opens GNOME Network Displays: pick your Chromecast or Miracast TV there", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.button({ glyph = "screen-share", text = "Present", variant = "primary", controlSize = "sm", enabled = busy == nil and (present == nil or present.installed == true), onClick = function()
			castAct("Present", { "present" }, nil)
		end }),
	}))
	local note = installNote(present)
	if note ~= nil then
		table.insert(kids, note)
	end
	table.insert(kids, section("TVs and Apple TVs on this network", "device-tv"))
	local devs = cast.devices or {}
	if #devs == 0 then
		local dis = cast.tools ~= nil and cast.tools.discover or nil
		table.insert(kids, ui.label({ text = (dis ~= nil and dis.installed ~= true) and "avahi-browse is not installed, so TVs cannot be found (install avahi and start avahi-daemon)." or "No TV or Apple TV was found on this network.", fontSize = 12, color = "on_surface_variant", maxLines = 3 }))
	end
	for _, d in ipairs(devs) do
		table.insert(kids, deviceRow(d))
	end
	local anyCast, anyAir = false, false
	for _, d in ipairs(devs) do
		if str(d.kind) == "chromecast" then
			anyCast = true
		else
			anyAir = true
		end
	end
	if anyCast then
		local n = installNote(cast.tools ~= nil and cast.tools.chromecast or nil)
		if n ~= nil then
			table.insert(kids, n)
		end
	end
	if anyAir then
		local n = installNote(cast.tools ~= nil and cast.tools.airplay or nil)
		if n ~= nil then
			table.insert(kids, n)
		end
	end
	table.insert(kids, section("Show your iPhone, iPad or Mac on this computer", "brand-apple"))
	local rec = cast.receive ~= nil and str(cast.receive.airplay) or "unknown"
	table.insert(kids, ui.row({ align = "center", gap = 10, padding = 12, radius = 16, fill = "on_surface/0.07" }, {
		ui.glyph({ name = "brand-apple", size = 22, color = "primary" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = "AirPlay receiver", fontSize = 13, fontWeight = "semibold" }),
			ui.label({ text = "This computer shows as BxOS in Screen Mirroring on your Apple devices", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.toggle({ checked = rec == "on", enabled = busy == nil, onChange = function(v)
			castAct("AirPlay receiver", { "receive", v == "true" and "on" or "off" }, fetchCast)
		end }),
	}))
	table.insert(kids, ui.label({ text = "Google Cast from a phone or tablet to this computer is not possible yet: no Linux program receives it.", fontSize = 10, color = "on_surface_variant", maxLines = 3 }))
	return kids
end

-- ---- the window ----

local function view()
	local head = {
		ui.glyph({ name = "device-desktop", size = 20, color = "on_surface_variant" }),
		ui.label({ text = "Displays", fontSize = 17, fontWeight = "bold" }),
		ui.label({ text = busy ~= nil and busy or (D ~= nil and (tostring(#monitors()) .. " connected") or ""), fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
		ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Look again", onClick = function()
			fetch()
			fetchCast()
		end }),
	}
	if closeButton then
		for _, b in ipairs(bxos.windowButtons({ plugin = "bxos/display", panel = "panel" })) do
			table.insert(head, b)
		end
	end
	if closeButton then
		table.insert(head, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	end
	local kids = {
		ui.row({ align = "center", gap = 10 }, head),
		kit.tabRow({
			tabs = { { "screens", "Screens", "device-desktop" }, { "cast", "Cast", "cast" } },
			current = page,
			onSelect = function(id)
				page = id
				if id == "cast" and cast == nil then
					fetchCast()
				end
				render()
			end,
			gap = 6,
		}),
	}
	local body = page == "cast" and castPage() or screensPage()
	local items = {}
	for _, b in ipairs(body) do
		table.insert(items, b)
	end
	if errorText ~= nil then
		table.insert(items, ui.label({ text = errorText, fontSize = 11, color = "error", maxLines = 3 }))
	end
	table.insert(kids, ui.scroll({ flexGrow = 1, gap = 12 }, items))
	return ui.column({ flexGrow = 1, gap = 12, padding = 16, fill = "surface" }, kids)
end

render = function()
	panel.render(view())
end

function onOpen(_context)
	kit.frostOn("display:panel")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	errorText = nil
	busy = nil
	keepDeadline = nil
	page = "screens"
	panel.setWantsSecondTicks(true)
	render()
	fetch()
end

function onClose()
	kit.frostOff("display:panel")
	panel.setWantsSecondTicks(false)
	if keepDeadline ~= nil then
		-- closing the window is no answer: the old layout comes back
		keepDeadline = nil
		bxos.run({ "display", "revert" }, function() end, 60000)
	end
end

function onCloseClicked()
	panel.close()
end

function update()
	if keepDeadline ~= nil then
		if noctalia.nowMs() >= keepDeadline then
			revert()
		else
			render()
		end
	end
end
