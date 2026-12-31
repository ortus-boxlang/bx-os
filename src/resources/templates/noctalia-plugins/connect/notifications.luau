--!nonstrict
-- The Notifications panel, three tabs: Notifications (Do Not Disturb, pause, the recent ones as a stack per app, urgent ones on top, pin, open, mute), Pinned and Settings (where and how they show, basic on top, the rest under a
-- collapsed "More options"). Everything runs `bxos notify ...` (dnd, snooze, clear, settings, list, dismiss, pin, mute, open); the panel holds no notification logic of its own.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")

local lastRev = nil
local BASIC = { position = true, max_visible = true, width = true, group_by_app = true }
local COLLAPSE_AFTER = 5 -- stacks start closed once there are more notifications than this

local function title(key)
	local t = string.gsub(key, "[-_]", " ")
	return string.upper(string.sub(t, 1, 1)) .. string.sub(t, 2)
end

-- Runs a notify command, then reads the state again.
local function act(key, args)
	store.apply("notify." .. key, args, function(done) store.refreshNotifications(done) end)
end

local function pills(prefix, options, current, onPick)
	-- rows of at most three, because a row does not wrap
	local rows, cur = {}, {}
	for _, o in ipairs(options) do
		table.insert(cur, kit.pill(prefix .. tostring(o), nil, title(tostring(o)), function() onPick(o) end, tostring(current) == tostring(o) and "primary" or nil))
		if #cur == 3 then
			table.insert(rows, ui.row({ gap = 6 }, cur))
			cur = {}
		end
	end
	if #cur > 0 then
		table.insert(rows, ui.row({ gap = 6 }, cur))
	end
	return ui.column({ gap = 6 }, rows)
end

-- Where the popups appear, drawn as a small screen split in six squares; a click on a square picks that place.
local function positionPicker(def, set)
	local cell = {}
	for _, o in ipairs(def.choices or {}) do
		local v = tostring(o)
		local r = string.find(v, "bottom", 1, true) and 2 or 1
		local c = string.find(v, "left", 1, true) and 1 or (string.find(v, "right", 1, true) and 3 or 2)
		cell[r * 10 + c] = v
	end
	local rows = {}
	for r = 1, 2 do
		local cols = {}
		for c = 1, 3 do
			local v = cell[r * 10 + c]
			local on = v ~= nil and tostring(def.value) == v
			table.insert(cols, ui.column({ key = "ntpos-" .. r .. c, flexGrow = 1, height = 52, radius = 8, align = "center", justify = "center", fill = on and "primary" or "on_surface/0.10", onClick = function() if v then set(v) end end }, {
				on and ui.glyph({ name = "bell", size = 18, color = "on_primary" }) or ui.spacer({}),
			}))
		end
		table.insert(rows, ui.row({ gap = 6 }, cols))
	end
	return ui.column({ gap = 6 }, {
		ui.label({ text = "Where notifications appear", fontSize = 12 }),
		ui.column({ gap = 6, padding = 8, radius = 14, fill = "on_surface/0.05" }, rows),
	})
end

-- One setting as a toggle, a slider or a row of choices.
local function control(def)
	local set = function(v) act(def.key, { "notify", "settings", def.key, tostring(v) }) end
	if def.key == "position" and def.kind ~= "bool" and def.kind ~= "number" then
		return positionPicker(def, set)
	end
	if def.kind == "bool" then
		return kit.toggleRow({ label = title(def.key), hint = def.text, checked = def.value == true, onChange = function(v) set(v and "on" or "off") end })
	elseif def.kind == "number" then
		return kit.sliderRow({ key = "nt-" .. def.key, glyph = "adjustments", label = title(def.key), value = tonumber(def.value) or def.min, min = def.min, max = def.max, step = def.step, onChange = function(x) set(x) end })
	end
	return ui.column({ gap = 4 }, { ui.label({ text = def.text or title(def.key), fontSize = 12 }), pills("ntc-" .. def.key .. "-", def.choices or {}, def.value, set) })
end

-- "5 min ago" style text for a time in seconds since 1970.
local function ago(t)
	local d = math.max(0, math.floor(noctalia.nowMs() / 1000) - (tonumber(t) or 0))
	if d < 60 then return "now" end
	if d < 3600 then return math.floor(d / 60) .. " min ago" end
	if d < 86400 then return math.floor(d / 3600) .. " h ago" end
	return math.floor(d / 86400) .. " d ago"
end

-- The picture of a notification: the app icon when there is a file, else a bell.
local function iconNode(n, size)
	if n.icon and n.icon ~= "" then
		return ui.image({ key = "nic-" .. tostring(n.id), path = n.icon, fit = "contain", radius = 6, width = size, height = size })
	end
	return ui.glyph({ name = "bell", size = size - 6, color = "on_surface_variant" })
end

