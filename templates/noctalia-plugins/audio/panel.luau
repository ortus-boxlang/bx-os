--!nonstrict
local bxrig = require("./bxrig.luau")

local data = nil
local errorText = nil
local closeButton = true
local volumeLabel = nil

local function str(v)
	return v == nil and "" or tostring(v)
end

local function fetch()
	bxrig.json({ "audio", "status", "--json" }, function(result, err)
		data = result
		errorText = err
		render()
	end)
end

local function deviceRow(d)
	return ui.row({ align = "center", gap = 10, paddingH = 12, paddingV = 9, radius = 12, fill = d.default and "primary/0.14" or "surface_container" }, {
		ui.glyph({ name = d.muted and "volume-off" or "volume-2", size = 20, color = d.default and "primary" or "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = str(d.description) ~= "" and str(d.description) or str(d.name), fontSize = 13, fontWeight = d.default and "semibold" or "normal", maxLines = 1 }),
			ui.label({ text = (tonumber(d.volume) or -1) >= 0 and (d.volume .. "%" .. (d.muted and " · muted" or "")) or str(d.state), fontSize = 11, color = "on_surface_variant" }),
		}),
		d.default and ui.label({ text = "DEFAULT", fontSize = 9, color = "primary" }) or ui.label({ text = "", fontSize = 9 }),
	})
end

function render()
	local outputs = data ~= nil and data.outputs or {}
	local inputs = data ~= nil and data.inputs or {}
	if volumeLabel == nil then
		volumeLabel = noctalia.getSetting("widget.volume.show_label") ~= false
	end
	local items = {}
	local head = {
		ui.glyph({ name = "volume-2", size = 22, color = "primary" }),
		ui.label({ text = "Audio", fontSize = 17, fontWeight = "bold", flexGrow = 1 }),
		ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", onClick = "onRefresh" }),
	}
	for _, b in ipairs(bxrig.windowButtons({ plugin = "bxrig/audio", panel = "panel" })) do table.insert(head, b) end
	if closeButton then table.insert(head, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onClose" })) end
	table.insert(items, ui.row({ align = "center", gap = 10 }, head))
	table.insert(items, ui.separator({}))
	table.insert(items, ui.label({ text = "OUTPUTS", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
	for _, d in ipairs(outputs) do table.insert(items, deviceRow(d)) end
	if #outputs == 0 then table.insert(items, ui.label({ text = errorText or "No audio outputs found.", fontSize = 12, color = "on_surface_variant" })) end
	table.insert(items, ui.label({ text = "INPUTS", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
	for _, d in ipairs(inputs) do table.insert(items, deviceRow(d)) end
	table.insert(items, ui.column({ gap = 8, padding = 12, radius = 12, fill = "surface_container" }, {
		ui.label({ text = "BAR LABELS", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		ui.row({ align = "center", gap = 10 }, {
			ui.label({ text = "Show volume percentage", fontSize = 12, flexGrow = 1 }),
			ui.toggle({ checked = volumeLabel, onChange = function(v)
				volumeLabel = v == true or v == "true"
				noctalia.runAsync({ "noctalia", "msg", "config-set", "widget.volume.show_label", volumeLabel and "true" or "false" })
				render()
			end }),
		}),
	}))
	panel.render(ui.column({ fill = "surface", gap = 10, padding = 14 }, { ui.scroll({ flexGrow = 1, gap = 8 }, items) }))
end

function onRefresh()
	fetch()
end

function onOpen()
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	render()
	fetch()
end

function onClose()
	panel.close()
end

function update()
	-- The audio panel is intentionally read-only except for the bar-label setting.
end
