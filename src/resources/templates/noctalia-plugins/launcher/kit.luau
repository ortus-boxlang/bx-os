--!nonstrict
-- BxOS panel kit: the small pieces every panel of the BxOS Noctalia plugins builds the same way (a nil-safe string, a search row, tab chips, a
-- footer bar, a grid of tiles, a guard against a double Enter, a guard against a late answer). Each piece is a plain function that takes a table
-- of options and returns what it makes; the kit keeps no state of its own except the closures `sequence` and `once` hand back, so a panel owns
-- its state and its render() and uses the kit only to build and guard. The same file ships in every plugin (the test keeps the copies identical).
--
--   kit.str(v)                       tostring that gives "" for nil
--   kit.sequence()                   { next() -> token, isCurrent(token) -> bool }: take a token before an async call, drop the answer when it is stale
--   kit.once(ms)                     a guard function: true the first time, then false until ms have passed (Enter reaches a panel twice)
--   kit.clamp(index, delta, count)   a selection moved by delta and kept inside 1..count (stays 1 when count is 0)
--   kit.searchRow(opts)              { glyph, key, value, placeholder, count, fontSize, glyphSize, paddingH, paddingV, radius, fill, focus (default true), onChange, onSubmit } -> the search row
--   kit.dropdown(opts)               { key, label, value, options = {{id, text}}, open, onToggle(open), onSelect(id) } -> a choice that opens a pick list under it (the caller keeps `open`)
--   kit.tabRow(opts)                 { tabs = {id | {id, label, glyph}}, current, onSelect(id), keyPrefix, gap, paddingH, paddingV } -> a centered capsule of tab pills
--   kit.footer(opts)                 { hint, hintColor, hintSize, leading = {nodes}, buttons = {nodes} } -> the bar at the bottom of a panel
--   kit.grid(opts)                   { items = {nodes}, columns, gap, justify } -> a list of rows to put in a scroll
--   kit.screenSize()                 the focused output's logical width and height (a window-mode panel lays itself out from it)
--   kit.windowButton(plugin, panel)  the footer button that swaps a popup and its window ("Window  F3" / "Popup  F3"); F3 calls kit.swap too
--   kit.swap(plugin, panel)          swaps the popup and its window (bxos.swapWindow)
--   kit.frostOn(id) / kit.frostOff(id)  first line of a panel's onOpen / onClose: the bar is frosted while the panel is open (bxos appearance bar frost)
-- Colors are palette roles only, so a panel built from the kit follows the active theme.

local bxos = require("./bxos.luau")

local M = {}

-- tostring that gives "" for nil.
function M.str(v)
	if v == nil then
		return ""
	end
	return tostring(v)
end

-- A late-answer guard: `local seq = kit.sequence()`, `local mine = seq.next()` before an async call, and in its callback
-- `if not seq.isCurrent(mine) then return end`.
function M.sequence()
	local n = 0
	return {
		next = function()
			n += 1
			return n
		end,
		isCurrent = function(token)
			return token == n
		end,
	}
end

-- A double-submit guard: `local once = kit.once(300)`, then `if not once() then return end`.
function M.once(ms)
	local last = -ms
	return function()
		local now = noctalia.nowMs()
		if now - last < ms then
			return false
		end
		last = now
		return true
	end
end

-- A selection moved by delta and kept inside 1..count.
function M.clamp(index, delta, count)
	if count <= 0 then
		return 1
	end
	return math.max(1, math.min(count, index + delta))
end

