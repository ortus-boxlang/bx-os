--!nonstrict
-- BxRig Displays bar widget: Tabler glyphs that open the Displays window. One screen draws a single monitor, two or more draw two small
-- monitors side by side (Tabler has no double monitor glyph; the tooltip says how many). The count is read from `bxrig display list --json` once a minute; until the
-- first answer the single monitor shows, so the icon is never missing.
-- Click opens the panel (the same window as the Display tile of Quick settings and Super+Ctrl+D).

local bxrig = require("./bxrig.luau")

local REFRESH_MS = 60000

local count = 1

local function draw()
	if count > 1 then
		local container = barWidget.isVertical() and ui.column or ui.row
		barWidget.render(container({ gap = 1, align = "center" }, {
			ui.glyph({ name = "device-desktop", size = 15 }),
			ui.glyph({ name = "device-desktop", size = 15 }),
		}))
	else
		barWidget.render(ui.glyph({ name = "device-desktop" }))
	end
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
	noctalia.togglePanel("bxrig/display:panel")
end

noctalia.setUpdateInterval(REFRESH_MS)
draw()
