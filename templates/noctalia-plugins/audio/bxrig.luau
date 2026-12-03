--!nonstrict
local M = {}

function M.command()
	local cmd = noctalia.getConfig("command")
	return type(cmd) == "string" and cmd ~= "" and cmd or "bxrig"
end

function M.json(args, callback, timeoutMs)
	local argv = { M.command() }
	for _, a in ipairs(args) do table.insert(argv, a) end
	noctalia.runAsync(argv, function(res)
		local decoded = noctalia.json.decode(res.stdout or "")
		if type(decoded) ~= "table" or decoded.ok ~= true then
			callback(nil, "bxrig audio request failed")
			return
		end
		callback(type(decoded.data) == "table" and decoded.data or {}, nil)
	end, timeoutMs or 15000)
end

function M.isWindow()
	return noctalia.getConfig("window") == true
end

function M.swapWindow(plugin, panelId)
	local window = M.isWindow()
	panel.close()
	noctalia.togglePanel(plugin .. ":" .. (window and panelId or (panelId .. "-window")))
end

function M.windowButtons(opts)
	return { ui.button({ glyph = M.isWindow() and "arrows-minimize" or "arrows-maximize", variant = "ghost", controlSize = "sm", tooltip = M.isWindow() and "Dock back to the bar" or "Detach into a window", onClick = function()
		M.swapWindow(opts.plugin, opts.panel)
	end }) }
end

return M
