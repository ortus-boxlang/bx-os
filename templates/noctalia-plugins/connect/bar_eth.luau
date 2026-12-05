--!nonstrict
-- The Ethernet plug. Only in the bar while a cable is plugged in, next to the Wi-Fi button. Click: the Network panel on the Ethernet tab.
local store = require("./store.luau")

local function draw()
	local net = store.net()
	local e = net.ethernet
	barWidget.setVisible(e.plugged == true)
	if e.plugged then
		barWidget.render(ui.glyph({ name = "plug-connected", size = 18, color = "on_surface" }))
		barWidget.setTooltip("Ethernet " .. e.speed .. (net.ip ~= "" and ("  " .. net.ip) or ""))
	end
end

noctalia.state.watch("rev", function(_)
	draw()
end)

function onClick()
	store.set("net_tab", "eth")
	noctalia.togglePanel("bxrig/connect:network")
end

function onRightClick()
	noctalia.togglePanel("bxrig/connect:netmenu")
end

draw()
