--!nonstrict
-- The Bluetooth panel. Same shape as Network: header, caps sections, rows that expand, pill footer.
-- Reads `bxos bluetooth list`; every change is a `bxos bluetooth ...` command through store.act.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")
local bxos = require("./bxos.luau")

local renameText = ""
local lastRev = nil

local function refresh()
	store.refreshBt()
end

local function pairable(d)
	return d.paired ~= true
end

local function devRow(d)
	local open = store.get("bt_open") == d.address
	local on = d.connected == true
	local badges = {}
	if on and tonumber(d.battery) and d.battery >= 0 then
		table.insert(badges, kit.badge(d.battery .. "%", d.battery < 20 and "error" or nil, "battery-3"))
	end
	if d.trusted == true then
		table.insert(badges, kit.badge("Trusted", nil, "shield-check"))
	end
	local sub = on and "Connected" or (d.paired and "Paired" or "Ready to pair")
	if store.get("pending") == d.address then
		sub = "Connecting..."
	end
	local row = kit.listRow({ key = "d-" .. d.address, glyph = store.btGlyph(d.kind), title = d.name ~= "" and d.name or d.address, sub = sub, active = on, badges = badges,
		trailing = ui.glyph({ name = open and "chevron-up" or "chevron-down", size = 14, color = "on_surface_variant" }),
		onClick = function() store.set("bt_open", open and "" or d.address) renameText = "" end })
	if not open then
		return row
	end
	local name = d.name ~= "" and d.name or d.address
	local actions = {}
	if pairable(d) then
		table.insert(actions, kit.pill("p", "link", "Pair", function()
			store.set("pending", d.address)
			store.act({ "bluetooth", "pair", d.address }, { ok = name .. " paired", glyph = store.btGlyph(d.kind), fail = "Could not pair " .. name, refresh = refresh, after = function() store.set("pending", "") end })
		end, "primary"))
	else
		table.insert(actions, kit.pill("c", on and "plug-x" or "plug", on and "Disconnect" or "Connect", function()
			if on then
				store.act({ "bluetooth", "disconnect", d.address }, { ok = name .. " disconnected", glyph = store.btGlyph(d.kind), refresh = refresh })
			else
				store.set("pending", d.address)
				store.act({ "bluetooth", "connect", d.address }, { ok = name .. " connected", glyph = store.btGlyph(d.kind), fail = "Could not connect " .. name, refresh = refresh, after = function() store.set("pending", "") end })
			end
		end, "primary"))
		table.insert(actions, kit.pill("f", "trash", "Forget", function()
			store.set("bt_open", "")
			store.act({ "bluetooth", "forget", d.address }, { ok = "Forgot " .. name, glyph = "trash", refresh = refresh })
		end, "danger"))
	end
	local opts = { ui.row({ gap = 8 }, actions) }
	if not pairable(d) then
		table.insert(opts, ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "shield-check", size = 14, color = "on_surface_variant" }),
			ui.column({ flexGrow = 1 }, {
				ui.label({ text = "Trust this device", fontSize = 12 }),
				ui.label({ text = "Connects without asking next time", fontSize = 10, color = "on_surface_variant" }),
			}),
			kit.toggle({ checked = d.trusted == true, onChange = function(v)
				store.act({ "bluetooth", v and "trust" or "untrust", d.address }, { refresh = refresh })
			end }),
		}))
		local function rename()
			if renameText ~= "" then
				store.act({ "bluetooth", "rename", d.address, renameText }, { ok = "Renamed to " .. renameText, glyph = "pencil", refresh = refresh })
			end
		end
		table.insert(opts, ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "pencil", size = 14, color = "on_surface_variant" }),
			ui.input({ key = "rn-" .. d.address, value = name, controlSize = "sm", flexGrow = 1, onChange = function(t) renameText = t end, onSubmit = rename }),
			kit.pill("rn", nil, "Rename", rename),
		}))
	end
	table.insert(opts, kit.kv("Address", d.address))
	return ui.column({ gap = 0 }, { row, ui.column({ gap = 10, paddingH = 14, paddingV = 10, radius = 14, fill = "on_surface/0.03" }, opts) })
end

local function startScan()
	store.act({ "bluetooth", "scan", "on" }, { refresh = refresh })
	store.set("bt_scan_until", noctalia.nowMs() + 12000)
end

local function scanning()
	return store.bt().scanning == true or (tonumber(store.get("bt_scan_until")) or 0) > noctalia.nowMs()
end

