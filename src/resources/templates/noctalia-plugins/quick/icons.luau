--!nonstrict
-- BxOS Quick settings, page 3: the icon set chooser (like the theme switcher). It is the panel `icons` of bxos/quick, opened by the "Icons" row of
-- the first page (panel.luau), the Appearance menu or `noctalia msg panel-toggle bxos/quick:icons`. Set list on the left (the one in use marked
-- "Active", sets that are not installed marked "Install"), nine sample icons of the highlighted set on the right, drawn in the active theme's colours.
--
-- Keys: type to filter, Up/Down/PageUp/PageDown move, Enter applies, Esc closes. Paste a git URL in the box and press Enter to install a set from it.
-- Data: `bxos appearance icons list --json` on every open, `appearance icons preview ID --json` for the samples of the highlighted set.
-- Apply: `bxos appearance icons ID --yes`, Redraw: `appearance icons redraw`. Papirus is installed by the apply step; Fluent is a system package you install yourself.
-- Colors are palette roles only, so the panel follows the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local sets = {} -- every set from bxos
local current = nil -- id of the set in use
local visible = {} -- filtered view: indexes into `sets`
local selected = 1 -- index into `visible`
local fresh = true -- the panel was just opened: start on the active set, not on the last one looked at
local query = ""
local inputKey = 0
local errorText = nil
local loading = false
local applying = nil -- label of the set being applied
local asked = {} -- sets whose samples were asked for in this session of the panel
local submitOnce = kit.once(300)

local str = kit.str

local function isUrl(text)
	local t = noctalia.string.trim(text or "")
	return t:sub(1, 8) == "https://" or t:sub(1, 1) == "/"
end

local function refilter()
	local keepId = nil
	local sel = visible[selected]
	if not fresh and sel ~= nil and sets[sel] ~= nil then
		keepId = sets[sel].id
	end

	visible = {}
	local q = noctalia.string.trim(query)
	for i, set in ipairs(sets) do
		if q == "" or isUrl(q) or noctalia.fuzzyScore(q, str(set.label)) ~= nil or noctalia.fuzzyScore(q, str(set.id)) ~= nil then
			table.insert(visible, i)
		end
	end

	selected = 1
	local target = keepId
	if target == nil and q == "" then
		target = current
	end
	if target ~= nil then
		for vi, si in ipairs(visible) do
			if sets[si].id == target then
				selected = vi
				break
			end
		end
	end
end

local function selectedSet()
	local si = visible[selected]
	if si == nil then
		return nil
	end
	return sets[si]
end

local function stateOf(set)
	if set.id == current then
		return "Active"
	end
	if set.available == true then
		return ""
	end
	if set.kind == "system" then
		return set.id == "papirus" and "Install" or "Not installed"
	end
	return "Missing"
end

local function samples(set)
	local nodes = {}
	local files = type(set.previews) == "table" and set.previews or {}
	for i = 1, 9 do
		local path = str(files[i])
		if path ~= "" and noctalia.fileExists(path) then
			table.insert(nodes, ui.image({ key = "ico-" .. str(set.id) .. "-" .. i, path = path, fit = "contain", width = 92, height = 92 }))
		else
			table.insert(nodes, ui.column({ width = 92, height = 92, radius = 14, fill = "on_surface/0.05" }, {}))
		end
	end
	return nodes
end

