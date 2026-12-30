--!nonstrict
-- The Appearance panel: Bar, Island, Dock and Themes. The basic settings of each tab are on top; every other setting sits under a collapsed
-- "More options". All values come from `bxos appearance bar|dock get`, `appearance island status` and `theme list|status`; every change runs
-- `bxos appearance ... set` (or `theme set|mode`). The panel holds no look logic of its own.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")
local bxos = require("./bxos.luau")

local lastRev = nil

local TABS = { { "bar", "Bar", "layout-navbar" }, { "island", "Island", "device-mobile" }, { "dock", "Dock", "layout-bottombar" }, { "themes", "Themes", "palette" } }

local function title(key)
	local t = string.gsub(key, "[-_]", " ")
	return string.upper(string.sub(t, 1, 1)) .. string.sub(t, 2)
end

local function pills(prefix, options, current, onPick)
	local out = {}
	for _, o in ipairs(options) do
		table.insert(out, kit.pill(prefix .. tostring(o), nil, title(tostring(o)), function() onPick(o) end, tostring(current) == tostring(o) and "primary" or nil))
	end
	return ui.row({ gap = 6 }, out)
end

local function refresher(group)
	return function(done) store.refreshAppearance(group, done) end
end

-- One bar or dock setting as a control: a toggle, a slider or a row of choices.
local function keyControl(group, def)
	local set = function(v) store.apply(group .. "." .. def.key, { "appearance", group, "set", def.key, tostring(v) }, refresher(group)) end
	if def.kind == "bool" then
		return kit.toggleRow({ label = title(def.key), hint = def.text, checked = def.value == true, onChange = function(v) set(v and "on" or "off") end })
	elseif def.kind == "number" then
		-- two decimals: Noctalia stores floats like 0.8799999952316284
		local v = math.floor((tonumber(def.value) or tonumber(def.min) or 0) * 100 + 0.5) / 100
		return kit.sliderRow({ key = "ap-" .. group .. def.key, glyph = "adjustments", label = title(def.key), value = v, min = def.min, max = def.max, step = def.step, onChange = function(x) set(x) end })
	end
	return ui.column({ gap = 4 }, { ui.label({ text = title(def.key), fontSize = 12 }), pills("apc-" .. group .. def.key .. "-", def.choices or {}, def.value, set) })
end

-- Basic settings, then a collapsed "More options".
local function groupBody(group)
	local d = store.appearance(group)
	local basic, more = {}, {}
	for _, def in ipairs(d.keys or {}) do
		table.insert(def.tab == "basic" and basic or more, keyControl(group, def))
	end
	return basic, more
end

