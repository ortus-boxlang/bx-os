--!nonstrict
-- BxRig keyboard layout picker: the current XKB layouts stay checked and each change applies through bxrig.

local framework = require("./framework.luau")
local kit = require("./kit.luau")

local str = kit.str
local P

local function selectedMap(layouts)
	local out = {}
	for _, id in ipairs(layouts or {}) do
		out[id] = true
	end
	return out
end

local function selectedList(catalog, selected)
	local out = {}
	for _, item in ipairs(catalog or {}) do
		if selected[item.id] == true then
			table.insert(out, item.id)
		end
	end
	return out
end

local function apply(self, id)
	local selected = {}
	for key, value in pairs(self.state.selected or {}) do
		selected[key] = value
	end
	if selected[id] == true then
		local count = 0
		for _, value in pairs(selected) do
			if value == true then
				count = count + 1
			end
		end
		if count == 1 then
			self:set({ note = "Keep at least one layout selected." })
			return
		end
		selected[id] = nil
	else
		selected[id] = true
	end
	self:set({ selected = selected, busy = true, note = "Applying…" })
	local ids = selectedList(self.state.catalog, selected)
	self:run({ "input", "layouts", table.concat(ids, ",") }, function(ok, message)
		self:set({ busy = false, note = ok and "Applied" or str(message) })
	end, 30000)
end

local function layoutRows(self)
	local rows = {}
	for _, item in ipairs(self.state.catalog or {}) do
		local on = self.state.selected[item.id] == true
		table.insert(rows, ui.button({
			key = "layout-" .. str(item.id),
			glyph = on and "check" or "square",
			text = str(item.label),
			variant = on and "primary" or "secondary",
			controlSize = "sm",
			flexGrow = 1,
			enabled = not self.state.busy,
			onClick = function()
				apply(self, item.id)
			end,
		}))
	end
	return rows
end

local function view(self)
	local body = {}
	table.insert(body, ui.label({ text = "Keyboard layouts", fontSize = 18, fontWeight = "bold" }))
	table.insert(body, ui.label({ text = "Choose one or more XKB layouts. The first selected layout is the default.", fontSize = 12, color = "on_surface_variant", maxLines = 2 }))
	if self.state.error ~= nil then
		table.insert(body, ui.label({ text = str(self.state.error), fontSize = 12, color = "error", maxLines = 3 }))
	elseif self.state.loading then
		table.insert(body, ui.label({ text = "Reading available layouts…", fontSize = 12, color = "on_surface_variant" }))
	else
		table.insert(body, ui.scroll({ flexGrow = 1, gap = 6 }, layoutRows(self)))
	end
	if self.state.note ~= nil and str(self.state.note) ~= "" then
		table.insert(body, ui.label({ text = str(self.state.note), fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
	end
	table.insert(body, ui.row({ gap = 6 }, {
		ui.button({ key = "close", glyph = "close", text = "Done", variant = "primary", flexGrow = 1, enabled = not self.state.busy, onClick = "onCloseClicked" }),
	}))
	return ui.column({ flexGrow = 1, gap = 10, padding = 14 }, body)
end

P = framework.panel({
	plugin = "bxrig/launcher",
	id = "layouts",
	swappable = false,
	state = function()
		return { catalog = {}, selected = {}, busy = false, note = "" }
	end,
	open = function(self)
		self:fetch({ "cache", "get", "layouts", "--json" }, function(data)
			self:set({ catalog = data.catalog or {}, selected = selectedMap(data.layouts or {}), note = "" })
		end, { timeout = 30000 })
	end,
	view = view,
})

function onOpen(context)
	P:open(context)
end

function onCloseClicked()
	P:close()
end
