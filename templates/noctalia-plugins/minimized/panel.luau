--!nonstrict
-- BxRig Minimized drawer: the named windows in special:minimized, with a restore button for each.

local bxrig = require("./bxrig.luau")

local data = nil
local errorText = nil
local busy = nil
local render

local function str(value)
	return value == nil and "" or tostring(value)
end

local function fetch()
	bxrig.json({ "window", "status", "--json" }, function(result, err)
		if err ~= nil then
			errorText = err
			data = nil
		else
			errorText = nil
			data = result
		end
		render()
	end)
end

local function restore(window)
	if busy ~= nil then
		return
	end
	busy = window.address
	render()
	bxrig.run({ "window", "restore", str(window.address) }, function(ok, message)
		busy = nil
		if not ok then
			errorText = message ~= "" and message or "Could not restore the window"
		end
		fetch()
	end, 30000)
end

local function row(window)
	local title = str(window.title)
	local name = str(window.class)
	if title == "" then
		title = name
	end
	local iconPath = noctalia.appIconPath(name, 24)
	local icon = iconPath ~= nil and ui.image({ key = "icon-" .. str(window.address), path = iconPath, fit = "contain", width = 24, height = 24, radius = 5 }) or ui.glyph({ name = "window-minimize", size = 20, color = "tertiary" })
	return ui.row({ key = "window-" .. str(window.address), align = "center", gap = 10, paddingV = 8 }, {
		icon,
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = title, fontSize = 12, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = name, fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.button({
			text = busy == window.address and "Restoring…" or "Restore",
			variant = "outline",
			controlSize = "sm",
			enabled = busy == nil,
			onClick = function()
				restore(window)
			end,
		}),
	})
end

render = function()
	local items = {
		ui.row({ align = "center", gap = 10 }, {
			ui.glyph({ name = "window-minimize", size = 22, color = "tertiary" }),
			ui.label({ text = "Minimized windows", fontSize = 17, fontWeight = "bold", flexGrow = 1 }),
			ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", onClick = "onRefresh" }),
			ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }),
		}),
		ui.separator({}),
	}
	if errorText ~= nil then
		table.insert(items, ui.label({ text = errorText, fontSize = 12, color = "error", maxLines = 3 }))
	elseif data == nil then
		table.insert(items, ui.label({ text = "Reading minimized windows…", fontSize = 12, color = "on_surface_variant" }))
	elseif type(data.windows) ~= "table" or #data.windows == 0 then
		table.insert(items, ui.label({ text = "No minimized windows.", fontSize = 12, color = "on_surface_variant" }))
	else
		for _, window in ipairs(data.windows) do
			table.insert(items, row(window))
		end
	end
	table.insert(items, ui.label({ text = "Alt-Tab also includes minimized windows.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
panel.render(ui.column({ fill = "surface", gap = 8, padding = 12 }, items))
end

function onRefresh()
	fetch()
end

function onCloseClicked()
	panel.close()
end

function onOpen(_context)
	busy = nil
	render()
	fetch()
end

function onClose()
	data = nil
	errorText = nil
	busy = nil
end