local function moreSection(group, nodes)
	if #nodes == 0 then
		return {}
	end
	local open = store.get("ap_more_" .. group) == true or store.get("ap_more_" .. group) == "1"
	local head = ui.row({ key = "apmore-" .. group, gap = 8, align = "center", paddingV = 6, onClick = function() store.set("ap_more_" .. group, open and "0" or "1") end }, {
		ui.glyph({ name = open and "chevron-down" or "chevron-right", size = 16, color = "on_surface_variant" }),
		ui.label({ text = "More options", fontSize = 12, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 }),
		ui.label({ text = tostring(#nodes), fontSize = 11, color = "on_surface_variant" }),
	})
	local out = { head }
	if open then
		for _, n in ipairs(nodes) do
			table.insert(out, n)
		end
	end
	return out
end

local function addAll(into, nodes)
	for _, n in ipairs(nodes) do
		table.insert(into, n)
	end
end

-- The hide mode now in force: smart wins over autohide, as it does in Noctalia.
local function hideMode(group)
	local on = {}
	for _, def in ipairs(store.appearance(group).keys or {}) do
		on[def.key] = def.value == true
	end
	return on["smart-auto-hide"] and "smart" or (on["auto-hide"] and "autohide" or "always")
end

-- The value of one bar or dock setting, or `fallback`.
local function keyValue(group, key, fallback)
	for _, def in ipairs(store.appearance(group).keys or {}) do
		if def.key == key and def.value ~= nil and def.value ~= "" then return def.value end
	end
	return fallback
end

-- A small picture of the bar as set now: its height, corner radius and how solid it is, over a sample wallpaper strip, with the capsule setting.
local function barPreview()
	local opacity = tonumber(keyValue("bar", "background-opacity", 0)) or 0
	local thick = math.max(20, math.min(44, math.floor((tonumber(keyValue("bar", "thickness", 36)) or 36) * 0.7)))
	local radius = math.min(thick / 2, (tonumber(keyValue("bar", "radius", 14)) or 14) * 0.7)
	local capsule = keyValue("bar", "capsule", false) == true
	local function dot(w) return ui.box({ width = w, height = 6, radius = 3, fill = "on_surface" }) end
	local function item(w)
		return ui.row({ paddingH = capsule and 8 or 0, paddingV = capsule and 5 or 0, radius = 10, fill = capsule and "on_surface/0.14" or nil }, { dot(w) })
	end
	return ui.column({ radius = 14, fill = "tertiary/0.35", paddingV = 12, paddingH = 12, gap = 6 }, {
		ui.row({ gap = 8, align = "center", height = thick, paddingH = 12, radius = radius, fill = "surface/" .. string.format("%.2f", opacity) }, {
			dot(14), ui.spacer({ flexGrow = 1 }), item(10), item(10), item(10), item(26),
		}),
		ui.label({ text = opacity < 0.05 and "See-through bar: icons only" or ("Bar " .. math.floor(opacity * 100) .. "% solid"), fontSize = 10, color = "on_surface_variant" }),
	})
end

local function barTab()
	local basic, more = groupBody("bar")
	local out = {
		barPreview(),
		kit.section("Look"),
		ui.row({ gap = 6 }, {
			kit.pill("bst-clear", "ghost-2", "Transparent", function() store.apply("bar.style", { "appearance", "bar", "style", "clear" }, refresher("bar")) end),
			kit.pill("bst-glassy", "blur", "Glass", function() store.apply("bar.style", { "appearance", "bar", "style", "glassy" }, refresher("bar")) end),
			kit.pill("bst-opaque", "square-filled", "Solid", function() store.apply("bar.style", { "appearance", "bar", "style", "opaque" }, refresher("bar")) end),
		}),
		kit.section("Icon legibility"),
		pills("bkl-", { "auto", "always", "off" }, store.str(store.get("ap_legibility"), "auto"), function(v)
			store.quiet("ap_legibility", v)
			store.apply("bar.legibility", { "appearance", "bar", "legibility", v }, refresher("bar"))
		end),
		ui.label({ text = "Auto puts a soft pill behind the icons when the wallpaper and the theme clash. Always keeps it. Off is a pure see-through bar.", fontSize = 10, color = "on_surface_variant", maxLines = 3 }),
		kit.section("Panels"),
		ui.row({ gap = 6 }, {
			kit.pill("pnl-glass", "blur", "Glass", function() store.quiet("ap_panels", "glass"); store.apply("panels", { "appearance", "panels", "glass" }, refresher("bar")) end),
			kit.pill("pnl-solid", "square-filled", "Solid", function() store.quiet("ap_panels", "solid"); store.apply("panels", { "appearance", "panels", "solid" }, refresher("bar")) end),
		}),
		ui.label({ text = "Glass panels are light and see-through (blurred on Hyprland) while open. Solid panels are opaque.", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		kit.section("Visibility"),
		pills("bkm-", { "always", "autohide", "smart" }, hideMode("bar"), function(v) store.apply("bar.mode", { "appearance", "bar", "mode", v }, refresher("bar")) end),
		kit.section("Basics"),
	}
	addAll(out, basic)
	addAll(out, moreSection("bar", more))
	return out
end

local function dockTab()
	local basic, more = groupBody("dock")
	local out = {
		kit.section("Visibility"),
		pills("dkm-", { "always", "autohide", "smart" }, hideMode("dock"), function(v) store.apply("dock.mode", { "appearance", "dock", "mode", v }, refresher("dock")) end),
		kit.section("Background"),
		ui.row({ gap = 6 }, {
			kit.pill("dkb-clear", "ghost-2", "Clear", function() store.apply("dock.bg", { "appearance", "dock", "background", "clear" }, refresher("dock")) end),
			kit.pill("dkb-glass", "blur", "Glass", function() store.apply("dock.bg", { "appearance", "dock", "background", "glass" }, refresher("dock")) end),
			kit.pill("dkb-solid", "square-filled", "Solid", function() store.apply("dock.bg", { "appearance", "dock", "background", "solid" }, refresher("dock")) end),
		}),
		kit.section("Basics"),
	}
	addAll(out, basic)
	addAll(out, moreSection("dock", more))
	return out
end

-- The island's settings come as a list { key, value, choices, tab, text }: a choice, a list of choices or a number.
local function islandControl(def)
	local set = function(v) store.apply("island." .. def.key, { "appearance", "island", "set", def.key, tostring(v) }, refresher("island")) end
	if type(def.value) == "table" then
		local on = {}
		for _, v in ipairs(def.value) do on[tostring(v)] = true end
		local chips = {}
		for _, c in ipairs(def.choices or {}) do
			table.insert(chips, kit.pill("apl-" .. def.key .. c, nil, title(c), function()
				local next = {}
				for _, v in ipairs(def.value) do
					if tostring(v) ~= c then table.insert(next, tostring(v)) end
				end
				if not on[c] then table.insert(next, c) end
				set(table.concat(next, ","))
			end, on[c] and "primary" or nil))
		end
		return ui.column({ gap = 4 }, { ui.label({ text = def.text, fontSize = 12 }), ui.row({ gap = 6, wrap = true }, chips) })
	elseif def.choices == nil then
		return kit.sliderRow({ key = "api-" .. def.key, glyph = "clock", label = def.text, value = tonumber(def.value) or 0, min = 0, max = 30, step = 1, suffix = " s", onChange = function(x) set(x) end })
	end
	return ui.column({ gap = 4 }, { ui.label({ text = def.text, fontSize = 12 }), pills("apc-i" .. def.key .. "-", def.choices, def.value, set) })
end

local function islandTab()
	local d = store.appearance("island")
	local byTab, order = {}, {}
	for _, def in ipairs(d.settings or {}) do
		if byTab[def.tab] == nil then
			byTab[def.tab] = {}
			table.insert(order, def.tab)
		end
		table.insert(byTab[def.tab], islandControl(def))
	end
	local out = {}
	for i, t in ipairs(order) do
		-- the first group is open; the others are the collapsed "More options"
		if i == 1 then
			table.insert(out, kit.section(t))
			addAll(out, byTab[t])
		end
	end
	local rest = {}
	for i, t in ipairs(order) do
		if i > 1 then
			table.insert(rest, ui.label({ text = string.upper(t), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
			addAll(rest, byTab[t])
		end
	end
	addAll(out, moreSection("island", rest))
	return out
end

-- The Themes tab: the mode, the current theme, and Browse themes, which opens the theme switcher (bxos/quick:themes, Super+Ctrl+Shift+Space)
-- so there is one theme list in BxOS.
local function themesTab()
	local list, cur = store.themes()
	local current = nil
	for _, t in ipairs(list.themes or {}) do
		if t.name == cur.name then current = t end
	end
	local out = {
		kit.section("Mode"),
		pills("thm-", { "theme", "dark", "light", "auto" }, cur.mode or "theme", function(v) store.apply("theme.mode", { "theme", "mode", v }, function(done) store.refreshThemes(done) end) end),
		kit.section("Theme"),
	}
	if current ~= nil then
		table.insert(out, kit.listRow({ key = "th-current", glyph = current.light == true and "sun" or "moon", title = current.label or current.name, sub = current.origin or "", thumb = current.thumb, active = true }))
	end
	table.insert(out, ui.row({ justify = "center" }, { kit.pill("th-browse", "palette", "Browse themes", function()
		panel.close()
		noctalia.togglePanel("bxos/quick:themes")
	end, "primary") }))
	table.insert(out, ui.label({ text = "Search, preview and apply any theme. Super+Ctrl+Shift+Space opens it from anywhere.", fontSize = 10, color = "on_surface_variant", maxLines = 2 }))
	return out
end

function render()
	local tab = store.str(store.get("ap_tab"), "bar")
	local body = tab == "island" and islandTab() or (tab == "dock" and dockTab() or (tab == "themes" and themesTab() or barTab()))
	local bar = kit.tabRow({ tabs = TABS, current = tab, onSelect = function(id) store.set("ap_tab", id) end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { top.row("appearance", bar), ui.scroll({ flexGrow = 1, gap = 12 }, body) }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:appearance")
	panel.setWantsSecondTicks(true)
	render()
	store.refreshAppearance("bar")
	store.refreshAppearance("dock")
	store.refreshAppearance("island")
	store.refreshThemes()
	if not store.get("th_wp") then
		-- The wallpapers download on demand, so ask for the missing ones once and redraw the list.
		store.set("th_wp", true)
		bxos.run({ "theme", "wallpapers" }, function() store.refreshThemes() end, 120000)
	end
end

function onClose()
	kit.frostOff("connect:appearance")
	panel.setWantsSecondTicks(false)
end
