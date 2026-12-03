--!nonstrict
-- BxRig Minimized: a hidden badge between the logo and workspaces while windows
-- live in special:minimized. Click it to open Noctalia's all-windows switcher.

local bxrig = require("./bxrig.luau")

local count = nil
local active = false
local errorText = nil

local function draw()
	if count == nil or count == 0 then
		barWidget.setVisible(false)
		return
	end
	barWidget.setVisible(true)
	local text = count > 99 and "99+" or tostring(count)
	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.render(container({ gap = 4, align = "center", paddingH = active and 6 or 0, paddingV = active and 2 or 0, radius = active and 8 or 0, fill = active and "tertiary/0.22" or nil }, {
		ui.glyph({ name = "window-minimize", size = 16, color = active and "tertiary" or "on_surface_variant" }),
		ui.label({ text = active and ("MIN " .. text) or text, fontWeight = "bold", color = active and "tertiary" or "on_surface_variant" }),
	}))
	barWidget.setTooltip(active and (text .. " minimized windows open") or (count == 1 and "1 minimized window - click to switch" or (text .. " minimized windows - click to switch")))
end

local function fetch()
	bxrig.json({ "window", "status", "--json" }, function(data, err)
		if err ~= nil then
			errorText = err
			count = nil
			active = false
		else
			errorText = nil
			count = tonumber(data.count) or 0
			active = data.active == true
		end
		draw()
	end, 15000)
end

function update()
	fetch()
end

function onClick()
	noctalia.togglePanel("bxrig/minimized:panel")
end

noctalia.setUpdateInterval(3000)
draw()
fetch()
