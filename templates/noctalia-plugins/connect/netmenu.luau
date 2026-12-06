--!nonstrict
-- Right click on Wi-Fi or the plug: a short menu, same row style as the Boxy menu.
local store = require("./store.luau")

local function row(key, glyph, text, onClick, tone)
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 12, onClick = function()
		panel.close()
		onClick()
	end }, {
		ui.glyph({ name = glyph, size = 16, color = tone or "on_surface" }),
		ui.label({ text = text, fontSize = 13, color = tone or "on_surface", flexGrow = 1 }),
	})
end

local function open(tab, extra, hidden)
	store.set("net_tab", tab)
	store.set("net_extra", extra or "")
	store.set("net_hidden", hidden == true)
	noctalia.togglePanel("bxrig/connect:network")
end

local function done()
	store.refreshNet()
	store.refreshNets(false)
end

function onOpen(_context)
	store.refreshNet()
	local net = store.net()
	local on = net.radio == "enabled"
	local items = {
		row("w", on and "wifi-off" or "wifi", on and "Turn Wi-Fi off" or "Turn Wi-Fi on", function()
			store.act({ "network", "radio", on and "off" or "on" }, { ok = on and "Wi-Fi off" or "Wi-Fi on", glyph = on and "wifi-off" or "wifi", refresh = done })
		end),
	}
	if net.ethernet.plugged then
		table.insert(items, row("e", "plug-x", "Disconnect Ethernet", function()
			store.act({ "network", "disconnect", "ethernet" }, { ok = "Ethernet disconnected", glyph = "plug-x", refresh = done })
		end))
	end
	local hs = net.hotspot.on == true
	table.insert(items, row("h", "access-point", hs and "Stop hotspot" or "Start hotspot", function()
		store.act({ "network", "hotspot", hs and "off" or "on" }, { ok = hs and "Hotspot off" or "Hotspot on", glyph = "access-point", refresh = done })
	end))
	if net.captive == true then
		table.insert(items, row("p", "world-www", "Open login page", function() noctalia.runAsync({ "xdg-open", "http://neverssl.com" }) end, "warning"))
	end
	table.insert(items, ui.separator({}))
	table.insert(items, row("j", "eye-off", "Join hidden network", function() open("wifi", "", true) end))
	table.insert(items, row("s", "gauge", "Speed test", function() open("speed") end))
	table.insert(items, row("d", "stethoscope", "Network diagnostics", function() open("wifi", "diag") end))
	table.insert(items, row("n", "settings", "Network settings", function() open("wifi") end))
	panel.render(ui.column({ gap = 2, paddingH = 8, paddingV = 8, fill = "surface", radius = 20 }, items))
end
