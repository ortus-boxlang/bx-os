--!nonstrict
-- BxRig Displays bar widget: a bare Tabler glyph that opens the Displays window. One screen draws a monitor, two or more draw a monitor with a plus
-- (the tooltip says how many). The count is read from `bxrig display list --json` once a minute; until the
-- first answer the single monitor shows, so the icon is never missing.
-- Click opens the panel (the same window as the Display tile of Quick settings and Super+Ctrl+D).

local bxrig = require("./bxrig.luau")

local REFRESH_MS = 60000

local count = 1

local function draw()
	barWidget.render(ui.glyph({ name = count > 1 and "device-desktop-plus" or "device-desktop" }))
	barWidget.setTooltip(count > 1 and (tostring(count) .. " displays") or "Display")
end

local function refresh()
	bxrig.json({ "display", "list", "--json" }, function(data, err)
		if err == nil and data ~= nil and data.monitors ~= nil and #data.monitors > 0 then
			count = #data.monitors
		end
		draw()
	end, 30000)
end

function update()
	refresh()
end

function onClick()
	noctalia.togglePanel("bxrig/connect:display")
end

noctalia.setUpdateInterval(REFRESH_MS)
draw()