-- A small round button: a glyph that runs an action.
local function tiny(key, glyph, onClick)
	return ui.row({ key = key, paddingH = 5, paddingV = 3, radius = 8, onClick = onClick }, { ui.glyph({ name = glyph, size = 14, color = "on_surface_variant" }) })
end

-- One notification: icon, title, a line of body (a click opens it), when, a pin button and a dismiss button.
local function item(n, pinnedTab)
	local critical = n.urgency == "critical"
	local open = function() act("open", { "notify", "open", tostring(n.id) }) end
	local pinBtn = n.pinned == true and tiny("npn-" .. tostring(n.id), "pinned-off", function() act("unpin", { "notify", "unpin", tostring(n.id) }) end) or tiny("npn-" .. tostring(n.id), "pin", function() act("pin", { "notify", "pin", tostring(n.id) }) end)
	return ui.row({ key = "ni-" .. tostring(n.id), gap = 8, align = "center", paddingH = 10, paddingV = 8, radius = 12, fill = critical and "error/0.12" or "on_surface/0.06" }, {
		ui.row({ key = "no-" .. tostring(n.id), gap = 10, align = "center", flexGrow = 1, onClick = open }, {
			iconNode(n, 28),
			ui.column({ gap = 2, flexGrow = 1 }, {
				ui.label({ text = n.summary ~= "" and n.summary or "(no title)", fontSize = 13, fontWeight = critical and "bold" or "semibold", color = critical and "error" or nil, maxLines = 1 }),
				ui.label({ text = (pinnedTab and n.app .. ": " or "") .. (n.body or ""), fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
			}),
		}),
		ui.column({ gap = 2, align = "end" }, {
			ui.label({ text = ago(n.time), fontSize = 10, color = "on_surface_variant" }),
			ui.row({ gap = 2 }, { pinBtn, tiny("nx-" .. tostring(n.id), "x", function() act("dismiss", { "notify", "dismiss", tostring(n.id) }) end) }),
		}),
	})
end

local function emptyState(text, hint)
	return ui.column({ gap = 6, align = "center", paddingV = 24 }, {
		ui.glyph({ name = "bell-check", size = 28, color = "on_surface_variant" }),
		ui.label({ text = text, fontSize = 13, color = "on_surface_variant" }),
		ui.label({ text = hint, fontSize = 10, color = "on_surface_variant" }),
	})
end

-- Is this app's stack open? The choice is remembered per app; with no choice, stacks are open while there are at most five notifications.
local function isOpen(app, total)
	local v = store.get("nt_x_" .. app)
	if v == "1" then return true end
	if v == "0" then return false end
	return total <= COLLAPSE_AFTER
end

-- One app's stack: a header (icon, name, count, chevron; "Clear app" and "Mute app"), then the newest notification and "+N more", or all of them when open.
local function stack(g, total)
	local open = isOpen(g.app, total)
	local out = {}
	local first = (g.items or {})[1]
	table.insert(out, ui.row({ gap = 8, align = "center", paddingV = 2 }, {
		ui.row({ key = "nsh-" .. g.app, gap = 8, align = "center", flexGrow = 1, onClick = function() store.set("nt_x_" .. g.app, open and "0" or "1") end }, {
			first and iconNode(first, 18) or ui.spacer({}),
			ui.label({ text = string.upper(g.app), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
			ui.label({ text = tostring(g.count), fontSize = 10, color = "on_surface_variant" }),
			ui.glyph({ name = open and "chevron-up" or "chevron-down", size = 14, color = "on_surface_variant" }),
		}),
		ui.row({ key = "nma-" .. g.app, paddingH = 6, paddingV = 2, radius = 8, onClick = function() act("mute", { "notify", "mute", g.app }) end }, {
			ui.label({ text = "Mute app", fontSize = 10, color = "on_surface_variant" }),
		}),
		ui.row({ key = "nca-" .. g.app, paddingH = 6, paddingV = 2, radius = 8, onClick = function() act("dismiss", { "notify", "dismiss", "--app=" .. g.app }) end }, {
			ui.label({ text = "Clear app", fontSize = 10, color = "primary" }),
		}),
	}))
	if open then
		for _, n in ipairs(g.items or {}) do
			table.insert(out, item(n, false))
		end
	elseif first then
		table.insert(out, item(first, false))
		if (tonumber(g.count) or 1) > 1 then
			table.insert(out, ui.row({ key = "nmore-" .. g.app, gap = 6, align = "center", justify = "center", paddingV = 4, radius = 10, fill = "on_surface/0.04", onClick = function() store.set("nt_x_" .. g.app, "1") end }, {
				ui.label({ text = "+" .. tostring(g.count - 1) .. " more", fontSize = 11, color = "on_surface_variant" }),
			}))
		end
	end
	return out
end

-- The recent notifications: the urgent ones first, then one stack per app (newest stack first).
local function groups()
	local list = store.notifyList()
	local out = {}
	if (tonumber(list.total) or 0) == 0 then
		table.insert(out, emptyState("You are all caught up", "New notifications show up here"))
		return out
	end
	local total = tonumber(list.total) or 0
	local urgent, rest = {}, {}
	for _, g in ipairs(list.groups or {}) do
		local keep = {}
		for _, n in ipairs(g.items or {}) do
			table.insert(n.urgency == "critical" and urgent or keep, n)
		end
		if #keep > 0 then
			table.insert(rest, { app = g.app, count = #keep, items = keep })
		end
	end
	if #urgent > 0 then
		table.insert(out, kit.section("Urgent"))
		for _, n in ipairs(urgent) do
			table.insert(out, item(n, false))
		end
	end
	for _, g in ipairs(rest) do
		for _, n in ipairs(stack(g, total)) do
			table.insert(out, n)
		end
	end
	return out
end

-- The first tab: Do not disturb, the recent notifications by app, and clearing.
local function mainTab(on)
	local body = {
		kit.toggleRow({ label = "Do not disturb", hint = on and "Notifications are held back" or "Notifications show as usual", checked = on, onChange = function(v) act("dnd", { "notify", "dnd", v and "on" or "off" }) end }),
		ui.row({ gap = 6 }, {
			kit.pill("ns30", "clock", "30 min", function() act("snooze", { "notify", "snooze", "30m" }) end),
			kit.pill("ns60", "clock", "1 hour", function() act("snooze", { "notify", "snooze", "1h" }) end),
			kit.pill("nsoff", "bell", "Cancel pause", function() act("snooze", { "notify", "snooze", "off" }) end),
		}),
		kit.section("Recent", kit.pill("nclall", "trash", "Clear all", function() act("dismiss", { "notify", "dismiss", "--all" }) end)),
	}
	for _, n in ipairs(groups()) do
		table.insert(body, n)
	end
	return body
end

-- The Pinned tab: the notifications you pinned stay until you unpin them (a click opens one).
local function pinnedTab()
	local list = store.notifyList()
	local body = { kit.section("Pinned") }
	if #(list.pinned or {}) == 0 then
		table.insert(body, emptyState("Nothing pinned", "Pin a notification to keep it here"))
		return body
	end
	for _, n in ipairs(list.pinned) do
		table.insert(body, item(n, true))
	end
	return body
end

-- The second tab: where and how notifications show, with a collapsed "More options".
local function settingsTab(d)
	local basic, more = {}, {}
	for _, def in ipairs(d.settings or {}) do
		table.insert(BASIC[def.key] and basic or more, control(def))
	end
	local open = store.get("nt_more") == "1"
	local body = { kit.section("Look and place") }
	for _, n in ipairs(basic) do
		table.insert(body, n)
	end
	if #more > 0 then
		table.insert(body, ui.row({ key = "ntmore", gap = 8, align = "center", paddingV = 6, onClick = function() store.set("nt_more", open and "0" or "1") end }, {
			ui.glyph({ name = open and "chevron-down" or "chevron-right", size = 16, color = "on_surface_variant" }),
			ui.label({ text = "More options", fontSize = 12, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 }),
			ui.label({ text = tostring(#more), fontSize = 11, color = "on_surface_variant" }),
		}))
		if open then
			for _, n in ipairs(more) do
				table.insert(body, n)
			end
		end
	end
	table.insert(body, kit.section("Muted apps"))
	local muted = store.notifyList().muted or {}
	if #muted == 0 then
		table.insert(body, ui.label({ text = "None. Use Mute app on a group in Notifications. Muting hides an app from this list; the pop-up still shows.", fontSize = 11, color = "on_surface_variant", maxLines = 3 }))
	end
	for _, app in ipairs(muted) do
		table.insert(body, ui.row({ gap = 8, align = "center", paddingH = 10, paddingV = 6, radius = 12, fill = "on_surface/0.06" }, {
			ui.label({ text = app, fontSize = 13, flexGrow = 1, maxLines = 1 }),
			kit.pill("num-" .. app, "bell", "Unmute", function() act("unmute", { "notify", "unmute", app }) end),
		}))
	end
	return body
end

function render()
	local d, dnd = store.notifications()
	local on = dnd == "on"
	local tab = store.str(store.get("nt_tab"), "main")
	local body = tab == "settings" and settingsTab(d) or (tab == "pinned" and pinnedTab() or mainTab(on))
	local bar = kit.tabRow({ tabs = { { "main", "Notifications", "bell" }, { "pinned", "Pinned", "pinned" }, { "settings", "Settings", "settings" } }, current = tab, onSelect = function(id) store.set("nt_tab", id) end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { top.row("notifications", bar), ui.scroll({ flexGrow = 1, gap = 12 }, body) }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:notifications")
	panel.setWantsSecondTicks(true)
	render()
	store.refreshNotifications()
end

function onClose()
	kit.frostOff("connect:notifications")
	panel.setWantsSecondTicks(false)
end
