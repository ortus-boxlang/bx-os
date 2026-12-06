--!nonstrict
-- The updates bar button: a small package icon with a subtle dot when updates are waiting (no count). Reads `bxrig system updates --json` about every
-- ten minutes. Click runs the update in a terminal (the update asks before it changes anything); right click checks again now.
local bxrig = require("./bxrig.luau")

local total = 0
local reboot = false
local lastCheck = 0
local PERIOD_MS = 600000

local function draw()
	local icon = ui.glyph({ name = "package", size = 18, color = "on_surface" })
	local node = icon
	if total > 0 or reboot then
		node = ui.row({ gap = 2, align = "start" }, { icon, ui.column({ width = 6, height = 6, radius = 3, fill = "primary" }, {}) })
	end
	barWidget.render(node)
	if total > 0 then
		barWidget.setTooltip(tostring(total) .. " updates waiting. Click to update.")
	elseif reboot then
		barWidget.setTooltip("Restart to finish the last update.")
	else
		barWidget.setTooltip("Up to date")
	end
end

local function check()
	lastCheck = noctalia.nowMs()
	bxrig.json({ "system", "updates", "--json" }, function(d)
		if d ~= nil then
			total = tonumber(d.total) or 0
			reboot = d.needs_reboot == true and d.reboot_pending == true
			draw()
		end
	end, 120000)
end

function update()
	if noctalia.nowMs() - lastCheck >= PERIOD_MS then
		check()
	end
end

function onClick()
	noctalia.runInTerminal(bxrig.command() .. " system update --yes; echo; printf 'Done. Press Enter to close. '; read -r _")
end

function onRightClick()
	check()
end

noctalia.setUpdateInterval(30000)
draw()
check()
