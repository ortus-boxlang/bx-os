--!nonstrict
-- BxOS Force Quit panel: the open apps (`bxos forcequit list --json`), one row each with a letter tile, its name, windows and memory, and a red
-- "Not responding" mark for a stuck one. Click (or Up and Down) selects, Enter or the Force Quit button asks "Force Quit NAME?" and the second Enter or
-- click runs `bxos forcequit quit APP --yes` (asks the app to close, kills it after 3 seconds). Esc closes. The list refreshes every 3 seconds.
-- Colors are palette roles only, so the panel follows the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")

local REFRESH_MS = 3000

local P
local str = kit.str

local function selectedApp(s)
	local apps = s.apps or {}
	return apps[s.selected]
end

local function load()
	P.state.lastMs = noctalia.nowMs()
	P:fetch({ "forcequit", "list" }, function(data)
		P.state.apps = data.apps or {}
		if P.state.selected > #P.state.apps then
			P.state.selected = math.max(1, #P.state.apps)
		end
	end)
end

local function quit(app)
	P.state.busy = true
	P.state.confirm = false
	P:render()
	bxos.run({ "forcequit", "quit", str(app.id), "--yes" }, function(ok, msg)
		P.state.busy = false
		if not ok then
			P.state.error = msg ~= "" and msg or "It did not close"
		end
		load()
	end, 30000)
end

local function appRow(app, index, selected)
	local stuck = str(app.state) == "stuck"
	local letters = string.upper(string.sub(str(app.name), 1, 2))
	local detail = tostring(app.windows) .. (app.windows == 1 and " window" or " windows") .. " · " .. tostring(app.memory_mb) .. " MB"
	local kids = {
		ui.column({ width = 34, height = 34, radius = 9, fill = stuck and "error/0.2" or "on_surface/0.08", align = "center", justify = "center" }, {
			ui.label({ text = letters, fontSize = 13, fontWeight = "bold", color = stuck and "error" or "on_surface_variant" }),
		}),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = str(app.name), fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = stuck and "Not responding" or detail, fontSize = 10, color = stuck and "error" or "on_surface_variant", maxLines = 1 }),
		}),
	}
	if stuck then
		table.insert(kids, ui.glyph({ name = "alert-triangle", size = 16, color = "error" }))
	end
	return ui.row({
		key = "app-" .. tostring(index),
		align = "center",
		gap = 10,
		paddingH = 10,
		paddingV = 8,
		radius = 12,
		fill = selected and (stuck and "error/0.16" or "primary/0.14") or (stuck and "error/0.08" or "surface_container"),
		onClick = function()
			P:set({ selected = index, confirm = false })
		end,
	}, kids)
end

local function view(self)
	local s = self.state
	local app = selectedApp(s)
	local head = {
		ui.glyph({ name = "x", size = 20, color = "error" }),
		ui.label({ text = "Force Quit", fontSize = 17, fontWeight = "bold", flexGrow = 1 }),
		ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Look again", onClick = load }),
		ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", tooltip = "Close (Esc)", onClick = function()
			panel.close()
		end }),
	}
	local kids = { ui.row({ align = "center", gap = 8 }, head) }
	if s.confirm and app ~= nil then
		table.insert(kids, ui.column({ gap = 10, paddingH = 14, paddingV = 14, radius = 14, fill = "surface_container" }, {
			ui.row({ align = "center", gap = 8 }, {
				ui.glyph({ name = "alert-triangle", size = 20, color = "error" }),
				ui.label({ text = "Force Quit " .. str(app.name) .. "?", fontSize = 15, fontWeight = "bold", maxLines = 2 }),
			}),
			ui.label({ text = "Unsaved changes in it will be lost. It is asked to close first and killed if it is still there after 3 seconds.", fontSize = 11, color = "on_surface_variant", maxLines = 4 }),
			ui.row({ gap = 8, justify = "end" }, {
				ui.button({ text = "Cancel", glyph = "arrow-back-up", variant = "outline", controlSize = "sm", onClick = function()
					P:set({ confirm = false })
				end }),
				ui.button({ text = "Force Quit", glyph = "skull", variant = "destructive", controlSize = "sm", enabled = not s.busy, onClick = function()
					quit(app)
				end }),
			}),
		}))
		return framework.stack(kids)
	end
	local rows = {}
	for i, a in ipairs(s.apps or {}) do
		if type(a) == "table" then
			table.insert(rows, appRow(a, i, i == s.selected))
		end
	end
	if #rows == 0 then
		local text = s.error ~= nil and s.error or (s.apps == nil and "Looking…" or "No apps are open")
		table.insert(rows, ui.column({ paddingV = 20, align = "center", gap = 6 }, {
			ui.glyph({ name = s.error ~= nil and "alert-triangle" or "apps", size = 22, color = s.error ~= nil and "error" or "on_surface_variant" }),
			ui.label({ text = text, fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 4 }),
			s.error ~= nil and ui.label({ text = "Use the crosshair instead: bxos forcequit --pick", fontSize = 11, color = "on_surface_variant", textAlign = "center" }) or ui.spacer({ height = 0 }),
		}))
	end
	table.insert(kids, ui.scroll({ flexGrow = 1, gap = 6 }, rows))
	table.insert(kids, ui.row({ align = "center", gap = 8 }, {
		ui.label({ text = s.busy and "Closing…" or "Select an app, then Force Quit", fontSize = 10, color = "on_surface_variant", flexGrow = 1 }),
		ui.button({ text = "Cancel", variant = "ghost", controlSize = "sm", onClick = function()
			panel.close()
		end }),
		ui.button({ text = "Force Quit", glyph = "skull", variant = "destructive", controlSize = "sm", enabled = app ~= nil and not s.busy, onClick = function()
			P:set({ confirm = true })
		end }),
	}))
	if s.error ~= nil and #(s.apps or {}) > 0 then
		table.insert(kids, ui.label({ text = s.error, fontSize = 10, color = "error", maxLines = 2 }))
	end
	return framework.stack(kids)
end

P = framework.panel({
	plugin = "bxos/forcequit",
	id = "panel",
	swappable = false,
	state = function()
		return { apps = nil, selected = 1, confirm = false, busy = false, error = nil, lastMs = 0 }
	end,
	open = function(self)
		panel.setWantsSecondTicks(true)
		load()
	end,
	view = view,
	keys = {
		Escape = "close",
		Up = function(self)
			self:move(-1, #(self.state.apps or {}))
		end,
		Down = function(self)
			self:move(1, #(self.state.apps or {}))
		end,
	},
	submit = function(self)
		local app = selectedApp(self.state)
		if app == nil or self.state.busy then
			return
		end
		if self.state.confirm then
			quit(app)
		else
			self:set({ confirm = true })
		end
	end,
})

-- The host calls these globals by name.
function onOpen(context)
	kit.frostOn("forcequit:panel")
	P:open(context)
end

function onClose()
	kit.frostOff("forcequit:panel")
	panel.setWantsSecondTicks(false)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end

function update()
	if not P.state.confirm and not P.state.busy and noctalia.nowMs() - (P.state.lastMs or 0) >= REFRESH_MS then
		load()
	end
end
