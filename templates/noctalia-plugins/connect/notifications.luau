--!nonstrict
-- The Notifications panel, two tabs: Notifications (Do Not Disturb, pause, clear) and Settings (where and how they show, basic on top, the rest under a
-- collapsed "More options"). Everything runs `bxrig notify ...` (dnd, snooze, clear, settings); the panel holds no notification logic of its own.
local kit = require("./kit.luau")
local store = require("./store.luau")

local lastRev = nil
local BASIC = { position = true, max_visible = true, width = true, group_by_app = true }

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

-- One setting as a toggle, a slider or a row of choices.
local function control(def)
	local set = function(v) act(def.key, { "notify", "settings", def.key, tostring(v) }) end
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

-- One notification: title, a line of body, when, and a dismiss button.
local function item(n)
	return ui.row({ key = "ni-" .. tostring(n.id), gap = 10, align = "center", paddingH = 10, paddingV = 8, radius = 12, fill = "on_surface/0.06" }, {
		ui.column({ gap = 2, flexGrow = 1 }, {
			ui.label({ text = n.summary ~= "" and n.summary or "(no title)", fontSize = 13, fontWeight = tonumber(n.urgency) == 2 and "bold" or "semibold", color = tonumber(n.urgency) == 2 and "error" or nil, maxLines = 1 }),
			ui.label({ text = n.body or "", fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.column({ gap = 4, align = "end" }, {
			ui.label({ text = ago(n.time), fontSize = 10, color = "on_surface_variant" }),
			ui.row({ key = "nx-" .. tostring(n.id), paddingH = 6, paddingV = 2, radius = 8, onClick = function() act("dismiss", { "notify", "dismiss", tostring(n.id) }) end }, {
				ui.glyph({ name = "x", size = 14, color = "on_surface_variant" }),
			}),
		}),
	})
end

-- The recent notifications, one group per app (newest group first), each with a "Clear app".
local function groups()
	local list = store.notifyList()
	local out = {}
	if (tonumber(list.total) or 0) == 0 then
		table.insert(out, ui.column({ gap = 6, align = "center", paddingV = 24 }, {
			ui.glyph({ name = "bell-check", size = 28, color = "on_surface_variant" }),
			ui.label({ text = "You are all caught up", fontSize = 13, color = "on_surface_variant" }),
			ui.label({ text = "New notifications show up here", fontSize = 10, color = "on_surface_variant" }),
		}))
		return out
	end
	for _, g in ipairs(list.groups or {}) do
		table.insert(out, ui.row({ gap = 8, align = "center", paddingV = 2 }, {
			ui.label({ text = string.upper(g.app), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
			ui.label({ text = tostring(g.count), fontSize = 10, color = "on_surface_variant", flexGrow = 1 }),
			ui.row({ key = "nca-" .. g.app, paddingH = 8, paddingV = 2, radius = 8, onClick = function() act("dismiss", { "notify", "dismiss", "--app=" .. g.app }) end }, {
				ui.label({ text = "Clear app", fontSize = 10, color = "primary" }),
			}),
		}))
		for _, n in ipairs(g.items or {}) do
			table.insert(out, item(n))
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
	return body
end

function render()
	local d, dnd = store.notifications()
	local on = dnd == "on"
	local tab = store.str(store.get("nt_tab"), "main")
	local body = tab == "settings" and settingsTab(d) or mainTab(on)
	local bar = kit.tabRow({ tabs = { { "main", "Notifications", "bell" }, { "settings", "Settings", "settings" } }, current = tab, onSelect = function(id) store.set("nt_tab", id) end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { bar, ui.scroll({ flexGrow = 1, gap = 12 }, body) }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(_context)
	panel.setWantsSecondTicks(true)
	render()
	store.refreshNotifications()
end

function onClose()
	panel.setWantsSecondTicks(false)
end
