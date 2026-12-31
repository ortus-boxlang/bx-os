--!nonstrict
-- The Clipboard panel: a wide panel with the history on the left and a preview of the chosen entry on the right (text in full, images as
-- pictures). Reads `bxos clipboard list|show`; Copy, Pin, Save and Delete run the same CLI verbs. Nothing about the history lives here.
-- Keys: type to search, Up/Down/PageUp/PageDown move, Enter copies the entry back to the clipboard and closes, F3 detaches or docks, Esc closes.
-- Clear history (`clipboard clear --yes`) asks twice. Super+Ctrl+V opens it; its window twin is `clipboard-window`.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")

local bxos = require("./bxos.luau")

local lastRev = nil
local query = ""
local armedDelete = nil
local armedClear = false

local FILTERS = { { "all", "All" }, { "pinned", "Pinned" }, { "image", "Images" }, { "link", "Links" }, { "code", "Code" } }
local KIND_GLYPH = { text = "file-text", link = "link", code = "code", image = "photo" }

local function entries()
	local d = store.data("d_clip", { entries = {} })
	return d.entries or {}
end

local function filtered()
	local f = store.str(store.get("cb_filter"), "all")
	local out = {}
	for _, e in ipairs(entries()) do
		if f == "all" or (f == "pinned" and e.pinned == true) or e.kind == f then
			table.insert(out, e)
		end
	end
	return out
end

local function selected()
	local id = store.str(store.get("cb_sel"), "")
	local list = filtered()
	for _, e in ipairs(list) do
		if tostring(e.id) == id then
			return e
		end
	end
	return list[1]
end

local function refreshList()
	local args = { "clipboard", "list" }
	local q = noctalia.string.trim(query)
	if q ~= "" then
		table.insert(args, q)
	end
	table.insert(args, "--limit=80")
	table.insert(args, "--json")
	store.fetch("d_clip", args)
end

-- The full text of the chosen text entry (images show their cached picture and need no fetch).
local function loadDetail()
	local e = selected()
	if e == nil or e.kind == "image" then
		return
	end
	local id = tostring(e.id)
	if store.str(store.get("cb_detail_id"), "") == id then
		return
	end
	store.quiet("cb_detail_id", id)
	store.fetch("d_clipd", { "clipboard", "show", id, "--json" })
end

local function bytes(n)
	n = tonumber(n) or 0
	if n >= 1048576 then
		return string.format("%.1f MB", n / 1048576)
	end
	if n >= 1024 then
		return string.format("%.0f KB", n / 1024)
	end
	return tostring(n) .. " B"
end

local function choose(e)
	armedDelete = nil
	store.set("cb_sel", tostring(e.id))
	loadDetail()
end

local function afterChange()
	store.quiet("cb_detail_id", "")
	refreshList()
end

local function listColumn()
	local rows = {}
	for _, e in ipairs(filtered()) do
		local on = tostring(e.id) == tostring((selected() or {}).id)
		local badges = {}
		if e.pinned == true then
			table.insert(badges, ui.glyph({ name = "pin", size = 13, color = "primary" }))
		end
		table.insert(rows, kit.listRow({
			key = "cb-" .. tostring(e.id),
			glyph = KIND_GLYPH[e.kind] or "file-text",
			title = e.kind == "image" and "Image" or tostring(e.preview or ""),
			sub = e.kind == "image" and tostring(e.preview or "") or (tostring(e.kind) .. " - " .. bytes(e.size)),
			badges = badges,
			active = on,
			onClick = function() choose(e) end,
		}))
	end
	if #rows == 0 then
		table.insert(rows, ui.label({ text = query == "" and "The clipboard history is empty" or "Nothing matches", fontSize = 13, color = "on_surface_variant" }))
	end
	return ui.scroll({ width = 330, flexGrow = 1, gap = 6, padding = 2 }, rows)
end