-- The search row: a glyph, the input (focused, frameless, grows) and an optional count on the right.
-- opts.key must change to reset the input (panels bump a counter when they open).
function M.searchRow(opts)
	local children = {
		ui.glyph({ name = opts.glyph or "search", size = opts.glyphSize or 18, color = "on_surface_variant" }),
		ui.input({
			key = opts.key,
			value = opts.value or "",
			placeholder = opts.placeholder or "",
			fontSize = opts.fontSize or 16,
			frameVisible = false,
			focus = opts.focus ~= false,
			flexGrow = 1,
			onChange = opts.onChange or "onQueryChanged",
			onSubmit = opts.onSubmit or "onSubmit",
		}),
	}
	if opts.count ~= nil then
		table.insert(children, ui.label({ text = M.str(opts.count), fontSize = 11, color = "on_surface_variant" }))
	end
	return ui.row({
		align = "center",
		gap = 10,
		paddingH = opts.paddingH or 14,
		paddingV = opts.paddingV or 6,
		radius = opts.radius,
		fill = opts.fill,
	}, children)
end

-- A row of tab pills, centered in a soft capsule. A tab is an id or { id, label, glyph }; the current one is a filled pill with its icon and
-- label, the others show the icon alone (or the label when a tab has no icon) with the label as the tooltip. The current one is highlighted
-- (nil highlights none); a click calls onSelect(id).
function M.tabRow(opts)
	local pills = {}
	for _, tab in ipairs(opts.tabs) do
		local id = tab
		local label = tab
		local glyph = nil
		if type(tab) == "table" then
			id = tab[1]
			label = tab[2] or tab[1]
			glyph = tab[3]
		end
		local on = id ~= nil and id == opts.current
		local color = on and "on_primary" or "on_surface_variant"
		local inner = {}
		if glyph ~= nil then
			table.insert(inner, ui.glyph({ name = glyph, size = 16, color = color }))
		end
		if on or glyph == nil then
			table.insert(inner, ui.label({ text = M.str(label), fontSize = 13, fontWeight = on and "bold" or "normal", color = color }))
		end
		table.insert(pills, ui.row({
			key = (opts.keyPrefix or "tab-") .. M.str(id),
			gap = 6,
			align = "center",
			justify = "center",
			paddingH = (on or glyph == nil) and 14 or 11,
			paddingV = 7,
			radius = 18,
			fill = on and "primary" or "on_surface/0.0",
			tooltip = M.str(label),
			onClick = function()
				opts.onSelect(id)
			end,
		}, inner))
	end
	return ui.row({ justify = "center", paddingH = opts.paddingH or 10, paddingV = opts.paddingV or 2 }, {
		ui.row({ gap = opts.gap or 4, align = "center", paddingH = 5, paddingV = 5, radius = 24, fill = "on_surface/0.07" }, pills),
	})
end

-- The footer bar: a hint that grows, then the buttons.
function M.footer(opts)
	local children = {}
	for _, b in ipairs(opts.leading or {}) do
		table.insert(children, b)
	end
	table.insert(
		children,
		ui.label({
			text = M.str(opts.hint),
			fontSize = opts.hintSize or 12,
			color = opts.hintColor or "on_surface_variant",
			flexGrow = 1,
			maxLines = 1,
		})
	)
	for _, b in ipairs(opts.buttons or {}) do
		table.insert(children, b)
	end
	return ui.row({ align = "center", gap = 8, paddingH = 14, paddingV = 8, fill = "surface_container", radius = 10 }, children)
end

-- Items chunked into rows of `columns` (the last row may be short), left aligned by default.
function M.grid(opts)
	local rows = {}
	local current = {}
	for _, item in ipairs(opts.items) do
		table.insert(current, item)
		if #current == opts.columns then
			table.insert(rows, ui.row({ gap = opts.gap or 4, justify = opts.justify or "start" }, current))
			current = {}
		end
	end
	if #current > 0 then
		table.insert(rows, ui.row({ gap = opts.gap or 4, justify = opts.justify or "start" }, current))
	end
	return rows
end

