--!nonstrict
-- The detail page of one VPN app in the BxRig VPN panel: the connect switch, the place (country, gateway), the app's own switches (kill switch,
-- auto-connect: `bxrig vpn settings NAME --json`, changed with `bxrig vpn setting NAME KEY on|off`), and for Tailscale the machines of the tailnet
-- (`bxrig vpn tailscale machines --json`) with copy address, send files (Taildrop, the system file chooser) and use as exit node.
-- The panel owns the header and the actions it already has; this file draws the body and runs the detail commands through env.perform.
--   D.open(item)          start loading what the page shows
--   D.refresh()           reload the machines (the panel calls it on its tick while the page is open)
--   D.body(item, env)     the page body; env = { perform, render, busyId, openPlaces, connect, disconnect, copy }

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")

local D = {}

local str = kit.str

local settings = nil -- { settings = { {key,label,hint,value} } } or nil while loading
local machines = nil -- the answer of `vpn tailscale machines`
local machinesError = nil
local filter = ""
local openId = nil

local function isTailscale(item)
	return str(item.id) == "tailscale"
end

function D.refresh()
	if openId == nil then
		return
	end
	local id = openId
	if id == "tailscale" then
		bxrig.json({ "vpn", "tailscale", "machines", "--json" }, function(answer, err)
			if openId ~= id then
				return
			end
			machinesError = err
			machines = err == nil and answer or nil
			D.rerender()
		end, 30000)
	end
end

D.rerender = function() end

function D.open(item, rerender)
	openId = str(item.id)
	D.rerender = rerender
	settings = nil
	machines = nil
	machinesError = nil
	filter = ""
	if str(item.group) == "apps" then
		bxrig.json({ "vpn", "settings", openId, "--json" }, function(answer, err)
			if openId == str(item.id) then
				settings = err == nil and answer or { settings = {} }
				D.rerender()
			end
		end, 30000)
	else
		settings = { settings = {} }
	end
	D.refresh()
end

function D.close()
	openId = nil
end

