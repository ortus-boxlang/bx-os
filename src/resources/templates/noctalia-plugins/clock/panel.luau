--!nonstrict
-- Retired: the Clock panel is now `bxos/connect:datetime` (its window twin is `bxos/connect:datetime-window`).
-- This entry only forwards there, with the same tab argument, so old keybinds and scripts keep working for one release; then it is
-- removed. Nothing else lives here.
function onOpen(context)
	panel.render(ui.column({}, {}))
	panel.close()
	local window = noctalia.getConfig("window") == true
	local args = { "noctalia", "msg", "panel-open", "bxos/connect:datetime" .. (window and "-window" or "") }
	if type(context) == "string" and noctalia.string.trim(context) ~= "" then
		table.insert(args, noctalia.string.trim(context))
	end
	noctalia.runAsync(args, function(_res) end, 10000)
end