local function diag()
	if store.get("bt_extra") ~= "diag" then return {} end
	local b = store.bt()
	local function check(ok, label, v)
		return ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = ok and "circle-check" or "alert-circle", size = 15, color = ok and "primary" or "error" }),
			ui.label({ text = label, fontSize = 12, flexGrow = 1 }),
			ui.label({ text = v, fontSize = 12, color = "on_surface_variant" }),
		})
	end
	return { kit.section("Diagnostics"), ui.column({ gap = 5 }, {
		check(b.powered == true, "Adapter", b.powered and "powered" or "off"),
		check(#(b.devices or {}) > 0, "Known devices", tostring(#(b.devices or {}))),
	}), ui.row({ justify = "center" }, { kit.pill("fix", "tool", "Apply resume fix", function()
		store.act({ "bluetooth", "resume-fix", "on" }, { ok = "Bluetooth resume fix applied", glyph = "tool" })
	end) }) }
end

function render()
	local b = store.bt()
	local on = b.powered == true
	local n = store.btConnected()
	local items = {}
	table.insert(items, top.row("bluetooth", kit.header({ glyph = on and (n > 0 and "bluetooth-connected" or "bluetooth") or "bluetooth-off", title = "Bluetooth", caption = on and (n > 0 and (n .. " connected") or "On  nothing connected") or "Off", stat = on and n or nil, statLabel = "connected", tone = on and "primary" or "muted" })))
	local power = kit.toggle({ checked = on, onChange = function(v)
		store.act({ "bluetooth", "power", v and "on" or "off" }, { ok = v and "Bluetooth on" or "Bluetooth off", glyph = v and "bluetooth" or "bluetooth-off", refresh = refresh })
	end })
	if on then
		table.insert(items, kit.section("Devices", ui.row({ gap = 6, align = "center" }, { kit.pill("add", "plus", "Add new device", startScan), power })))
		local mine, near = {}, {}
		for _, d in ipairs(b.devices or {}) do
			if d.paired == true then table.insert(mine, d) else table.insert(near, d) end
		end
		local rows = {}
		for _, d in ipairs(mine) do if d.connected then table.insert(rows, devRow(d)) end end
		for _, d in ipairs(mine) do if not d.connected then table.insert(rows, devRow(d)) end end
		if #rows == 0 then
			table.insert(rows, ui.label({ text = "No paired devices yet.", fontSize = 12, color = "on_surface_variant" }))
		end
		table.insert(items, ui.column({ gap = 4 }, rows))
		if scanning() then
			table.insert(items, kit.section("Nearby"))
			table.insert(items, ui.row({ gap = 8, align = "center", justify = "center", paddingV = 10 }, {
				ui.glyph({ name = "radar-2", size = 18, color = "primary" }),
				ui.label({ text = "Looking for devices...", fontSize = 12, color = "on_surface_variant" }),
			}))
		end
		if #near > 0 then
			local nrows = {}
			for _, d in ipairs(near) do table.insert(nrows, devRow(d)) end
			if not scanning() then table.insert(items, kit.section("Nearby")) end
			table.insert(items, ui.column({ gap = 4 }, nrows))
		end
		table.insert(items, kit.section("Audio output"))
		table.insert(items, ui.row({ gap = 6, justify = "center" }, { kit.pill("vol", "volume", "Choose sound output", function()
			panel.close()
			noctalia.togglePanel("bxos/connect:volume")
		end) }))
	else
		table.insert(items, ui.row({ align = "center", gap = 8 }, { ui.label({ text = "Bluetooth", fontSize = 13, fontWeight = "bold", flexGrow = 1 }), power }))
		table.insert(items, ui.row({ justify = "center", paddingV = 18 }, { ui.label({ text = "Turn Bluetooth on to see your devices", fontSize = 12, color = "on_surface_variant" }) }))
	end
	for _, x in ipairs(diag()) do table.insert(items, x) end
	local footer = ui.row({ gap = 8, justify = "center" }, {
		kit.pill("rescan", "refresh", "Rescan", startScan),
		kit.pill("diag", "stethoscope", "Diagnostics", function() store.set("bt_extra", store.get("bt_extra") == "diag" and "" or "diag") end, store.get("bt_extra") == "diag" and "primary" or nil),
	})
	panel.render(ui.column({ gap = 10, paddingH = 18, paddingV = 14, flexGrow = 1, fill = "surface", radius = 20 }, { ui.scroll({ flexGrow = 1, gap = 10 }, items), ui.separator({}), footer }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
	if scanning() then
		refresh()
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:bluetooth")
	panel.setWantsSecondTicks(true)
	render()
	refresh()
end

function onClose()
	kit.frostOff("connect:bluetooth")
	panel.setWantsSecondTicks(false)
	store.quiet("bt_scan_until", 0)
	noctalia.runAsync({ bxos.command(), "bluetooth", "scan", "off", "--yes" }, function(_) end)
end
