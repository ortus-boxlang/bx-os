--!nonstrict
-- The top row of a Connect panel: its tabs (or its header) and, at the right, Detach in the popup or Dock in the window. Every panel here
-- has a "<id>-window" twin in plugin.toml: the same script, bigger and centered, with the panel setting `window = true`.
local bxos = require("./bxos.luau")

local M = {}

-- main: the tab row or header node. panelId: the popup's entry id ("power", "display", ...). Returns one row.
function M.row(panelId, main)
	local kids = { ui.column({ flexGrow = 1 }, { main }) }
	for _, b in ipairs(bxos.windowButtons({ plugin = "bxos/connect", panel = panelId })) do
		table.insert(kids, b)
	end
	return ui.row({ gap = 6, align = "center" }, kids)
end

-- True when this script runs in its window entry.
function M.isWindow()
	return bxos.isWindow()
end

return M