local function sectionLabel(text)
	return ui.label({ text = string.upper(text), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" })
end

local function stateBlock(item, env)
	local state = str(item.state)
	local usable = state ~= "unavailable" and state ~= "login"
	local kids = {
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = item.connected == true and "Connected" or (state == "connecting" and "Connecting…" or "Off"), fontSize = 14, fontWeight = "bold" }),
			ui.label({ text = str(item.location) ~= "" and str(item.location) or (not usable and str(item.detail) or ""), fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.toggle({
			key = "detail-switch",
			checked = item.connected == true or state == "connecting",
			enabled = env.busyId() == nil and usable,
			onChange = function(value)
				if value == "true" then
					env.connect(item, nil)
				else
					env.disconnect(item)
				end
			end,
		}),
	}
	return ui.row({ align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 14, fill = item.connected == true and "primary/0.1" or "surface_container" }, kids)
end

local function placeRow(item, env)
	if item.can_pick ~= true or isTailscale(item) then
		return nil
	end
	return ui.row({ key = "detail-place", align = "center", gap = 8, paddingH = 12, paddingV = 8, radius = 12, fill = "surface_container", onClick = function()
		if env.busyId() == nil then
			env.openPlaces(item)
		end
	end }, {
		ui.glyph({ name = "map-pin", size = 16, color = "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = "Location", fontSize = 12, fontWeight = "semibold" }),
			ui.label({ text = str(item.location) ~= "" and str(item.location) or "Choose a country or place, search the list", fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }),
	})
end

local function switchRows(item, env)
	local list = settings ~= nil and settings.settings or {}
	if #list == 0 then
		return nil
	end
	local kids = { sectionLabel("Settings") }
	for i, s in ipairs(list) do
		table.insert(kids, ui.row({ key = "setting-" .. str(s.key), align = "center", gap = 10, paddingH = 12, paddingV = 6, radius = 12, fill = "surface_container" }, {
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.label({ text = str(s.label), fontSize = 12, fontWeight = "semibold", maxLines = 1 }),
				ui.label({ text = str(s.hint), fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
			}),
			ui.toggle({
				key = "setting-toggle-" .. i,
				checked = s.value == true,
				enabled = env.busyId() == nil,
				onChange = function(value)
					env.perform("*setting", "Saving…", { "vpn", "setting", str(item.id), str(s.key), value == "true" and "on" or "off" }, function()
						bxrig.json({ "vpn", "settings", str(item.id), "--json" }, function(answer, err)
							if err == nil then
								settings = answer
							end
							env.render()
						end, 30000)
					end)
				end,
			}),
		}))
	end
	return ui.column({ gap = 6 }, kids)
end

local function machineRow(m, env)
	local name = str(m.name)
	local online = m.online == true
	local buttons = {}
	local function btn(key, glyph, tip, enabled, onClick, active)
		table.insert(buttons, ui.button({
			key = key .. "-" .. name,
			glyph = glyph,
			variant = active and "tonal" or "ghost",
			controlSize = "sm",
			tooltip = tip,
			enabled = enabled,
			onClick = onClick,
		}))
	end
	btn("copy", "copy", "Copy the address " .. str(m.ip), str(m.ip) ~= "", function()
		env.copy(str(m.ip), "Address of " .. name)
	end, false)
	if m.self ~= true then
		btn("send", "send", online and "Send files to " .. name or name .. " is offline", online and env.busyId() == nil, function()
			env.perform("*send", "Choose files…", { "vpn", "tailscale", "send", "--to=" .. name }, nil, 600000)
		end, false)
	end
	if m.exit_node_option == true then
		btn("exit", "route", m.exit_node == true and "Stop using " .. name .. " as the exit node" or "Use " .. name .. " as the exit node", online and env.busyId() == nil, function()
			env.perform("*exit", "Switching exit node…", { "vpn", "tailscale", "exit-node", m.exit_node == true and "none" or name }, function()
				D.refresh()
			end)
		end, m.exit_node == true)
	end
	local sub = str(m.ip)
	if str(m.os) ~= "" then
		sub = sub .. " · " .. str(m.os)
	end
	if m.self == true then
		sub = sub .. " · this machine"
	elseif m.exit_node == true then
		sub = sub .. " · exit node"
	end
	return ui.row({ key = "machine-" .. name, align = "center", gap = 10, paddingH = 10, paddingV = 6, radius = 12, fill = m.exit_node == true and "primary/0.1" or "surface_container" }, {
		ui.box({ width = 8, height = 8, radius = 4, fill = online and "primary" or "on_surface_variant/0.4" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = name, fontSize = 12, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = sub, fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.row({ gap = 2, align = "center" }, buttons),
	})
end

local function machineBlock(env)
	if machinesError ~= nil then
		return ui.label({ text = machinesError, fontSize = 11, color = "error", maxLines = 3 })
	end
	if machines == nil then
		return ui.label({ text = "Loading machines…", fontSize = 11, color = "on_surface_variant" })
	end
	local needle = string.lower(filter)
	local kids = { sectionLabel("Machines") }
	table.insert(kids, ui.input({
		key = "machine-filter",
		placeholder = "Search machines",
		controlSize = "sm",
		onChange = function(text)
			filter = str(text)
			D.rerender()
		end,
	}))
	local shown = 0
	for _, m in ipairs(machines.machines or {}) do
		if type(m) == "table" and (needle == "" or string.find(string.lower(str(m.name)), needle, 1, true) ~= nil) then
			shown = shown + 1
			table.insert(kids, machineRow(m, env))
		end
	end
	if shown == 0 then
		table.insert(kids, ui.label({ text = "No machine matches", fontSize = 11, color = "on_surface_variant" }))
	end
	return ui.column({ gap = 6 }, kids)
end

function D.body(item, env)
	local blocks = { stateBlock(item, env) }
	local place = placeRow(item, env)
	if place ~= nil then
		table.insert(blocks, place)
	end
	local sw = switchRows(item, env)
	if sw ~= nil then
		table.insert(blocks, sw)
	elseif settings == nil and str(item.group) == "apps" then
		table.insert(blocks, ui.label({ text = "Loading settings…", fontSize = 11, color = "on_surface_variant" }))
	end
	if isTailscale(item) then
		table.insert(blocks, machineBlock(env))
	end
	local state = str(item.state)
	if str(item.note) ~= "" and (state == "login" or state == "unavailable") then
		table.insert(blocks, ui.label({ text = str(item.note), fontSize = 10, color = "on_surface_variant/0.8", maxLines = 6 }))
	end
	return ui.scroll({ flexGrow = 1, gap = 12 }, blocks)
end

return D
