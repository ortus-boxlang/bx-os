--!nonstrict
-- The Wi-Fi bar button. Always there. A drawn bars icon (level by signal), a shield beside it on VPN, a warning colour when a login page is needed.
-- Click: the Network panel. Right click: the menu. Also drives the data refresh for every connect widget.
local store = require("./store.luau")

-- Four rising bars; bars above the level are dim. level 0..4
local function bars(level, color)
	local cells = {}
	for i = 1, 4 do
		local lit = i <= level
		table.insert(cells, ui.box({ width = 3, height = 3 + i * 3, radius = 1, fill = lit and color or (color .. "/0.28") }))
	end
	return ui.row({ gap = 2, align = "end", height = 18 }, cells)
end

local function level(signal)
	if signal <= 0 then return 0 end
	return signal >= 75 and 4 or (signal >= 50 and 3 or (signal >= 25 and 2 or 1))
end

local function draw()
	local net = store.net()
	local connected = net.radio == "enabled" and net.ssid ~= ""
	local color = "on_surface"
	if not connected then
		color = "on_surface_variant"
	elseif net.captive == true then
		color = "warning"
	end
	local kids = { connected and bars(level(tonumber(net.signal) or 0), color) or ui.glyph({ name = "wifi-off", size = 18, color = color .. "/0.6" }) }
	if net.vpn ~= "" then
		table.insert(kids, ui.glyph({ name = "shield-lock", size = 11, color = "primary" }))
	end
	barWidget.render(ui.row({ gap = 3, align = "center" }, kids))
	if connected then
		barWidget.setTooltip(net.ssid .. "  " .. net.band .. "  " .. tostring(net.signal) .. "%\n" .. net.ip .. (net.captive and "\nSign-in needed" or ""))
	else
		barWidget.setTooltip("Wi-Fi: " .. (net.radio == "enabled" and "not connected" or "off"))
	end
end

noctalia.state.watch("rev", function(_)
	draw()
end)

function update()
	store.tick(6)
end

function onClick()
	local net = store.net()
	if net.ethernet.plugged and net.ssid == "" then
		store.set("net_tab", "eth")
	elseif store.get("net_tab") == "eth" and not net.ethernet.plugged then
		store.set("net_tab", "wifi")
	end
	noctalia.togglePanel("bxrig/connect:network")
end

function onRightClick()
	noctalia.togglePanel("bxrig/connect:netmenu")
end

noctalia.setUpdateInterval(1000)
draw()