-- The focused output's logical size; 1280x800 when Noctalia does not say.
function M.screenSize()
	local list = noctalia.outputs() or {}
	local focus = noctalia.focusedOutputName()
	for _, o in ipairs(list) do
		if focus == nil or o.name == focus then
			local scale = tonumber(o.scale) or 1
			if scale <= 0 then
				scale = 1
			end
			return (tonumber(o.width) or 1280) / scale, (tonumber(o.height) or 800) / scale
		end
	end
	return 1280, 800
end

-- Swaps a popup and its window: plugin "bxos/launcher", panel "emoji" (the popup's entry id).
function M.swap(plugin, panelId)
	bxos.swapWindow(plugin, panelId)
end

-- The footer button that swaps popup and window.
function M.windowButton(plugin, panelId)
	local window = bxos.isWindow()
	return ui.button({
		key = "kit-window",
		text = window and "Popup  F3" or "Window  F3",
		glyph = window and "arrows-minimize" or "arrows-maximize",
		variant = "ghost",
		controlSize = "sm",
		onClick = function()
			M.swap(plugin, panelId)
		end,
	})
end


-- ---------------------------------------------------------------------------------------------------------------------------------------
-- SPIKE additions for panel unison: every panel is header, optional tabs, caps sections, rows, a pill footer.

-- A pill button. style: "primary" (filled), "soft" (default), "danger".
function M.pill(key, glyph, text, onClick, style)
	local fill = "on_surface/0.10"
	local color = "on_surface"
	if style == "primary" then
		fill = "primary"
		color = "on_primary"
	elseif style == "danger" then
		fill = "error/0.18"
		color = "error"
	end
	local kids = {}
	if glyph then
		table.insert(kids, ui.glyph({ name = glyph, size = 15, color = color }))
	end
	if text and text ~= "" then
		table.insert(kids, ui.label({ text = text, fontSize = 12, fontWeight = style == "primary" and "bold" or "normal", color = color }))
	end
	return ui.row({ key = key, gap = 6, align = "center", justify = "center", paddingH = 14, paddingV = 8, radius = 18, fill = fill, onClick = onClick }, kids)
end

-- A dropdown: a row showing the current choice that opens a list of choices under it. The caller keeps whether it is open (a store key) and
-- redraws on onToggle, so the kit holds no state. opts { key, label, value, options = { { id, text } }, open, onToggle(open), onSelect(id) }.
function M.dropdown(opts)
	local current = tostring(opts.value)
	local shown = current
	for _, o in ipairs(opts.options or {}) do
		if tostring(o[1]) == current then
			shown = o[2]
		end
	end
	local head = ui.row({ key = opts.key, gap = 8, align = "center", paddingH = 14, paddingV = 9, radius = 14, fill = "on_surface/0.10", onClick = function() opts.onToggle(not opts.open) end }, {
		ui.label({ text = shown, fontSize = 13, flexGrow = 1, maxLines = 1 }),
		ui.glyph({ name = opts.open and "chevron-up" or "chevron-down", size = 16, color = "on_surface_variant" }),
	})
	local kids = {}
	if opts.label and opts.label ~= "" then
		table.insert(kids, ui.label({ text = opts.label, fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }))
	end
	table.insert(kids, head)
	if opts.open then
		local rows = {}
		for _, o in ipairs(opts.options or {}) do
			local on = tostring(o[1]) == current
			table.insert(rows, ui.row({ key = opts.key .. "-" .. tostring(o[1]), gap = 8, align = "center", paddingH = 14, paddingV = 8, radius = 10, fill = on and "primary/0.14" or "on_surface/0.04", onClick = function()
				opts.onToggle(false)
				opts.onSelect(o[1])
			end }, {
				ui.label({ text = o[2], fontSize = 12, fontWeight = on and "bold" or "normal", flexGrow = 1, maxLines = 1 }),
				on and ui.glyph({ name = "check", size = 14, color = "primary" }) or ui.spacer({}),
			}))
		end
		table.insert(kids, ui.column({ gap = 3 }, rows))
	end
	return ui.column({ gap = 5 }, kids)
end

-- A small rounded label: a band ("5 GHz"), a state ("Saved"), a VPN name. tone: "primary" | "warning" | "error" | nil (neutral).
function M.badge(text, tone, glyph)
	local color = tone or "on_surface_variant"
	local fill = tone and (tone .. "/0.16") or "on_surface/0.10"
	local kids = {}
	if glyph then
		table.insert(kids, ui.glyph({ name = glyph, size = 11, color = color }))
	end
	table.insert(kids, ui.label({ text = text, fontSize = 10, fontWeight = "bold", color = color }))
	return ui.row({ gap = 4, align = "center", paddingH = 8, paddingV = 3, radius = 10, fill = fill }, kids)
end

-- The panel header: an icon plate, the name, a caps caption, and the big number on the right.
-- opts { glyph, title, caption, stat, statLabel, tone ("primary" default | "error" | "warning" | "muted"), badges = {nodes} }
function M.header(opts)
	local tone = opts.tone or "primary"
	local plateFill = tone == "muted" and "on_surface/0.10" or tone
	local plateColor = tone == "muted" and "on_surface_variant" or ("on_" .. tone)
	local left = {
		ui.label({ text = opts.title, fontSize = 17, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = string.upper(opts.caption or ""), fontSize = 10, fontWeight = "bold", color = "on_surface_variant", maxLines = 1 }),
	}
	if opts.badges and #opts.badges > 0 then
		table.insert(left, ui.row({ gap = 6, paddingV = 2 }, opts.badges))
	end
	local row = {
		ui.column({ width = 48, height = 48, radius = 24, fill = plateFill, align = "center", justify = "center" }, {
			ui.glyph({ name = opts.glyph, size = 24, color = plateColor }),
		}),
		ui.column({ gap = 2, flexGrow = 1 }, left),
	}
	if opts.stat ~= nil then
		table.insert(row, ui.column({ gap = 0, align = "end" }, {
			ui.label({ text = M.str(opts.stat), fontSize = 28, fontWeight = "bold", color = tone == "muted" and "on_surface_variant" or tone }),
			ui.label({ text = string.upper(opts.statLabel or ""), fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }),
		}))
	end
	return ui.row({ gap = 12, align = "center" }, row)
end

-- A caps section title with a line, and optional content on the right.
function M.section(title, right)
	local kids = { ui.label({ text = string.upper(title), fontSize = 10, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 }) }
	if right then
		table.insert(kids, right)
	end
	return ui.column({ gap = 6 }, { ui.row({ align = "center", gap = 8 }, kids), ui.separator({}) })
end

-- A label on the left and a value on the right (details tables).
function M.kv(label, value, tone)
	return ui.row({ align = "center", gap = 8 }, {
		ui.label({ text = label, fontSize = 12, color = "on_surface_variant", flexGrow = 1 }),
		ui.label({ text = M.str(value), fontSize = 12, fontWeight = "bold", color = tone or "on_surface", maxLines = 1 }),
	})
end

-- A list row: a glyph, a title with a small line under it, badges, a trailing node. active = tinted. onClick toggles an expanded row.
-- opts { key, glyph, title, sub, badges = {nodes}, trailing (node), active, onClick }
function M.listRow(opts)
	local mid = { ui.label({ text = opts.title, fontSize = 13, fontWeight = opts.active and "bold" or "normal", maxLines = 1 }) }
	if opts.sub and opts.sub ~= "" then
		table.insert(mid, ui.label({ text = opts.sub, fontSize = 10, color = "on_surface_variant", maxLines = 1 }))
	end
	local lead = ui.glyph({ name = opts.glyph, size = 18, color = opts.active and "primary" or "on_surface" })
	if opts.thumb and opts.thumb ~= "" then
		-- A small picture (a theme's wallpaper) in place of the glyph.
		lead = ui.image({ key = (opts.key or "li") .. "-img", path = opts.thumb, fit = "cover", radius = 8, width = 64, height = 38 })
	end
	local kids = {
		lead,
		ui.column({ gap = 1, flexGrow = 1 }, mid),
	}
	for _, b in ipairs(opts.badges or {}) do
		table.insert(kids, b)
	end
	if opts.trailing then
		table.insert(kids, opts.trailing)
	end
	return ui.row({ key = opts.key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 14, fill = opts.active and "primary/0.14" or "on_surface/0.05", onClick = opts.onClick }, kids)
end

-- A bar chart from numbers (0..max). The last bar is the newest and is filled; the rest are softer.
function M.chart(values, opts)
	opts = opts or {}
	local max = opts.max or 1
	for _, v in ipairs(values) do
		if v > max then
			max = v
		end
	end
	local h = opts.height or 56
	local bars = {}
	for i, v in ipairs(values) do
		local bh = math.max(3, math.floor(h * v / max))
		table.insert(bars, ui.column({ flexGrow = 1, height = h, justify = "end" }, {
			ui.box({ height = bh, radius = 3, fill = i == #values and (opts.tone or "primary") or ((opts.tone or "primary") .. "/0.45") }),
		}))
	end
	return ui.row({ gap = 3, height = h, align = "end" }, bars)
end

-- A slider line: glyph, label, value, slider. opts { key, glyph, label, value, min, max, suffix, onChange }
function M.sliderRow(opts)
	return ui.column({ gap = 4 }, {
		ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = opts.glyph, size = 16, color = "on_surface_variant" }),
			ui.label({ text = opts.label, fontSize = 12, flexGrow = 1 }),
			ui.label({ text = M.str(opts.value) .. (opts.suffix or ""), fontSize = 12, fontWeight = "bold" }),
		}),
		ui.slider({ key = opts.key, min = opts.min or 0, max = opts.max or 100, step = opts.step or 1, value = opts.value, onChange = opts.onChange }),
	})
