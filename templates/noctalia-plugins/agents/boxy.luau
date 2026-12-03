--!nonstrict
-- BxRig Boxy bar widget: Boxy's live portrait as a separate icon beside the AI Center.

local REFRESH_MS = 3000
local image = ""

local function draw()
	if image ~= "" and noctalia.fileExists(image) then
		barWidget.render(ui.image({ key = "boxy-bar-" .. image, path = image, fit = "contain", width = 18, height = 18 }))
	else
		barWidget.render(ui.glyph({ name = "sparkles", size = 18 }))
	end
	barWidget.setTooltip("Boxy")
end

local function fetch()
	noctalia.runAsync({ "bxrig", "boxy", "--json" }, function(result)
		if result.exitCode == 0 then
			local ok, data = pcall(noctalia.json.decode, result.stdout or "{}")
			if ok and type(data) == "table" then
				image = tostring(data.image or "")
			end
		end
		draw()
	end)
end

function update()
	fetch()
end

function onClick()
	noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxrig/launcher:panel", "boxy" })
end

noctalia.setUpdateInterval(REFRESH_MS)
draw()
fetch()
