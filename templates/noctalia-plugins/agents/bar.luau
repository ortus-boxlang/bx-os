--!nonstrict
-- BxRig AI Center bar widget: left click opens the panel, right click launches the default coding agent.

local bxrig = require("./bxrig.luau")

local REFRESH_MS = 3000
local count = 0
local defaultName = ""
local failure = nil
local loading = false

local function draw()
	barWidget.render(ui.glyph({ name = "sparkles", size = 16 }))
	local tip = "AI Center"
	if defaultName ~= "" then
		tip = tip .. " · Default: " .. defaultName
	end
	if count > 0 then
		tip = tip .. " · " .. count .. (count == 1 and " agent" or " agents")
	end
	if failure ~= nil then
		tip = tip .. " · unavailable"
	end
	barWidget.setTooltip(tip)
end

local function fetch()
	if loading then
		return
	end
	loading = true
	bxrig.json({ "ai", "panel", "--json" }, function(data, err)
		if err ~= nil then
			failure = err
		else
			failure = nil
			count = type(data.agents) == "table" and #data.agents or 0
		end
		draw()
	end, 30000)
	bxrig.json({ "ai", "list", "--json" }, function(data, err)
		loading = false
		if err == nil then
			defaultName = ""
			for _, agent in ipairs(data.agents or {}) do
				if agent.default == true then
					defaultName = tostring(agent.name or agent.id or "")
					break
				end
			end
		end
		draw()
	end, 30000)
end

function onClick()
	noctalia.togglePanel("bxrig/agents:panel")
end

function onRightClick()
	bxrig.run({ "ai", "launch" }, function(ok, message)
		if not ok then
			failure = message
			draw()
		end
	end, 120000)
end

function update()
	fetch()
end

noctalia.setUpdateInterval(REFRESH_MS)
draw()
fetch()
