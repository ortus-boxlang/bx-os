--!nonstrict
-- The widgets the Boxy settings pages share, on top of kit.luau: headings, labelled rows, choice buttons, inputs, list rows and
-- two-click confirm buttons. Pure builders: a page keeps its own state in the context the panel hands it.

local kit = require("./kit.luau")

local M = {}

local str = kit.str

-- A grey line of explanation that wraps.
function M.note(text, tone)
	return ui.label({ text = str(text), fontSize = 11, color = tone or "on_surface_variant", maxLines = 6 })
end

-- A caps heading over a card of rows.
function M.group(title, kids, right)
	return ui.column({ gap = 6 }, { kit.section(title, right), kit.card(kids, { gap = 10 }) })
end

-- A label (with an optional hint) on the left and a control on the right.
function M.row(label, hint, control)
	local mid = { ui.label({ text = label, fontSize = 13 }) }
	if hint and hint ~= "" then
		table.insert(mid, M.note(hint))
	end
	local kids = { ui.column({ flexGrow = 1, gap = 2 }, mid) }
	if control then
		table.insert(kids, control)
	end
	return ui.row({ align = "center", gap = 12 }, kids)
end

-- A switch row. onChange gets a real true or false.
function M.switch(key, label, hint, checked, onChange)
	return M.row(label, hint, kit.toggle({ key = key, checked = checked == true, onChange = onChange }))
end

-- Choice buttons side by side. options = { { id, text } }.
function M.segment(key, options, current, onSelect)
	local kids = {}
	for _, option in ipairs(options) do
		local on = str(option[1]) == str(current)
		table.insert(kids, kit.pill(key .. "-" .. str(option[1]), nil, option[2], function()
			onSelect(option[1])
		end, on and "primary" or "soft"))
	end
	return ui.row({ gap = 6, align = "center" }, kids)
end

-- A labelled text input. The key holds a generation so a revert shows the saved value again.
function M.input(key, label, value, placeholder, onChange, secret)
	local kids = {}
	if label and label ~= "" then
		table.insert(kids, ui.label({ text = label, fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }))
	end
	table.insert(kids, ui.input({
		key = key,
		value = str(value),
		placeholder = placeholder or "",
		password = secret == true,
		controlSize = "sm",
		onChange = onChange,
	}))
	return ui.column({ gap = 4, flexGrow = 1 }, kids)
end

-- A slider with its label and value.
function M.slider(key, label, value, min, max, step, shown, onChange)
	return ui.column({ gap = 4 }, {
		ui.row({ align = "center", gap = 8 }, {
			ui.label({ text = label, fontSize = 13, flexGrow = 1 }),
			ui.label({ text = str(shown), fontSize = 12, fontWeight = "bold" }),
		}),
		ui.slider({ key = key, min = min, max = max, step = step, value = value, onChange = function(v)
			onChange(tonumber(v) or value)
		end }),
	})
end

-- A small button.
function M.button(key, text, glyph, onClick, style)
	return kit.pill(key, glyph, text, onClick, style or "soft")
end

-- One line of a list: a glyph, a title over a small line, badges, then buttons.
function M.item(key, glyph, title, sub, badges, buttons)
	local mid = { ui.label({ text = str(title), fontSize = 13, maxLines = 1 }) }
	if sub and sub ~= "" then
		table.insert(mid, ui.label({ text = str(sub), fontSize = 10, color = "on_surface_variant", maxLines = 2 }))
	end
	local kids = { ui.glyph({ name = glyph, size = 18, color = "on_surface_variant" }), ui.column({ flexGrow = 1, gap = 2 }, mid) }
	for _, badge in ipairs(badges or {}) do
		table.insert(kids, badge)
	end
	for _, button in ipairs(buttons or {}) do
		table.insert(kids, button)
	end
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 8, radius = 12, fill = "on_surface/0.05" }, kids)
end

-- A stat tile for the Activity page.
function M.stat(label, value)
	return ui.column({ flexGrow = 1, gap = 2, paddingH = 14, paddingV = 12, radius = 16, fill = "on_surface/0.06" }, {
		ui.label({ text = str(value), fontSize = 22, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = string.upper(label), fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }),
	})
end

-- What a page shows while a part of it cannot be read.
function M.unavailable(data)
	return M.group("Not available", {
		M.note(str(data.error) ~= "" and data.error or "This part cannot be read right now.", "error"),
		M.note(data.hint),
	})
end

-- 2048 -> "2 KB".
function M.size(bytes)
	local n = tonumber(bytes) or 0
	local units = { "B", "KB", "MB", "GB" }
	local i = 1
	while n >= 1024 and i < #units do
		n /= 1024
		i += 1
	end
	if i == 1 or n >= 100 then
		return string.format("%d %s", math.floor(n + 0.5), units[i])
	end
	return string.format("%.1f %s", n, units[i])
end

return M
