--!nonstrict
-- The Bluetooth bar button. The icon shape says on or off; no count, no colour change (the tooltip and the panel carry the details).
local store = require("./store.luau")

local function draw()
	local on = store.bt().powered == true
	local n = store.btConnected()
	barWidget.render(ui.glyph({ name = on and "bluetooth" or "bluetooth-off", size = 18, color = "on_surface" }))
	barWidget.setTooltip(on and (n > 0 and (tostring(n) .. " connected") or "Bluetooth on, nothing connected") or "Bluetooth off")
end

noctalia.state.watch("rev", function(_)
	draw()
end)

function update()
	store.tick(6)
end

function onClick()
	noctalia.togglePanel("bxrig/connect:bluetooth")
end

function onRightClick()
	noctalia.togglePanel("bxrig/connect:btmenu")
end

noctalia.setUpdateInterval(1000)
draw()