local function render()
	local search = kit.searchRow({ key = "search-" .. inputKey, value = query, placeholder = "Search icon sets, or paste a git URL to install one…" })

	local rows = {}
	if loading and #sets == 0 then
		table.insert(rows, ui.label({ text = "Loading icon sets…", fontSize = 13, color = "on_surface_variant" }))
	elseif errorText ~= nil and #sets == 0 then
		table.insert(rows, ui.label({ text = errorText, fontSize = 12, color = "error", maxLines = 6 }))
	elseif #visible == 0 then
		table.insert(rows, ui.label({ text = "No matching icon sets", fontSize = 13, color = "on_surface_variant" }))
	end
	for vi, si in ipairs(visible) do
		local set = sets[si]
		local isSel = vi == selected
		local state = stateOf(set)
		local children = {
			ui.column({ flexGrow = 1, gap = 1 }, {
				ui.label({
					text = str(set.label),
					fontSize = 14,
					fontWeight = isSel and "semibold" or "normal",
					color = isSel and "on_surface" or "on_surface_variant",
					maxLines = 1,
				}),
				ui.label({ text = (set.kind == "system" and state ~= "" and state ~= "Active") and "Package" or str(set.source), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
			}),
		}
		if state == "Active" then
			table.insert(children, kit.badge("Active", "primary", "check"))
		elseif state ~= "" then
			table.insert(children, kit.badge(state, "warning"))
		end
		table.insert(rows, ui.row({
			key = "set-" .. str(set.id),
			align = "center",
			gap = 6,
			paddingH = 12,
			paddingV = 8,
			radius = 8,
			-- An explicit transparent fill: a nil fill keeps the retained one.
			fill = isSel and "on_surface/0.08" or "on_surface/0",
			onClick = function()
				if vi == selected then
					onSubmit()
				else
					selected = vi
					render()
					askSamples()
				end
			end,
		}, children))
	end
	local sel = selectedSet()
	local list = ui.scroll({
		width = 300,
		height = 420,
		gap = 2,
		padding = 8,
		revealKey = sel and ("set-" .. str(sel.id)) or nil,
	}, rows)

	-- Right: nine sample icons (or a screenshot of a system set that is not installed), then what the set is.
	local right
	if sel == nil then
		right = ui.column({ flexGrow = 1, padding = 14, align = "center", justify = "center" }, {
			ui.label({ text = "", fontSize = 12 }),
		})
	else
		local preview
		local shot = str(sel.screenshot)
		local files = type(sel.previews) == "table" and sel.previews or {}
		if #files == 0 and shot ~= "" and noctalia.fileExists(shot) then
			preview = ui.image({ key = "shot-" .. str(sel.id), path = shot, fit = "contain", radius = 10, height = 300 })
		else
			local grid = kit.grid({ items = samples(sel), columns = 3, gap = 14, justify = "center" })
			preview = ui.column({ gap = 14, align = "center", padding = 8 }, grid)
		end
		local note = str(sel.source)
		if sel.kind == "system" and sel.available ~= true then
			if sel.id == "papirus" then
				note = "Papirus is installed from the package " .. str(sel.package) .. " when you apply it."
			else
				note = "Fluent is a system package (" .. str(sel.package) .. ", on Arch from the AUR). Install it, then apply it here."
			end
		elseif sel.kind == "user" then
			note = "Installed by you. Remove it from the Appearance menu."
		elseif sel.kind == "system" then
			note = note .. "  ·  drawn by the icon package itself"
		else
			note = note .. "  ·  drawn in the colours of your theme"
		end
		right = ui.column({ flexGrow = 1, padding = 14, gap = 10 }, {
			preview,
			ui.label({ text = note, fontSize = 12, color = "on_surface_variant", maxLines = 3 }),
		})
	end

	local status = "Switch icon set"
	if sel ~= nil then
		status = str(sel.label) .. "  ·  " .. str(sel.theme)
	end
	local statusColor = "on_surface_variant"
	if isUrl(query) then
		status = "Press Enter to install an icon set from " .. noctalia.string.trim(query)
		statusColor = "primary"
	elseif applying ~= nil then
		status = "Applying " .. applying .. "…"
		statusColor = "primary"
	elseif errorText ~= nil and #sets > 0 then
		status = errorText
		statusColor = "error"
	end
	local footer = kit.footer({
		leading = { ui.button({ glyph = "arrow-left", text = "Quick settings", variant = "ghost", controlSize = "sm", onClick = "onBack" }) },
		hint = status,
		hintColor = statusColor,
		buttons = {
			ui.button({ glyph = "refresh", text = "Redraw", variant = "ghost", controlSize = "sm", onClick = "onRedraw" }),
			ui.row({ gap = 2 }, bxos.windowButtons({ plugin = "bxos/quick", panel = "icons" })),
			ui.button({
				text = isUrl(query) and "Install  ↵" or "Apply  ↵",
				variant = "primary",
				controlSize = "sm",
				enabled = (isUrl(query) or (sel ~= nil and sel.kind ~= nil)) and applying == nil,
				onClick = "onSubmit",
			}),
		},
	})

	panel.render(ui.column({ fill = "surface", flexGrow = 1, gap = 6, padding = 6 }, {
		search,
		ui.separator({}),
		ui.row({ height = bxos.isWindow() and 540 or 420, gap = 0, align = "start" }, {
			list,
			ui.separator({ orientation = "vertical" }),
			right,
		}),
		footer,
	}))
end

local function fetch()
	loading = true
	bxos.json({ "appearance", "icons", "list", "--json" }, function(result, err)
		loading = false
		if err ~= nil then
			errorText = err
		else
			errorText = nil
			sets = type(result.sets) == "table" and result.sets or {}
			current = type(result.current) == "string" and result.current or nil
			refilter()
			fresh = false
		end
		render()
		askSamples()
	end)
end

-- Draw the nine samples of the highlighted set once per panel session, then read the list again so they show.
function askSamples()
	local set = selectedSet()
	if set == nil or asked[set.id] == true then
		return
	end
	if type(set.previews) == "table" and #set.previews > 0 then
		asked[set.id] = true
		return
	end
	asked[set.id] = true
	bxos.run({ "appearance", "icons", "preview", str(set.id) }, function(ok)
		if ok then
			fetch()
		end
	end, 60000)
end

local function move(delta)
	if #visible == 0 then
		return
	end
	selected = kit.clamp(selected, delta, #visible)
	render()
	askSamples()
end

function onQueryChanged(value)
	query = value or ""
	refilter()
	render()
	askSamples()
end

function onSubmit()
	-- Enter can reach us both through the input's onSubmit and onKey("Return").
	if not submitOnce() then
		return
	end
	if applying ~= nil then
		return
	end
	if isUrl(query) then
		local source = noctalia.string.trim(query)
		applying = source
		render()
		bxos.run({ "appearance", "icons", "install", source, "--yes" }, function(ok, message)
			applying = nil
			if not ok then
				noctalia.notifyError("Icons", message ~= "" and message or ("Could not install " .. source))
			end
			query = ""
			inputKey += 1
			fetch()
		end, 300000)
		return
	end
	local set = selectedSet()
	if set == nil then
		return
	end
	local id = str(set.id)
	applying = str(set.label)
	render()
	bxos.run({ "appearance", "icons", id, "--yes" }, function(ok, message)
		applying = nil
		if not ok then
			noctalia.notifyError("Icons", message ~= "" and message or ("Could not apply " .. id))
		end
	end, 600000)
	panel.close()
end

function onRedraw()
	bxos.run({ "appearance", "icons", "redraw" }, function(ok, message)
		if not ok then
			noctalia.notifyError("Icons", message ~= "" and message or "Could not redraw the icons")
		end
		asked = {}
		fetch()
	end, 120000)
end

-- Back to page 1. Opening a panel replaces the open one (the shell keeps one panel in its slot), so this does not close first.
function onBack()
	noctalia.togglePanel("bxos/quick:panel")
end

function onKey(chord, pressed)
	if not pressed then
		return
	end
	if chord == "Up" then
		move(-1)
	elseif chord == "Down" then
		move(1)
	elseif chord == "Page_Up" then
		move(-8)
	elseif chord == "Page_Down" then
		move(8)
	elseif chord == "Return" or chord == "KP_Enter" then
		onSubmit()
	end
end

function onOpen(_context)
	kit.frostOn("quick:icons")
	query = ""
	inputKey += 1
	applying = nil
	errorText = nil
	asked = {}
	fresh = true
	refilter()
	render()
	fetch()
end

function onClose()
	kit.frostOff("quick:icons")
end
