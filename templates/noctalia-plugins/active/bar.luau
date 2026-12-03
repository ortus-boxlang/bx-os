--!nonstrict
-- BxRig Active App: the focused application's icon and name, not its document title.

local bxrig = require("./bxrig.luau")

local data = nil

local function draw()
	if data == nil or tostring(data.name or "") == "" then
		barWidget.setVisible(false)
		return
	end
	barWidget.setVisible(true)
	local icon = noctalia.appIconPath(tostring(data.class or ""), 16)
	local mark = icon ~= nil and ui.image({ key = "active-icon-" .. tostring(data.class), path = icon, fit = "contain", width = 16, height = 16, radius = 3 }) or ui.glyph({ name = "app-window", size = 16, color = "on_surface_variant" })
	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.render(container({ gap = 6, align = "center" }, { mark, ui.label({ text = tostring(data.name), fontSize = 12, maxLines = 1 }) }))
	barWidget.setTooltip(tostring(data.name) .. (tostring(data.title or "") ~= "" and ("\n" .. tostring(data.title)) or ""))
end

local function fetch()
	bxrig.json({ "window", "active", "--json" }, function(result, err)
		data = err == nil and result or nil
		draw()
	end, 10000)
end

function update()
	fetch()
end

noctalia.setUpdateInterval(1000)
draw()
fetch()