end

-- A switch. Noctalia hands the new state over as the text "true" or "false", and in Luau any text counts as yes, so onChange gets a
-- real true or false here. Panels use this one, never ui.toggle. opts { checked, onChange, key, enabled, ... }
function M.toggle(opts)
	local props = table.clone(opts)
	if opts.onChange then
		props.onChange = function(v)
			opts.onChange(v == true or v == "true")
		end
	end
	return ui.toggle(props)
end

-- A label with a hint on the left and a toggle on the right. opts { label, hint, checked, onChange }
function M.toggleRow(opts)
	local mid = { ui.label({ text = opts.label, fontSize = 13 }) }
	if opts.hint then
		table.insert(mid, ui.label({ text = opts.hint, fontSize = 10, color = "on_surface_variant" }))
	end
	return ui.row({ align = "center", gap = 8 }, { ui.column({ flexGrow = 1, gap = 1 }, mid), M.toggle({ checked = opts.checked, onChange = opts.onChange }) })
end

-- A card: a soft rounded block. kids is a list of nodes. opts { gap, flexGrow, tone }
function M.card(kids, opts)
	opts = opts or {}
	return ui.column({ gap = opts.gap or 8, flexGrow = opts.flexGrow, paddingH = 14, paddingV = 12, radius = 16, fill = opts.tone and (opts.tone .. "/0.14") or "on_surface/0.06" }, kids)
end

-- Frosts the bar while a panel is open: call frostOn(id) first thing in the panel's onOpen and frostOff(id) in its onClose. A panel file
-- cannot wrap those hooks (Noctalia binds them when the file loads), so each panel calls these two itself. The CLI keeps a count of open
-- panels, so two that overlap restore the bar only when the last one closes. A failed call leaves the bar as it was.
function M.frostOn(id)
	bxos.run({ "appearance", "bar", "frost", "on", id })
end

function M.frostOff(id)
	bxos.run({ "appearance", "bar", "frost", "off", id })
end

return M