local function previewColumn()
	local e = selected()
	if e == nil then
		return ui.column({ flexGrow = 1, align = "center", justify = "center", gap = 8 }, {
			ui.glyph({ name = "clipboard", size = 40, color = "on_surface_variant" }),
			ui.label({ text = "Copy something and it shows up here", fontSize = 13, color = "on_surface_variant" }),
		})
	end
	local body
	if e.kind == "image" then
		local thumb = store.str(e.thumb, "")
		if thumb ~= "" then
			body = ui.image({ key = "cbimg-" .. tostring(e.id), path = thumb, fit = "contain", radius = 12, flexGrow = 1 })
		else
			body = ui.label({ text = "The picture could not be shown", fontSize = 12, color = "on_surface_variant" })
		end
	else
		local d = store.data("d_clipd", { text = "" })
		local text = store.str(d.text, tostring(e.preview or ""))
		body = ui.scroll({ flexGrow = 1, gap = 6, padding = 4 }, { ui.label({ text = text, fontSize = 13, maxLines = 60 }) })
	end
	local id = tostring(e.id)
	local actions = {
		kit.pill("cbcopy", "copy", "Copy", function()
			store.act({ "clipboard", "copy", id }, { ok = "Copied", glyph = "copy" })
		end, "primary"),
		kit.pill("cbpin", "pin", e.pinned == true and "Unpin" or "Pin", function()
			store.act({ "clipboard", "pin", id }, { after = afterChange })
		end),
		kit.pill("cbsave", "download", "Save", function()
			store.act({ "clipboard", "save", id }, { ok = "Saved to Downloads", glyph = "download" })
		end),
		kit.pill("cbdel", "trash", armedDelete == id and "Delete?" or "Delete", function()
			if armedDelete ~= id then
				armedDelete = id
				render()
				return
			end
			armedDelete = nil
			store.act({ "clipboard", "delete", id }, { after = afterChange })
		end, "danger"),
	}
	return ui.column({ flexGrow = 1, gap = 10 }, {
		ui.row({ gap = 8, align = "center" }, {
			kit.badge(string.upper(tostring(e.kind)), "primary", KIND_GLYPH[e.kind]),
			ui.label({ text = bytes(e.size), fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
		}),
		body,
		ui.row({ gap = 8, justify = "end" }, actions),
	})
end

-- Moves the highlight by delta inside the filtered list and loads the preview.
local function move(delta)
	local list = filtered()
	if #list == 0 then return end
	local cur = selected()
	local at = 1
	for i, e in ipairs(list) do
		if cur ~= nil and tostring(e.id) == tostring(cur.id) then at = i end
	end
	choose(list[kit.clamp(at, delta, #list)])
end

-- Copies the highlighted entry back to the clipboard and closes (Enter).
local function copyAndClose()
	local e = selected()
	if e == nil then return end
	bxos.run({ "clipboard", "copy", tostring(e.id) }, function(ok, msg)
		if not ok then store.toast("Could not copy the entry" .. (msg ~= "" and (": " .. msg) or ""), "alert-circle", 8) end
	end, 30000)
	panel.close()
end

local function clearButton()
	return kit.pill("cbclear", "trash", armedClear and "Click again to clear" or "Clear history", function()
		if #entries() == 0 then return end
		if not armedClear then
			armedClear = true
			render()
			return
		end
		armedClear = false
		store.act({ "clipboard", "clear" }, { ok = "Clipboard history cleared", glyph = "trash", after = afterChange })
	end, armedClear and "danger" or nil)
end

function render()
	local cur = store.str(store.get("cb_filter"), "all")
	local pills = {}
	for _, f in ipairs(FILTERS) do
		table.insert(pills, kit.pill("cbf-" .. f[1], nil, f[2], function()
			store.set("cb_filter", f[1])
			loadDetail()
		end, cur == f[1] and "primary" or nil))
	end
	local head = kit.header({ glyph = "clipboard", title = "Clipboard", caption = #entries() .. " entries", tone = "primary" })
	local search = ui.input({ key = "cbq", placeholder = "Search the history", focus = true, flexGrow = 1, value = query, onChange = function(t)
		query = t or ""
		refreshList()
	end })
	panel.render(ui.column({ gap = 12, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, {
		top.row("clipboard", head),
		ui.row({ gap = 8, align = "center" }, { search, clearButton() }),
		ui.row({ gap = 6 }, pills),
		ui.row({ gap = 14, flexGrow = 1 }, { listColumn(), ui.separator({ orientation = "vertical" }), previewColumn() }),
	}))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(_context)
	kit.frostOn("connect:clipboard")
	panel.setWantsSecondTicks(true)
	query = ""
	armedDelete = nil
	armedClear = false
	store.quiet("cb_detail_id", "")
	render()
	refreshList()
end

function onKey(chord, pressed)
	if not pressed then return end
	if chord == "Up" then move(-1)
	elseif chord == "Down" then move(1)
	elseif chord == "Page_Up" then move(-8)
	elseif chord == "Page_Down" then move(8)
	elseif chord == "Return" or chord == "KP_Enter" then copyAndClose()
	elseif chord == "F3" then bxos.swapWindow("bxos/connect", "clipboard")
	elseif chord == "Escape" then panel.close()
	end
end

function onClose()
	kit.frostOff("connect:clipboard")
	panel.setWantsSecondTicks(false)
end
