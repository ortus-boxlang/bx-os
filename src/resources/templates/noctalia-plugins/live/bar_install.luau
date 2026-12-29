--!nonstrict
-- The Install BxOS bar button on the live system. Reads `bxos live status --json` every 15 seconds: hidden off the live system, Installing
-- while an install runs (installer_running). Click runs `bxos live install`, which opens the installer pages (during an install they show
-- how far it is); right click opens the Welcome card.
local bxos = require("./bxos.luau")

local live = false
local running = false

local function draw()
	if not live then
		barWidget.render(ui.row({}, {}))
		barWidget.setTooltip("")
		return
	end
	if running then
		barWidget.render(ui.row({ gap = 6, align = "center", paddingH = 10, paddingV = 4, radius = 10, fill = "on_surface/0.08" }, {
			ui.glyph({ name = "loader-2", size = 16, color = "on_surface_variant" }),
			ui.label({ text = "Installing", fontSize = 12, fontWeight = "bold", color = "on_surface_variant" }),
		}))
		barWidget.setTooltip("BxOS is being installed. Click to see how far it is.")
		return
	end
	barWidget.render(ui.row({ gap = 6, align = "center", paddingH = 12, paddingV = 4, radius = 10, fill = "primary" }, {
		ui.glyph({ name = "download", size = 16, color = "on_primary" }),
		ui.label({ text = "Install BxOS", fontSize = 12, fontWeight = "bold", color = "on_primary" }),
	}))
	barWidget.setTooltip("Install BxOS on this computer. Right click for the Welcome card.")
end

local function check()
	bxos.json({ "live", "status", "--json" }, function(d)
		if d ~= nil then
			live = d.live == true
			running = d.installer_running == true
			draw()
		end
	end, 30000)
end

function update()
	check()
end

function onClick()
	if live then
		bxos.run({ "live", "install" })
	end
end

function onRightClick()
	noctalia.togglePanel("bxos/live:welcome")
end

noctalia.setUpdateInterval(15000)
draw()
check()
